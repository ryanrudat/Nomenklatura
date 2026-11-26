//
//  TodayService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the one entry point for each day action in the
//  new loop, shared by the Today screen and the simulation harness, so the two
//  can never play the day in different orders (plan "the playable slice" §5).
//  Owned by lane D.
//
//  The day, in order:
//  1. `startDay` once a turn: the phase back to the day, the turn's upkeep
//     (from turn 2), the Hours, the day's one dynamic event, the scenario
//     when no AI will write it, and the day's documents.
//  2. The screen reads `fronts`, `morning` and `agenda`; none of them draws
//     RNG or writes.
//  3. `answer` an issue, `resolveEvent`, moves (MoveService), rival counters.
//  4. `closeDay` (from `TurnCoordinator.endDay`): the unshown documents are
//     filed; what was shown and left unanswered takes the Desk's neglect
//     penalties, each under its cause.
//
//  The day's state lives in `game.variables` (JSON), so the Agenda is the
//  same after a view reload or an app restart. Nothing here runs in the
//  classic loop.
//

import Foundation
import SwiftData

// MARK: - The day's stored state

/// The turn's scenario, kept so the Agenda is stable across reloads.
struct TodayScenarioRecord: Codable {
    var turn: Int
    var scenario: Scenario
    var wasAIGenerated: Bool
}

/// The day's documents (DeskDocument ids, best first): the one the Agenda
/// shows, and the filler it shows when the day is short.
struct TodayDocumentPlan: Codable, Equatable {
    var turn: Int
    var documentIds: [String]
}

/// An issue answered today, for the answered card that replaces the
/// outcome screen.
struct TodayAnsweredIssue: Codable, Equatable, Identifiable {
    var issueId: String
    var optionId: String
    var source: AgendaSource
    var title: String
    var presenterId: String?
    var presenterName: String
    var optionLabel: String
    var outcomeText: String
    var statChanges: [String: Int]
    var stanceChanges: [String: Int]

    var id: String { issueId }

    var answer: AgendaAnswer {
        AgendaAnswer(issueId: issueId, optionId: optionId, outcomeText: outcomeText,
                     statChanges: statChanges, stanceChanges: stanceChanges)
    }
}

/// The day's answers.
struct TodayAnswerLog: Codable {
    var turn: Int
    var answers: [TodayAnsweredIssue]
}

/// The day's one dynamic event (the Desk's rule: at most one a turn).
struct TodayEventRecord: Codable {
    var turn: Int
    var event: DynamicEvent?
    var resolved: Bool
}

@MainActor
final class TodayService {
    static let shared = TodayService()
    private init() {}

    // MARK: Keys

    static let scenarioKey = "today_scenario"
    static let documentsKey = "today_documents"
    static let answersKey = "today_answers"
    static let eventKey = "today_event"
    static let closedTurnKey = "today_closed_turn"
    /// The Desk's onboarding window: no dynamic events before this turn.
    static let eventOnboardingStartTurn = 4
    /// The turns ScenarioManager keeps to its curated fallback content.
    static let scenarioOnboardingTurns = 4

    // MARK: - Start the day

    /// Start the day once a turn: the turn's upkeep (`TurnCoordinator.startTurn`),
    /// the documents, the Hours, the phase back to the day.
    func startDay(game: Game) {
        guard game.isTodayLoop, game.currentStatus == .active else { return }
        let turn = game.turnNumber
        let previous = game.variables[TodayLoop.startedTurnKey]
        guard Int(previous ?? "") != turn else { return }
        game.setIntVariable(TodayLoop.startedTurnKey, turn)
        // Arrivals since last turn join the cast's saved order (a save from
        // before the order was kept gets its list here).
        NomenklaturaService.shared.recordCastOrder(game)

        // Old saves: the classic phases are never entered in the new loop.
        switch game.currentPhase {
        case .outcome, .directive, .personalAction, .decision:
            game.phase = GamePhase.briefing.rawValue
        case .briefing, .standingCommittee:
            break
        }

        // A save from the classic loop already ran this turn's upkeep on the
        // Desk; running it again would age projects and documents twice.
        let migratedMidTurn = previous == nil && turn > 1
        if turn > 1 && !migratedMidTurn {
            // The morning's upkeep (projects, documents) under its own cause.
            game.withCause(StepCauseLabels.cause(forStep: "startDay", game: game)) {
                TurnCoordinator.shared.startTurn(game: game)
            }
        }

        // The storyline's day: it opens before the Agenda is read.
        StorylineService.shared.beginDay(game: game)

        game.actionPoints = max(0, min(game.actionPoints, TodayLoop.hoursPerTurn))

        selectEvent(game: game)
        if !aiWillWriteScenario(game: game) {
            _ = loadScenarioSync(game: game)
        }
        planDocuments(game: game)
    }

    /// Whether the turn's scenario comes from the AI (the UI then loads it
    /// asynchronously); the harness runs with AI off.
    func aiWillWriteScenario(game: Game) -> Bool {
        game.turnNumber > Self.scenarioOnboardingTurns && Secrets.isAIEnabled && Secrets.userAIEnabled
    }

    // MARK: - The scenario

    /// The turn's scenario as stored, or nil before it loads.
    func scenarioRecord(game: Game) -> TodayScenarioRecord? {
        guard let record: TodayScenarioRecord = TodayStore.load(Self.scenarioKey, game: game),
              record.turn == game.turnNumber else { return nil }
        return record
    }

    /// Whether the Agenda is still waiting for the turn's scenario.
    func isScenarioPending(game: Game) -> Bool {
        game.isTodayLoop && scenarioRecord(game: game) == nil
            && game.intVariable(TodayLoop.startedTurnKey) == game.turnNumber
    }

    /// The harness's path: the fallback scenario, synchronously, stored for
    /// the turn (a stored one is returned as it is).
    @discardableResult
    func loadScenarioSync(game: Game) -> Scenario {
        if let record = scenarioRecord(game: game) { return record.scenario }
        let scenario = ScenarioManager.shared.getScenario(for: game)
        setScenario(scenario, game: game, wasAIGenerated: false)
        return scenario
    }

    /// The Today screen's path: the AI from turn 5 when enabled, else the
    /// fallback, stored for the turn.
    func loadScenario(game: Game) async {
        guard game.isTodayLoop, scenarioRecord(game: game) == nil else { return }
        let turn = game.turnNumber
        let config = CampaignLoader.shared.currentCampaign()
        let scenario = await ScenarioManager.shared.getScenarioAsync(for: game, config: config)
        // The day may have ended while the AI wrote.
        guard game.turnNumber == turn, scenarioRecord(game: game) == nil else { return }
        setScenario(scenario, game: game, wasAIGenerated: ScenarioManager.shared.lastWasAIGenerated)
    }

    /// Store the turn's scenario (the UI loader's result).
    func setScenario(_ scenario: Scenario, game: Game, wasAIGenerated: Bool = false) {
        TodayStore.save(TodayScenarioRecord(turn: game.turnNumber, scenario: scenario, wasAIGenerated: wasAIGenerated),
                        Self.scenarioKey, game: game)
    }

    // MARK: - The documents

    /// Choose the day's documents once a turn (no RNG: the desk's order).
    private func planDocuments(game: Game) {
        if let plan = documentPlan(game: game), plan.turn == game.turnNumber { return }
        // The day holds at least two decisions (CORE_LOOP_REDESIGN §2): the
        // storyline's and the scenario's count, documents make up the rest
        // (at least one a day), and a dry desk is topped up.
        var others = StorylineService.shared.agendaIssues(game: game).count
        if isScenarioPending(game: game) {
            others += 1
        } else if let record = scenarioRecord(game: game), AgendaBuilder.scenarioIssue(record, game: game) != nil {
            others += 1
        }
        // One document a day from turn 2 (turn 1 is the introduction and the
        // rival's first move), never past the Agenda's four.
        let floor = game.turnNumber == 1 ? 0 : 1
        let wanted = max(0, min(AgendaBuilder.maxIssues - others, max(floor, AgendaBuilder.minIssues - others)))
        var candidates = AgendaBuilder.documentCandidates(game: game)
        if candidates.count < wanted {
            DocumentQueueService.shared.topUpDecisionDocuments(game: game, count: wanted - candidates.count)
            candidates = AgendaBuilder.documentCandidates(game: game)
        }
        let ids = candidates.prefix(wanted).map { $0.id.uuidString }
        TodayStore.save(TodayDocumentPlan(turn: game.turnNumber, documentIds: Array(ids)), Self.documentsKey, game: game)
    }

    private func documentPlan(game: Game) -> TodayDocumentPlan? {
        TodayStore.load(Self.documentsKey, game: game)
    }

    /// The day's documents, in plan order.
    func plannedDocuments(game: Game) -> [DeskDocument] {
        guard let plan = documentPlan(game: game), plan.turn == game.turnNumber else { return [] }
        return plan.documentIds.compactMap { id in game.deskDocuments.first { $0.id.uuidString == id } }
    }

    // MARK: - The day's readings

    /// The five pressures.
    func fronts(game: Game) -> [FrontReading] {
        FrontsService.fronts(game: game)
    }

    /// "Since last quarter".
    func morning(game: Game) -> [MorningCard] {
        MorningService.cards(game: game)
    }

    /// Today's 2–4 decisions, still open.
    func agenda(game: Game) -> [AgendaIssue] {
        guard game.isTodayLoop else { return [] }
        return AgendaBuilder.build(
            game: game,
            // A Congress's question leads, so the day's cap never drops it.
            storyline: TermLimitService.agendaIssues(game: game) + StorylineService.shared.agendaIssues(game: game),
            scenario: scenarioRecord(game: game),
            scenarioPending: isScenarioPending(game: game),
            documents: plannedDocuments(game: game),
            answered: answered(game: game)
        )
    }

    /// The issues answered today, in the order they were answered.
    func answered(game: Game) -> [TodayAnsweredIssue] {
        guard let log: TodayAnswerLog = TodayStore.load(Self.answersKey, game: game),
              log.turn == game.turnNumber else { return [] }
        return log.answers
    }

    // MARK: - Answering

    /// Answer an Agenda issue.
    func answer(issueId: String, optionId: String, game: Game, context: ModelContext?) -> AgendaAnswer? {
        guard game.isTodayLoop, !isDayClosed(game: game),
              let issue = agenda(game: game).first(where: { $0.id == issueId }),
              let option = issue.options.first(where: { $0.id == optionId }) else { return nil }

        // A storyline issue carries its own label ("You defended Stennar").
        let storylineCause = issue.source == .storyline
            ? StorylineService.shared.answerCause(issue: issue, option: option, game: game) : nil
        let cause = storylineCause ?? Cause(kind: .decision,
                                            id: "decision:\(issueId):\(optionId)",
                                            label: "You chose: \(Self.shortLabel(option.label))",
                                            actorId: issue.presenterId,
                                            turn: game.turnNumber)
        let before = Self.ledgerTotals(game: game)
        var outcome = ""

        game.withCause(cause) {
            switch issue.source {
            case .scenario:
                outcome = answerScenario(issue: issue, optionId: optionId, game: game)
            case .document:
                outcome = answerDocument(issue: issue, optionId: optionId, game: game, context: context)
            case .storyline:
                outcome = StorylineService.shared.answer(issue: issue, option: option, game: game)
            case .congress:
                outcome = TermLimitService.answer(issue: issue, option: option, game: game)
            }
        }

        // What the answer changed, as the ledger recorded it (a diff, so a
        // cause the storyline nests inside this one still shows).
        let after = Self.ledgerTotals(game: game)
        var statChanges: [String: Int] = [:]
        for key in Set(before.keys).union(after.keys).sorted() {
            let delta = (after[key] ?? 0) - (before[key] ?? 0)
            if delta != 0 { statChanges[key] = delta }
        }
        let stanceChanges = OpinionService.shared.stanceChanges(cause: cause, game: game)

        let record = TodayAnsweredIssue(
            issueId: issueId, optionId: optionId, source: issue.source, title: issue.title,
            presenterId: issue.presenterId, presenterName: issue.presenterName, optionLabel: option.label,
            outcomeText: outcome, statChanges: statChanges, stanceChanges: stanceChanges)
        var log: TodayAnswerLog = TodayStore.load(Self.answersKey, game: game) ?? TodayAnswerLog(turn: game.turnNumber, answers: [])
        if log.turn != game.turnNumber { log = TodayAnswerLog(turn: game.turnNumber, answers: []) }
        log.answers.append(record)
        TodayStore.save(log, Self.answersKey, game: game)

        return record.answer
    }

    /// The scenario's answer: the engine's decision path, then the table's
    /// stakeholders. The outcome screen is skipped (the answered card shows it).
    private func answerScenario(issue: AgendaIssue, optionId: String, game: Game) -> String {
        guard let record = scenarioRecord(game: game),
              let option = record.scenario.options.first(where: { $0.id == optionId }) else { return "" }
        let presenter = AgendaBuilder.scenarioPresenter(record.scenario, game: game)
        // Priced before the engine moves anyone, exactly as the Agenda showed it.
        let shares = AgendaBuilder.scenarioShares(option, presenter: presenter, game: game)
        let outcome = TurnCoordinator.shared.applyScenarioDecision(
            scenario: record.scenario, option: option, game: game, wasAIGenerated: record.wasAIGenerated)
        game.phase = GamePhase.briefing.rawValue
        StakeholderTable.apply(shares)
        return outcome.outcomeText
    }

    /// The document's answer: the Desk's decision path, then the table's
    /// stakeholders. (The Desk also applied the character reaction a second
    /// time in its view; the new loop applies it once.)
    private func answerDocument(issue: AgendaIssue, optionId: String, game: Game, context: ModelContext?) -> String {
        guard let document = game.deskDocuments.first(where: { $0.id.uuidString == issue.sourceId }),
              let option = document.options.first(where: { $0.id == optionId }) else { return "" }
        let presenter = AgendaBuilder.documentPresenter(document, game: game)
        let shares = AgendaBuilder.documentShares(option, document: document, presenter: presenter, game: game)
        document.markAsRead()
        if let context {
            _ = DocumentQueueService.shared.selectOptionWithCodexReaction(
                document: document, optionId: optionId, game: game, context: context)
        } else {
            _ = DocumentQueueService.shared.selectOption(document: document, optionId: optionId, game: game)
        }
        StakeholderTable.apply(shares)
        var text = option.shortDescription.hasSuffix(".") ? option.shortDescription : option.shortDescription + "."
        if let reaction = option.characterReaction, !reaction.delayed, let line = reaction.reactionText, !line.isEmpty {
            text += "\n\n\(reaction.characterName): “\(line)”"
        }
        return text
    }

    /// Today's ledger, summed by stat.
    private static func ledgerTotals(game: Game) -> [String: Int] {
        var totals: [String: Int] = [:]
        for entry in game.causalLedger.entries(turn: game.turnNumber) {
            totals[entry.stat, default: 0] += entry.delta
        }
        return totals
    }

    /// An answer's label, short enough for a cause ("You chose: …").
    static func shortLabel(_ label: String) -> String {
        AgendaBuilder.firstSentence(label, limit: 56)
    }

    // MARK: - The day's event

    /// The day's dynamic event, while it waits for an answer.
    func pendingEvent(game: Game) -> DynamicEvent? {
        guard let record: TodayEventRecord = TodayStore.load(Self.eventKey, game: game),
              record.turn == game.turnNumber, !record.resolved else { return nil }
        return record.event
    }

    /// Pick the day's one event, the Desk's way (DeskView+ContentLoading's
    /// `checkForDynamicEventsSync`): none on turn 1 or in the onboarding
    /// window, a plenum's warning first, at most one a turn, a quiet turn
    /// after two eventful ones, then the queue and the evaluators.
    private func selectEvent(game: Game) {
        let event = chooseEvent(game: game)
        TodayStore.save(TodayEventRecord(turn: game.turnNumber, event: event, resolved: event == nil),
                        Self.eventKey, game: game)
    }

    /// The critical card to show first: an urgent one ahead of the rest,
    /// then the oldest, then the queue's order (never the event's UUID).
    static func nextCritical(in queue: [DynamicEvent]) -> DynamicEvent? {
        queue.enumerated()
            .filter { $0.element.priority == .critical }
            .min { lhs, rhs in
                if lhs.element.isUrgent != rhs.element.isUrgent { return lhs.element.isUrgent }
                if lhs.element.turnGenerated != rhs.element.turnGenerated {
                    return lhs.element.turnGenerated < rhs.element.turnGenerated
                }
                return lhs.offset < rhs.offset
            }?
            .element
    }

    private func chooseEvent(game: Game) -> DynamicEvent? {
        guard game.turnNumber > 1 else { return nil }
        if game.turnNumber < Self.eventOnboardingStartTurn {
            game.pendingDynamicEvents = []
            game.resetEventPacing()
            return nil
        }
        if let warning = game.pendingDynamicEvents.first(where: NomenklaturaService.isTimeCritical) {
            game.pendingDynamicEvents.removeAll { $0.id == warning.id }
            game.lastDynamicEventTurn = game.turnNumber
            return warning
        }
        if game.lastDynamicEventTurn == game.turnNumber { return nil }
        // A card whose own date has passed is stale: it would arrive after
        // the thing it reports.
        game.pendingDynamicEvents.removeAll { event in
            event.expiresOnTurn.map { $0 < game.turnNumber } ?? false
        }
        // A critical card "interrupts immediately" (`EventPriority`): the
        // garrison's orders at Founders' Square, a plot's exposure, a health
        // scare. The quiet-turn rule below held it back while its clock ran
        // (the Square falls on the third uprising turn, and its card had no
        // other way to the screen), so a critical card is never held.
        if let critical = Self.nextCritical(in: game.pendingDynamicEvents) {
            game.pendingDynamicEvents.removeAll { $0.id == critical.id }
            game.lastDynamicEventTurn = game.turnNumber
            return critical
        }
        if game.shouldForceQuietTurn {
            game.resetEventPacing()
            return nil
        }
        if let queued = game.popNextDynamicEvent() { return queued }
        if let event = DynamicEventTriggerService.shared.evaluateTriggers(game: game, phase: .briefing) {
            game.queueDynamicEvent(event)
            return game.popNextDynamicEvent()
        }
        if let event = CharacterAgencyService.shared.evaluateCharacterActions(game: game) {
            game.queueDynamicEvent(event)
            return game.popNextDynamicEvent()
        }
        if let event = GoalDrivenAgencyService.shared.evaluateGoalDrivenActions(game: game).first {
            game.queueDynamicEvent(event)
            return game.popNextDynamicEvent()
        }
        if let event = MemoryIntegrationService.shared.evaluateMemoryDrivenActions(game: game).first {
            game.queueDynamicEvent(event)
            return game.popNextDynamicEvent()
        }
        game.resetEventPacing()
        return nil
    }

    /// Answer the day's event (nil = dismissed: the event's default, if it
    /// has one), inside its cause, with the Desk's bookkeeping.
    func resolveEvent(_ response: EventResponse?, game: Game) {
        guard !isDayClosed(game: game), let event = pendingEvent(game: game) else { return }
        let response = response ?? DynamicEventResponseService.shared.defaultResponse(for: event)
        let cause = Cause(kind: .event,
                          id: "event:\(game.turnNumber):\(event.title)",
                          label: response == nil ? event.title : "You answered: \(event.title)",
                          actorId: event.initiatingCharacterId.flatMap { id in
                              game.characters.first { $0.id == id }?.templateId
                          },
                          turn: game.turnNumber)
        game.withCause(cause) {
            if let response {
                if event.eventType == .patronDirective {
                    answerPositionOffer(response, game: game)
                }
                TurnCoordinator.shared.applyDynamicEventResponse(response, game: game)
            }
        }
        if let callbackFlag = event.callbackFlag, !game.flags.contains(callbackFlag) {
            game.flags.append(callbackFlag)
        }
        let logged = GameEvent(turnNumber: game.turnNumber, eventType: .narrative, summary: "Event: \(event.title)")
        logged.game = game
        game.events.append(logged)
        game.lastDynamicEventTurn = game.turnNumber
        var cooldowns = game.dynamicEventCooldowns
        cooldowns[event.eventType.rawValue] = game.turnNumber
        game.dynamicEventCooldowns = cooldowns
        TodayStore.save(TodayEventRecord(turn: game.turnNumber, event: event, resolved: true), Self.eventKey, game: game)
    }

    /// A position offer's answer (the Desk's handlePositionOfferResponse).
    private func answerPositionOffer(_ response: EventResponse, game: Game) {
        guard let offer = game.positionOffers.first(where: { offer in
            response.id == "accept_\(offer.offerId)" || response.id == "decline_\(offer.offerId)"
                || response.id == "consider_\(offer.offerId)"
        }) else { return }
        if response.id.hasPrefix("accept_") {
            PositionOfferService.shared.acceptOffer(offer, game: game, config: CampaignLoader.shared.currentCampaign())
        } else if response.id.hasPrefix("decline_") {
            PositionOfferService.shared.declineOffer(offer, game: game)
        } else {
            PositionOfferService.shared.requestTimeForOffer(offer, game: game)
        }
    }

    // MARK: - Rival moves

    /// "Take no action" on a rival move: its base damage now, inside its
    /// cause (the Desk's handleRivalMoveIgnored).
    func ignoreRivalMove(_ move: RivalMove, game: Game) {
        guard !isDayClosed(game: game) else { return }
        let actor = game.characters.first { $0.id == move.rivalCharacterId }?.templateId
        let cause = Cause(kind: .rivalMove, id: "rivalmove:\(actor ?? "~"):\(move.createdTurn):ignored",
                          label: "You let \(move.rivalName)'s move stand", actorId: actor, turn: game.turnNumber)
        game.withCause(cause) {
            RivalMoveGenerator.shared.applyExpiredMove(move, to: game, multiplier: 1.0)
        }
        var moves = game.activeRivalMoves
        guard let index = moves.firstIndex(where: { $0.id == move.id }) else { return }
        moves[index].resolution = .ignored
        game.activeRivalMoves = moves
    }

    // MARK: - End of the day

    /// How many Agenda issues are still open (the End Turn confirmation).
    func openIssueCount(game: Game) -> Int {
        agenda(game: game).count
    }

    /// What ending the day now charges for the issues still open: their
    /// "if unanswered" costs, summed by stat (the End Turn confirmation).
    func unansweredCost(game: Game) -> [String: Int] {
        agenda(game: game).compactMap(\.ifUnanswered).reduce(into: [String: Int]()) { total, costs in
            for (stat, change) in costs { total[stat, default: 0] += change }
        }
    }

    /// Whether the day has closed (`closeDay` ran this turn): the night is
    /// next, and no day action is taken.
    func isDayClosed(game: Game) -> Bool {
        game.intVariable(Self.closedTurnKey) == game.turnNumber
    }

    /// Before the night: file the documents the day did not show, so no
    /// hidden expiry or neglect penalty lands. What the day showed and left
    /// unanswered takes the Desk's penalties, each under its cause.
    func closeDay(game: Game) {
        guard game.isTodayLoop, !isDayClosed(game: game) else { return }
        let shownIssues = agenda(game: game)
        // Closed once everything below has landed (it runs in one go).
        defer { game.setIntVariable(Self.closedTurnKey, game.turnNumber) }

        // The day's event, left open: dismissed, as the Desk dismisses it.
        if pendingEvent(game: game) != nil {
            resolveEvent(nil, game: game)
        }

        // The documents. Shown = on the Agenda at day's end, still open.
        let shownIds = Set(shownIssues.filter { $0.source == .document }.map(\.sourceId))
        let active = DocumentQueueService.shared.getActiveDocuments(for: game)
        for document in active where !shownIds.contains(document.id.uuidString) {
            document.file()
        }

        // A shown document left unanswered: the Desk's neglect penalty, one
        // document at a time so each lands under its own cause (the penalty
        // reads every open document, so the others wait filed).
        let shown = active.filter { shownIds.contains($0.id.uuidString) }
        let held = shown.map { ($0, $0.status) }
        for document in shown { document.file() }
        for (document, status) in held {
            document.status = status
            let cause = Cause(kind: .consequence, id: "neglect:document:\(AgendaBuilder.stableDocumentKey(document))",
                              label: "You let “\(document.title)” lapse",
                              actorId: AgendaBuilder.documentPresenter(document, game: game)?.templateId,
                              turn: game.turnNumber)
            game.withCause(cause) {
                TurnCoordinator.shared.applyEndOfTurnNeglectPenalties(game: game, unresolvedScenario: nil)
            }
            if document.statusEnum != .expired { document.file() }
        }

        // The scenario left unsigned.
        if let record = scenarioRecord(game: game), record.scenario.requiresDecision,
           shownIssues.contains(where: { $0.id == AgendaBuilder.scenarioIssueId(record) }) {
            let cause = Cause(kind: .consequence, id: "neglect:scenario:\(record.turn)",
                              label: "You left \(record.scenario.presenterName)'s matter unsigned",
                              actorId: AgendaBuilder.scenarioPresenter(record.scenario, game: game)?.templateId,
                              turn: game.turnNumber)
            game.withCause(cause) {
                TurnCoordinator.shared.applyEndOfTurnNeglectPenalties(game: game, unresolvedScenario: record.scenario)
            }
        }
    }
}

// MARK: - Storage

/// JSON in `game.variables`.
private enum TodayStore {
    static func load<T: Decodable>(_ key: String, game: Game) -> T? {
        guard let json = game.variables[key], let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, _ key: String, game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(value), let json = String(data: data, encoding: .utf8) else { return }
        game.variables[key] = json
    }
}
