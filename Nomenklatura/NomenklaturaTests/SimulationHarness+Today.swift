//
//  SimulationHarness+Today.swift
//  NomenklaturaTests
//
//  Core-loop redesign, step 1: the harness for the new loop. A TodayStrategy
//  plays the day through TodayService (the Today screen's own entry points),
//  in the screen's order: start the day, the one popup, the rival moves, the
//  Agenda, the Hours spent on moves, end the day (the Committee if due), the
//  night, the next turn. Owned by lane E.
//
//  The bookkeeping (turnsPlayed, curves, endReason, endStatus, boardLog)
//  mirrors the classic runner in SimulationHarness.swift; what only the new
//  loop has (Hours, phases, Morning cards, Agenda issues, the storyline) is
//  logged per turn in `TodayHarness.log(strategy:seed:)`.
//
//  Before integration the lanes' services are stubs (TodayService's agenda is
//  empty, MoveService lists no moves). Until then the runner answers the
//  storyline's own issues through StorylineService when TodayService's
//  Agenda is empty, and says so in the log (`usedStorylineFallback`).
//

import Foundation
import SwiftData
@testable import Nomenklatura

/// A strategy for the new loop.
@MainActor
protocol TodayStrategy: PlayerStrategy {
    /// The option to answer an Agenda issue with, or nil to leave it.
    func chooseAgendaOption(_ issue: AgendaIssue, game: Game, rng: inout SeededRNG) -> AgendaOption?
    /// The next move to spend an Hour on, or nil to end the day.
    func nextMove(available: [MoveOption], game: Game, rng: inout SeededRNG) -> MoveOption?
    /// A region whose books to audit (the Country screen) before the day's
    /// moves, or nil.
    func auditTarget(game: Game) -> Region?
}

extension TodayStrategy {
    /// By default, no audits.
    func auditTarget(game: Game) -> Region? { nil }
}

// MARK: - The log

/// One turn of the new loop, as the harness saw it.
struct TodayTurnLog {
    var turn: Int
    /// `actionPoints` when the day opened.
    var hoursAtStart = 0
    /// The lowest `actionPoints` seen during the day.
    var minHours = Int.max
    /// Every phase the game was in during the turn.
    var phases: [String] = []
    /// TodayService's Morning cards when the day opened.
    var morningCards = 0
    /// The storyline's own Morning cards when the day opened.
    var storylineCards = 0
    /// TodayService's Agenda issues when the day opened.
    var agendaIssues = 0
    /// Each issue's options: whether every one names a loser or a cost.
    var everyOptionHasACost = true
    /// The storyline's issues answered through StorylineService because
    /// TodayService's Agenda was empty (pre-integration stub).
    var usedStorylineFallback = false
    var answered: [String] = []
    var moves: [String] = []
    var counters: [String] = []
    var event: String?
    var heldCommittee = false
    /// The storyline's act after the night.
    var storylineAct: String?
}

/// One run of the new loop.
struct TodayRunLog {
    var strategyName: String
    var seed: UInt64
    var turns: [TodayTurnLog] = []
    /// The storyline state after the run.
    var storyline: RivalStorylineState?
}

/// The runs' logs, by strategy and seed (the runner is reused across runs).
@MainActor
enum TodayHarness {
    private static var logs: [String: TodayRunLog] = [:]

    static func key(_ strategy: String, _ seed: UInt64) -> String { "\(strategy)#\(seed)" }

    static func log(strategy: String, seed: UInt64) -> TodayRunLog? { logs[key(strategy, seed)] }

    static func store(_ log: TodayRunLog) { logs[key(log.strategyName, log.seed)] = log }
}

// MARK: - The runner

extension SimulationRunner {
    /// Play the new loop headlessly through TodayService, the way the Today
    /// screen plays it. Deterministic for a given (seed, strategy).
    func runTodayLoop(
        game: Game,
        ladder: [LadderPosition],
        strategy: TodayStrategy,
        seed: UInt64,
        maxTurns: Int,
        trace: Bool,
        observe: ((Game) -> Void)?
    ) async -> SimulationResult {
        var result = SimulationResult(strategyName: strategy.name, seed: seed)
        var strategyRNG = SeededRNG(seed: seed &+ 0x9E3779B97F4A7C15)
        var log = TodayRunLog(strategyName: strategy.name, seed: seed)
        defer {
            // Never leave a dangling pipeline sentinel to poison the next run.
            GameEngine.shared.completeTurnPipeline(game: game)
            log.storyline = StorylineService.shared.state(in: game)
            TodayHarness.store(log)
        }

        func say(_ line: @autoclosure () -> String) {
            if trace { print("TRACE t\(game.turnNumber) \(line())") }
        }

        while game.turnNumber <= maxTurns {
            var day = TodayTurnLog(turn: game.turnNumber)
            func note() {
                day.minHours = min(day.minHours, game.actionPoints)
                if day.phases.last != game.phase { day.phases.append(game.phase) }
            }
            func closeDay() { log.turns.append(day) }

            // 1. Start the day. The storyline's own start is idempotent (lane
            // D's startDay is to call it; calling it here as well is harmless).
            TodayService.shared.startDay(game: game)
            StorylineService.shared.beginDay(game: game)
            // `TodayService.loadScenarioSync` does not exist yet (lane D adds
            // it); when it lands, call it here, after startDay.
            day.hoursAtStart = game.actionPoints
            day.morningCards = TodayService.shared.morning(game: game).count
            day.storylineCards = StorylineService.shared.morningCards(game: game).count
            note()

            // 2. One dynamic event: presented and consumed as the classic
            // Desk does; answered by the strategy or by the event's default.
            if let event = game.popNextDynamicEvent() {
                let chosen = strategy.respondToDynamicEvent(event, game: game, rng: &strategyRNG)
                var response = chosen
                game.withCause(Cause(kind: .event, id: "event:\(event.eventType.rawValue):t\(game.turnNumber)",
                                     label: event.title, actorId: nil, turn: game.turnNumber)) {
                    if let chosen {
                        TurnCoordinator.shared.applyDynamicEventResponse(chosen, game: game)
                    } else {
                        response = DynamicEventResponseService.shared.applyDefaultResponse(for: event, game: game)
                    }
                }
                if let callbackFlag = event.callbackFlag, !game.flags.contains(callbackFlag) {
                    game.flags.append(callbackFlag)
                }
                game.lastDynamicEventTurn = game.turnNumber
                var cooldowns = game.dynamicEventCooldowns
                cooldowns[event.eventType.rawValue] = game.turnNumber
                game.dynamicEventCooldowns = cooldowns
                day.event = "\(event.title) -> \(response?.id ?? "dismissed")"
                say("event: \(day.event ?? "")")
            }
            note()

            // 3. Rival moves on the Desk: the same counter surface the card
            // gives a player, costs charged as the counter sheet charges them.
            for move in game.activeRivalMoves where !move.resolution.isResolved {
                let affordable = move.counterOptions.filter { option in
                    game.actionPoints >= option.cost.actionPoints
                        && game.network >= option.cost.network
                        && game.treasury >= option.cost.treasury
                }
                guard let option = strategy.counterRivalMove(move, affordable: affordable, game: game, rng: &strategyRNG) else {
                    continue
                }
                game.withCause(Cause(kind: .rivalMove, id: "counter:\(move.kind.rawValue):t\(game.turnNumber)",
                                     label: "Your answer to \(move.rivalName)", actorId: nil, turn: game.turnNumber)) {
                    if option.cost.actionPoints > 0 {
                        game.actionPoints = max(0, game.actionPoints - option.cost.actionPoints)
                    }
                    if option.cost.network > 0 { game.applyStat("network", change: -option.cost.network) }
                    if option.cost.treasury > 0 { game.applyStat("treasury", change: -option.cost.treasury) }
                    RivalMoveGenerator.shared.resolve(move: move, with: option, in: game)
                }
                day.counters.append("\(move.kind.rawValue):\(option.label)")
                say("counter: \(move.rivalName) with \(option.label)")
                note()
            }

            // 4. The Agenda, answered in its order.
            let agenda = TodayService.shared.agenda(game: game)
            day.agendaIssues = agenda.count
            var issues = agenda
            if issues.isEmpty {
                issues = StorylineService.shared.agendaIssues(game: game)
                day.usedStorylineFallback = !issues.isEmpty
            }
            for issue in issues {
                // A cost is what the game calls one (StakeholderTable.isCost):
                // a fall, or a rise in a stat where higher is worse (Rival
                // Threat, World Tension).
                if issue.options.contains(where: { option in
                    option.stakeholders.allSatisfy { $0.stanceDelta >= 0 }
                        && !option.statEffects.contains { StakeholderTable.isCost(stat: $0.key, delta: $0.value) }
                        && option.costLines.isEmpty && option.odds == nil
                }) {
                    day.everyOptionHasACost = false
                }
                guard let option = strategy.chooseAgendaOption(issue, game: game, rng: &strategyRNG) else { continue }
                if day.usedStorylineFallback {
                    _ = StorylineService.shared.answer(issue: issue, option: option, game: game)
                } else {
                    _ = TodayService.shared.answer(issueId: issue.id, optionId: option.id, game: game, context: context)
                }
                day.answered.append(option.id)
                say("agenda: \(issue.title) -> \(option.label)")
                note()
            }

            // 5. The Hours: an audit from the Country screen when the strategy
            // wants one, then moves over the principals.
            if game.actionPoints > 0, !TodayService.shared.isDayClosed(game: game),
               let region = strategy.auditTarget(game: game) {
                let result = EconomyService.shared.auditRegion(region, game: game)
                note()
                day.moves.append("audit:\(region.regionId)")
                say("audit: \(region.name) -> \(result)")
            }
            var attempted = Set<String>()
            while game.actionPoints > 0 {
                let available = game.todayPrincipals()
                    .flatMap { MoveService.shared.options(for: $0, game: game) }
                    .filter { !attempted.contains($0.id) }
                guard !available.isEmpty,
                      let move = strategy.nextMove(available: available, game: game, rng: &strategyRNG) else { break }
                attempted.insert(move.id)
                let before = game.actionPoints
                let outcome = MoveService.shared.perform(move, game: game, context: context)
                note()
                guard let outcome else { break }
                day.moves.append("\(move.kind.rawValue):\(move.targetId)\(outcome.succeeded ? "" : " (failed)")")
                say("move: \(move.title) -> \(outcome.headline)")
                if game.actionPoints >= before { break }   // nothing spent; avoid spinning
            }

            // 6. End the day: a loss, the Committee if due, else the night.
            let advance = TurnCoordinator.shared.endDay(game: game, ladder: ladder)
            note()
            switch advance {
            case .gameEnded(let check):
                closeDay()
                finishToday(&result, game: game, check: check)
                return result
            case .enteredStandingCommittee:
                day.heldCommittee = true
                game.withCause(Cause(kind: .decision, id: "committee:t\(game.turnNumber)",
                                     label: "The Standing Committee's session", actorId: nil, turn: game.turnNumber)) {
                    let results = holdTodayCommittee(strategy: strategy, game: game, rng: &strategyRNG, trace: trace)
                    StandingCommitteeMeetingService.shared.completeMeeting(results: results, game: game)
                }
                note()
                // As the meeting screen's close does: a staged removal ends
                // the day here, else the night.
                if game.hasStagedRemoval {
                    let check = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
                    if check.gameOver {
                        closeDay()
                        finishToday(&result, game: game, check: check)
                        return result
                    }
                }
                game.phase = GamePhase.briefing.rawValue
            case .readyForNight:
                break
            }

            // 7. The night, the loss check, the next turn.
            await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: ladder, context: context)
            note()
            if let plan = NomenklaturaService.shared.board(in: game)?.scheduledPlenum, plan.calledTurn == game.turnNumber {
                let lead = plan.organizerIds.first.flatMap { id in game.characters.first { $0.id.uuidString == id }?.name } ?? "?"
                result.boardLog.append("t\(game.turnNumber) called by \(lead) against=\(plan.projectedAgainst) \(plan.opening) leaked=\(plan.leaked)")
            }
            day.storylineAct = StorylineService.shared.state(in: game)?.act.rawValue
            recordTodayStats(game, into: &result)
            closeDay()
            observe?(game)
            result.turnsPlayed = game.turnNumber

            let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
            if endCheck.gameOver {
                finishToday(&result, game: game, check: endCheck)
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
                    return result
                case .handOver:
                    if case .rejected = SuccessionHandoverService.shared.performHandover(game: game) {
                        result.turnsPlayed = game.turnNumber
                        result.endReason = VictoryType.survival.epitaph
                        result.endStatus = "won"
                        return result
                    }
                }
            }
        }
        return result
    }

    // MARK: - Bookkeeping (the classic runner's, which are private there)

    private func recordTodayStats(_ game: Game, into result: inout SimulationResult) {
        for stat in Self.trackedStats {
            result.curves[stat, default: []].append(Self.statValue(stat, of: game))
        }
    }

    private func finishToday(_ result: inout SimulationResult, game: Game, check: GameEndCheck) {
        result.turnsPlayed = game.turnNumber
        result.endReason = check.reason ?? "unspecified"
        result.endStatus = check.result.map { String(describing: $0) }
        // The terminal turn is on the curve even when the game ends before
        // the pipeline ran this turn.
        let recorded = result.curves[Self.trackedStats[0]]?.count ?? 0
        if recorded < game.turnNumber {
            recordTodayStats(game, into: &result)
        }
    }

    /// The Standing Committee session as SCMeetingView runs it (the classic
    /// runner's holdStandingCommitteeMeeting, which is private there).
    private func holdTodayCommittee(strategy: PlayerStrategy, game: Game, rng: inout SeededRNG, trace: Bool) -> [SCMeetingVoteResult] {
        let service = StandingCommitteeMeetingService.shared
        guard let committee = game.standingCommittee else { return [] }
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
        func rank(_ priority: CommitteeAgendaItem.AgendaPriority) -> Int {
            switch priority {
            case .routine: return 1
            case .important: return 2
            case .urgent: return 3
            case .critical: return 4
            }
        }
        items.sort { rank($0.priority) > rank($1.priority) }
        var results: [SCMeetingVoteResult] = []
        for item in items {
            let vote = committee.playerIsOnCommittee ? strategy.voteOn(item: item, game: game, rng: &rng) : .abstain
            let result = service.resolveVote(item: item, playerVote: vote, game: game)
            if trace {
                print("TRACE t\(game.turnNumber) committee: \(item.title) you=\(vote.rawValue) -> \(result.passed ? "passed" : "defeated")")
            }
            results.append(result)
        }
        return results
    }
}

// MARK: - Strategies

/// Plays the slice the way a competent player reads it: answers each issue
/// with the option whose faces gain most after its costs (standing counts
/// double), spends the Hours on the rival (file, watch), then on the people
/// being courted or against you, then the exposure; answers each rival move
/// as the classic greedy does (expected value, network and treasury priced
/// at their current weight). Like the classic greedy it keeps the network
/// shield up: below the reserve it weighs network heavily, meets before it
/// rewards, and spends a spare Hour on a meeting.
@MainActor
struct TodayGreedyStrategy: TodayStrategy {
    private typealias Tuning = MoveService.Tuning
    let name = "today-greedy"
    private let classic = GreedyStrategy()
    /// The classic greedy's network reserve; below it the shield comes first.
    static let networkReserve = 30
    /// Below this the office fund is kept for emergencies: no rewards.
    static let treasuryReserve = 20
    /// How often a careful player has an unreliable governor's books audited.
    static let auditEvery = 12

    /// The Country screen's audit, used as a careful player would: from turn 8,
    /// at most one a day, with the fee to spare, the least reliable governor
    /// (LOW or MODERATE on the screen) whose books have not been audited in
    /// the last `auditEvery` turns. It reads only what the screen shows (the
    /// governor's reliability, from competence and corruption), never the
    /// padding itself. Without it, padding grows unseen until the warehouses
    /// turn up empty: on seed 10 four statistics scandals took 62 treasury
    /// between turns 22 and 27, and the treasury reached 0 by turn 29.
    func auditTarget(game: Game) -> Region? {
        guard game.turnNumber >= 8, game.actionPoints >= GrowthTournament.auditAPCost,
              game.treasury >= GrowthTournament.auditTreasuryCost + Self.treasuryReserve / 2 else { return nil }
        return game.regions
            .filter { region in
                guard region.status != .seceded, game.auditCooldownRemaining(for: region.regionId) == 0 else { return false }
                let last = game.intVariable("audit_turn_\(region.regionId)")
                return last == 0 || game.turnNumber - last >= Self.auditEvery
            }
            .compactMap { region -> (region: Region, score: Int)? in
                guard let governor = region.governor else { return nil }
                let score = governor.competence - governor.corruption
                return score < 25 ? (region, score) : nil
            }
            .min { $0.score != $1.score ? $0.score < $1.score : $0.region.regionId < $1.region.regionId }?
            .region
    }

    /// What an option is worth: the faces' opinion changes plus its stat
    /// effects (standing ×2, a rising rival threat is a loss, network and
    /// treasury weighted up when low), scaled by its odds, less a point per
    /// cost line.
    func score(_ option: AgendaOption, game: Game) -> Double {
        let faces = Double(option.stakeholders.reduce(0) { $0 + $1.stanceDelta })
        let stats = option.statEffects.keys.sorted().reduce(0.0) { total, key in
            let value = Double(option.statEffects[key] ?? 0)
            switch Game.statKeyAliases[key] ?? key {
            case "standing": return total + value * 2
            case "network": return total + value * (game.network < 20 ? 4 : (game.network < 35 ? 2.5 : 1))
            case "treasury": return total + value * (game.treasury < Self.treasuryReserve ? 2 : 1)
            case "rivalThreat", "worldTension", "corruptionEvidence": return total - value
            default: return total + value
            }
        }
        var score = faces + stats - Double(option.costLines.count)
        if let odds = option.odds { score *= Double(odds) / 100 }
        return score
    }

    func chooseAgendaOption(_ issue: AgendaIssue, game: Game, rng: inout SeededRNG) -> AgendaOption? {
        // The second Congress: stand for a third term, as every strategy
        // rules on at the retirement offer, so the windows keep measuring
        // the late game (TermLimitService).
        if issue.source == .congress {
            return issue.options.first { $0.id == TermLimitService.thirdTermOptionId }
        }
        var best: (option: AgendaOption, score: Double, standing: Int)?
        for option in issue.options {
            let value = score(option, game: game)
            let standing = option.statEffects["standing"] ?? 0
            if let current = best, (current.score, current.standing) >= (value, standing) { continue }
            best = (option, value, standing)
        }
        return best?.option
    }

    func nextMove(available: [MoveOption], game: Game, rng: inout SeededRNG) -> MoveOption? {
        let open = available.filter { $0.isAvailable && $0.hours <= game.actionPoints }
        func pick(_ kind: MoveKind, _ target: String) -> MoveOption? {
            open.first { $0.kind == kind && $0.targetId == target }
        }
        let storyline = StorylineService.shared
        let rivalId = storyline.state(in: game)?.rivalId ?? game.primaryRival?.templateId
        if let rivalId {
            if game.filePulledTurn(rivalId) == nil, let move = pick(.pullFile, rivalId) { return move }
            if !game.isWatched(rivalId), let move = pick(.watch, rivalId) { return move }
        }
        // The people being courted (the bloc first, then the next target),
        // then the principals against you, lowest opinion first.
        var targets = storyline.blocMembers(game: game).map(\.templateId)
        if let next = storyline.nextCourtingTarget(game: game) { targets.append(next.templateId) }
        let order = NomenklaturaService.shared.castOrder(game)
        let against = game.todayPrincipals()
            .filter { $0.templateId != rivalId }
            .map { ($0, storyline.stance(of: $0, game: game)) }
            .filter { $0.1 <= 45 }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : (order[$0.0.id] ?? .max) < (order[$1.0.id] ?? .max) }
            .map(\.0.templateId)
        // A meeting builds network and costs nothing; a reward costs the
        // office fund. Below the fund's reserve, no rewards at all; low on
        // network, the meeting comes first.
        let canReward = game.treasury - Tuning.rewardTreasury >= Self.treasuryReserve
        let meetFirst = game.network < Self.networkReserve || !canReward
        for target in targets + against {
            let reward = canReward ? pick(.reward, target) : nil
            let move = meetFirst ? (pick(.meet, target) ?? reward) : (reward ?? pick(.meet, target))
            if let move { return move }
        }
        if let rivalId, let move = pick(.expose, rivalId) { return move }
        // A spare Hour below the reserve: meet someone, in the cast's order.
        if game.network < Self.networkReserve {
            let order = NomenklaturaService.shared.castOrder(game)
            let principals = game.todayPrincipals()
                .filter { $0.templateId != rivalId }
                .sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }
            for principal in principals {
                if let move = pick(.meet, principal.templateId) { return move }
            }
        }
        return nil
    }

    func counterRivalMove(_ move: RivalMove, affordable: [RivalCounterOption], game: Game, rng: inout SeededRNG) -> RivalCounterOption? {
        classic.counterRivalMove(move, affordable: affordable, game: game, rng: &rng)
    }

    func respondToDynamicEvent(_ event: DynamicEvent, game: Game, rng: inout SeededRNG) -> EventResponse? {
        classic.respondToDynamicEvent(event, game: game, rng: &rng)
    }

    // The classic phases never run in the new loop.
    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption? { nil }
    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote {
        classic.voteOn(item: item, game: game, rng: &rng)
    }
    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption? { nil }
    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask? { nil }
    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction? { nil }
}

/// Answers nothing and moves no one: the new loop's neglect baseline.
@MainActor
struct TodayPassiveStrategy: TodayStrategy {
    let name = "today-passive"

    func chooseAgendaOption(_ issue: AgendaIssue, game: Game, rng: inout SeededRNG) -> AgendaOption? { nil }
    func nextMove(available: [MoveOption], game: Game, rng: inout SeededRNG) -> MoveOption? { nil }
    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption? { nil }
    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote { .abstain }
    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption? { nil }
    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask? { nil }
    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction? { nil }
}

/// Engaged but aimless: answers every issue and spends every Hour, uniformly
/// at random. Like the classic random strategy it never counters a rival
/// move and dismisses events (the protocol defaults): the new loop's floor
/// for "actively playing, however badly".
@MainActor
struct TodayRandomStrategy: TodayStrategy {
    let name = "today-random"
    private let classic = RandomStrategy()

    func chooseAgendaOption(_ issue: AgendaIssue, game: Game, rng: inout SeededRNG) -> AgendaOption? {
        issue.options.randomElement(using: &rng)
    }
    func nextMove(available: [MoveOption], game: Game, rng: inout SeededRNG) -> MoveOption? {
        available.filter { $0.isAvailable && $0.hours <= game.actionPoints }.randomElement(using: &rng)
    }
    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption? { nil }
    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote {
        classic.voteOn(item: item, game: game, rng: &rng)
    }
    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption? { nil }
    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask? { nil }
    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction? { nil }
}
