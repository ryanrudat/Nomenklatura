//
//  SimulationHarness.swift
//  NomenklaturaTests
//
//  Headless full-game simulation: plays complete games through the same
//  TurnCoordinator / GameBootstrapService code path the UI uses, with a
//  pluggable PlayerStrategy deciding scenario options, committee votes,
//  directives, and personal actions. AI generation is forced off so every
//  run is local, synchronous, and (given a seed) deterministic.
//

import Foundation
import SwiftData
import XCTest
@testable import Nomenklatura

// MARK: - Fixtures

@MainActor
enum SimulationFixtures {
    static let schemaTypes: [any PersistentModel.Type] = [
        Game.self, GameCharacter.self, GameFaction.self, GameEvent.self,
        Policy.self, PositionHolder.self, SuccessionRelationship.self,
        PurgeCampaign.self, UnlockedAchievement.self, Region.self,
        ForeignCountry.self, Law.self, PositionOffer.self, TradeAgreement.self,
        NPCRelationship.self, CongressSession.self, WorldEventRecord.self,
        HistoricalSession.self
    ]

    static func makeContainer() throws -> ModelContainer {
        let schema = Schema(schemaTypes)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }
}

// MARK: - Player Strategy

/// A scripted player. Strategy decisions draw from their own RNG stream so
/// strategy randomness never perturbs the game's seeded stream.
@MainActor
protocol PlayerStrategy {
    var name: String { get }

    /// Return the option to sign, or nil to leave the day's decision unsigned.
    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption?

    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote

    /// Return the option to act on, or nil to let the document rot (it will
    /// expire with penalties at end of turn).
    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption?

    /// Called while directive points remain. Return nil to stop spending.
    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask?

    /// Called while action points remain. Return nil to stop spending.
    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction?

    /// The nomenklatura board (Dossier → BOARD). Called while action points
    /// remain, before personal actions (at most two moves a turn). Moves are
    /// executed through NomenklaturaService exactly as the board UI does.
    func nextBoardMove(game: Game, rng: inout SeededRNG) -> BoardMove?

    /// The turn-40 retirement offer: rule on, retire (Survival win), or hand
    /// power to the heir (SuccessionHandoverService).
    func retirementChoice(game: Game, rng: inout SeededRNG) -> RetirementChoice

    /// A named rival scheme is on the Desk with a deadline (RivalMoveCard in
    /// the UI). Return one of the affordable counter options to authorize it
    /// (costs are charged exactly like RivalMoveCounterSheet), or nil to
    /// leave it pending — it will expire at 1.5x damage after the deadline.
    func counterRivalMove(_ move: RivalMove, affordable: [RivalCounterOption], game: Game, rng: inout SeededRNG) -> RivalCounterOption?

    /// A dynamic event popup (DynamicEventView in the UI). The popup is
    /// always presented and consumed — like the UI, the player cannot refuse
    /// to see it — but responding is optional. Return one of the event's
    /// response options to act on it, or nil to dismiss it. A dismissal
    /// applies the event's `defaultResponseId` when it has one (§7.4.4).
    func respondToDynamicEvent(_ event: DynamicEvent, game: Game, rng: inout SeededRNG) -> EventResponse?

    /// A country-targeted directive needs a target (the country picker
    /// DirectivePhaseView shows). Return the country to target, or nil to
    /// close the picker without executing.
    func pickDirectiveTargetCountry(for task: BureauTask, countries: [ForeignCountry], game: Game, rng: inout SeededRNG) -> ForeignCountry?

    // MARK: Control state (design §7.8, §8.4, §10.1; every default is nil)

    /// Whether the directive list shows the new bureau cards (§10.1). The
    /// legacy strategies see only `SimulationRunner.legacyDirectiveIds`, so
    /// their windows stay comparable; the control strategies set this true.
    var seesNewDirectives: Bool { get }

    /// §2.10: the Society screen's levers. Loops until nil, unaffordable or
    /// `SimulationRunner.harnessControlMovesPerHook`.
    func nextSocietyMove(game: Game, rng: inout SeededRNG) -> SocietyMove?

    /// §3.9: the surveillance umbrella's orders, rollouts, dials and laws.
    func nextSurveillanceMove(game: Game, rng: inout SeededRNG) -> SurveillanceMove?

    /// §6.3: levers over the four champions.
    func nextFirmMove(game: Game, rng: inout SeededRNG) -> FirmMove?

    /// §6.6: the overseas layer.
    func nextOverseasMove(game: Game, rng: inout SeededRNG) -> OverseasMove?

    /// §7.8: every other Grid lever — §4's directive bundle and levers, §5's
    /// levers, all laws and policy slots, region interventions. Pick from
    /// `available`, which carries each lever's price and preview.
    func nextGridLever(available: [GridLever], game: Game, rng: inout SeededRNG) -> GridLever?

    /// §1.5: a sector focus, asked once per sector in `allCases` order. Return
    /// a focusId from `options` to switch (Game.setSectorFocus charges the
    /// retooling), or nil to keep the current one.
    func chooseSectorFocus(sector: EconomicSector, options: [SectorFocus], game: Game, rng: inout SeededRNG) -> String?

    /// §1.5: an emergency decree from the available ones, or nil.
    func chooseEmergencyDecree(available: [EmergencyDecree], game: Game, rng: inout SeededRNG) -> EmergencyDecree?

    /// §1.5: the National Compute Program toggle (true on, false off, nil no change).
    func computeProgramDecision(game: Game, rng: inout SeededRNG) -> Bool?

    /// §10.1: one bureau's move, asked once per bureau in the fixed order
    /// Economic Planning, Security, Party, Military-Political, State Ministry.
    /// Pick from `available`. Foreign Affairs stays on `nextDirective`.
    func nextBureauMove(bureau: ExpandedCareerTrack, available: [BureauMove], game: Game, rng: inout SeededRNG) -> BureauMove?

    /// §5.15: the faction the Discipline Campaign directive is aimed at.
    /// nil lets the service auto-pick, as the card does without a choice.
    func pickDirectiveTargetFaction(for task: BureauTask, factions: [GameFaction], game: Game, rng: inout SeededRNG) -> GameFaction?

    /// §7.8: a Crisis Panel case, asked once per active case after the
    /// scenario decision. Return one of `options` to execute it through
    /// CrisisResponseService, or nil to leave the case open.
    func respondToCrisis(_ crisis: CrisisType, options: [CrisisResponseOption], game: Game, rng: inout SeededRNG) -> CrisisResponseOption?
}

extension PlayerStrategy {
    /// Default: never counters — preserves the pure-neglect baseline.
    func counterRivalMove(_ move: RivalMove, affordable: [RivalCounterOption], game: Game, rng: inout SeededRNG) -> RivalCounterOption? { nil }

    /// Default: dismiss every popup without choosing a response.
    func respondToDynamicEvent(_ event: DynamicEvent, game: Game, rng: inout SeededRNG) -> EventResponse? { nil }

    /// Default: close the picker — the directive is not executed.
    func pickDirectiveTargetCountry(for task: BureauTask, countries: [ForeignCountry], game: Game, rng: inout SeededRNG) -> ForeignCountry? { nil }

    /// Default: leave the nomenklatura board alone.
    func nextBoardMove(game: Game, rng: inout SeededRNG) -> BoardMove? { nil }

    /// Default: decline the turn-40 retirement offer and rule on (keeps the
    /// balance tests measuring one reign).
    func retirementChoice(game: Game, rng: inout SeededRNG) -> RetirementChoice { .ruleOn }

    // Control state: every legacy strategy keeps these nil, so the legacy
    // windows stay comparable (§8.4).
    var seesNewDirectives: Bool { false }
    func nextSocietyMove(game: Game, rng: inout SeededRNG) -> SocietyMove? { nil }
    func nextSurveillanceMove(game: Game, rng: inout SeededRNG) -> SurveillanceMove? { nil }
    func nextFirmMove(game: Game, rng: inout SeededRNG) -> FirmMove? { nil }
    func nextOverseasMove(game: Game, rng: inout SeededRNG) -> OverseasMove? { nil }
    func nextGridLever(available: [GridLever], game: Game, rng: inout SeededRNG) -> GridLever? { nil }
    func chooseSectorFocus(sector: EconomicSector, options: [SectorFocus], game: Game, rng: inout SeededRNG) -> String? { nil }
    func chooseEmergencyDecree(available: [EmergencyDecree], game: Game, rng: inout SeededRNG) -> EmergencyDecree? { nil }
    func computeProgramDecision(game: Game, rng: inout SeededRNG) -> Bool? { nil }
    func nextBureauMove(bureau: ExpandedCareerTrack, available: [BureauMove], game: Game, rng: inout SeededRNG) -> BureauMove? { nil }
    func pickDirectiveTargetFaction(for task: BureauTask, factions: [GameFaction], game: Game, rng: inout SeededRNG) -> GameFaction? { nil }
    func respondToCrisis(_ crisis: CrisisType, options: [CrisisResponseOption], game: Game, rng: inout SeededRNG) -> CrisisResponseOption? { nil }
}

/// The answer to the retirement offer (ContentView's "Retire with Honor?").
enum RetirementChoice {
    case ruleOn
    case retire
    case handOver
}

// MARK: - Control-state moves (placeholders)

/// Moves for the §2–§6 hooks. The owners' apply functions arrive with P1–P5
/// (SocietyService.apply, SurveillanceService.execute, TechFirmService); until
/// then the runner records a move and executes nothing, so the hooks have
/// their final shape and the legacy strategies (every hook nil) are untouched.
/// P1, P2 and P5 replace these with the app target's types and delete them.
enum SocietyMove: Equatable {                                               // §2.10
    case welfare(Int)
    case benefit(SegmentId)
    case survey
    case assessment
    case portal(Int)
    case equalHearing(Bool)
}

enum SurveillanceMove: Equatable {                                          // §3.9
    case rollout(LayerId, decree: Bool)
    case mothball(LayerId)
    case swapPriority(add: String, drop: String)
    case order(String, zoneId: String?, segment: SegmentId?, decree: Bool)
    case setQuota(String)                       // P2: §3.4 ReportQuota
    case setHandling(String)                    // P2: §3.4 FlagHandling
    case demeanorScreening
    case setPolicy(slotId: String, optionId: String, decree: Bool)
    case proposeLaw(lawId: String, state: LawState)
    case audit
    case harden
    case releaseReview
    case periphery(delta: Int, decree: Bool)
}

enum FirmMove: Equatable {                                                  // §6.3
    case dataOrder(String)
    case goldenShare(String)
    case partyCell(String)
    case audit(String)
    case correction(String, settlement: String, decree: Bool)              // P5: §6.3 CorrectionSettlement
    case cooptTitle(String)
    case cooptSeat(String)
    case detainFounder(String, decree: Bool)
    case releaseFounder(String)
    case exitBan(String)
    case endUsePledge
}

enum OverseasMove: Equatable {                                              // §6.6
    case familyPressure(exileId: String)
    case circular(exileId: String)
    case openStation(countryId: String)
    case persuade(exileId: String)
    case stationReview
    case influenceOp(countryId: String)
}

/// The catatonic Chairman: signs nothing, orders nothing, lets every
/// document rot. Establishes the game's passive-collapse baseline.
@MainActor
struct DoNothingStrategy: PlayerStrategy {
    let name = "do-nothing"

    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption? { nil }
    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote { .abstain }
    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption? { nil }
    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask? { nil }
    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction? { nil }
    func nextBoardMove(game: Game, rng: inout SeededRNG) -> BoardMove? { nil }
}

/// A move on the nomenklatura board.
enum BoardMove {
    case appoint(GameCharacter, postId: String)
    case rotate(GameCharacter, postId: String)
    case dismiss(GameCharacter)
    case kickUpstairs(GameCharacter, postId: String)
}

/// Board play shared by the competent strategies: what a player reads off
/// the BOARD tab and the plenum warnings.
@MainActor
enum BoardPlay {
    /// The plenum warning (An Extraordinary Plenum). The count against you
    /// is on the card and the BOARD; the votes a lobbying round can win
    /// back are the wavering delegations the BOARD shows. Lobby when that
    /// is enough, postpone to lobby twice, preempt when State Protection
    /// gives good odds, otherwise concede — and when they can no longer be
    /// bought off, preempt whatever the odds.
    static func answerPlenumLeak(_ options: [EventResponse], game: Game) -> EventResponse? {
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game), let plan = board.scheduledPlenum,
              let count = service.scheduledPlenumCount(game: game) else { return nil }
        func option(_ flag: String) -> EventResponse? { options.first { $0.setsFlag == flag } }

        let margin = count - NomenklaturaCatalog.majority + 1   // votes to win back
        guard margin > 0 else { return nil }                     // the count already fails them
        let organizers = plan.organizerIds.compactMap { id in game.characters.first { $0.id.uuidString == id } }
        let reachable = service.lobbyTargets(organizers: organizers, board: board, game: game).reduce(0.0) { total, holder in
            guard let postId = service.postId(heldBy: holder, board: board, game: game),
                  let post = NomenklaturaCatalog.post(postId) else { return total }
            return total + Double(post.ccVotes) * (board.assignments[postId]?.alignment ?? 0) * 0.5
        }
        if let lobby = option(NomenklaturaService.gambitLobbyFlag),
           game.actionPoints >= BalanceConfig.gambitLobbyAPCost, reachable >= Double(margin) {
            return lobby
        }
        if let postpone = option(NomenklaturaService.gambitPostponeFlag), reachable * 2 >= Double(margin) {
            return postpone
        }
        if let preempt = option(NomenklaturaService.gambitPreemptFlag),
           service.preemptChance(organizers: organizers, board: board, game: game) >= 65 {
            return preempt
        }
        return option(NomenklaturaService.gambitConcedeFlag) ?? option(NomenklaturaService.gambitPreemptFlag)
    }

    /// A vacancy the baron can move to without a demotion.
    static func rotationTarget(for baron: PostDefinition, game: Game) -> PostDefinition? {
        NomenklaturaService.shared.vacantPosts(in: game)
            .filter { $0.id != NomenklaturaService.heirPostId && $0.ccVotes >= baron.ccVotes && $0.rank >= baron.rank }
            .sorted { ($0.ccVotes, $1.id) < ($1.ccVotes, $0.id) }
            .first
    }
}

/// Chaotic but engaged: always signs something, spends everything, picks
/// uniformly at random. A floor for "actively playing, however badly."
@MainActor
struct RandomStrategy: PlayerStrategy {
    let name = "random"

    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption? {
        scenario.options.randomElement(using: &rng)
    }

    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote {
        [PlayerVote.for, .against, .abstain].randomElement(using: &rng) ?? .abstain
    }

    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption? {
        document.options.randomElement(using: &rng)
    }

    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask? {
        available.randomElement(using: &rng)
    }

    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction? {
        available.randomElement(using: &rng)
    }

    // counterRivalMove / respondToDynamicEvent / pickDirectiveTargetCountry
    // deliberately keep the protocol defaults (never counter, dismiss, close
    // picker): random is the long-pinned floor for "actively playing,
    // however badly," and layering random spend onto the new defensive
    // surfaces made flailing lethally self-destructive (network burned to 0
    // by turn 2). The new surfaces are exercised by GreedyStrategy.
}

/// Greedy stat-maximizer: scores every choice by its immediate stat effects,
/// weighted toward regime survival. A proxy for a competent player.
///
/// Fidelity notes (all information used here is player-visible):
///   - Weights scale with how endangered a stat currently is — a human
///     triages the red bars first (PersistentStatBar / ThreatDashboard).
///   - Personal actions carry a displayed risk level; a competent player
///     avoids high-risk schemes while weak (low network, watchful rivals).
///   - Rival moves are countered via the same options/costs the
///     RivalMoveCounterSheet offers, judged by their printed success
///     chance and outcome deltas.
@MainActor
struct GreedyStrategy: PlayerStrategy {
    let name = "greedy"

    /// Danger-aware weight for one point of a given stat, from state the
    /// player sees on screen. Loss conditions (patron purge, dismissal,
    /// rival takeover, state collapse) are documented in-game — a
    /// competent player defends the stat nearest its cliff.
    private func weight(for stat: String, game: Game) -> Double {
        switch stat {
        case "stability":
            return game.stability < 30 ? 4.5 : 3
        case "popularSupport":
            return game.popularSupport < 25 ? 3 : 2
        case "eliteLoyalty":
            // The BOARD's Central Committee meter: with the committee lost,
            // the elite's mood is what the unfollowed delegates vote by.
            if NomenklaturaService.shared.projection(game: game)?.band == .lost { return 4.5 }
            return game.eliteLoyalty < 40 ? 3.5 : 2
        case "militaryLoyalty":
            return game.militaryLoyalty < 35 ? 3 : 1.5
        case "foodSupply":
            return game.foodSupply < 30 ? 3 : 1.5
        case "standing":
            return game.standing < 35 ? 4 : 1.5
        case "patronFavor":
            if game.patronFavor < 25 { return 5 }
            return game.patronFavor < 45 ? 3 : 1
        case "network":
            // The shield stat: protection from discovery and the rival-
            // takeover loss requires keeping it healthy.
            if game.network < 20 { return 4 }
            return game.network < 35 ? 2.5 : 0.8
        case "rivalThreat":
            if game.rivalThreat >= 85 { return -5 }
            return game.rivalThreat >= 65 ? -3.5 : -2
        case "industrialOutput":
            return 0.8
        case "internationalStanding":
            return 1
        case "treasury":
            return game.treasury < 15 ? 0.8 : 0.3
        // Bad-when-high stats (the UI colors these inverted): more of them
        // is worse, so a positive delta must score negative.
        case "worldTension":
            return -2
        // Crisis cards also show the country's own tension and relations.
        case "diplomaticTension":
            return -1
        case "relationship":
            return 0.3
        case "corruptionEvidence", "coalitionStrength":
            return -1
        case "wealthVisibility", "resistanceAccumulation":
            return -0.5
        default:
            return 0.25
        }
    }

    private func score(_ effects: [String: Int]?, game: Game) -> Double {
        guard let effects else { return 0 }
        return effects.reduce(0) { acc, kv in
            // Score the stat the effect really moves (the UI shows the same).
            acc + Double(kv.value) * weight(for: Game.statKeyAliases[kv.key] ?? kv.key, game: game)
        }
    }

    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption? {
        // Ducking the decision has its own cost (standing + patron favor),
        // so sign the best option unless everything on offer is worse.
        let best = scenario.options.max { lhs, rhs in
            score(lhs.statEffects, game: game) + score(lhs.personalEffects, game: game)
                < score(rhs.statEffects, game: game) + score(rhs.personalEffects, game: game)
        }
        guard let best else { return nil }
        let bestScore = score(best.statEffects, game: game) + score(best.personalEffects, game: game)
        return bestScore > -10 ? best : nil
    }

    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote {
        // Back routine business, block nothing outright: keeps the committee warm.
        .for
    }

    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption? {
        // Letting a document rot costs neglect penalties, so always decide.
        document.options.max { score($0.effects, game: game) < score($1.effects, game: game) }
    }

    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask? {
        // World tension is on the situation map; when it runs hot, a
        // competent player reaches for the Foreign Affairs bureau and the
        // action whose card promises de-escalation (negative tension).
        if game.worldTension >= 55 {
            let deescalators: [(BureauTask, Int)] = available.compactMap { task in
                guard task.actionCategory == "diplomatic",
                      let action = DiplomaticAction.allActions.first(where: { $0.id == task.actionId }),
                      action.successEffects.tensionChange < 0,
                      action.successEffects.treasuryCost <= game.treasury else { return nil }
                return (task, action.successEffects.tensionChange)
            }
            if let best = deescalators.min(by: { $0.1 < $1.1 }) {
                return best.0
            }
        }

        // Every task card shows its network cost and risk stamp. Never spend
        // the network shield down: keep a reserve, and skip critical-risk
        // campaigns outright. Directive points bank (cap 2), so passing is
        // a real option, not a waste.
        let networkReserve = 30
        let affordable = available.filter { task in
            game.network - task.networkCost >= networkReserve
                && task.riskLevel != .critical
                && task.actionCategory != "diplomatic"
        }
        guard !affordable.isEmpty else { return nil }
        // Prefer the cheap, low-risk instruments; investigation feeds the
        // prosecution lane against the rival, surveillance is the budget play.
        let preferredOrder = ["sec_open_investigation", "sec_request_surveillance"]
        for id in preferredOrder {
            if let task = affordable.first(where: { $0.id == id }) {
                return task
            }
        }
        return affordable.min { $0.networkCost < $1.networkCost }
    }

    func pickDirectiveTargetCountry(for task: BureauTask, countries: [ForeignCountry], game: Game, rng: inout SeededRNG) -> ForeignCountry? {
        // De-escalation aims at the hottest flashpoint — the country list
        // shows each nation's tension gauge.
        countries.max { $0.diplomaticTension < $1.diplomaticTension }
    }

    func nextBoardMove(game: Game, rng: inout SeededRNG) -> BoardMove? {
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game) else { return nil }

        // 1. Fill the weightiest vacancy you can afford: a leaderless
        //    delegation drifts with mood, an appointee follows you. Prefer
        //    cadres who leave no hole behind and who would be with you (the
        //    card shows their stance and the vote gain): a competent
        //    appointee who is not yours drifts, and a plenum counts them.
        let vacancies = service.vacantPosts(in: game).sorted { ($0.ccVotes, $1.id) > ($1.ccVotes, $0.id) }
        for post in vacancies where game.actionPoints >= service.apCost(forAppointingTo: post) {
            let fresh = service.candidates(for: post.id, game: game).filter { candidate in
                guard candidate.stanceAfter >= BalanceConfig.ccWithYouThreshold else { return false }
                guard let current = candidate.currentPostId else { return true }
                return NomenklaturaCatalog.post(current)?.isSidelining ?? true
            }
            if let best = fresh.max(by: {
                ($0.deltaAfterCongress, $0.stanceAfter, $0.character.personalityCompetent)
                    < ($1.deltaAfterCongress, $1.stanceAfter, $1.character.personalityCompetent)
            }), best.deltaAfterCongress > 0 {
                return .appoint(best.character, postId: post.id)
            }
        }

        guard game.actionPoints >= BalanceConfig.boardMoveAPCost else { return nil }

        // 2. A dangerous rival schemes from a working post; send them to an
        //    honorary chair or an embassy (the threat then fades).
        if game.rivalThreat >= 60, let rival = game.primaryRival,
           service.holdsWorkingPost(rival, in: game),
           let seat = service.vacantPosts(in: game, includeSidelining: true)
               .filter(\.isSidelining)
               .sorted(by: { ($0.isHonorary ? 0 : 1, $0.id) < ($1.isHonorary ? 0 : 1, $1.id) })
               .first {
            return .kickUpstairs(rival, postId: seat.id)
        }

        // 3. Break a corrupt regional machine before its padded books bring
        //    the region down (the BARON badge and the governor's corruption
        //    are both on screen): rotate the baron if a post is open,
        //    otherwise dismiss them.
        for post in NomenklaturaCatalog.posts(in: .regions) {
            if case .held(let holder) = service.occupancy(of: post.id, board: board, game: game),
               service.isBaron(postId: post.id, board: board, game: game),
               holder.personalityCorrupt >= 70 {
                if let target = BoardPlay.rotationTarget(for: post, game: game) {
                    return .rotate(holder, postId: target.id)
                }
                return .dismiss(holder)
            }
        }
        return nil
    }

    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction? {
        // Risk discipline: the card shows its risk level, and the player
        // knows schemes backfire while exposed (low network) or heavily
        // watched (high rival threat). Discount risky plays accordingly.
        func riskDiscount(_ action: PersonalAction) -> Double {
            let exposed = game.network < 25 || game.rivalThreat >= 70
            switch action.riskLevel {
            case .low: return 0
            case .medium: return exposed ? 8 : 2
            case .high: return exposed ? 18 : 6
            }
        }
        let scored = available.map { action in
            (action, score(action.effects, game: game) - riskDiscount(action))
        }
        guard let best = scored.max(by: { $0.1 < $1.1 }), best.1 > 0 else {
            // Nothing worth doing beats holding still.
            return nil
        }
        return best.0
    }

    func counterRivalMove(_ move: RivalMove, affordable: [RivalCounterOption], game: Game, rng: inout SeededRNG) -> RivalCounterOption? {
        // Expected value of authorizing an option, versus eating the
        // uncountered expiry (1.5x pending damage — printed on the card).
        let expiryDamage = abs(move.pendingEffect.magnitude) * 1.5
            * abs(weight(for: move.pendingEffect.stat, game: game))

        func expectedValue(_ option: RivalCounterOption) -> Double {
            let succeed = option.outcome.onSuccess.reduce(0.0) { acc, delta in
                acc + delta.delta * weight(for: delta.stat, game: game)
            }
            let fail = option.outcome.onFailure.reduce(0.0) { acc, delta in
                acc + delta.delta * weight(for: delta.stat, game: game)
            }
            let p = option.outcome.successChance
            var ev = p * succeed + (1 - p) * fail + expiryDamage
            // Costs: network/treasury at current marginal weight, AP at a
            // flat opportunity cost (an AP usually buys ~4-6 score).
            ev -= Double(option.cost.network) * abs(weight(for: "network", game: game))
            ev -= Double(option.cost.treasury) * abs(weight(for: "treasury", game: game))
            ev -= Double(option.cost.actionPoints) * 5
            return ev
        }

        let best = affordable
            .map { ($0, expectedValue($0)) }
            .max { $0.1 < $1.1 }
        guard let best, best.1 > 0 else { return nil }
        return best.0
    }

    func respondToDynamicEvent(_ event: DynamicEvent, game: Game, rng: inout SeededRNG) -> EventResponse? {
        guard let options = event.responseOptions, !options.isEmpty else { return nil }
        // Special knowledge a player reads off the card: the conspiracy
        // exposure prompt offers Strike/Infiltrate/Watch. Infiltrate is the
        // bloodless unravel when the network can carry it; Strike otherwise.
        if options.contains(where: { $0.setsFlag == "conspiracy_strike" }) {
            if game.network >= 40, let infiltrate = options.first(where: { $0.setsFlag == "conspiracy_infiltrate" }) {
                return infiltrate
            }
            return options.first { $0.setsFlag == "conspiracy_strike" }
        }
        // An extraordinary plenum against you has leaked: answer it.
        if options.contains(where: { $0.setsFlag?.hasPrefix(NomenklaturaService.gambitFlagPrefix) == true }) {
            return BoardPlay.answerPlenumLeak(options, game: game)
        }
        // The plenum sustained you: sweep the anti-party group while you can.
        if let sweep = options.first(where: { $0.setsFlag == NomenklaturaService.sweepGroupFlag }) {
            return sweep
        }
        // Otherwise: take the best-scoring response; dismiss when everything
        // on offer is punitive.
        func total(_ response: EventResponse) -> Double {
            score(response.effects, game: game) + regionalScore(response, game: game)
        }
        let best = options.max { total($0) < total($1) }
        guard let best else { return nil }
        return total(best) >= 0 ? best : nil
    }

    /// A regional crisis card prints what it does to the region (its hint,
    /// from RegionSecessionService.regionShift). A competent player weighs
    /// it — secession risk in a region that could break away most of all.
    private func regionalScore(_ response: EventResponse, game: Game) -> Double {
        guard case .regional(let action, let regionId)? = EventResponseRoute(responseId: response.id),
              let kind = RegionalCrisisResponse(rawValue: action),
              let region = game.regions.first(where: { $0.regionId == regionId }) else { return 0 }
        let restive = region.hasDistinctCulture && region.type != .capital
        func value(_ shift: RegionShift) -> Double {
            -Double(shift.secessionProgress) * (restive ? 1 : 0)
                - Double(shift.autonomyDesire) * (restive ? 0.5 : 0.2)
                + Double(shift.partyControl) * 0.3
                + Double(shift.popularLoyalty) * 0.3
        }
        let service = RegionSecessionService.shared
        guard kind == .infiltrate else { return value(service.regionShift(for: kind)) }
        let p = Double(service.infiltrationSuccessChance(for: region)) / 100
        return p * value(service.regionShift(for: kind)) + (1 - p) * value(service.regionShift(for: kind, failed: true))
    }
}

/// Patronage: greedy everywhere else, but plays the nomenklatura board the
/// way the design intends (§11): rotates barons before their machines set,
/// fills every vacancy with the candidate most loyal to you, sidelines a
/// dangerous rival, and answers plenum warnings.
@MainActor
struct PatronageStrategy: PlayerStrategy {
    let name = "patronage"
    private let greedy = GreedyStrategy()

    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption? {
        greedy.chooseScenarioOption(scenario: scenario, game: game, rng: &rng)
    }
    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote {
        greedy.voteOn(item: item, game: game, rng: &rng)
    }
    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption? {
        greedy.decideDocument(document, game: game, rng: &rng)
    }
    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask? {
        greedy.nextDirective(available: available, game: game, rng: &rng)
    }
    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction? {
        greedy.nextPersonalAction(available: available, game: game, rng: &rng)
    }
    func counterRivalMove(_ move: RivalMove, affordable: [RivalCounterOption], game: Game, rng: inout SeededRNG) -> RivalCounterOption? {
        greedy.counterRivalMove(move, affordable: affordable, game: game, rng: &rng)
    }
    func respondToDynamicEvent(_ event: DynamicEvent, game: Game, rng: inout SeededRNG) -> EventResponse? {
        greedy.respondToDynamicEvent(event, game: game, rng: &rng)
    }
    func pickDirectiveTargetCountry(for task: BureauTask, countries: [ForeignCountry], game: Game, rng: inout SeededRNG) -> ForeignCountry? {
        greedy.pickDirectiveTargetCountry(for: task, countries: countries, game: game, rng: &rng)
    }

    func nextBoardMove(game: Game, rng: inout SeededRNG) -> BoardMove? {
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game) else { return nil }

        // 1. Rotate the longest-entrenched baron while a post is open for
        //    them (no demotion): their machine is broken, their delegation
        //    and their debt to you reset, and their old post opens.
        if game.actionPoints >= BalanceConfig.boardMoveAPCost {
            let barons = NomenklaturaCatalog.posts.filter { service.isBaron(postId: $0.id, board: board, game: game) }
                .sorted { (service.tenure(of: $0.id, board: board, game: game), $1.id) > (service.tenure(of: $1.id, board: board, game: game), $0.id) }
            for post in barons {
                guard case .held(let holder) = service.occupancy(of: post.id, board: board, game: game),
                      post.id != NomenklaturaService.heirPostId,
                      let target = BoardPlay.rotationTarget(for: post, game: game) else { continue }
                return .rotate(holder, postId: target.id)
            }
        }

        // 2. Fill the weightiest vacancy with the most loyal candidate who
        //    leaves no hole behind.
        let vacancies = service.vacantPosts(in: game).sorted { ($0.ccVotes, $1.id) > ($1.ccVotes, $0.id) }
        for post in vacancies where game.actionPoints >= service.apCost(forAppointingTo: post) {
            let fresh = service.candidates(for: post.id, game: game).filter { candidate in
                guard let current = candidate.currentPostId else { return true }
                return NomenklaturaCatalog.post(current)?.isSidelining ?? true
            }
            if let loyalist = fresh.max(by: {
                ($0.stanceAfter, $0.character.personalityCompetent) < ($1.stanceAfter, $1.character.personalityCompetent)
            }), loyalist.stanceAfter >= BalanceConfig.ccWithYouThreshold {
                return .appoint(loyalist.character, postId: post.id)
            }
        }

        // 3. Everything else as greedy plays it (sideline a dangerous rival,
        //    break a corrupt regional machine).
        return greedy.nextBoardMove(game: game, rng: &rng)
    }
}

// MARK: - Simulation Result

/// One turn's spending and penalties (design §7.8, §8.4 runner change 6).
struct SimulationTurnLedger {
    let turn: Int
    /// Action points spent wherever the runner spends them: crisis answers,
    /// rival counters, Economic bureau moves, board moves, personal actions.
    var apSpent: Int = 0
    /// General-pool directive points spent on directives and bureau moves.
    var generalDPSpent: Int = 0
    /// Grid points spent on Grid orders. Placeholder: Grid points arrive with
    /// P1's GridOrderService, and nothing spends them yet.
    var gridDPSpent: Int = 0
    /// Bureaus (track raw values) whose chief acted on neglect this turn.
    var neglectPenalties: [String] = []
    /// Bureaus (track raw values) the runner directed this turn.
    var bureausDirected: Set<String> = []
    /// What the control step did, hook by hook (placeholder hooks record the
    /// move without executing it).
    var controlMoves: [String] = []

    /// Run `body` and book the AP and general DP it spent.
    @discardableResult
    mutating func charging<T>(_ game: Game, _ body: () -> T) -> T {
        let ap = game.actionPoints
        let dp = game.directivePoints
        let value = body()
        apSpent += max(0, ap - game.actionPoints)
        generalDPSpent += max(0, dp - game.directivePoints)
        return value
    }
}

struct SimulationResult {
    let strategyName: String
    let seed: UInt64
    var turnsPlayed: Int = 0
    /// nil = survived to maxTurns
    var endReason: String?
    var endStatus: String?
    /// stat name -> value after each completed turn (index 0 = after turn 1)
    var curves: [String: [Int]] = [:]
    /// The Central Committee's story: plenums called, leaked, answered, voted.
    var boardLog: [String] = []
    /// Per-turn AP, DP and Grid-point spending, bureau neglect penalties and
    /// control-step moves (one entry per turn played, the last one partial
    /// when the game ended before the pipeline ran).
    var ledgers: [SimulationTurnLedger] = []

    /// Distinct sectors that fell into sector crisis (output ≤ 15) during the run.
    var sectorCrisisFlags: Int = 0

    var survivedToEnd: Bool { endReason == nil }

    var totalAPSpent: Int { ledgers.reduce(0) { $0 + $1.apSpent } }
    var totalGeneralDPSpent: Int { ledgers.reduce(0) { $0 + $1.generalDPSpent } }
    var totalGridDPSpent: Int { ledgers.reduce(0) { $0 + $1.gridDPSpent } }
    var neglectPenaltyCount: Int { ledgers.reduce(0) { $0 + $1.neglectPenalties.count } }

    func csv() -> String {
        let stats = curves.keys.sorted()
        var lines = ["turn," + stats.joined(separator: ",")]
        for i in 0..<turnsPlayed {
            let row = stats.map { curves[$0].map { $0.indices.contains(i) ? String($0[i]) : "" } ?? "" }
            lines.append("\(i + 1)," + row.joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    /// One line a turn: AP, general DP, Grid DP and the bureaus whose chief acted.
    func ledgerSummary() -> String {
        var lines = ["turn,ap,dp,gridDP,neglect"]
        for ledger in ledgers {
            lines.append("\(ledger.turn),\(ledger.apSpent),\(ledger.generalDPSpent),\(ledger.gridDPSpent),\(ledger.neglectPenalties.joined(separator: "|"))")
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Simulation Runner

@MainActor
final class SimulationRunner {
    static let trackedStats = [
        "treasury", "stability", "popularSupport", "militaryLoyalty",
        "eliteLoyalty", "foodSupply", "industrialOutput", "internationalStanding",
        "standing", "patronFavor", "rivalThreat", "network",
        "worldTension", "regionsInUnrest", "hostileCountries", "resourceDeficits", "gdpIndex",
        "ccWithYou", "ccAgainst"
    ]

    /// Tracked stats on the 0...100 scale (the rest are counts or the
    /// 50...200 GDP index) — what the clamping invariant checks.
    static let percentStats: Set<String> = [
        "treasury", "stability", "popularSupport", "militaryLoyalty",
        "eliteLoyalty", "foodSupply", "industrialOutput", "internationalStanding",
        "standing", "patronFavor", "rivalThreat", "network", "worldTension"
    ]

    /// Moves a control hook may make in one turn (§8.4). A test-target
    /// constant, not a BalanceConfig tunable.
    static let harnessControlMovesPerHook = 3

    /// The directive cards the legacy strategies (Greedy, Patronage, Random,
    /// DoNothing) see (§10.1; §8.4 runner change 5): today's four `sec_*`
    /// tasks and `dir_<id>` for the 14 surviving diplomatic ids, with the
    /// rare-earth squeeze (10.6.3) in place of nuclear posturing. Strategies
    /// whose `seesNewDirectives` is true see the whole list.
    static let legacyDirectiveIds: Set<String> = {
        let security = ["sec_open_investigation", "sec_request_surveillance", "sec_issue_detention", "sec_launch_purge"]
        let diplomatic = [
            "propose_cultural_exchange", "recommend_protest", "negotiate_trade", "expand_embassy",
            "authorize_backchannel", "propose_defense_pact", "negotiate_aid", "expel_diplomats",
            "summit_diplomacy", "declare_sanctions", "lift_sanctions", "authorize_intervention",
            "withdraw_forces", "abrogate_treaty",
            "rare_earth_squeeze"
        ]
        return Set(security + diplomatic.map { "dir_\($0)" })
    }()

    /// The bureaus `nextBureauMove` is asked about, in its fixed order (§10.1):
    /// Economic Planning (AP), then the DP bureaus. Foreign Affairs stays on
    /// `nextDirective`.
    static let bureauMoveOrder: [ExpandedCareerTrack] = [
        .economicPlanning, .securityServices, .partyApparatus, .militaryPolitical, .stateMinistry
    ]

    private let container: ModelContainer
    private let context: ModelContext

    init() throws {
        container = try SimulationFixtures.makeContainer()
        context = ModelContext(container)
    }

    /// Play one full game headlessly. Deterministic for a given (seed, strategy).
    /// `trace: true` prints per-phase decisions and stat deltas for diagnosis.
    func run(
        seed: UInt64,
        strategy: PlayerStrategy,
        maxTurns: Int = 60,
        factionId: String = "old_guard",
        trace: Bool = false,
        setup: ((Game) -> Void)? = nil,
        observe: ((Game) -> Void)? = nil
    ) async -> SimulationResult {
        // Force the fully local content path: no network, no AI, no async loading.
        let aiKey = "settings.ai.enabled"
        let previousAISetting = UserDefaults.standard.object(forKey: aiKey)
        UserDefaults.standard.set(false, forKey: aiKey)
        defer {
            if let previousAISetting {
                UserDefaults.standard.set(previousAISetting, forKey: aiKey)
            } else {
                UserDefaults.standard.removeObject(forKey: aiKey)
            }
        }

        var result = SimulationResult(strategyName: strategy.name, seed: seed)
        var strategyRNG = SeededRNG(seed: seed &+ 0x9E3779B97F4A7C15)

        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "sim_\(strategy.name)_\(seed)",
            factionId: factionId,
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed
        )
        let ladder = CampaignLoader.shared.getColdWarCampaign().ladder
        setup?(game)

        defer {
            // Never leave a dangling pipeline sentinel to poison the next run.
            GameEngine.shared.completeTurnPipeline(game: game)
        }

        func snapshot(_ label: String) {
            guard trace else { return }
            let stats = Self.trackedStats
                .map { "\($0)=\(Self.statValue($0, of: game))" }
                .joined(separator: " ")
            print("TRACE t\(game.turnNumber) [\(label)] \(stats)")
        }

        while game.turnNumber <= maxTurns {
            if game.turnNumber > 1 {
                TurnCoordinator.shared.startTurn(game: game)
            }
            snapshot("turn-start")

            // This turn's books: what was spent and which chiefs acted.
            var ledger = SimulationTurnLedger(turn: game.turnNumber)
            func closeLedger() { result.ledgers.append(ledger) }

            // Dynamic event popups: the UI presents and consumes every queued
            // event (DynamicEventView); the player picks a response or just
            // dismisses. Mirrors DeskView.handleDynamicEventDismissed minus
            // journal/position-offer bookkeeping the sim doesn't model.
            while let event = game.popNextDynamicEvent() {
                var response = strategy.respondToDynamicEvent(event, game: game, rng: &strategyRNG)
                var viaDefault = false
                // A nil answer applies the event's default (§7.4.4): what a
                // dismissal does to a climax in the UI.
                if response == nil, let defaultId = event.defaultResponseId,
                   let fallback = event.responseOptions?.first(where: { $0.id == defaultId }) {
                    response = fallback
                    viaDefault = true
                }
                if let response {
                    // The same path DeskView.handleDynamicEventDismissed uses.
                    TurnCoordinator.shared.applyDynamicEventResponse(response, game: game)
                    if trace {
                        print("TRACE t\(game.turnNumber) event: \(event.title) -> \(response.id)\(viaDefault ? " (default)" : "") effects=\(response.effects)")
                    }
                } else if trace {
                    print("TRACE t\(game.turnNumber) event: \(event.title) -> dismissed")
                }
                if let callbackFlag = event.callbackFlag, !game.flags.contains(callbackFlag) {
                    game.flags.append(callbackFlag)
                }
                game.lastDynamicEventTurn = game.turnNumber
                var cooldowns = game.dynamicEventCooldowns
                cooldowns[event.eventType.rawValue] = game.turnNumber
                game.dynamicEventCooldowns = cooldowns
            }
            snapshot("after-events")

            // Rival moves on the Desk: give the strategy the same counter
            // surface RivalMoveCard/RivalMoveCounterSheet gives a player.
            // Costs are charged exactly as the sheet's authorizeCounter does.
            for move in game.activeRivalMoves where !move.resolution.isResolved {
                let affordable = move.counterOptions.filter { option in
                    game.actionPoints >= option.cost.actionPoints
                        && game.network >= option.cost.network
                        && game.treasury >= option.cost.treasury
                }
                guard let option = strategy.counterRivalMove(move, affordable: affordable, game: game, rng: &strategyRNG) else {
                    continue
                }
                ledger.charging(game) {
                    if option.cost.actionPoints > 0 {
                        game.actionPoints = max(0, game.actionPoints - option.cost.actionPoints)
                    }
                    if option.cost.network > 0 {
                        game.applyStat("network", change: -option.cost.network)
                    }
                    if option.cost.treasury > 0 {
                        game.applyStat("treasury", change: -option.cost.treasury)
                    }
                    RivalMoveGenerator.shared.resolve(move: move, with: option, in: game)
                }
                if trace {
                    print("TRACE t\(game.turnNumber) counter: \(move.rivalName)/\(move.kind.rawValue) with \(option.label)")
                }
            }
            snapshot("after-counters")

            // Desk documents: let the strategy act before they can expire.
            let pendingDocuments = DocumentQueueService.shared.getActiveDocuments(for: game)
                .filter { $0.requiresDecision }
            for document in pendingDocuments {
                guard let option = strategy.decideDocument(document, game: game, rng: &strategyRNG) else { continue }
                if trace {
                    print("TRACE t\(game.turnNumber) document: \(document.title) -> \(option.shortDescription) effects=\(option.effects)")
                }
                _ = DocumentQueueService.shared.selectOptionWithCodexReaction(
                    document: document,
                    optionId: option.id,
                    game: game,
                    context: context
                )
            }
            snapshot("after-documents")

            // Decision phase: the day's central scenario (local fallback content).
            let scenario = ScenarioManager.shared.getScenario(for: game)
            var unresolvedScenario: Scenario? = scenario
            if let option = strategy.chooseScenarioOption(scenario: scenario, game: game, rng: &strategyRNG) {
                if trace {
                    print("TRACE t\(game.turnNumber) scenario: \(scenario.templateId) -> \(option.shortDescription) stat=\(option.statEffects) personal=\(option.personalEffects ?? [:])")
                }
                _ = TurnCoordinator.shared.applyScenarioDecision(
                    scenario: scenario,
                    option: option,
                    game: game,
                    wasAIGenerated: false
                )
                unresolvedScenario = nil
            }
            snapshot("after-scenario")

            // Crisis Panel cases (CrisisResponseView): one answer per active
            // case, after the scenario and before the Standing Committee
            // (§7.8 runner change 3), executed through CrisisResponseService
            // exactly as the panel does.
            for crisis in CrisisResponseService.shared.activeCrises(in: game) {
                let options = CrisisResponseService.shared.availableOptions(for: crisis, in: game)
                guard !options.isEmpty,
                      let option = strategy.respondToCrisis(crisis, options: options, game: game, rng: &strategyRNG) else {
                    continue
                }
                let outcome = ledger.charging(game) {
                    CrisisResponseService.shared.executeOption(option, in: game)
                }
                if trace {
                    print("TRACE t\(game.turnNumber) crisis: \(crisis.rawValue) -> \(option.id) success=\(outcome.success) changes=\(outcome.statChanges)")
                }
            }
            snapshot("after-crises")

            // Standing Committee (when due) then directive phase.
            var advance = TurnCoordinator.shared.advanceAfterDecision(game: game, ladder: ladder)
            if case .enteredStandingCommittee = advance {
                let results = holdStandingCommitteeMeeting(strategy: strategy, game: game, rng: &strategyRNG, trace: trace)
                StandingCommitteeMeetingService.shared.completeMeeting(results: results, game: game)
                advance = TurnCoordinator.shared.beginDirectivePhase(game: game)
            }
            if case .gameEnded(let check) = advance {
                closeLedger()
                finish(&result, game: game, check: check)
                return result
            }

            // The control step (§7.8 runner change 2): the Grid's hooks, the
            // §1.5 hooks, then one nextBureauMove per bureau, before the
            // directives.
            runControlStep(strategy: strategy, game: game, rng: &strategyRNG, ledger: &ledger, trace: trace)
            snapshot("after-control")

            // Directive phase: spend directive points per the strategy.
            // The surface mirrors DirectivePhaseView: core-bureau tasks from
            // BureauOperationsService plus the Foreign Affairs list generated
            // from DiplomaticAction (availableTasksForBureau does the same).
            // P0-merge: BureauTask.directiveTasks replaces both builders.
            var attemptedDirectives: Set<String> = []
            while game.directivePoints > 0 {
                let coreTasks = ExpandedCareerTrack.allCases
                    .flatMap { BureauOperationsService.shared.getAvailableTasks(for: $0, game: game) }
                // The legacy strategies see only today's cards (§10.1), so
                // the new bureau cards never move their windows.
                let available = (coreTasks + Self.diplomaticDirectiveTasks(game: game))
                    .filter { $0.isAvailable && !attemptedDirectives.contains($0.id) }
                    .filter { strategy.seesNewDirectives || Self.legacyDirectiveIds.contains($0.id) }
                guard !available.isEmpty,
                      let task = strategy.nextDirective(available: available, game: game, rng: &strategyRNG) else {
                    break
                }
                attemptedDirectives.insert(task.id)

                // Country-targeted directives go through the same picker flow
                // the UI forces (directiveNeedsTarget -> country selection).
                var targetCountry: ForeignCountry?
                if task.actionCategory == "diplomatic",
                   let action = DiplomaticAction.allActions.first(where: { $0.id == task.actionId }),
                   action.targetType == .country {
                    targetCountry = strategy.pickDirectiveTargetCountry(
                        for: task,
                        countries: game.foreignCountries,
                        game: game,
                        rng: &strategyRNG
                    )
                    if targetCountry == nil { continue }  // picker closed
                }
                // The Discipline Campaign's faction (§5.15). The answer is
                // recorded here and travels as DirectiveTarget.faction once
                // executeDirective takes one target; until then the service
                // auto-picks, as it does for the card today.
                // P0-merge: new signature
                var targetFaction: GameFaction?
                if task.actionId == "launch_anti_corruption_campaign" {
                    let factions = game.factions.sorted { $0.factionId < $1.factionId }
                    targetFaction = strategy.pickDirectiveTargetFaction(for: task, factions: factions, game: game, rng: &strategyRNG)
                }
                if trace {
                    print("TRACE t\(game.turnNumber) directive: \(task.name) [\(task.actionCategory)] target=\(targetCountry?.name ?? targetFaction?.factionId ?? "-")")
                }
                let outcome = ledger.charging(game) {
                    TurnCoordinator.shared.executeDirective(
                        task,
                        game: game,
                        modelContext: context,
                        targetCountry: targetCountry
                    )
                }
                // A refused directive spends nothing; the attempted-guard
                // stops re-picking it, so trying another is loop-safe.
                if !outcome.operationInitiated { continue }
                if let track = task.bureau { ledger.bureausDirected.insert(track.rawValue) }
            }
            snapshot("after-directives")

            // Personal action phase.
            let personalAdvance = TurnCoordinator.shared.beginPersonalActionPhase(game: game, ladder: ladder)
            if case .gameEnded(let check) = personalAdvance {
                closeLedger()
                finish(&result, game: game, check: check)
                return result
            }
            var boardMoves = 0
            while game.actionPoints > 0, boardMoves < 2,
                  let move = strategy.nextBoardMove(game: game, rng: &strategyRNG) {
                let outcome: NomenklaturaMoveResult = ledger.charging(game) {
                    switch move {
                    case .appoint(let character, let postId):
                        return NomenklaturaService.shared.appoint(character, to: postId, game: game)
                    case .rotate(let character, let postId):
                        return NomenklaturaService.shared.rotate(character, to: postId, game: game)
                    case .dismiss(let character):
                        return NomenklaturaService.shared.dismiss(character, game: game)
                    case .kickUpstairs(let character, let postId):
                        return NomenklaturaService.shared.kickUpstairs(character, to: postId, game: game)
                    }
                }
                if trace { print("TRACE t\(game.turnNumber) board: \(outcome.message)") }
                boardMoves += 1
                if !outcome.success { break }
            }
            while game.actionPoints > 0 {
                let available = PersonalActionGenerator.shared.generateActions(for: game, ladder: ladder)
                    .filter { action in
                        !action.isLocked
                            && action.costAP <= game.actionPoints
                            && !game.usedActionsThisTurn.contains(action.id)
                            && action.isAvailable(game: game).available
                    }
                guard !available.isEmpty,
                      let action = strategy.nextPersonalAction(available: available, game: game, rng: &strategyRNG) else {
                    break
                }
                let apBefore = game.actionPoints
                let actionResult = ledger.charging(game) {
                    GameEngine.shared.executeAction(action, game: game, ladder: ladder)
                }
                if trace {
                    print("TRACE t\(game.turnNumber) action: \(action.id) risk=\(action.riskLevel.rawValue) discovered=\(actionResult.wasDiscovered) effects=\(action.effects)")
                }
                if game.actionPoints >= apBefore { break }  // nothing spent; avoid spinning
            }
            snapshot("after-actions")

            // Ending the turn: neglect penalties, then the full pipeline.
            TurnCoordinator.shared.applyEndOfTurnNeglectPenalties(game: game, unresolvedScenario: unresolvedScenario)
            let neglectBefore = game.bureauNeglectTurns
            await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: ladder, context: context)
            recordNeglectPenalties(before: neglectBefore, game: game, into: &ledger)
            snapshot("after-pipeline")
            if let plan = NomenklaturaService.shared.board(in: game)?.scheduledPlenum, plan.calledTurn == game.turnNumber {
                let lead = plan.organizerIds.first.flatMap { id in game.characters.first { $0.id.uuidString == id }?.name } ?? "?"
                result.boardLog.append("t\(game.turnNumber) called by \(lead) against=\(plan.projectedAgainst) \(plan.opening) leaked=\(plan.leaked)")
            }

            recordStats(game, into: &result)
            recordSectorCrises(game, into: &result)
            closeLedger()
            observe?(game)
            result.turnsPlayed = game.turnNumber

            let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
            if endCheck.gameOver {
                finish(&result, game: game, check: endCheck)
                return result
            }

            let nextTurn = TurnCoordinator.shared.advanceToNextTurn(game: game, ladder: ladder)
            if nextTurn.retirementOfferAvailable {
                switch strategy.retirementChoice(game: game, rng: &strategyRNG) {
                case .ruleOn:
                    game.setIntVariable("retirement_declined_turn", game.turnNumber)
                case .retire:
                    result.turnsPlayed = game.turnNumber
                    result.endReason = VictoryType.survival.epitaph
                    result.endStatus = "won"
                    collectBoardLog(&result, game: game)
                    return result
                case .handOver:
                    if case .rejected = SuccessionHandoverService.shared.performHandover(game: game) {
                        result.turnsPlayed = game.turnNumber
                        result.endReason = VictoryType.survival.epitaph
                        result.endStatus = "won"
                        collectBoardLog(&result, game: game)
                        return result
                    }
                }
            }
        }

        collectBoardLog(&result, game: game)
        return result
    }

    // MARK: - Standing Committee

    /// The Standing Committee session as SCMeetingView runs it: the agenda is
    /// the committee's pending items plus the state-based ones (prepareAgenda),
    /// each item is voted through resolveVote, and the caller hands the
    /// results to completeMeeting so laws and lever items resolve and
    /// lastMeetingTurn advances (§7.8 runner change 1). The no-confidence
    /// challenge the view can raise after the votes is not simulated.
    private func holdStandingCommitteeMeeting(strategy: PlayerStrategy, game: Game, rng: inout SeededRNG, trace: Bool) -> [SCMeetingVoteResult] {
        let service = StandingCommitteeMeetingService.shared
        guard let committee = game.standingCommittee else { return [] }

        // Combine existing pending agenda with state-based items that don't
        // duplicate them (SCMeetingView.prepareAgenda).
        var items = committee.pendingAgenda
        let existingTitles = Set(items.map { $0.title })
        for item in service.generateStateBasedAgenda(game: game) where !existingTitles.contains(item.title) {
            items.append(item)
        }
        if items.isEmpty {
            items.append(CommitteeAgendaItem(
                title: "Quarterly Status Report",
                description: "The Secretariat presents the regular quarterly report on Party affairs, economic indicators, and administrative matters for committee review.",
                category: .policy,
                priority: .routine,
                sponsorId: committee.secretaryId ?? committee.chairId,
                turnSubmitted: game.turnNumber,
                effects: ["stability": 2]
            ))
        }
        items.sort { Self.priorityValue($0.priority) > Self.priorityValue($1.priority) }

        var results: [SCMeetingVoteResult] = []
        for item in items {
            let vote = strategy.voteOn(item: item, game: game, rng: &rng)
            let result = service.resolveVote(item: item, playerVote: vote, game: game)
            if trace {
                print("TRACE t\(game.turnNumber) committee: \(item.title) you=\(vote.rawValue) -> \(result.passed ? "passed" : "defeated") \(result.votesFor.count)-\(result.votesAgainst.count)")
            }
            results.append(result)
        }
        return results
    }

    private static func priorityValue(_ priority: CommitteeAgendaItem.AgendaPriority) -> Int {
        switch priority {
        case .routine: return 1
        case .important: return 2
        case .urgent: return 3
        case .critical: return 4
        }
    }

    // MARK: - The control step

    /// The control hooks in §8.4's fixed order, each looping until nil,
    /// unaffordable or `harnessControlMovesPerHook`. The §2–§6 hooks have no
    /// owner yet, so their moves are recorded and nothing executes; the §1.5
    /// hooks run through Game.setSectorFocus and EmergencyDecreeService; the
    /// bureau moves run through the UI's execution paths.
    private func runControlStep(strategy: PlayerStrategy, game: Game, rng: inout SeededRNG, ledger: inout SimulationTurnLedger, trace: Bool) {
        let cap = Self.harnessControlMovesPerHook
        func record(_ hook: String, _ move: String) {
            ledger.controlMoves.append("\(hook): \(move)")
            if trace { print("TRACE t\(game.turnNumber) control \(hook): \(move)") }
        }

        var made = 0
        while made < cap, let move = strategy.nextSocietyMove(game: game, rng: &rng) {
            record("society", String(describing: move))        // P1: §2.10 SocietyService.apply
            made += 1
        }
        made = 0
        while made < cap, let move = strategy.nextSurveillanceMove(game: game, rng: &rng) {
            record("surveillance", String(describing: move))   // P2: §3.9 SurveillanceService.execute
            made += 1
        }
        made = 0
        while made < cap, let move = strategy.nextFirmMove(game: game, rng: &rng) {
            record("firm", String(describing: move))           // P5: §6.3 TechFirmService
            made += 1
        }
        made = 0
        while made < cap, let move = strategy.nextOverseasMove(game: game, rng: &rng) {
            record("overseas", String(describing: move))       // P5: §6.6 TechFirmService
            made += 1
        }
        made = 0
        while made < cap, let lever = strategy.nextGridLever(available: [], game: game, rng: &rng) {
            record("grid", lever.id)                           // P1: §7.1.7 GridOrderService.availableLevers / sign
            made += 1
        }

        // §1.5 focuses: Game.setSectorFocus is the UI's path (SectorDetailView)
        // and charges the retooling.
        for sector in EconomicSector.allCases {
            let options = SectorFocus.allFocuses[sector] ?? []
            guard !options.isEmpty,
                  let focusId = strategy.chooseSectorFocus(sector: sector, options: options, game: game, rng: &rng),
                  options.contains(where: { $0.focusId == focusId }),
                  game.sectorFocuses[sector.rawValue] != focusId else { continue }
            game.setSectorFocus(focusId, for: sector)
            record("focus", "\(sector.rawValue) -> \(focusId)")
        }

        // §1.5 emergency decrees: EmergencyDecreeService.apply, the panel's path.
        made = 0
        while made < cap {
            let available = EmergencyDecreeService.shared.decreesWithAvailability(in: game)
                .filter { $0.available }
                .map { $0.decree }
            guard !available.isEmpty,
                  let decree = strategy.chooseEmergencyDecree(available: available, game: game, rng: &rng),
                  EmergencyDecreeService.shared.apply(decree, to: game) else { break }
            record("decree", decree.rawValue)
            made += 1
        }

        // §1.5 Compute Program. P6: national_compute_program toggle (§1.5)
        if let on = strategy.computeProgramDecision(game: game, rng: &rng) {
            record("compute", on ? "on" : "off")
        }

        // The bureaus (§10.1): once per bureau, in the fixed order.
        for bureau in Self.bureauMoveOrder {
            made = 0
            while made < cap {
                let available = bureauMoves(for: bureau, game: game)
                guard !available.isEmpty,
                      let move = strategy.nextBureauMove(bureau: bureau, available: available, game: game, rng: &rng) else { break }
                let executed = ledger.charging(game) { executeBureauMove(move, game: game) }
                record("bureau", "\(bureau.rawValue).\(move.actionId)\(move.variantId.map { "/\($0)" } ?? "")\(executed ? "" : " (refused)")")
                guard executed else { break }   // refused or unaffordable ends the bureau's turn
                ledger.bureausDirected.insert(bureau.rawValue)
                made += 1
            }
        }
    }

    /// The moves a strategy may pick from for one bureau. A registered
    /// `BureauActionOwner` prices availability; without one, Economic
    /// Planning's rows pass the cheap checks of `validateAction` (cooldown,
    /// AP, treasury, the project cap; the Tier D gates wait for execution,
    /// since `validateAction` itself seeds the reform laws), and the DP
    /// bureaus' cards carry their own `isAvailable`.
    private func bureauMoves(for bureau: ExpandedCareerTrack, game: Game) -> [BureauMove] {
        let owner = BureauActionRegistry.owner(for: bureau)
        if bureau == .economicPlanning {
            let service = EconomicActionService.shared
            let cooldowns = service.getEconomicCooldowns(for: game)
            let activeProjects = service.getActiveProjects(for: game).count
            var moves: [BureauMove] = []
            for action in EconomicAction.allActions {
                let sectors: [EconomicSector?] = action.targetType == .sector && action.targetSector == nil
                    ? EconomicSector.allCases
                    : [nil]
                let variantIds: [String?] = [nil] + action.variants.map { $0.id }
                for variantId in variantIds {
                    for sector in sectors {
                        let target = sector.map { DirectiveTarget.sector($0.rawValue) }
                        if let owner {
                            guard owner.availability(of: action.id, target: target, game: game) == nil else { continue }
                        } else {
                            guard !cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber),
                                  game.actionPoints >= action.costAP else { continue }
                            let effects = action.variant(withId: variantId)?.successEffects ?? action.successEffects
                            if effects.treasuryChange < 0, game.treasury < abs(effects.treasuryChange) { continue }
                            if action.successEffects.startsProject, activeProjects >= 3 { continue }
                        }
                        moves.append(BureauMove(bureau: bureau, actionId: action.id, variantId: variantId, target: target))
                    }
                }
            }
            return moves
        }
        return Self.bureauDirectiveTasks(for: bureau, game: game)
            .filter { task in
                if let owner { return owner.availability(of: task.actionId, target: nil, game: game) == nil }
                return task.isAvailable
            }
            .map { BureauMove(bureau: bureau, actionId: $0.actionId) }
    }

    /// Execute a bureau move the UI's way: Economic Planning through
    /// EconomicActionService.executeAction (AP, at once), the DP bureaus
    /// through TurnCoordinator.executeDirective. Returns false when refused.
    private func executeBureauMove(_ move: BureauMove, game: Game) -> Bool {
        if move.bureau == .economicPlanning {
            guard let action = EconomicAction.allActions.first(where: { $0.id == move.actionId }) else { return false }
            var sector: EconomicSector?
            if case .sector(let raw)? = move.target { sector = EconomicSector(rawValue: raw) }
            let apBefore = game.actionPoints
            let result = EconomicActionService.shared.executeAction(
                action,
                targetSector: sector,
                variantId: move.variantId,
                for: game,
                modelContext: context
            )
            return result.succeeded || result.roll > 0 || result.projectStarted != nil || game.actionPoints < apBefore
        }

        guard let task = Self.bureauDirectiveTasks(for: move.bureau, game: game)
            .first(where: { $0.actionId == move.actionId }) else { return false }
        // P0-merge: new signature — executeDirective takes one DirectiveTarget.
        // Until then the targets the old parameters can carry are mapped
        // (characters and countries) and the rest (.faction, .segment,
        // .region, .post, .issue, .treaty, .detention) fall back to each
        // service's auto-pick; viaCommittee (R21's Put to the Committee)
        // waits on the same change.
        var character: GameCharacter?
        var country: ForeignCountry?
        switch move.target {
        case .character(let id)?, .cadre(let id)?:
            character = game.characters.first { $0.id == id }
        case .country(let id)?:
            country = game.foreignCountries.first { $0.countryId == id }
        default:
            break
        }
        let outcome = TurnCoordinator.shared.executeDirective(
            task,
            game: game,
            modelContext: context,
            targetCountry: country,
            targetOfficer: character,
            targetOfficial: character,
            targetCharacter: character
        )
        return outcome.operationInitiated
    }

    /// Directive cards for a bureau, as DirectivePhaseView builds them
    /// (generateDirectiveTasks): Security's BureauTasks from
    /// BureauOperationsService, and `dir_<id>` cards from the Party,
    /// Military and State Ministry action lists (the view has no Party cards
    /// yet; 10.3.3 adds them). Foreign Affairs has its own mirror below.
    /// P0-merge: BureauTask.directiveTasks replaces this mirror.
    static func bureauDirectiveTasks(for bureau: ExpandedCareerTrack, game: Game) -> [BureauTask] {
        let positionIndex = game.currentPositionIndex
        func cards<T>(
            _ actions: [T], category: String,
            minPosition: (T) -> Int, id: (T) -> String, name: (T) -> String, description: (T) -> String,
            iconName: (T) -> String, cooldown: (T) -> Int, executionTurns: (T) -> Int, risk: (T) -> BureauRiskLevel
        ) -> [BureauTask] {
            actions
                .filter { minPosition($0) <= positionIndex }
                .map { action in
                    let execTurns = executionTurns(action)
                    return BureauTask(
                        id: "dir_\(id(action))",
                        bureauTrack: bureau.rawValue,
                        name: name(action),
                        briefDescription: description(action),
                        iconName: iconName(action),
                        actionId: id(action),
                        actionCategory: category,
                        minimumPosition: minPosition(action),
                        cooldownTurns: cooldown(action),
                        estimatedDuration: execTurns > 1 ? execTurns : nil,
                        riskLevel: risk(action),
                        potentialEffects: []
                    )
                }
        }

        switch bureau {
        case .securityServices:
            return BureauOperationsService.shared.getAvailableTasks(for: bureau, game: game)
        case .partyApparatus:
            return cards(
                PartyAction.allActions, category: "party",
                minPosition: { $0.minimumPositionIndex }, id: { $0.id },
                name: { $0.name }, description: { $0.description }, iconName: { $0.iconName },
                cooldown: { $0.cooldownTurns }, executionTurns: { $0.executionTurns },
                risk: { bureauRisk($0.riskLevel) }
            )
        case .militaryPolitical:
            return cards(
                MilitaryAction.allActions, category: "military",
                minPosition: { $0.minimumPositionIndex }, id: { $0.id },
                name: { $0.name }, description: { $0.description }, iconName: { $0.iconName },
                cooldown: { $0.cooldownTurns }, executionTurns: { $0.executionTurns },
                risk: { bureauRisk($0.riskLevel) }
            )
        case .stateMinistry:
            return cards(
                StateMinistryAction.allActions, category: "stateMinistry",
                minPosition: { $0.category.minimumPositionIndex }, id: { $0.id },
                name: { $0.name }, description: { $0.description }, iconName: { $0.iconName },
                cooldown: { $0.cooldownTurns }, executionTurns: { $0.executionTurns },
                risk: { bureauRisk($0.riskLevel) }
            )
        case .foreignAffairs:
            return diplomaticDirectiveTasks(game: game)
        case .economicPlanning, .shared, .regional:
            return []
        }
    }

    // The risk mappings DirectivePhaseView.mapRisk applies to the bureau cards.
    private static func bureauRisk(_ risk: PartyRiskLevel) -> BureauRiskLevel {
        switch risk {
        case .routine: return .minimal
        case .moderate: return .moderate
        case .significant, .major: return .high
        case .extreme: return .critical
        }
    }

    private static func bureauRisk(_ risk: MilitaryRiskLevel) -> BureauRiskLevel {
        switch risk {
        case .routine: return .minimal
        case .moderate: return .moderate
        case .significant, .major: return .high
        case .extreme: return .critical
        }
    }

    private static func bureauRisk(_ risk: MinistryRiskLevel) -> BureauRiskLevel {
        switch risk {
        case .routine: return .minimal
        case .moderate: return .moderate
        case .significant, .major: return .high
        case .extreme: return .critical
        }
    }

    private static let boardLogKinds: Set<String> = ["plenum", "plenum_gambit_leaked", "plenum_gambit_answer", "sidelined"]

    private func collectBoardLog(_ result: inout SimulationResult, game: Game) {
        let entries = game.events
            .filter { Self.boardLogKinds.contains($0.details["kind"] ?? "") || $0.summary.contains("emerging as your principal rival") }
            .sorted { $0.turnNumber < $1.turnNumber }
            .map { "t\($0.turnNumber) \($0.details["kind"] ?? ""): \($0.summary)" }
        result.boardLog = (result.boardLog + entries).sorted { lhs, rhs in
            Int(lhs.dropFirst().prefix { $0.isNumber }) ?? 0 < Int(rhs.dropFirst().prefix { $0.isNumber }) ?? 0
        }
    }

    /// Foreign Affairs directive tasks, generated exactly the way
    /// DirectivePhaseView.generateDiplomaticTasks builds them for the UI.
    /// P0-merge: BureauTask.directiveTasks replaces this mirror.
    static func diplomaticDirectiveTasks(game: Game) -> [BureauTask] {
        let positionIndex = game.currentPositionIndex
        return DiplomaticAction.allActions
            .filter { $0.minimumPositionIndex <= positionIndex }
            .map { action in
                let risk: BureauRiskLevel
                switch action.riskLevel {
                case .minimal: risk = .minimal
                case .low: risk = .low
                case .moderate: risk = .moderate
                case .high: risk = .high
                case .extreme: risk = .critical
                }
                return BureauTask(
                    id: "dir_\(action.id)",
                    bureauTrack: ExpandedCareerTrack.foreignAffairs.rawValue,
                    name: action.name,
                    briefDescription: action.description,
                    iconName: action.iconName,
                    actionId: action.id,
                    actionCategory: "diplomatic",
                    minimumPosition: action.minimumPositionIndex,
                    cooldownTurns: action.cooldownTurns,
                    estimatedDuration: action.executionTurns > 1 ? action.executionTurns : nil,
                    riskLevel: risk,
                    potentialEffects: []
                )
            }
    }

    // MARK: - Recording

    /// Which chiefs acted on neglect this turn (§8.4 runner change 6). The
    /// chief acts when a bureau's counter reaches `bureauNeglectThreshold`
    /// and resets it, so a counter one short of the threshold that is now
    /// zero means a penalty, unless the runner directed that bureau this
    /// turn (a directive also resets the counter).
    private func recordNeglectPenalties(before: [String: Int], game: Game, into ledger: inout SimulationTurnLedger) {
        let after = game.bureauNeglectTurns
        let threshold = BalanceConfig.bureauNeglectThreshold
        for track in ExpandedCareerTrack.allCases {
            let key = track.rawValue
            guard (before[key] ?? 0) + 1 >= threshold, (after[key] ?? 0) == 0,
                  !ledger.bureausDirected.contains(key) else { continue }
            ledger.neglectPenalties.append(key)
        }
    }

    private func recordStats(_ game: Game, into result: inout SimulationResult) {
        for stat in Self.trackedStats {
            result.curves[stat, default: []].append(Self.statValue(stat, of: game))
        }
    }

    static func statValue(_ key: String, of game: Game) -> Int {
        switch key {
        case "treasury": return game.treasury
        case "stability": return game.stability
        case "popularSupport": return game.popularSupport
        case "militaryLoyalty": return game.militaryLoyalty
        case "eliteLoyalty": return game.eliteLoyalty
        case "foodSupply": return game.foodSupply
        case "industrialOutput": return game.industrialOutput
        case "internationalStanding": return game.internationalStanding
        case "standing": return game.standing
        case "patronFavor": return game.patronFavor
        case "rivalThreat": return game.rivalThreat
        case "network": return game.network
        case "worldTension": return game.worldTension
        // Regions at crisis severity or worse (crisis, rebellion, seceding, seceded…)
        case "regionsInUnrest": return game.regions.filter { $0.status.severity >= 2 }.count
        case "hostileCountries":
            return game.foreignCountries.filter { $0.diplomaticTension > BalanceConfig.hostileTensionThreshold }.count
        case "resourceDeficits": return game.lastSupplyChainResult?.deficitResources.count ?? 0
        case "gdpIndex": return game.gdpIndex
        // The Central Committee count on the board (0 without a board).
        case "ccWithYou": return NomenklaturaService.shared.projection(game: game)?.withYou ?? 0
        case "ccAgainst": return NomenklaturaService.shared.projection(game: game)?.against ?? 0
        default: return 0
        }
    }

    private func recordSectorCrises(_ game: Game, into result: inout SimulationResult) {
        result.sectorCrisisFlags = game.flags.filter { $0.hasPrefix("sector_crisis_") }.count
    }

    private func finish(_ result: inout SimulationResult, game: Game, check: GameEndCheck) {
        collectBoardLog(&result, game: game)
        result.turnsPlayed = game.turnNumber
        result.endReason = check.reason ?? "unspecified"
        result.endStatus = check.result.map { String(describing: $0) }
        // Make sure the terminal turn is on the curve even when the game ends
        // before the pipeline ran this turn.
        let recorded = result.curves[Self.trackedStats[0]]?.count ?? 0
        if recorded < game.turnNumber {
            recordStats(game, into: &result)
        }
    }
}
