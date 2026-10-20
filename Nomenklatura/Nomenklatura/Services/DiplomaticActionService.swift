//
//  DiplomaticActionService.swift
//  Nomenklatura
//
//  Executes the Foreign Affairs bureau's actions (design §10.6). One
//  validation with the Year 104 gates, one success chance that is shown,
//  stored and rolled, the effects, ripples and delayed consequences, the
//  treaties, the Committee route (ruling R21), the record store the
//  newspaper reads, the cooldowns, and the recurring states (trade measures,
//  the expeditionary contingent). Conforms to BureauActionOwner (§10.1) so the
//  directive phase, the portal and the harness see one price, one
//  availability and one preview per action, and to DirectiveTargetOptions
//  so the directive phase can pick a treaty.
//

import Foundation
import SwiftData

// MARK: - Action Execution Result

/// Result of executing a diplomatic action
struct ActionExecutionResult {
    let succeeded: Bool
    let description: String
    let effectsApplied: DiplomaticEffects
    let triggeredEvents: [String]
    let pendingRecord: DiplomaticActionRecord?
    /// True on every path past validation: an immediate roll won or lost, a
    /// pending record, or a motion queued for the Committee. The directive
    /// point is spent when this is true (R17), never on a refusal.
    let tookEffect: Bool
    /// The roll made (0 when nothing rolled) and the chance it rolled
    /// against, which is the chance the previews showed.
    let roll: Int
    let successChance: Int

    var isPending: Bool {
        pendingRecord != nil && !succeeded
    }

    /// A validation failure: nothing happened and nothing is owed.
    static func refused(_ reason: String) -> ActionExecutionResult {
        ActionExecutionResult(
            succeeded: false,
            description: reason,
            effectsApplied: DiplomaticEffects(),
            triggeredEvents: [],
            pendingRecord: nil,
            tookEffect: false,
            roll: 0,
            successChance: 0
        )
    }
}

// MARK: - Diplomatic Action Service

@MainActor
final class DiplomaticActionService: BureauActionOwner {

    static let shared = DiplomaticActionService()

    let bureau: ExpandedCareerTrack = .foreignAffairs

    init() {
        BureauActionRegistry.register(self)
    }

    // MARK: - Available Actions

    /// Every action is the General Secretary's; the bureau has no track gate.
    func availableActions(for game: Game) -> [DiplomaticAction] {
        DiplomaticAction.allActions
    }

    /// Get actions on cooldown
    func actionsOnCooldown(for game: Game) -> [String: Int] {
        let tracker = getCooldownTracker(for: game)
        var onCooldown: [String: Int] = [:]

        for action in DiplomaticAction.allActions {
            let remaining = tracker.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
            if remaining > 0 {
                onCooldown[action.id] = remaining
            }
        }

        return onCooldown
    }

    // The directive cards (`dir_<id>`) come from the one builder,
    // `BureauTask.directiveTasks(for: .foreignAffairs, game:)`, which reads
    // this owner's `availability` (§10.1, 10.6.6 item 17).

    // MARK: - Validation

    /// Validate whether an action can be executed against this target. A
    /// country or treaty action needs its target here; `availability(of:target:game:)`
    /// answers the no-target question the card builder asks.
    func validateAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        treatyId: String? = nil,
        for game: Game
    ) -> ActionValidationResult {
        validate(action, targetCountry: targetCountry, treatyId: treatyId, game: game, skipCooldown: false)
    }

    private func validate(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        treatyId: String?,
        game: Game,
        skipCooldown: Bool
    ) -> ActionValidationResult {
        if let reason = targetIndependentLock(action, game: game, skipCooldown: skipCooldown) {
            return .failure(reason)
        }

        switch action.targetType {
        case .country:
            guard let country = targetCountry else {
                return .failure("Must select a target country")
            }
            if let reason = targetLock(action, country: country, treatyId: treatyId, game: game) {
                return .failure(reason)
            }
        case .treaty:
            // Treaty actions need a treaty partner; without one the roll would
            // apply no effects and only burn the cooldown.
            guard let country = targetCountry else {
                return .failure("Must select a country with an active treaty")
            }
            if let reason = targetLock(action, country: country, treatyId: treatyId, game: game) {
                return .failure(reason)
            }
        case .bloc, .organization, .none:
            break
        }

        return .success(chance: calculateSuccessChance(action, targetCountry: targetCountry, game: game))
    }

    /// The checks that do not depend on the target: cooldown and treasury.
    private func targetIndependentLock(_ action: DiplomaticAction, game: Game, skipCooldown: Bool) -> String? {
        if !skipCooldown {
            let tracker = getCooldownTracker(for: game)
            if tracker.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
                let remaining = tracker.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
                return "On cooldown for \(remaining) more turn(s)"
            }
        }

        // One-off treasury is refused when short (R5).
        if action.successEffects.treasuryCost > 0 {
            guard game.treasury >= action.successEffects.treasuryCost else {
                return "Insufficient treasury (need \(action.successEffects.treasuryCost))"
            }
        }

        return nil
    }

    /// The per-target gates (10.6.2): the persistent states and their
    /// reciprocals, the one-per-partner treaties, the bloc and nuclear gates,
    /// and the squeeze's one target.
    private func targetLock(_ action: DiplomaticAction, country: ForeignCountry, treatyId: String?, game: Game) -> String? {
        switch action.id {
        case "declare_sanctions":
            if game.sanctionedCountryIds.contains(country.countryId) {
                return "\(country.name) is already under sanctions"
            }

        case "lift_sanctions":
            if !game.sanctionedCountryIds.contains(country.countryId) {
                return "No active sanctions against \(country.name)"
            }

        case "authorize_intervention":
            // Never a nuclear-armed or Concord state: the contingent goes to
            // the Compact's smaller members and the Unaligned.
            if country.hasNuclearWeapons {
                return "\(country.name) is a nuclear power; the General Staff will not plan against it"
            }
            if country.politicalBloc == .capitalist {
                return "An operation against a Concord state is a war with the Concord"
            }
            if game.activeOccupations.contains(where: { $0.countryId == country.countryId }) {
                return "Forces are already committed in \(country.name)"
            }

        case "withdraw_forces":
            if !game.activeOccupations.contains(where: { $0.countryId == country.countryId }) {
                return "No forces deployed in \(country.name)"
            }

        case "propose_defense_pact":
            // Compact targets only, one per partner (item 7).
            if country.politicalBloc != .socialist {
                return "A defense treaty binds only a Compact partner"
            }
            if country.hasTreaty(of: .mutualDefense) {
                return "A defense treaty with \(country.name) already stands"
            }

        case "negotiate_aid":
            // Compact and Unaligned targets only, one per partner (item 7):
            // the PSR lends to them, never to the Concord or the rival.
            if country.politicalBloc == .capitalist || country.politicalBloc == .rival {
                return "\(country.name) takes no credit from the PSR"
            }
            if country.hasTreaty(of: .aidPackage) {
                return "A credit package with \(country.name) is already running"
            }

        case "rare_earth_squeeze":
            // The controls are set from the Concord's leading state (§6.4),
            // so the licenses are withheld from it alone.
            guard let lead = concordLead(in: game) else {
                return "No Concord state keeps a Denial Roll"
            }
            if country.countryId != lead.countryId {
                return "The licenses are withheld from \(lead.name), which sets the controls"
            }
            // P5: refused while §6.3's End-Use Pledge runs, at §3 peripheryStage > 2,
            // and for good once TechFirmState.rareEarthLeverage reaches 0.

        case "abrogate_treaty":
            guard !country.treaties.isEmpty else {
                return "No active treaty with \(country.name)"
            }
            if let treatyId, !country.treaties.contains(where: { $0.id == treatyId }) {
                return "That treaty with \(country.name) no longer stands"
            }

        default:
            break
        }
        return nil
    }

    /// Why a country or treaty action has no eligible target at all.
    private func noTargetReason(for action: DiplomaticAction) -> String {
        switch action.id {
        case "lift_sanctions": return "No trade measures are in force"
        case "withdraw_forces": return "No contingent is deployed"
        case "abrogate_treaty": return "No treaty is held"
        case "propose_defense_pact": return "No Compact partner is without a defense treaty"
        case "negotiate_aid": return "No Compact or Unaligned partner is without a credit package"
        case "rare_earth_squeeze": return "The Concord's leading state cannot be squeezed now"
        default: return "No eligible country"
        }
    }

    // MARK: - BureauActionOwner

    /// nil when the action can be signed now with this target. With no target,
    /// a country or treaty action is available when at least one country
    /// passes its gates, scanned in sorted `countryId` order (item 17's
    /// nil-target mode); the per-country checks stay with the picker.
    func availability(of actionId: String, target: DirectiveTarget?, game: Game) -> LockReason? {
        guard let action = DiplomaticAction.action(withId: actionId) else {
            return .other("Unknown diplomatic action")
        }
        if let reason = targetIndependentLock(action, game: game, skipCooldown: false) {
            let remaining = actionsOnCooldown(for: game)[action.id] ?? 0
            return remaining > 0 ? .cooldownActive(turnsRemaining: remaining) : .other(reason)
        }

        switch target {
        case .country(let countryId):
            guard let country = country(withId: countryId, in: game) else { return .other("Unknown country") }
            return targetLock(action, country: country, treatyId: nil, game: game).map { .other($0) }

        case .treaty(let treatyId):
            guard let held = countryHoldingTreaty(id: treatyId, in: game) else {
                return .other("That treaty no longer stands")
            }
            return targetLock(action, country: held.country, treatyId: treatyId, game: game).map { .other($0) }

        case nil:
            guard action.targetType == .country || action.targetType == .treaty else { return nil }
            let passes = sortedCountries(in: game).contains { country in
                targetLock(action, country: country, treatyId: nil, game: game) == nil
            }
            return passes ? nil : .other(noTargetReason(for: action))

        default:
            return .other("Not a Foreign Affairs target")
        }
    }

    /// The projected effects, with no RNG: the success effects as stat deltas,
    /// keyed per country where there is one, and the chance as an estimate.
    func preview(_ actionId: String, target: DirectiveTarget?, game: Game) -> LeverPreview {
        guard let action = DiplomaticAction.action(withId: actionId) else { return LeverPreview() }
        let country: ForeignCountry?
        switch target {
        case .country(let id): country = self.country(withId: id, in: game)
        case .treaty(let id): country = countryHoldingTreaty(id: id, in: game)?.country
        default: country = nil
        }

        let effects = action.successEffects
        var deltas: [String: Int] = [:]
        if effects.treasuryCost != 0 { deltas["treasury"] = -effects.treasuryCost }
        if effects.standingChange != 0 { deltas["standing"] = effects.standingChange }
        if effects.networkChange != 0 { deltas["network"] = effects.networkChange }
        let suffix = country.map { ":\($0.countryId)" } ?? ""
        if effects.relationshipChange != 0 { deltas["relationship\(suffix)"] = effects.relationshipChange }
        if effects.tensionChange != 0 { deltas["tension\(suffix)"] = effects.tensionChange }
        if effects.intelligenceChange != 0 { deltas["intelligenceAssets\(suffix)"] = effects.intelligenceChange }
        if effects.counterIntelChange != 0 { deltas["espionage\(suffix)"] = effects.counterIntelChange }

        var preview = LeverPreview(statDeltas: deltas)
        preview.estimateDeltas["successChance"] = Double(calculateSuccessChance(action, targetCountry: country, game: game))
        return preview
    }

    /// The four costs of each action (§7.1.7, 10.6.2–10.6.3).
    func fourCosts(for actionId: String) -> FourCosts? {
        Self.fourCostsTable[actionId]
    }

    private static let fourCostsTable: [String: FourCosts] = [
        "propose_cultural_exchange": FourCosts(
            fiscal: "Treasury −5 at signing: the places, the stipends, the visiting lecturers.",
            informational: "The partner's newsrooms learn what our students say abroad.",
            agent: "The Ministry's exchange office picks the names; its clients travel first.",
            backlash: "A Concord partner keeps the students who stay. A refusal costs standing abroad −2.",
            overused: "Repeated with one partner it buys nothing new: the relationship term shrinks as the score climbs."
        ),
        "recommend_protest": FourCosts(
            fiscal: "Nothing at the briefing. The retaliation it invites costs treasury −3…−8 within three turns.",
            informational: "The spokesperson's line becomes the Ministry's reading of the partner.",
            agent: "The Minister signs a rebuke they did not choose.",
            backlash: "Hostile: the partner retaliates in proportion, and a bordering state's frontier zone hardens.",
            overused: "Every two turns the rebuke is routine. The partner stops hearing it and the retaliations stack."
        ),
        "negotiate_trade": FourCosts(
            fiscal: "Nothing at signing; treasury +15 on success and a ledger agreement for 40 turns.",
            informational: "The ledger's income is the Finance ministry's figure, not the customs house's.",
            agent: "The trading houses that broker the terms take their share of the volume.",
            backlash: "A failed round costs relations −5 and standing −3; hawks at home read any accord with the Concord as weakness.",
            overused: "A second accord with one partner renews the first: no second income, no second volume."
        ),
        "expand_embassy": FourCosts(
            fiscal: "Treasury −10 for the new wing and its staff.",
            informational: "The new posts go to Commission officers under cover; their cables are the Chair's before they are yours.",
            agent: "Reliance on the Chair of the State Security Commission +1.",
            backlash: "Assets abroad +10 raise the stake a host can expose.",
            overused: "Ten turns between expansions; each one deepens the Chair's hold on the overseas picture."
        ),
        "authorize_backchannel": FourCosts(
            fiscal: "None.",
            informational: "A channel the Ministry does not run: what passes through it reaches you as the Chair reports it.",
            agent: "Reliance on the Chair +1; the channel is the Chair's people.",
            backlash: "Exposed, it costs relations −10 and tension +10, and the partner's bloc learns you deal in secret.",
            overused: "Every five turns. A partner approached too often stops treating the channel as discreet."
        ),
        "propose_defense_pact": FourCosts(
            fiscal: "Nothing at signing; the Concord's answer costs standing abroad and treasury in retaliation.",
            informational: "The treaty's clauses commit forces the Defense Council has not counted.",
            agent: "The General Staff gains a mission abroad, and a claim on the budget to match it.",
            backlash: "Tension +15 with the partner's rivals; every Concord state's tension climbs a point a turn while a treaty stands.",
            overused: "One treaty per partner, 40 turns. Two or more drive the Union toward the superpower-crisis line."
        ),
        "negotiate_aid": FourCosts(
            fiscal: "Treasury −20 at signing, then −2 a turn for 20 turns as the report's \"Development credit\" line.",
            informational: "The recipient's project reports are padded: the Grid's influence reading for that country runs +10 while the package runs.",
            agent: "The ambassador for that country skims: corruption +1 a package.",
            backlash: "A kit market adds Concord alarm +2; three packages running draw a \"debt diplomacy\" report, alarm +5 and standing abroad −2.",
            overused: "One package per partner. Credit the Concord reads as credit for kits hastens its de-risking."
        ),
        "expel_diplomats": FourCosts(
            fiscal: "Nothing at the order; retaliation costs treasury −3…−8.",
            informational: "The host expels ours in turn: assets abroad −10, and that turn's station or operation roll there runs +10 exposure.",
            agent: "Counter-intelligence takes the credit and the files.",
            backlash: "Relations −25, tension +20; the partner's allies protest, and a large enough swing brings a military buildup.",
            overused: "Every eight turns. Each expulsion strips the embassy that reads the host for you."
        ),
        "summit_diplomacy": FourCosts(
            fiscal: "Nothing at the announcement.",
            informational: "While you are abroad the plenum's plotters have the capital to themselves.",
            agent: "The General Office arranges the trip; the Minister is a passenger at their own summit.",
            backlash: "A failed summit costs relations −15, tension +10 and standing −10.",
            overused: "Twenty turns between summits; the one way back from the superpower-crisis line is spent on small partners."
        ),
        "declare_sanctions": FourCosts(
            fiscal: "Our treasury −max(2, trade volume/10) a turn while the measures stand; every agreement with the target is suspended.",
            informational: "Suspended accords stop the customs figures that told you what the partner buys.",
            agent: "The license office sells exemptions; the trading houses route around the holds.",
            backlash: "Relations −40, bloc −10, tension +35; measures on a Concord state add alarm +5, and on the Union cross the superpower-crisis line.",
            overused: "Fifteen turns between measures. Measures on a supplier are a self-inflicted squeeze on components or energy."
        ),
        "lift_sanctions": FourCosts(
            fiscal: "None; the per-turn loss ends.",
            informational: "The customs figures return a quarter late.",
            agent: "The license office loses its exemption trade.",
            backlash: "Conciliatory: hawks at home read it as retreat.",
            overused: "Three turns between lifts; measures lifted and re-imposed read as caprice."
        ),
        "authorize_intervention": FourCosts(
            fiscal: "Treasury −50 at the order (−75 if it fails), then −4 a turn as the \"Expeditionary contingent\" line; military loyalty −1 a turn.",
            informational: "Field reports are the General Staff's; casualty figures reach the Politburo late and low.",
            agent: "The General Staff gains a theater and the standing that comes with it.",
            backlash: "Concord alarm +10 at the start and +0.5 a turn; workers and rural grievance every four turns; tension +50 with the target and its bloc.",
            overused: "Twenty-five turns between operations. A second contingent doubles every drain and halves the army's patience."
        ),
        "withdraw_forces": FourCosts(
            fiscal: "None; the contingent's drain ends.",
            informational: "The last reports from the theater are the only honest ones.",
            agent: "The General Staff loses a theater; its commanders remember who ordered the return.",
            backlash: "Standing −5; relations +5 and tension −10 with the target.",
            overused: "Five turns between returns. A contingent sent and brought home within a year reads as indecision."
        ),
        "rare_earth_squeeze": FourCosts(
            fiscal: "Brechtland answers for the Concord: the Machinery Accord is suspended for four turns and the shortfall is bought at the strategic import price. Retaliation costs treasury −3…−8.",
            informational: "The licenses become a padded trade: Ulmark's figures distort +3 while the withheld concentrate finds the smugglers.",
            agent: "The Ulmark First Secretary sells exemptions: corruption +2.",
            backlash: "Ulmark's workers grievance +3 as shifts are cut; Union tension +10 (+15 on failure) toward the superpower-crisis line; Concord alarm +3 (+8 on failure).",
            overused: "Each use spends 25 of 100 leverage. At 25 or below a use adds alarm +10; at 0 the action is gone and the alarm floor rises to 15."
        ),
        "abrogate_treaty": FourCosts(
            fiscal: "Nothing at signing. A withdrawn trade accord ends its ledger income; a withdrawn credit package ends its drain.",
            informational: "The partner's figures stop with the accord.",
            agent: "The Ministry's treaty office loses the file it administered.",
            backlash: "Relations −35, bloc −10, tension +25; hawkish toward a Concord or rival partner.",
            overused: "Fifteen turns between withdrawals. A state that tears up accords finds no one to sign the next."
        )
    ]

    /// A Committee-flagged action that was put to the vote (R21). Parses the
    /// lever id, re-runs the gates against that country or treaty and, on a
    /// pass, executes with no bypass price. A rejected or lapsed item refunds
    /// nothing: the DP went at signing and the cooldown runs either way.
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard let leverId = item.relatedLeverId,
              let parsed = LeverAgendaId.parse(leverId),
              parsed.bureau == .foreignAffairs,
              let action = DiplomaticAction.action(withId: parsed.actionId) else { return }

        // The cooldown belongs to the motion, not the vote. `queueForCommittee`
        // starts it; a motion queued by another route (none sets a cooldown)
        // starts it here at the latest.
        if !getCooldownTracker(for: game).isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            setCooldown(actionId: action.id, cooldownTurns: action.cooldownTurns, for: game)
        }

        guard passed else {
            logEvent(game, importance: 5, "The Standing Committee declined \(action.name).")
            return
        }

        var country: ForeignCountry?
        var treatyId: String?
        if let key = parsed.targetKey {
            if action.targetType == .treaty {
                if let held = countryHoldingTreaty(id: key, in: game) {
                    country = held.country
                    treatyId = key
                }
            } else {
                country = self.country(withId: key, in: game)
            }
            if country == nil {
                logEvent(game, importance: 5, "\(action.name): the Committee's approval lapsed; its target no longer stands.")
                return
            }
        }

        let validation = validate(action, targetCountry: country, treatyId: treatyId, game: game, skipCooldown: true)
        guard validation.canExecute else {
            logEvent(game, importance: 5, "\(action.name): the Committee's approval lapsed. \(validation.reason ?? "")")
            return
        }

        logEvent(game, importance: 5, "The Standing Committee approved \(action.name).")
        _ = performAction(
            action,
            targetCountry: country,
            treatyId: treatyId,
            game: game,
            successChance: validation.successChance,
            applyCooldown: false
        )
    }

    // MARK: - Success Calculation

    /// The one success chance: shown on the tiles and pickers, stored in the
    /// result and rolled against. The Position-8 tier bonus is folded into
    /// each base, and the Minister's competence scales the sum inside the
    /// 5–95 clamp (§10.1 rule 5), so no roll exceeds 95.
    func calculateSuccessChance(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        game: Game
    ) -> Int {
        var chance = action.baseSuccessChance

        // Network bonus (connections help diplomacy)
        let networkBonus = min(10, game.network / 10)
        chance += networkBonus

        // Standing bonus (reputation matters)
        let standingBonus = min(5, game.standing / 20)
        chance += standingBonus

        // Target country relationship modifier
        if let country = targetCountry {
            // Better relations = easier positive actions
            if action.successEffects.relationshipChange > 0 {
                let relationshipBonus = country.relationshipScore / 10
                chance += relationshipBonus
            }
            // Better relations = harder negative actions
            else if action.successEffects.relationshipChange < 0 {
                let relationshipPenalty = country.relationshipScore / 15
                chance -= relationshipPenalty
            }

            // Ally bonus for friendly actions
            if country.politicalBloc == .socialist && action.successEffects.relationshipChange > 0 {
                chance += 10
            }

            // Penalty against powerful nations
            if country.militaryStrength > 70 {
                chance -= 5
            }

            // Intelligence level affects covert actions
            // (backchannel absorbed request_intel's covert-intel niche)
            if action.id == "authorize_backchannel" {
                let intelBonus = country.ourIntelligenceAssets / 10
                chance += intelBonus
            }

            // Item 13: the ambassador who answers for this country.
            chance += embassyTerm(for: country, game: game)

            // P5: rare_earth_squeeze × TechFirmState.rareEarthLeverage / 100.
        }

        // Risk level affects chance
        switch action.riskLevel {
        case .minimal: chance += 5
        case .low: chance += 0
        case .moderate: chance -= 5
        case .high: chance -= 10
        case .extreme: chance -= 15
        }

        // P3: §4.8's hawkish term, +(N − 50)/5 below base 100.

        // The bureau chief's competence scales the chance (0.85–1.15).
        let chiefModifier = bureauChief(for: ExpandedCareerTrack.foreignAffairs.rawValue, in: game)?.competenceSuccessModifier ?? 1.0
        chance = Int((Double(chance) * chiefModifier).rounded())

        return max(5, min(95, chance))
    }

    /// The ambassador's term: (competence − 50)/10, −`dipEmbassyAgainstPenalty`
    /// while he is against you, −`dipEmbassyVacantPenalty` while the post is
    /// vacant; 0 for a country no embassy answers for.
    private func embassyTerm(for country: ForeignCountry, game: Game) -> Int {
        guard let postId = Self.embassyPost(for: country.countryId) else { return 0 }
        let service = NomenklaturaService.shared
        guard let holder = service.holder(of: postId, in: game) else {
            return -BalanceConfig.dipEmbassyVacantPenalty
        }
        var term = (holder.personalityCompetent - 50) / 10
        if let board = service.board(in: game),
           service.stance(forScore: service.stanceScore(of: holder, board: board, game: game)) == .against {
            term -= BalanceConfig.dipEmbassyAgainstPenalty
        }
        return term
    }

    /// Which embassy post answers for a country (item 13). This is
    /// `WorldCast.embassyPost` once C3's roster lands; until then the design's
    /// map, which reads nothing on the legacy roster. The Concord and the
    /// rival have none.
    static func embassyPost(for countryId: String) -> String? {
        switch countryId {
        case "zimograd", "velmora": return "embassy_fraternal"
        case "karsk", "meridia", "aurenne": return "embassy_distant"
        case "federated_states", "marzovia": return "embassy_nonaligned"
        default: return nil
        }
    }

    /// The Concord's leading state, the squeeze's one target (10.6.3). This is
    /// `WorldCast.superpowerId` once C3's roster lands; until then the
    /// strongest Concord (capitalist-bloc) state, ties by countryId.
    func concordLead(in game: Game) -> ForeignCountry? {
        if let union = country(withId: "atlantic_union", in: game) { return union }
        return game.foreignCountries
            .filter { $0.politicalBloc == .capitalist }
            .sorted { a, b in
                a.militaryStrength != b.militaryStrength
                    ? a.militaryStrength > b.militaryStrength
                    : a.countryId < b.countryId
            }
            .first
    }

    // MARK: - Hostility

    /// §4.8's one test (item 4): an act is hostile if it lowers the
    /// relationship, or raises tension without raising the relationship.
    /// `resolveAction` passes it to the ripples and to ConsequenceEngine, so a
    /// protest reaches a bordering state's frontier and draws retaliation
    /// instead of a treasury payout.
    static func isHostile(relationshipChange: Int, tensionChange: Int) -> Bool {
        relationshipChange < 0 || (tensionChange > 0 && relationshipChange <= 0)
    }

    // MARK: - Execution

    /// Execute a diplomatic action. `treatyId` names the treaty a withdrawal
    /// is aimed at. For a Committee-flagged action, `viaCommittee` puts the
    /// motion to the vote (R21; `resolveAgendaItem` executes it with no toll
    /// if it carries) and is refused when no Committee is seated; otherwise
    /// the action runs now at the tiered bypass price. `TurnCoordinator.executeDirective`
    /// spends the DP and records the bureau's use when the result `tookEffect`.
    func executeAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        treatyId: String? = nil,
        viaCommittee: Bool = false,
        for game: Game,
        modelContext: ModelContext
    ) -> ActionExecutionResult {
        // Final validation
        let validation = validateAction(action, targetCountry: targetCountry, treatyId: treatyId, for: game)
        guard validation.canExecute else {
            return .refused(validation.reason ?? "Cannot execute action")
        }

        if action.requiresCommitteeApproval {
            if viaCommittee {
                // The player chose the vote; a missing Committee is a refusal,
                // never a silent fall-through to the bypass toll.
                guard game.standingCommittee != nil else {
                    return .refused("No Standing Committee is seated to receive the motion")
                }
                return queueForCommittee(action, targetCountry: targetCountry, treatyId: treatyId, chance: validation.successChance, game: game)
            }
            // Act now: the tiered bypass price.
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

        return performAction(
            action,
            targetCountry: targetCountry,
            treatyId: treatyId,
            game: game,
            successChance: validation.successChance,
            applyCooldown: true
        )
    }

    /// Put to the Committee (R21): a `CommitteeAgendaItem` under
    /// `lever:foreign.<actionId>:<target>:<turn>`, carrying
    /// `committee_queued_<actionId>` in `triggeredEvents` so
    /// `TurnCoordinator.executeDiplomaticDirective` reads the route. The DP is
    /// spent and the cooldown starts now; `resolveAgendaItem` executes the
    /// motion if it passes. The caller has checked a Committee is seated.
    private func queueForCommittee(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        treatyId: String?,
        chance: Int,
        game: Game
    ) -> ActionExecutionResult {
        guard let committee = game.standingCommittee else {
            return .refused("No Standing Committee is seated to receive the motion")
        }
        let target: DirectiveTarget?
        if let treatyId {
            target = .treaty(treatyId)
        } else {
            target = targetCountry.map { .country($0.countryId) }
        }
        guard let leverId = LeverAgendaId.make(bureau: .foreignAffairs, actionId: action.id, target: target, turn: game.turnNumber) else {
            return .refused("This bureau cannot put motions to the Committee")
        }

        var agenda = committee.pendingAgenda
        if !agenda.contains(where: { $0.relatedLeverId == leverId }) {
            let title = targetCountry.map { "\(action.name): \($0.name)" } ?? action.name
            var item = CommitteeAgendaItem(
                title: title,
                description: action.description,
                category: .foreign,
                priority: action.riskLevel == .extreme ? .urgent : .important,
                sponsorId: "player",
                turnSubmitted: game.turnNumber
            )
            item.relatedLeverId = leverId
            agenda.append(item)
            committee.pendingAgenda = agenda
        }

        setCooldown(actionId: action.id, cooldownTurns: action.cooldownTurns, for: game)
        logEvent(game, importance: 4, "\(action.name) put to the Standing Committee.")

        return ActionExecutionResult(
            succeeded: false,
            description: "\(action.name) is on the Standing Committee's agenda. It executes if the vote carries.",
            effectsApplied: DiplomaticEffects(),
            triggeredEvents: ["committee_queued_\(action.id)"],
            pendingRecord: nil,
            tookEffect: true,
            roll: 0,
            successChance: chance
        )
    }

    /// Start a multi-turn action or resolve an immediate one. The one-off
    /// treasury is paid here, at signing and before any roll (§10.1 rule 3,
    /// R5): a summit's or an operation's cost is owed when it is announced,
    /// win or lose. `resolveAction` settles only what remains.
    private func performAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        treatyId: String?,
        game: Game,
        successChance: Int,
        applyCooldown: Bool
    ) -> ActionExecutionResult {
        let upfront = Self.treasuryPaidAtSigning(for: action)
        if upfront > 0 {
            game.applyStat("treasury", change: -upfront)
        }

        if action.executionTurns > 0 {
            return initiateMultiTurnAction(action, targetCountry: targetCountry, treatyId: treatyId, game: game, successChance: successChance, applyCooldown: applyCooldown)
        }
        return resolveAction(action, targetCountry: targetCountry, treatyId: treatyId, game: game, successChance: successChance, applyCooldown: applyCooldown, writeRecord: true)
    }

    /// The one-off cost charged at signing: the success cost when it is a
    /// cost. A gain (a negative cost) and a dearer failure settle at the roll.
    private static func treasuryPaidAtSigning(for action: DiplomaticAction) -> Int {
        max(0, action.successEffects.treasuryCost)
    }

    /// What the roll still owes or pays after the signing charge: a success
    /// pays out its gain; a failure that costs more than was paid charges the
    /// difference, and one that costs less refunds nothing.
    private static func treasurySettlement(for action: DiplomaticAction, effects: DiplomaticEffects, succeeded: Bool) -> Int {
        let remaining = effects.treasuryCost - treasuryPaidAtSigning(for: action)
        return succeeded ? -remaining : -max(0, remaining)
    }

    /// Initiate a multi-turn action (creates pending record)
    private func initiateMultiTurnAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        treatyId: String?,
        game: Game,
        successChance: Int,
        applyCooldown: Bool
    ) -> ActionExecutionResult {
        // Create pending action record
        let record = DiplomaticActionRecord(
            actionId: action.id,
            actionName: action.name,
            targetCountryId: targetCountry?.countryId,
            targetBlocId: nil,
            targetTreatyId: treatyId,
            initiatedTurn: game.turnNumber,
            completionTurn: game.turnNumber + action.executionTurns,
            initiatedBy: "player"
        )

        // Store pending action
        addRecord(record, for: game)

        if applyCooldown {
            setCooldown(actionId: action.id, cooldownTurns: action.cooldownTurns, for: game)
        }

        let description = "\(action.name) initiated. Will complete in \(action.executionTurns) turn(s)."

        return ActionExecutionResult(
            succeeded: false,
            description: description,
            effectsApplied: DiplomaticEffects(),
            triggeredEvents: [],
            pendingRecord: record,
            tookEffect: true,
            roll: 0,
            successChance: successChance
        )
    }

    /// Resolve an action (roll for success and apply effects).
    /// `applyCooldown` is false when resolving a pending multi-turn action,
    /// whose cooldown was already set at initiation; `writeRecord` is false
    /// then too, because the pending record is updated in place.
    private func resolveAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        treatyId: String?,
        game: Game,
        successChance: Int,
        applyCooldown: Bool,
        writeRecord: Bool
    ) -> ActionExecutionResult {
        // One draw, written back at once: ConsequenceEngine copies the same
        // stream next, and a deferred write would overwrite its draws (item 9).
        var rng = game.rng
        let roll = Int.random(in: 1...100, using: &rng)
        game.rng = rng
        let succeeded = roll <= successChance

        // Determine effects to apply
        let effects = succeeded ? action.successEffects : action.failureEffects

        // Apply effects
        var triggeredEvents: [String] = []

        applyEffects(
            effects,
            treasuryChange: Self.treasurySettlement(for: action, effects: effects, succeeded: succeeded),
            targetCountry: targetCountry,
            game: game
        )

        if let country = targetCountry {
            let hostile = Self.isHostile(relationshipChange: effects.relationshipChange, tensionChange: effects.tensionChange)

            // Cascade immediate ripple effects to allies, trade, world tension
            DiplomaticRippleService.shared.processRipples(
                relationshipChange: effects.relationshipChange,
                blocRelationshipChange: effects.blocRelationshipChange,
                tensionChange: effects.tensionChange,
                targetCountry: country,
                wasHostile: hostile,
                game: game
            )

            // Schedule delayed diplomatic consequences (retaliation, alliance response)
            if effects.relationshipChange != 0 || effects.tensionChange != 0 {
                ConsequenceEngine.shared.generateDiplomaticConsequences(
                    wasHostile: hostile,
                    targetCountryName: country.name,
                    relationshipChange: effects.relationshipChange,
                    tensionChange: effects.tensionChange,
                    openedTradeTreaty: succeeded && effects.triggersTreaty == .tradeAgreement,
                    game: game
                )
            }
        }

        // Treaties: signing, renewal and withdrawal (item 7).
        if succeeded, let treatyType = effects.triggersTreaty, let country = targetCountry {
            signTreaty(type: treatyType, with: country, game: game, triggeredEvents: &triggeredEvents)
        }

        if succeeded, action.targetType == .treaty, let country = targetCountry {
            withdrawTreaty(id: treatyId, from: country, triggeredEvents: &triggeredEvents)
        }

        // Sanctions and interventions create persistent state that is read
        // back every turn by processOngoingDiplomaticStates; the lift/withdraw
        // reciprocals tear it down.
        if succeeded, let country = targetCountry {
            applyOngoingStateTransitions(for: action, country: country, game: game, triggeredEvents: &triggeredEvents)
        }

        applyControlTies(action: action, country: targetCountry, succeeded: succeeded, game: game)

        // Handle event triggering
        if let eventId = effects.triggersEvent {
            triggeredEvents.append(eventId)
        }

        if applyCooldown {
            setCooldown(actionId: action.id, cooldownTurns: action.cooldownTurns, for: game)
        }

        // Generate description
        let description = generateResultDescription(
            action: action,
            succeeded: succeeded,
            targetCountry: targetCountry,
            roll: roll,
            chance: successChance
        )

        // Every executed action leaves a completed record (item 6).
        if writeRecord {
            var record = DiplomaticActionRecord(
                actionId: action.id,
                actionName: action.name,
                targetCountryId: targetCountry?.countryId,
                targetBlocId: nil,
                targetTreatyId: treatyId,
                initiatedTurn: game.turnNumber,
                completionTurn: game.turnNumber,
                initiatedBy: "player"
            )
            record.succeeded = succeeded
            record.resultDescription = description
            record.effectsApplied = effects
            addRecord(record, for: game)
        }

        return ActionExecutionResult(
            succeeded: succeeded,
            description: description,
            effectsApplied: effects,
            triggeredEvents: triggeredEvents,
            pendingRecord: nil,
            tookEffect: true,
            roll: roll,
            successChance: successChance
        )
    }

    // MARK: - Effect Application

    /// Apply diplomatic effects to the game state. `treasuryChange` is the
    /// roll's settlement (`treasurySettlement`), since the one-off cost was
    /// paid at signing.
    private func applyEffects(
        _ effects: DiplomaticEffects,
        treasuryChange: Int,
        targetCountry: ForeignCountry?,
        game: Game
    ) {
        // Apply relationship changes to target country
        if let country = targetCountry {
            country.modifyRelationship(by: effects.relationshipChange)
            country.diplomaticTension += effects.tensionChange
            country.diplomaticTension = max(0, min(100, country.diplomaticTension))

            // Intelligence changes
            country.ourIntelligenceAssets += effects.intelligenceChange
            country.ourIntelligenceAssets = max(0, min(100, country.ourIntelligenceAssets))
            country.espionageActivity += effects.counterIntelChange
            country.espionageActivity = max(0, min(100, country.espionageActivity))
        }

        // (Bloc-wide reactions, including blocRelationshipChange, are applied
        // once, by DiplomaticRippleService.)

        // Settle the treasury and apply player stats through the unified stat pipeline.
        game.applyStat("treasury", change: treasuryChange)
        game.applyStat("standing", change: effects.standingChange)
        game.applyStat("network", change: effects.networkChange)

        // Handle game flags
        if let flag = effects.createsFlag {
            if !game.flags.contains(flag) {
                game.flags.append(flag)
            }
        }
        if let flag = effects.removesFlag {
            game.flags.removeAll { $0 == flag }
        }
    }

    /// The ties into the control state (10.6.2's "Ties into" column), after
    /// the effects. Each goes through its owner's seam in `ControlHooks`,
    /// which is a no-op until the owning phase lands; a tie with no seam yet
    /// is marked with its phase.
    private func applyControlTies(action: DiplomaticAction, country: ForeignCountry?, succeeded: Bool, game: Game) {
        switch action.id {
        case "expand_embassy", "authorize_backchannel":
            // The new posts and the channel run through the Chair's people (R19).
            if succeeded {
                ControlHooks.addReliance(postId: "state_protection", amount: BalanceConfig.dipChairReliance, game: game)
            }

        case "declare_sanctions":
            // Measures on a Concord state teach the Concord to de-risk.
            if succeeded, let country, country.politicalBloc == .capitalist {
                ControlHooks.addConcordAlarm(BalanceConfig.dipMeasuresConcordAlarm, source: "trade_measures", game: game)
            }

        case "authorize_intervention":
            if succeeded {
                ControlHooks.addConcordAlarm(BalanceConfig.dipOperationAlarm, source: "expeditionary_operation", game: game)
            }
            // P3: §4.8's rally, N +dipOperationN at the start; a failure adds
            //     A +dipOperationFailA ("too weak") through ThoughtWorkService.applyAudienceCost.
            // P5: a target with diasporaWeight ≥ 1 adds §6.6 diasporaMobilization +3.

        case "rare_earth_squeeze":
            ControlHooks.addConcordAlarm(
                succeeded ? BalanceConfig.concordRareEarthAlarm : BalanceConfig.concordRareEarthFailAlarm,
                source: "rare_earth_squeeze",
                game: game
            )
            if succeeded {
                // Shifts are cut at the mines while the concentrate waits at the port.
                ControlHooks.enqueueSocietyImpulse(
                    SocietyImpulse.on(.workers, kind: .grievanceShock, regionId: "zone_4",
                                      intensity: BalanceConfig.concordRareEarthGrievance, visible: true,
                                      source: "rare_earth_squeeze"),
                    game: game
                )
            }
            // P5: TechFirmService.freezeControls (controlFreezeUntil = now + concordRareEarthFreezeTurns)
            //     on success; rareEarthLeverage −concordRareEarthLeverageStep every use; the
            //     Brechtland reprisal term in TradeService.isTradeHostile; stat_distortion_zone_4
            //     +concordRareEarthDistortion; the region_northern holder's corruption +2.

        case "propose_cultural_exchange":
            // P5: §6.4 influence_c +dipExchangeInfluence on a Compact or Unaligned partner;
            //     §6.6 diasporaSize +1 in a Concord haven (diasporaWeight ≥ 2).
            break

        case "negotiate_aid":
            // P5: §6.4 influence_c +dipCreditInfluence × (1 − influence/100) a turn; the
            //     +dipCreditReportPad padded reading; a kit market's alarm +dipCreditKitAlarm.
            // C3: the ambassador for that country gains corruption +1 (item 13).
            break

        case "expel_diplomats":
            // P5: reciprocity, ourIntelligenceAssets −dipReciprocalAssets, and
            //     +dipReciprocalExposure on that turn's §6.6 station or operation roll there.
            break

        default:
            break
        }
    }

    /// Apply persistent-state transitions for sanctions and interventions.
    /// `declare_sanctions` / `authorize_intervention` open a ledger entry that
    /// processOngoingDiplomaticStates drains every turn; `lift_sanctions` /
    /// `withdraw_forces` close it (and clear the shared game flag once the
    /// last entry is gone).
    private func applyOngoingStateTransitions(
        for action: DiplomaticAction,
        country: ForeignCountry,
        game: Game,
        triggeredEvents: inout [String]
    ) {
        switch action.id {
        case "declare_sanctions":
            var sanctioned = game.sanctionedCountryIds
            if !sanctioned.contains(country.countryId) {
                sanctioned.append(country.countryId)
                game.sanctionedCountryIds = sanctioned
            }
            triggeredEvents.append("sanctions_imposed_\(country.countryId)")

        case "lift_sanctions":
            var sanctioned = game.sanctionedCountryIds
            sanctioned.removeAll { $0 == country.countryId }
            game.sanctionedCountryIds = sanctioned
            if sanctioned.isEmpty {
                game.flags.removeAll { $0 == "sanctions_active" }
            }
            triggeredEvents.append("sanctions_lifted_\(country.countryId)")

        case "authorize_intervention":
            var occupations = game.activeOccupations
            if !occupations.contains(where: { $0.countryId == country.countryId }) {
                occupations.append(MilitaryOccupation(
                    countryId: country.countryId,
                    countryName: country.name,
                    startedTurn: game.turnNumber,
                    decisionTurn: game.turnNumber + BalanceConfig.interventionOccupationTurns
                ))
                game.activeOccupations = occupations
            }
            triggeredEvents.append("occupation_started_\(country.countryId)")

        case "withdraw_forces":
            var occupations = game.activeOccupations
            occupations.removeAll { $0.countryId == country.countryId }
            game.activeOccupations = occupations
            if occupations.isEmpty {
                game.flags.removeAll { $0 == "military_intervention" }
            }
            triggeredEvents.append("forces_withdrawn_\(country.countryId)")

        default:
            break
        }
    }

    // MARK: - Treaties

    /// Sign the treaty an action creates. A trade agreement goes through
    /// TradeService, which sets its expiry and opens its ledger agreement; a
    /// second one with the same partner renews the first instead of stacking.
    /// A defense treaty or a credit package runs for its design duration.
    private func signTreaty(type: TreatyType, with country: ForeignCountry, game: Game, triggeredEvents: inout [String]) {
        switch type {
        case .tradeAgreement:
            if let existing = country.treaties.first(where: { $0.type == .tradeAgreement }) {
                var treaties = country.treaties
                if let index = treaties.firstIndex(where: { $0.id == existing.id }) {
                    treaties[index].expirationTurn = game.turnNumber + BalanceConfig.treatyDurationTurns
                }
                country.treaties = treaties
                triggeredEvents.append("treaty_renewed_\(type.rawValue)")
            } else {
                TradeService.shared.signTradeAgreement(with: country, game: game)
                triggeredEvents.append("treaty_created_\(type.rawValue)")
            }

        case .mutualDefense, .aidPackage:
            let duration = type == .mutualDefense ? BalanceConfig.dipPactTurns : BalanceConfig.dipCreditTurns
            country.addTreaty(ActiveTreaty(
                type: type,
                signedTurn: game.turnNumber,
                expirationTurn: game.turnNumber + duration,
                terms: "\(type.displayName) with \(country.name)",
                isSecret: false
            ))
            triggeredEvents.append("treaty_created_\(type.rawValue)")

        default:
            country.addTreaty(ActiveTreaty(
                type: type,
                signedTurn: game.turnNumber,
                expirationTurn: nil,
                terms: "\(type.displayName) with \(country.name)",
                isSecret: false
            ))
            triggeredEvents.append("treaty_created_\(type.rawValue)")
        }
    }

    /// Withdraw from the chosen treaty. With no choice (a legacy caller), the
    /// oldest treaty goes, ties by type: never the arbitrary `first`.
    private func withdrawTreaty(id treatyId: String?, from country: ForeignCountry, triggeredEvents: inout [String]) {
        let treaties = country.treaties
        let chosen = treatyId.flatMap { id in treaties.first { $0.id == id } }
            ?? treaties.sorted { ($0.signedTurn, $0.type.rawValue) < ($1.signedTurn, $1.type.rawValue) }.first
        guard let treaty = chosen else { return }
        country.removeTreaty(id: treaty.id)
        triggeredEvents.append("treaty_abrogated_\(treaty.type.rawValue)")
    }

    // MARK: - Result Description

    /// Generate a human-readable description of the action result
    private func generateResultDescription(
        action: DiplomaticAction,
        succeeded: Bool,
        targetCountry: ForeignCountry?,
        roll: Int,
        chance: Int
    ) -> String {
        let countryName = targetCountry?.name ?? "target"

        if succeeded {
            switch action.category {
            case .departmental:
                return "Your proposal for \(action.name.lowercased()) has been approved."
            case .senior:
                return "Successfully negotiated \(action.name.lowercased()) with \(countryName)."
            case .executive:
                return "\(action.name) with \(countryName) executed successfully."
            case .supreme:
                return "Historic \(action.name.lowercased()) with \(countryName) achieved."
            }
        } else {
            let effects = action.failureEffects
            var description = "\(action.name) with \(countryName) failed."

            if effects.relationshipChange < 0 {
                description += " Relations have deteriorated."
            }
            if effects.tensionChange > 0 {
                description += " Tensions have increased."
            }
            if effects.standingChange < 0 {
                description += " Your standing has suffered."
            }

            return description
        }
    }

    // MARK: - Pending Actions

    /// Process pending actions at the start of a turn
    func processPendingActions(for game: Game, modelContext: ModelContext) -> [ActionExecutionResult] {
        // Runs once per end-of-turn (GameEngine wires this call), so it also
        // hosts the recurring costs of sanctions and occupations.
        processOngoingDiplomaticStates(for: game)

        var results: [ActionExecutionResult] = []
        var records = getRecords(for: game)

        // Item 2: a record whose action no longer exists would be skipped
        // forever, and completed records are the newspaper's, not an archive.
        records.removeAll { DiplomaticAction.action(withId: $0.actionId) == nil }
        records.removeAll { $0.isComplete && $0.completionTurn < game.turnNumber - BalanceConfig.dipRecordKeepTurns }

        for i in records.indices {
            // Runs during end-of-turn processing, before turnNumber increments,
            // so an action completing on turn N resolves as turn N ends.
            if records[i].completionTurn <= game.turnNumber && !records[i].isComplete {
                // This action is ready to resolve
                guard let action = DiplomaticAction.action(withId: records[i].actionId) else { continue }

                let targetCountry: ForeignCountry? = records[i].targetCountryId.flatMap { targetId in
                    country(withId: targetId, in: game)
                }

                let successChance = calculateSuccessChance(action, targetCountry: targetCountry, game: game)
                let result = resolveAction(
                    action,
                    targetCountry: targetCountry,
                    treatyId: records[i].targetTreatyId,
                    game: game,
                    successChance: successChance,
                    applyCooldown: false,
                    writeRecord: false
                )

                // Update the pending record
                records[i].succeeded = result.succeeded
                records[i].resultDescription = result.description
                records[i].effectsApplied = result.effectsApplied

                results.append(result)
            }
        }

        // Save updated records
        saveRecords(records, for: game)

        return results
    }

    // MARK: - Ongoing Diplomatic States

    /// The per-turn reader for the `sanctions_active` and `military_intervention`
    /// flags. Sanctions cost trade income on both sides until lifted; an
    /// occupation drains treasury and military loyalty every turn, and after
    /// its decision window fires a withdrawal-decision event (the drain keeps
    /// running until the player executes Withdraw Forces).
    ///
    /// Item 8 (R5) moves the treasury flows into `EconomyService.processEconomy`
    /// as the "Trade measures" and "Expeditionary contingent" report lines,
    /// read from `recurringReportLines(for:)`; until that lands they are
    /// charged here as before.
    private func processOngoingDiplomaticStates(for game: Game) {
        // Sanctions: our treasury loses a share of the (shrinking) trade
        // volume; the target's trade volume decays while sanctioned.
        for countryId in game.sanctionedCountryIds.sorted() {
            guard let country = country(withId: countryId, in: game) else { continue }
            game.applyStat("treasury", change: -Self.measuresPenalty(for: country))
            country.tradeVolume = max(0, country.tradeVolume - BalanceConfig.sanctionsTargetTradeDecayPerTurn)
        }

        // Occupations: recurring drain plus a one-time withdrawal-decision event.
        var occupations = game.activeOccupations
        guard !occupations.isEmpty else { return }

        for i in occupations.indices {
            game.applyStat("treasury", change: -BalanceConfig.occupationTreasuryDrainPerTurn)
            game.applyStat("militaryLoyalty", change: -BalanceConfig.occupationMilitaryLoyaltyDrainPerTurn)

            // The Concord watches the contingent; casualties reach the shop
            // floors and the villages every few turns (§2).
            ControlHooks.addConcordAlarm(BalanceConfig.dipOperationAlarmPerTurn, source: "expeditionary_operation", game: game)
            let turnsRunning = game.turnNumber - occupations[i].startedTurn
            if turnsRunning > 0, turnsRunning % BalanceConfig.dipOperationCasualtyTurns == 0 {
                ControlHooks.enqueueSocietyImpulse(
                    SocietyImpulse(
                        kind: .grievanceShock,
                        segmentWeights: [SegmentId.workers.rawValue: 1, SegmentId.rural.rawValue: 1],
                        regionId: nil,
                        intensity: BalanceConfig.dipOperationCasualtyIntensity,
                        visible: true,
                        source: "expeditionary_operation"
                    ),
                    game: game
                )
            }

            if !occupations[i].decisionEventFired && game.turnNumber >= occupations[i].decisionTurn {
                occupations[i].decisionEventFired = true
                logEvent(
                    game,
                    importance: 8,
                    "The occupation of \(occupations[i].countryName) has run \(turnsRunning) turns. Field commanders demand a decision: order Withdraw Forces, or the drain on the treasury and the army's patience continues."
                )
            }
        }
        game.activeOccupations = occupations
    }

    private static func measuresPenalty(for country: ForeignCountry) -> Int {
        max(
            BalanceConfig.sanctionsTreasuryPenaltyFloor,
            country.tradeVolume / BalanceConfig.sanctionsTradePenaltyDivisor
        )
    }

    /// The bureau's recurring treasury flows as economic-report lines (R5,
    /// item 8), for `EconomyService.processEconomy` to charge: "Trade
    /// measures" (one line per sanctioned partner, summed), "Expeditionary
    /// contingent" and "Development credit". Amounts are positive costs.
    func recurringReportLines(for game: Game) -> [(label: String, amount: Int)] {
        var lines: [(label: String, amount: Int)] = []

        let measures = game.sanctionedCountryIds.sorted().reduce(0) { total, countryId in
            total + (country(withId: countryId, in: game).map(Self.measuresPenalty) ?? 0)
        }
        if measures > 0 { lines.append(("Trade measures", measures)) }

        let contingent = game.activeOccupations.count * BalanceConfig.occupationTreasuryDrainPerTurn
        if contingent > 0 { lines.append(("Expeditionary contingent", contingent)) }

        let packages = sortedCountries(in: game).filter { $0.hasTreaty(of: .aidPackage) }.count
        if packages > 0 { lines.append(("Development credit", packages * BalanceConfig.dipCreditDrainPerTurn)) }

        return lines
    }

    /// Append an importance-weighted crisis entry to the game's event log.
    private func logEvent(_ game: Game, importance: Int, _ summary: String) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
        event.importance = importance
        event.game = game
        game.events.append(event)
    }

    // MARK: - Countries

    private func country(withId countryId: String, in game: Game) -> ForeignCountry? {
        game.foreignCountries.first { $0.countryId == countryId }
    }

    /// The relationship array has no guaranteed order; scans use this.
    private func sortedCountries(in game: Game) -> [ForeignCountry] {
        game.foreignCountries.sorted { $0.countryId < $1.countryId }
    }

    /// The country that holds a treaty, and the treaty.
    func countryHoldingTreaty(id treatyId: String, in game: Game) -> (country: ForeignCountry, treaty: ActiveTreaty)? {
        for country in sortedCountries(in: game) {
            if let treaty = country.treaties.first(where: { $0.id == treatyId }) {
                return (country, treaty)
            }
        }
        return nil
    }

    // MARK: - Cooldown Management

    private func getCooldownTracker(for game: Game) -> ActionCooldownTracker {
        guard let data = game.diplomaticCooldownsData else {
            return ActionCooldownTracker()
        }
        return (try? JSONDecoder().decode(ActionCooldownTracker.self, from: data)) ?? ActionCooldownTracker()
    }

    private func setCooldown(actionId: String, cooldownTurns: Int, for game: Game) {
        var tracker = getCooldownTracker(for: game)
        tracker.setCooldown(actionId: actionId, availableTurn: game.turnNumber + cooldownTurns)
        game.diplomaticCooldownsData = try? JSONEncoder().encode(tracker)
    }

    // MARK: - Record Store

    /// The General Secretary negotiates a summit in person: while one is in
    /// progress you are out of the capital — the opening plenum plotters wait
    /// for (NomenklaturaService.plenumOpening).
    func isGeneralSecretaryAbroad(game: Game) -> Bool {
        getRecords(for: game).contains { record in
            record.actionId == "summit_diplomacy" && record.initiatedBy == "player" && record.isPending
        }
    }

    /// The player's diplomacy: pending multi-turn actions and the completed
    /// records of the last `dipRecordKeepTurns` turns, oldest first.
    func records(for game: Game) -> [DiplomaticActionRecord] {
        getRecords(for: game)
    }

    private func getRecords(for game: Game) -> [DiplomaticActionRecord] {
        guard let data = game.pendingDiplomaticActionsData else {
            return []
        }
        return (try? JSONDecoder().decode([DiplomaticActionRecord].self, from: data)) ?? []
    }

    private func addRecord(_ record: DiplomaticActionRecord, for game: Game) {
        var records = getRecords(for: game)
        records.append(record)
        saveRecords(records, for: game)
    }

    private func saveRecords(_ records: [DiplomaticActionRecord], for game: Game) {
        game.pendingDiplomaticActionsData = try? JSONEncoder().encode(records)
    }
}

// MARK: - Directive-phase treaty picker

extension DiplomaticActionService: DirectiveTargetOptions {
    /// The directive phase's picker for Withdraw from a Treaty (10.6.6 item
    /// 7): every treaty held, as `.treaty(id)`, countries in `countryId`
    /// order and each country's treaties by (signedTurn, type). Other actions
    /// list nothing and keep the view's country picker.
    func targetOptions(for actionId: String, game: Game) -> [DirectiveTarget] {
        guard let action = DiplomaticAction.action(withId: actionId), action.targetType == .treaty else { return [] }
        return sortedCountries(in: game).flatMap { country in
            country.treaties
                .sorted { ($0.signedTurn, $0.type.rawValue) < ($1.signedTurn, $1.type.rawValue) }
                .map { DirectiveTarget.treaty($0.id) }
        }
    }
}

// MARK: - Game Extension for Diplomatic Action Storage

extension Game {
    /// Data storage for action cooldowns (uses variables dictionary)
    var diplomaticCooldownsData: Data? {
        get {
            guard let string = variables["_diplomatic_cooldowns"] else { return nil }
            return string.data(using: .utf8)
        }
        set {
            if let data = newValue, let string = String(data: data, encoding: .utf8) {
                variables["_diplomatic_cooldowns"] = string
            } else {
                variables.removeValue(forKey: "_diplomatic_cooldowns")
            }
        }
    }

    /// Data storage for the diplomatic record store: pending multi-turn
    /// actions and recent completed records (uses variables dictionary).
    var pendingDiplomaticActionsData: Data? {
        get {
            guard let string = variables["_pending_diplomatic_actions"] else { return nil }
            return string.data(using: .utf8)
        }
        set {
            if let data = newValue, let string = String(data: data, encoding: .utf8) {
                variables["_pending_diplomatic_actions"] = string
            } else {
                variables.removeValue(forKey: "_pending_diplomatic_actions")
            }
        }
    }

    /// Country ids currently under our economic sanctions (uses variables dictionary).
    /// The per-turn reader lives in DiplomaticActionService.processOngoingDiplomaticStates.
    var sanctionedCountryIds: [String] {
        get {
            guard let string = variables["_sanctioned_countries"],
                  let data = string.data(using: .utf8) else { return [] }
            return (try? JSONDecoder().decode([String].self, from: data)) ?? []
        }
        set {
            if !newValue.isEmpty,
               let data = try? JSONEncoder().encode(newValue),
               let string = String(data: data, encoding: .utf8) {
                variables["_sanctioned_countries"] = string
            } else {
                variables.removeValue(forKey: "_sanctioned_countries")
            }
        }
    }

    /// Active military occupations (uses variables dictionary).
    /// Created by `authorize_intervention`, torn down by `withdraw_forces`.
    var activeOccupations: [MilitaryOccupation] {
        get {
            guard let string = variables["_active_occupations"],
                  let data = string.data(using: .utf8) else { return [] }
            return (try? JSONDecoder().decode([MilitaryOccupation].self, from: data)) ?? []
        }
        set {
            if !newValue.isEmpty,
               let data = try? JSONEncoder().encode(newValue),
               let string = String(data: data, encoding: .utf8) {
                variables["_active_occupations"] = string
            } else {
                variables.removeValue(forKey: "_active_occupations")
            }
        }
    }
}
