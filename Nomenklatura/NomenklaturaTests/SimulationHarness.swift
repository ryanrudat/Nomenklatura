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

    /// §2.10: the Society screen's levers, signed through
    /// `GridOrderService.sign` (Grid points first). Loops until nil,
    /// unaffordable or `SimulationRunner.harnessControlMovesPerHook`.
    func nextSocietyMove(game: Game, rng: inout SeededRNG) -> SocietyMove?

    /// §3.9: the surveillance umbrella's orders, rollouts, dials and laws.
    func nextSurveillanceMove(game: Game, rng: inout SeededRNG) -> SurveillanceMove?

    /// §6.3: levers over the four champions.
    func nextFirmMove(game: Game, rng: inout SeededRNG) -> FirmMove?

    /// §6.6: the overseas layer.
    func nextOverseasMove(game: Game, rng: inout SeededRNG) -> OverseasMove?

    /// §7.8: every other Grid lever — §4's directive bundle and levers, §5's
    /// levers, all laws and policy slots, region interventions. Pick from
    /// `available` (`GridOrderService.availableLevers` without the society
    /// agency orders, which are `nextSocietyMove`'s), which carries each
    /// lever's price, lock reason and four costs; the runner plays the pick
    /// through `GridOrderService.perform`. P1 lists the region interventions
    /// and the Year 99 reassessment; later phases add their owners' levers.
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

/// Moves for the §3–§6 hooks. The owners' apply functions arrive with P2–P5
/// (SurveillanceService.execute, TechFirmService); until then the runner
/// records a move and executes nothing, so the hooks have their final shape
/// and the legacy strategies (every hook nil) are untouched. P2 and P5
/// replace these with the app target's types and delete them. §2's
/// `SocietyMove` is the app target's (Models/Society.swift) since P1, and the
/// runner signs it through `GridOrderService.sign(_:game:)`, which runs
/// `SocietyService.apply(_:game:)`.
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

/// The Founders' Square card (§2.7) as a player reads it: its answers route
/// to `society:square_<answer>:<zone>`.
@MainActor
enum SquareCard {
    /// The card's answer for `action` (`square_force`, `square_hold`,
    /// `square_concede`), nil when the card does not offer it.
    static func answer(_ action: String, in options: [EventResponse]) -> EventResponse? {
        options.first { option in
            if case .society(let a, _)? = EventResponseRoute(responseId: option.id) { return a == action }
            return false
        }
    }

    /// Whether these are the Square's answers.
    static func isSquare(_ options: [EventResponse]) -> Bool {
        options.contains { option in
            if case .society(let a, _)? = EventResponseRoute(responseId: option.id) { return a.hasPrefix("square_") }
            return false
        }
    }

    /// The Square action a response routes to, nil for any other response.
    static func action(of response: EventResponse?) -> String? {
        guard let response, case .society(let a, _)? = EventResponseRoute(responseId: response.id),
              a.hasPrefix("square_") else { return nil }
        return a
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
        // Founders' Square (§2.7): Force at any odds, said here rather than
        // left to the scorer below, which reached Force only by option
        // order (every answer carries `effects: [:]`, so all three tie at 0
        // and `max` keeps options[0]); the answer is unchanged. The card
        // prints the odds (reading them is allowed, §8.4), and the runner
        // records them for every Square answer in `SimulationResult.squareLog`.
        // No concede threshold: as built, Concede and Hold cannot end an
        // uprising (the balance plan's ruling C1), and "Concede below 60%"
        // measured worse. Patronage answers through this delegate.
        if SquareCard.isSquare(options), let force = SquareCard.answer("square_force", in: options) {
            return force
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

/// GreedyControl (design §2.10, §7.8, §8.4): Greedy everywhere, plus a
/// moderate use of the control hooks. The new balance windows are pinned on
/// it, so the legacy Greedy keeps every hook nil. Society play (§2.10's row):
/// a survey every 8 turns if the treasury holds ≥ 30; welfare 3 when the
/// estimated retiree or rural private support falls under 40 and the treasury
/// is above 50; a targeted benefit for the segment with the highest estimated
/// grievance while the risk estimate is ≥ 55; at Founders' Square, Force at
/// ≥ 60% odds, else Concede. Every decision reads `SocietyService.estimate`
/// and the public state of the levers, never the truth (§8.4's rule); the
/// Square and the crisis cards arrive through `respondToDynamicEvent` and
/// `respondToCrisis` as today. Society orders cost 1 point each, which
/// `GridOrderService.sign` takes from the Grid points first. The §3–§6
/// hooks and `nextGridLever` stay nil until their owners land (P2–P5).
@MainActor
struct GreedyControlStrategy: PlayerStrategy {
    let name = "greedy-control"
    private let greedy = GreedyStrategy()

    /// The control strategies see the whole directive list (§10.1).
    var seesNewDirectives: Bool { true }

    // Survey cadence and the two thresholds (§2.10's GreedyControl row).
    static let surveyEveryTurns = 8
    static let surveyTreasuryFloor = 30
    static let welfareRealThreshold = 40.0
    static let welfareTreasuryFloor = 50
    static let welfareTargetLevel = 3
    static let benefitRiskThreshold = 55.0
    static let squareForceOddsThreshold = 60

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
    func nextBoardMove(game: Game, rng: inout SeededRNG) -> BoardMove? {
        greedy.nextBoardMove(game: game, rng: &rng)
    }
    func counterRivalMove(_ move: RivalMove, affordable: [RivalCounterOption], game: Game, rng: inout SeededRNG) -> RivalCounterOption? {
        greedy.counterRivalMove(move, affordable: affordable, game: game, rng: &rng)
    }
    func pickDirectiveTargetCountry(for task: BureauTask, countries: [ForeignCountry], game: Game, rng: inout SeededRNG) -> ForeignCountry? {
        greedy.pickDirectiveTargetCountry(for: task, countries: countries, game: game, rng: &rng)
    }

    // MARK: Society (§2.10)

    /// The regime's own view of a field: the best current reading, never the
    /// truth. nil until an instrument has reported it.
    private func estimate(_ field: SocietyField, _ segment: SegmentId? = nil, game: Game) -> Double? {
        SocietyService.shared.estimate(field, segment: segment, regionId: nil, game: game)?.value
    }

    func nextSocietyMove(game: Game, rng: inout SeededRNG) -> SocietyMove? {
        let service = SocietyService.shared
        // The levers' public state (welfare level, benefits, survey turns) is
        // the regime's own record, which the Society screen shows; the
        // segment fields in the same struct are the truth and are not read.
        let levers = service.state(in: game)
        // Every society order costs 1 point, Grid points first (§7.1.7).
        guard GridOrderService.shared.availablePoints(in: game) >= 1 else { return nil }

        // 1. A survey every 8 turns while the treasury can carry its 8.
        let lastSurvey = levers.surveyTurns.max()
        if game.treasury >= Self.surveyTreasuryFloor,
           lastSurvey == nil || game.turnNumber - (lastSurvey ?? 0) >= Self.surveyEveryTurns {
            return .survey
        }

        // 2. Welfare 3 when the estimated retiree or rural private support
        //    reads under 40 and the treasury is above 50.
        if levers.welfareLevel < Self.welfareTargetLevel, game.treasury > Self.welfareTreasuryFloor {
            let retirees = estimate(.realSupport, .retirees, game: game) ?? 100
            let rural = estimate(.realSupport, .rural, game: game) ?? 100
            if retirees < Self.welfareRealThreshold || rural < Self.welfareRealThreshold {
                return .welfare(Self.welfareTargetLevel)
            }
        }

        // 3. A targeted benefit for the highest estimated grievance while the
        //    risk estimate is ≥ 55 (at most two running, §2.9). Only benefits
        //    still running count: one that ended last turn stays in the saved
        //    list until the next step's tick retires it, but it holds neither
        //    a slot nor its segment.
        let running = service.activeBenefits(game: game)
        if let risk = estimate(.cascadeRisk, game: game), risk >= Self.benefitRiskThreshold,
           running.count < BalanceConfig.societyBenefitMax {
            let covered = Set(running.map(\.segment))
            var best: (segment: SegmentId, grievance: Double)?
            for segment in SegmentId.allCases where !covered.contains(segment.rawValue) {
                guard let grievance = estimate(.grievance, segment, game: game) else { continue }
                if best == nil || grievance > best!.grievance {   // ties keep allCases order
                    best = (segment, grievance)
                }
            }
            if let best { return .benefit(best.segment) }
        }
        return nil
    }

    /// The Square's odds exactly as the card prints them ("Do the forces
    /// hold?", §7.6.1): the Cascade lane's `squareForceOdds`, the sum of the
    /// terms the card lists (militaryLoyalty − 10, the Capital District
    /// commander +15 / −25 or −10 with the post empty, ±5 for the Minister
    /// of Internal Affairs, the garrison rotation, the capital crowd's
    /// mobilization/2), clamped 5–95. The card shows the player every term,
    /// so reading it is not reading the truth (§8.4's rule).
    static func squareForceOdds(game: Game) -> Int {
        // The figure the card printed, which is the figure the Force roll
        // uses (the Cascade lane's staged odds); the live terms only before
        // a card is staged.
        SocietyService.shared.shownSquareForceOdds(game: game)
    }

    func respondToDynamicEvent(_ event: DynamicEvent, game: Game, rng: inout SeededRNG) -> EventResponse? {
        guard let options = event.responseOptions, !options.isEmpty else {
            return greedy.respondToDynamicEvent(event, game: game, rng: &rng)
        }
        // Founders' Square (§2.7): Force at ≥ 60% odds, else Concede.
        func square(_ action: String) -> EventResponse? {
            options.first { option in
                if case .society(let a, _)? = EventResponseRoute(responseId: option.id) { return a == action }
                return false
            }
        }
        let isSquare = options.contains { option in
            if case .society(let a, _)? = EventResponseRoute(responseId: option.id) { return a.hasPrefix("square_") }
            return false
        }
        if isSquare {
            if let force = square("square_force"),
               Self.squareForceOdds(game: game) >= Self.squareForceOddsThreshold {
                return force
            }
            // Concede when it is on the card; otherwise the dismissal default
            // (Hold while a hold remains, §7.4.4) applies.
            return square("square_concede")
        }
        return greedy.respondToDynamicEvent(event, game: game, rng: &rng)
    }
}

// MARK: - The truth, for `observe` (§2.10, §8.4)

/// What a test's `observe` closure may read that no strategy may: the
/// society model's true state. Strategies decide from `SocietyService.estimate`
/// and the public lever state; assertions read these.
@MainActor
enum SocietyTruth {
    /// The saved `society_state` (seeded for a game that has none).
    static func state(_ game: Game) -> SocietyState {
        SocietyService.shared.state(in: game)
    }

    /// Share-weighted private support, 0–100.
    static func nationalReal(_ game: Game) -> Double {
        SocietyService.shared.nationalReal(state(game))
    }

    /// National participation P_nat in % of the population: Σ_s share_s/100 ·
    /// Σ_r d[s][r]/100 · P[r][s] (§2.7). The stage logic's own formula
    /// (the Cascade lane's), so the tests and the stages read one number;
    /// a bare game's pseudo-region carries the national shares.
    static func nationalParticipation(_ state: SocietyState, game: Game) -> Double {
        SocietyService.shared.nationalParticipation(state, game: game)
    }

    /// A region's mobilization M_r = Σ_s mix[r][s]·P[r][s] / 100 (§2.3),
    /// the Cascade lane's formula (the pseudo-region takes the national shares).
    static func mobilization(_ state: SocietyState, regionId: String, game: Game) -> Double {
        SocietyService.shared.regionMobilization(state, regionId: regionId, game: game)
    }

    /// Whether the run ended through Founders' Square: §2.7's two losses
    /// write `end_kind` "square_refused" or "square_streets" (§7.6).
    static func endedAtTheSquare(_ game: Game) -> Bool {
        guard let kind = game.variables["end_kind"] else { return false }
        return kind.hasPrefix("square")
    }
}

// MARK: - Simulation Result

/// What one hook spent in a turn (§8.4: AP, general DP and Grid DP "per hook").
struct HookSpend: Equatable {
    var ap: Int = 0
    var dp: Int = 0
    /// The Grid's earmarked points (`GridOrderService.gridPoints`, §7.1.7),
    /// which Grid orders spend before the general pool.
    var gridDP: Int = 0

    static func + (lhs: HookSpend, rhs: HookSpend) -> HookSpend {
        HookSpend(ap: lhs.ap + rhs.ap, dp: lhs.dp + rhs.dp, gridDP: lhs.gridDP + rhs.gridDP)
    }
}

/// One turn's spending and penalties (design §7.8, §8.4 runner change 6).
struct SimulationTurnLedger {
    let turn: Int
    /// Action points spent wherever the runner spends them: crisis answers,
    /// rival counters, Economic bureau moves, board moves, personal actions.
    var apSpent: Int = 0
    /// General-pool directive points spent on directives and bureau moves.
    var generalDPSpent: Int = 0
    /// Grid points spent on Grid orders (`GridOrderService.sign` takes them
    /// before the general pool; `beginDirectivePhase` regenerates them).
    var gridDPSpent: Int = 0
    /// The same spending broken down by the hook that spent it (§8.4, §8.7's
    /// per-hook usage report): "counter", "crisis", "decree",
    /// "bureau.<track>", "directive", "board", "personal", "society" and
    /// "grid". Only hooks that spent something appear.
    var spentByHook: [String: HookSpend] = [:]
    /// Bureaus (track raw values) whose chief acted on neglect this turn.
    var neglectPenalties: [String] = []
    /// Bureaus (track raw values) the runner directed this turn.
    var bureausDirected: Set<String> = []
    /// What the control step did, hook by hook (placeholder hooks record the
    /// move without executing it).
    var controlMoves: [String] = []

    /// Run `body` and book the AP, general DP and Grid points it spent, under `hook`.
    @discardableResult
    mutating func charging<T>(_ game: Game, hook: String, _ body: () -> T) -> T {
        let ap = game.actionPoints
        let dp = game.directivePoints
        let grid = GridOrderService.shared.gridPoints(in: game)
        let value = body()
        let apUsed = max(0, ap - game.actionPoints)
        let dpUsed = max(0, dp - game.directivePoints)
        let gridUsed = max(0, grid - GridOrderService.shared.gridPoints(in: game))
        apSpent += apUsed
        generalDPSpent += dpUsed
        gridDPSpent += gridUsed
        if apUsed > 0 || dpUsed > 0 || gridUsed > 0 {
            spentByHook[hook] = (spentByHook[hook] ?? HookSpend())
                + HookSpend(ap: apUsed, dp: dpUsed, gridDP: gridUsed)
        }
        return value
    }

    /// `hook=ap/dp` per spending hook, sorted by hook; `/gridN` follows when
    /// the hook spent Grid points.
    var hookSummary: String {
        spentByHook.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.ap)/\($0.value.dp)\($0.value.gridDP > 0 ? "/grid\($0.value.gridDP)" : "")" }
            .joined(separator: ";")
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
    /// Every Founders' Square card answered (§2.7): "t<turn> <answer>
    /// shown=<odds>%", the Force odds as the card printed them and the
    /// answer taken (the strategy's, or the dismissal default).
    var squareLog: [String] = []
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

    /// The run's spending by hook (§8.4), summed over the turns played.
    var totalSpentByHook: [String: HookSpend] {
        var totals: [String: HookSpend] = [:]
        for ledger in ledgers {
            for (hook, spend) in ledger.spentByHook {
                totals[hook] = (totals[hook] ?? HookSpend()) + spend
            }
        }
        return totals
    }

    func csv() -> String {
        let stats = curves.keys.sorted()
        var lines = ["turn," + stats.joined(separator: ",")]
        for i in 0..<turnsPlayed {
            let row = stats.map { curves[$0].map { $0.indices.contains(i) ? String($0[i]) : "" } ?? "" }
            lines.append("\(i + 1)," + row.joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    /// One line a turn: AP, general DP, Grid DP, the bureaus whose chief
    /// acted, and the per-hook breakdown (`hook=ap/dp;…`).
    func ledgerSummary() -> String {
        var lines = ["turn,ap,dp,gridDP,neglect,byHook"]
        for ledger in ledgers {
            lines.append("\(ledger.turn),\(ledger.apSpent),\(ledger.generalDPSpent),\(ledger.gridDPSpent),\(ledger.neglectPenalties.joined(separator: "|")),\(ledger.hookSummary)")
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

    /// A society move's stable ledger label: "survey", "assessment",
    /// "welfare(3)", "benefit(youth)", "portal(2)", "equalHearing(true)".
    /// Module-free, so a trace or a test can match it exactly.
    static func label(for move: SocietyMove) -> String {
        switch move {
        case .welfare(let level): return "welfare(\(level))"
        case .benefit(let segment): return "benefit(\(segment.rawValue))"
        case .survey: return "survey"
        case .assessment: return "assessment"
        case .portal(let level): return "portal(\(level))"
        case .equalHearing(let on): return "equalHearing(\(on))"
        }
    }

    /// The directive cards the legacy strategies (Greedy, Patronage, Random,
    /// DoNothing) see (§10.1; §8.4 runner change 5): today's four `sec_*`
    /// tasks and `dir_<id>` for the 14 surviving diplomatic ids
    /// (`DiplomaticAction.legacyIds`, 10.6.7). Strategies whose
    /// `seesNewDirectives` is true see the whole list.
    static let legacyDirectiveIds: Set<String> = {
        let security = ["sec_open_investigation", "sec_request_surveillance", "sec_issue_detention", "sec_launch_purge"]
        return Set(security + DiplomaticAction.legacyIds.map { "dir_\($0)" })
    }()

    /// The bureaus `nextBureauMove` is asked about, in its fixed order (§10.1):
    /// Economic Planning (AP), then the DP bureaus. Foreign Affairs stays on
    /// `nextDirective`.
    static let bureauMoveOrder: [ExpandedCareerTrack] = [
        .economicPlanning, .securityServices, .partyApparatus, .militaryPolitical, .stateMinistry
    ]

    private let container: ModelContainer
    /// Internal so the new loop's runner (SimulationHarness+Today.swift) can use it.
    let context: ModelContext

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

        // The registry must look the same on the first turn as on the last:
        // the owners register in their singletons' init, so touch them before
        // `bureauMoves` prices availability or `completeMeeting` dispatches.
        BureauActionRegistry.ensureRegistered()

        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "sim_\(strategy.name)_\(seed)",
            factionId: factionId,
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed
        )
        let ladder = CampaignLoader.shared.currentCampaign().ladder
        setup?(game)

        // A strategy that plays the new loop takes its own runner, which drives
        // the day through TodayService exactly as the Today screen does (core-
        // loop redesign, step 1). Every other strategy plays the classic loop
        // the balance windows were measured on.
        if let todayStrategy = strategy as? TodayStrategy {
            game.setTurnLoop(.today)
            return await runTodayLoop(game: game, ladder: ladder, strategy: todayStrategy, seed: seed,
                                      maxTurns: maxTurns, trace: trace, observe: observe)
        }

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
                // The Square prints its Force odds; record them as shown,
                // before the answer rolls against them. Reads, draws nothing.
                let shownSquareOdds = SquareCard.isSquare(event.responseOptions ?? [])
                    ? SocietyService.shared.shownSquareForceOdds(game: game) : nil
                let chosen = strategy.respondToDynamicEvent(event, game: game, rng: &strategyRNG)
                var response = chosen
                var viaDefault = false
                if let chosen {
                    // The same path DeskView.handleDynamicEventDismissed uses.
                    TurnCoordinator.shared.applyDynamicEventResponse(chosen, game: game)
                } else {
                    // A nil answer is a dismissal, which applies the event's
                    // default (§7.4.4) through the one call the Desk makes,
                    // so the UI and the harness share the lookup.
                    response = DynamicEventResponseService.shared.applyDefaultResponse(for: event, game: game)
                    viaDefault = response != nil
                }
                if let shownSquareOdds {
                    let answer = SquareCard.action(of: response) ?? "dismissed"
                    result.squareLog.append("t\(game.turnNumber) \(answer)\(viaDefault ? " (default)" : "") shown=\(shownSquareOdds)%")
                }
                if trace {
                    if let response {
                        let odds = shownSquareOdds.map { " shownForceOdds=\($0)%" } ?? ""
                        print("TRACE t\(game.turnNumber) event: \(event.title) -> \(response.id)\(viaDefault ? " (default)" : "")\(odds) effects=\(response.effects)")
                    } else {
                        print("TRACE t\(game.turnNumber) event: \(event.title) -> dismissed")
                    }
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
                ledger.charging(game, hook: "counter") {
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
                let outcome = ledger.charging(game, hook: "crisis") {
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
            // The surface is DirectivePhaseView's: the one builder,
            // `BureauTask.directiveTasks`, for every bureau (§10.1, R17).
            var attemptedDirectives: Set<String> = []
            while game.directivePoints > 0 {
                let cards = ExpandedCareerTrack.allCases
                    .flatMap { BureauTask.directiveTasks(for: $0, game: game) }
                // The legacy strategies see only today's cards (§10.1), so
                // the new bureau cards never move their windows.
                let available = cards
                    .filter { $0.isAvailable && !attemptedDirectives.contains($0.id) }
                    .filter { strategy.seesNewDirectives || Self.legacyDirectiveIds.contains($0.id) }
                guard !available.isEmpty,
                      let task = strategy.nextDirective(available: available, game: game, rng: &strategyRNG) else {
                    break
                }
                attemptedDirectives.insert(task.id)

                // Country-targeted directives go through the same picker flow
                // the UI forces (directiveNeedsTarget -> country selection).
                var target: DirectiveTarget?
                var targetLabel = "-"
                if task.actionCategory == "diplomatic",
                   let action = DiplomaticAction.allActions.first(where: { $0.id == task.actionId }),
                   action.targetType == .country {
                    guard let country = strategy.pickDirectiveTargetCountry(
                        for: task,
                        countries: game.foreignCountries,
                        game: game,
                        rng: &strategyRNG
                    ) else { continue }  // picker closed
                    target = .country(country.countryId)
                    targetLabel = country.name
                }
                // The Discipline Campaign's faction (§5.15) travels as
                // DirectiveTarget.faction; with no answer the service
                // auto-picks, as it does for the card.
                if task.actionId == "launch_anti_corruption_campaign" {
                    let factions = game.factions.sorted { $0.factionId < $1.factionId }
                    if let faction = strategy.pickDirectiveTargetFaction(for: task, factions: factions, game: game, rng: &strategyRNG) {
                        target = .faction(faction.factionId)
                        targetLabel = faction.factionId
                    }
                }
                if trace {
                    print("TRACE t\(game.turnNumber) directive: \(task.name) [\(task.actionCategory)] target=\(targetLabel)")
                }
                let outcome = ledger.charging(game, hook: "directive") {
                    TurnCoordinator.shared.executeDirective(
                        task,
                        game: game,
                        modelContext: context,
                        target: target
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
                let outcome: NomenklaturaMoveResult = ledger.charging(game, hook: "board") {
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
                let actionResult = ledger.charging(game, hook: "personal") {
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
            // An observer has no vote: the view calls the vote with ABSTAIN
            // ("OBSERVE THE VOTE"), and the player's vote also signs
            // chairAlignment, so asking the strategy would move members.
            let vote = committee.playerIsOnCommittee
                ? strategy.voteOn(item: item, game: game, rng: &rng)
                : .abstain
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
    /// unaffordable or `harnessControlMovesPerHook`. The §2 hook signs Grid
    /// orders through GridOrderService.sign → SocietyService.apply and the
    /// Grid hook plays GridOrderService.perform (P1); the §3–§6 hooks have no
    /// owner yet, so their moves are recorded and nothing executes; the §1.5
    /// hooks run through Game.setSectorFocus and EmergencyDecreeService; the
    /// bureau moves run through the UI's execution paths.
    private func runControlStep(strategy: PlayerStrategy, game: Game, rng: inout SeededRNG, ledger: inout SimulationTurnLedger, trace: Bool) {
        let cap = Self.harnessControlMovesPerHook
        func record(_ hook: String, _ move: String) {
            ledger.controlMoves.append("\(hook): \(move)")
            if trace { print("TRACE t\(game.turnNumber) control \(hook): \(move)") }
        }

        // §2.10: the Society screen's levers, signed as Grid orders through
        // `GridOrderService.sign`, the UI's path: it spends the order's point
        // (Grid points first, then the general pool), runs
        // `SocietyService.apply`, and refunds when the owner refuses. The
        // loop ends on nil, on a refused or unaffordable move, on a move
        // already tried this turn (loop safety: the strategies are stateless
        // and read the saved state back), or at the cap. The spend is booked
        // under the "society" hook of the per-hook ledger.
        var made = 0
        var societyTried: [String] = []
        while made < cap, GridOrderService.shared.availablePoints(in: game) >= 1,
              let move = strategy.nextSocietyMove(game: game, rng: &rng) {
            let key = Self.label(for: move)
            guard !societyTried.contains(key) else { break }
            societyTried.append(key)
            let applied = ledger.charging(game, hook: "society") {
                GridOrderService.shared.sign(move, game: game)
            }
            record("society", "\(key)\(applied ? "" : " (refused)")")
            guard applied else { break }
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
        // §7.1.7: the Grid's other levers (the region interventions and the
        // Year 99 reassessment) from `GridOrderService.availableLevers`,
        // played through `perform`, the Grid's own path. The society agency
        // orders are the hook above's (`nextSocietyMove`), so they are left
        // off this list and cannot be signed twice. Same loop rules.
        made = 0
        var gridTried: [String] = []
        while made < cap {
            let available = GridOrderService.shared.availableLevers(game: game)
                .filter { $0.costClass != .agencyOrder }
            guard !available.isEmpty,
                  let lever = strategy.nextGridLever(available: available, game: game, rng: &rng),
                  !gridTried.contains(lever.id) else { break }
            gridTried.append(lever.id)
            let performed = ledger.charging(game, hook: "grid") {
                GridOrderService.shared.perform(lever, game: game)
            }
            record("grid", "\(lever.id)\(performed ? "" : " (refused)")")
            guard performed else { break }
            made += 1
        }

        // §1.5 focuses: Game.setSectorFocus is the UI's path (SectorDetailView
        // .commitFocus) and charges the retooling. The view also appends a
        // journal GameEvent ("sector_focus_change", importance 4) that nothing
        // reads; the harness records the move on the ledger instead.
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
                  let decree = strategy.chooseEmergencyDecree(available: available, game: game, rng: &rng) else { break }
            let applied = ledger.charging(game, hook: "decree") { EmergencyDecreeService.shared.apply(decree, to: game) }
            guard applied else { break }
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
                let executed = ledger.charging(game, hook: "bureau.\(bureau.rawValue)") { executeBureauMove(move, game: game) }
                record("bureau", "\(bureau.rawValue).\(move.actionId)\(move.variantId.map { "/\($0)" } ?? "")\(executed ? "" : " (refused)")")
                guard executed else { break }   // refused or unaffordable ends the bureau's turn
                ledger.bureausDirected.insert(bureau.rawValue)
                made += 1
            }
        }
    }

    /// The moves a strategy may pick from for one bureau (§8.4's
    /// `nextBureauMove` row). Economic Planning's list is the service's own
    /// (`availableMoves`: every row, variant and sector `validateAction`
    /// passes, then the SDZ by region); the DP bureaus' cards come from the
    /// one builder, priced by their `BureauActionOwner`.
    private func bureauMoves(for bureau: ExpandedCareerTrack, game: Game) -> [BureauMove] {
        if bureau == .economicPlanning {
            return EconomicActionService.shared.availableMoves(for: game)
        }
        let owner = BureauActionRegistry.owner(for: bureau)
        return BureauTask.directiveTasks(for: bureau, game: game)
            .filter { task in
                if let owner { return owner.availability(of: task.actionId, target: nil, game: game) == nil }
                return task.isAvailable
            }
            .map { BureauMove(bureau: bureau, actionId: $0.actionId) }
    }

    /// Execute a bureau move the UI's way: Economic Planning through the
    /// service (AP, at once; `viaCommittee` queues its item), the DP bureaus
    /// through TurnCoordinator.executeDirective with the move's own
    /// `DirectiveTarget` and Committee route. Returns false when refused.
    private func executeBureauMove(_ move: BureauMove, game: Game) -> Bool {
        if move.bureau == .economicPlanning {
            let apBefore = game.actionPoints
            guard let result = EconomicActionService.shared.execute(move, game: game, modelContext: context) else { return false }
            return result.succeeded || result.roll > 0 || result.projectStarted != nil || game.actionPoints < apBefore
        }

        guard let task = BureauTask.directiveTasks(for: move.bureau, game: game)
            .first(where: { $0.actionId == move.actionId }) else { return false }
        let outcome = TurnCoordinator.shared.executeDirective(
            task,
            game: game,
            modelContext: context,
            target: move.target,
            viaCommittee: move.viaCommittee
        )
        return outcome.operationInitiated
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

    // MARK: - Recording

    /// Which chiefs acted on neglect this turn (§8.4 runner change 6). The
    /// chief acts when a bureau's counter reaches `bureauNeglectThreshold`
    /// and resets it, so a counter one short of the threshold that is now
    /// zero means a penalty, unless the runner directed that bureau this
    /// turn: every priced act (a signed directive, an Economic AP action)
    /// writes `bureau_last_directed`, which BureauChiefAgencyService reads to
    /// reset the counter, so `bureausDirected` and the service's own check
    /// name the same bureaus.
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
