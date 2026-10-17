//
//  TradeService.swift
//  Nomenklatura
//
//  The one per-turn trade model. Every trade relationship is a
//  TradeAgreement on the ledger (game.tradeAgreements): the starter barter
//  pacts, and one agreement per signed trade treaty. Each turn, from the
//  international step (InternationalEventService.processTurn), this service:
//    1. keeps the ledger in step with the treaties — a new trade treaty opens
//       an agreement, a lapsed or abrogated one closes it;
//    2. gates every agreement on the partner's hostility — trade with a
//       partner at war with us, under our sanctions, deeply hostile or on the
//       brink is suspended (its commodity flows and income stop) and resumes
//       once relations recover;
//    3. ages agreements (expiry; a pact with a friendly partner is renewed)
//       and pays the income of agreements settled in money. Agreements
//       settled in goods pay through their commodity flows, which the supply
//       chain applies while the agreement is active (EconomySupplyChainEngine).
//

import Foundation
import SwiftData

@MainActor
final class TradeService {
    static let shared = TradeService()
    private init() {}

    /// Ledger id prefix of the agreement backing a trade treaty.
    static let treatyAgreementPrefix = "treaty:"

    // MARK: - Turn Processing

    func processTurn(game: Game) {
        reconcileTreaties(game: game)

        var partners: [String: ForeignCountry] = [:]
        for country in game.foreignCountries { partners[country.countryId] = country }

        for agreement in game.tradeAgreements.sorted(by: Self.ledgerOrder) {
            guard let partner = partners[agreement.partnerCountryId] else { continue }

            switch agreement.status {
            case .active:
                if isTradeHostile(partner, game: game) {
                    agreement.suspend()
                    log(game, "Trade with \(partner.name) suspended: the \(agreement.agreementName) is frozen while relations are hostile.")
                    continue
                }
            case .suspended:
                guard canResumeTrade(with: partner, game: game) else { continue }
                agreement.resume()
                log(game, "Trade with \(partner.name) resumes under the \(agreement.agreementName).")
            default:
                continue
            }

            agreement.processTurn()
            agreement.checkExpiration(currentTurn: game.turnNumber)
            if agreement.status == .expired {
                guard partner.relationshipScore >= BalanceConfig.tradeRenewalRelationshipMin else {
                    log(game, "The \(agreement.agreementName) has lapsed; \(partner.name) declined to renew it.")
                    continue
                }
                agreement.activate(on: game.turnNumber)
                agreement.turnsActive = 0
            }

            if !agreement.hasCommodityFlows {
                game.applyStat("treasury", change: agreement.treasuryEffect)
                game.applyStat("industrialOutput", change: agreement.industrialEffect)
                game.applyStat("foodSupply", change: agreement.foodEffect)
            }
        }
    }

    // MARK: - Hostility Gate

    /// Trade stops with a partner we are fighting or sanctioning, one whose
    /// relations have collapsed, or one on the brink of conflict.
    func isTradeHostile(_ partner: ForeignCountry, game: Game) -> Bool {
        isAtWar(with: partner, game: game)
            || game.sanctionedCountryIds.contains(partner.countryId)
            || partner.relationshipScore < BalanceConfig.tradeSuspendRelationshipBelow
            || partner.diplomaticTension >= BalanceConfig.tradeSuspendTensionAtOrAbove
    }

    /// A suspended partner trades again only once relations are clearly
    /// better than the point at which trade stopped.
    func canResumeTrade(with partner: ForeignCountry, game: Game) -> Bool {
        !isAtWar(with: partner, game: game)
            && !game.sanctionedCountryIds.contains(partner.countryId)
            && partner.relationshipScore >= BalanceConfig.tradeResumeRelationshipAtOrAbove
            && partner.diplomaticTension < BalanceConfig.tradeResumeTensionBelow
    }

    private func isAtWar(with partner: ForeignCountry, game: Game) -> Bool {
        partner.status == .atWar
            || game.flags.contains("war_with_\(partner.countryId)")
            || game.activeOccupations.contains { $0.countryId == partner.countryId }
    }

    // MARK: - Signing

    /// Sign a trade treaty with `country` (an accepted trade proposal) and
    /// open its ledger agreement at once.
    func signTradeAgreement(with country: ForeignCountry, game: Game) {
        guard !country.hasTreaty(of: .tradeAgreement) else { return }
        let treaty = ActiveTreaty(
            type: .tradeAgreement,
            signedTurn: game.turnNumber,
            expirationTurn: game.turnNumber + BalanceConfig.treatyDurationTurns,
            terms: "Trade Agreement with \(country.name)",
            isSecret: false
        )
        country.addTreaty(treaty)
        treatySigned(treaty, with: country, game: game)
    }

    /// A trade treaty was just signed (by any path): commerce grows and the
    /// treaty's ledger agreement opens.
    func treatySigned(_ treaty: ActiveTreaty, with country: ForeignCountry, game: Game) {
        guard treaty.type == .tradeAgreement else { return }
        country.tradeVolume = min(100, country.tradeVolume + BalanceConfig.tradeAgreementVolumeGain)
        if !game.tradeAgreements.contains(where: { $0.agreementId == Self.treatyAgreementPrefix + treaty.id }) {
            openLedgerAgreement(for: treaty, with: country, game: game)
        }
    }

    // MARK: - Disruption

    /// A hostile power squeezes our commerce: a one-off treasury loss and
    /// lost trade volume. Returns the treasury loss.
    @discardableResult
    func applyTradeDisruption(from country: ForeignCountry, game: Game) -> Int {
        let loss = max(1, country.economicPower / BalanceConfig.tradeDisruptionTreasuryDivisor)
        game.applyStat("treasury", change: -loss)
        country.tradeVolume = max(0, country.tradeVolume - BalanceConfig.tradeDisruptionVolumeLoss)
        return loss
    }

    // MARK: - Ledger

    /// Every trade treaty has exactly one live ledger agreement; one whose
    /// treaty has lapsed or been abrogated is closed. Also migrates saves
    /// whose trade treaties predate the ledger (they paid a flat stipend).
    private func reconcileTreaties(game: Game) {
        var backing: [String: TradeAgreement] = [:]
        for agreement in game.tradeAgreements where agreement.agreementId.hasPrefix(Self.treatyAgreementPrefix) {
            backing[agreement.agreementId] = agreement
        }

        var liveIds: Set<String> = []
        for country in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) {
            for treaty in country.treaties where treaty.type == .tradeAgreement {
                let ledgerId = Self.treatyAgreementPrefix + treaty.id
                liveIds.insert(ledgerId)
                if backing[ledgerId] == nil {
                    openLedgerAgreement(for: treaty, with: country, game: game)
                }
            }
        }

        for (ledgerId, agreement) in backing
        where !liveIds.contains(ledgerId) && (agreement.status == .active || agreement.status == .suspended) {
            agreement.terminate()
        }
    }

    private func openLedgerAgreement(for treaty: ActiveTreaty, with country: ForeignCountry, game: Game) {
        let agreement = TradeAgreement.createBasicTrade(with: country, tradeVolume: country.tradeVolume, turn: game.turnNumber)
        agreement.agreementId = Self.treatyAgreementPrefix + treaty.id
        agreement.durationTurns = nil   // lives exactly as long as its treaty
        agreement.treasuryEffect = max(1, min(
            BalanceConfig.tradeIncomePerAgreementCap,
            country.tradeVolume / BalanceConfig.tradeIncomeVolumeDivisor
        ))
        agreement.activate(on: game.turnNumber)
        game.modelContext?.insert(agreement)
        agreement.game = game
        if !game.tradeAgreements.contains(where: { $0.id == agreement.id }) {
            game.tradeAgreements.append(agreement)
        }
    }

    /// Stable processing order (relationship arrays have no guaranteed order).
    private static func ledgerOrder(_ a: TradeAgreement, _ b: TradeAgreement) -> Bool {
        (a.turnSigned, a.partnerCountryId, a.agreementName, a.agreementId)
            < (b.turnSigned, b.partnerCountryId, b.agreementName, b.agreementId)
    }

    private func log(_ game: Game, _ summary: String) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .narrative, summary: summary)
        event.game = game
        game.events.append(event)
    }
}
