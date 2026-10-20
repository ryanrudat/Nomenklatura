//
//  TodayLoopTests.swift
//  NomenklaturaTests
//
//  Core-loop redesign, step 1 (plan "the playable slice"), lane D: the day
//  on one screen through TodayService, the entry point the Today screen and
//  the harness share. New-loop games with AI off and local content only.
//
//  Assertions that need another lane are guarded with XCTSkip and say which
//  lane; the integrator removes the skips.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class TodayLoopTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private let aiKey = "settings.ai.enabled"
    private var previousAISetting: Any?

    override func setUp() async throws {
        try await super.setUp()
        // The harness's rule: no network, no AI, no async loading.
        previousAISetting = UserDefaults.standard.object(forKey: aiKey)
        UserDefaults.standard.set(false, forKey: aiKey)
        container = try SimulationFixtures.makeContainer()
        context = ModelContext(container)
    }

    override func tearDown() async throws {
        if let previousAISetting {
            UserDefaults.standard.set(previousAISetting, forKey: aiKey)
        } else {
            UserDefaults.standard.removeObject(forKey: aiKey)
        }
        context = nil
        container = nil
        try await super.tearDown()
    }

    // MARK: - Fixtures

    private var ladder: [LadderPosition] { CampaignLoader.shared.currentCampaign().ladder }

    private func makeGame(seed: UInt64 = 11) -> Game {
        BureauActionRegistry.ensureRegistered()
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "today_\(seed)",
            factionId: "old_guard",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed,
            turnLoop: .today
        )
        defer { GameEngine.shared.completeTurnPipeline(game: game) }
        return game
    }

    /// End the day, skip the Committee if it sits, run the night, start the
    /// next turn: the screen's own order.
    private func playNight(_ game: Game, file: StaticString = #filePath, line: UInt = #line) async {
        let advance = TurnCoordinator.shared.endDay(game: game, ladder: ladder)
        if case .gameEnded(let end) = advance {
            XCTFail("The game ended on turn \(game.turnNumber): \(end.reason ?? "?")", file: file, line: line)
            return
        }
        if case .enteredStandingCommittee = advance {
            game.phase = GamePhase.briefing.rawValue
        }
        await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: ladder, context: context)
        _ = TurnCoordinator.shared.advanceToNextTurn(game: game, ladder: ladder)
    }

    /// Every option has someone who loses or a stat that falls.
    private func assertNoPureUpside(_ issues: [AgendaIssue], file: StaticString = #filePath, line: UInt = #line) {
        for issue in issues {
            for option in issue.options {
                let loser = option.stakeholders.contains { $0.stanceDelta < 0 }
                let cost = option.statEffects.contains { StakeholderTable.isCost(stat: $0.key, delta: $0.value) }
                XCTAssertTrue(loser || cost,
                              "Turn \(issue.id): option \(option.id) (\(option.label)) is pure upside",
                              file: file, line: line)
            }
        }
    }

    // MARK: - Start of the day

    func testStartDayIsIdempotent() async {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let first = game.variables
        let documents = game.deskDocuments.count
        TodayService.shared.startDay(game: game)
        XCTAssertEqual(game.variables, first, "A second startDay on turn 1 changed the day")

        await playNight(game)
        XCTAssertEqual(game.turnNumber, 2)
        TodayService.shared.startDay(game: game)
        let second = game.variables
        let documentsTurn2 = game.deskDocuments.count
        XCTAssertGreaterThanOrEqual(documentsTurn2, documents)
        TodayService.shared.startDay(game: game)
        XCTAssertEqual(game.variables, second, "A second startDay on turn 2 changed the day (RNG, documents or plan)")
        XCTAssertEqual(game.deskDocuments.count, documentsTurn2, "A second startDay generated documents again")
        XCTAssertEqual(game.intVariable(TodayLoop.startedTurnKey), 2)
        XCTAssertLessThanOrEqual(game.actionPoints, TodayLoop.hoursPerTurn)
        XCTAssertEqual(game.currentPhase, .briefing)
    }

    func testStartDayDoesNothingInTheClassicLoop() {
        let game = makeGame()
        game.setTurnLoop(.classic)
        let before = game.variables
        TodayService.shared.startDay(game: game)
        TodayService.shared.closeDay(game: game)
        XCTAssertEqual(game.variables, before)
        XCTAssertTrue(TodayService.shared.agenda(game: game).isEmpty)
    }

    func testStartDayNormalizesClassicPhases() {
        let game = makeGame()
        game.phase = GamePhase.personalAction.rawValue
        TodayService.shared.startDay(game: game)
        XCTAssertEqual(game.currentPhase, .briefing)
    }

    // MARK: - The Agenda

    /// 2–4 issues on turns 1–3 from fallback scenarios and documents. Until
    /// the storyline (lane E) brings its issues, a day can only be as full
    /// as its sources: turn 1 has the introduction and no documents, and a
    /// later day may draw no document. So: never more than four, never
    /// none, and two whenever two sources exist.
    func testAgendaHasTwoToFourIssuesOnTurnsOneToThree() async {
        var reachedTwoWithoutStoryline = false
        for seed: UInt64 in [3, 11, 29] {
            let game = makeGame(seed: seed)
            for turn in 1...3 {
                XCTAssertEqual(game.turnNumber, turn)
                TodayService.shared.startDay(game: game)
                let agenda = TodayService.shared.agenda(game: game)
                let storyline = StorylineService.shared.agendaIssues(game: game).count
                let scenario = TodayService.shared.scenarioRecord(game: game)?.scenario.requiresDecision == true ? 1 : 0
                let documents = TodayService.shared.plannedDocuments(game: game).count
                let sources = storyline + scenario + documents

                XCTAssertLessThanOrEqual(agenda.count, AgendaBuilder.maxIssues, "seed \(seed) turn \(turn)")
                XCTAssertGreaterThanOrEqual(agenda.count, 1, "seed \(seed) turn \(turn): an empty Agenda")
                XCTAssertGreaterThanOrEqual(agenda.count, min(2, sources), "seed \(seed) turn \(turn): sources unused")
                if turn == 1 {
                    XCTAssertTrue(agenda.contains { $0.source == .scenario && $0.sourceId == "introduction" },
                                  "Turn 1's scenario is the introduction")
                }
                if storyline == 0, turn > 1, agenda.count >= 2 { reachedTwoWithoutStoryline = true }
                assertNoPureUpside(agenda)
                await playNight(game)
            }
        }
        XCTAssertTrue(reachedTwoWithoutStoryline, "No day reached two issues from the scenario and documents alone")
    }

    /// With the storyline merged, every day of turns 1–3 has 2–4 issues.
    func testAgendaHasTwoToFourIssuesWithTheStoryline() async throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        XCTAssertFalse(StorylineService.shared.agendaIssues(game: game).isEmpty,
                       "the storyline brings turn 1's second issue")
        for turn in 1...3 {
            TodayService.shared.startDay(game: game)
            let count = TodayService.shared.agenda(game: game).count
            XCTAssertTrue((2...4).contains(count), "turn \(turn): \(count) issues")
            await playNight(game)
        }
    }

    func testEveryOptionHasALoserOrACost() async {
        let game = makeGame(seed: 5)
        for _ in 1...3 {
            TodayService.shared.startDay(game: game)
            assertNoPureUpside(TodayService.shared.agenda(game: game))
            await playNight(game)
        }
    }

    func testAgendaIsStableAcrossReads() async {
        let game = makeGame(seed: 5)
        await playNight(game)
        TodayService.shared.startDay(game: game)
        let rng = game.variables["rng_seed"]
        let first = TodayService.shared.agenda(game: game)
        let second = TodayService.shared.agenda(game: game)
        XCTAssertEqual(first, second)
        XCTAssertEqual(game.variables["rng_seed"], rng, "Building the Agenda drew RNG")
        _ = TodayService.shared.fronts(game: game)
        _ = TodayService.shared.morning(game: game)
        XCTAssertEqual(game.variables["rng_seed"], rng, "Reading the fronts or the Morning drew RNG")
    }

    // MARK: - Answering

    func testAnsweringRemovesTheIssueAndRecordsUnderItsCause() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let agenda = TodayService.shared.agenda(game: game)
        let issue = try XCTUnwrap(agenda.first { $0.source == .scenario })
        let option = try XCTUnwrap(issue.options.first)

        // The predicted opinion change is the change in each stakeholder's
        // feeling term (what the opinion recorder remembers).
        let feelings = Dictionary(uniqueKeysWithValues: option.stakeholders.compactMap { stakeholder -> (String, Double)? in
            guard let character = game.characters.first(where: { $0.templateId == stakeholder.characterId }) else { return nil }
            return (stakeholder.characterId, OpinionRecorder.feelingTerm(of: character))
        })

        let answer = try XCTUnwrap(TodayService.shared.answer(issueId: issue.id, optionId: option.id, game: game, context: context))
        XCTAssertEqual(answer.issueId, issue.id)
        XCTAssertFalse(TodayService.shared.agenda(game: game).contains { $0.id == issue.id }, "The answered issue is still open")
        XCTAssertEqual(TodayService.shared.answered(game: game).map(\.issueId), [issue.id])
        XCTAssertEqual(game.currentPhase, .briefing, "The outcome phase is skipped")

        // The ledger holds the answer's changes under the decision's cause.
        let causeId = "decision:\(issue.id):\(option.id)"
        let entries = game.causalLedger.entries(turn: game.turnNumber).filter { $0.cause.id == causeId }
        XCTAssertFalse(entries.isEmpty, "Nothing recorded under \(causeId)")
        XCTAssertTrue(entries.allSatisfy { $0.cause.kind == .decision })
        var underCause: [String: Int] = [:]
        for entry in entries { underCause[entry.stat, default: 0] += entry.delta }
        XCTAssertEqual(answer.statChanges, underCause)
        XCTAssertFalse(answer.statChanges.isEmpty)

        for stakeholder in option.stakeholders {
            guard let before = feelings[stakeholder.characterId],
                  let character = game.characters.first(where: { $0.templateId == stakeholder.characterId }) else { continue }
            let moved = OpinionRecorder.feelingTerm(of: character) - before
            XCTAssertEqual(Int(moved.rounded()), stakeholder.stanceDelta,
                           "\(character.name)'s feeling moved \(moved), predicted \(stakeholder.stanceDelta)")
        }

        // A second answer to the same issue is refused.
        XCTAssertNil(TodayService.shared.answer(issueId: issue.id, optionId: option.id, game: game, context: context))
    }

    /// The opinion recorder (lane B) remembers exactly what the Agenda predicted.
    func testPredictedStanceEqualsRecordedMemory() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let issue = try XCTUnwrap(TodayService.shared.agenda(game: game).first { $0.source == .scenario })
        let option = try XCTUnwrap(issue.options.first)
        let answer = try XCTUnwrap(TodayService.shared.answer(issueId: issue.id, optionId: option.id, game: game, context: context))
        XCTAssertFalse(option.stakeholders.isEmpty, "the option names who gains and who loses")
        // Every stakeholder, the presenter included (the recorder also watches
        // the cause's own character): what the Agenda predicted is what was
        // remembered. A missing key is a change of 0.
        for stakeholder in option.stakeholders {
            XCTAssertEqual(answer.stanceChanges[stakeholder.characterId] ?? 0, stakeholder.stanceDelta,
                           "\(stakeholder.characterId): predicted \(stakeholder.stanceDelta), recorded \(answer.stanceChanges[stakeholder.characterId] ?? 0)")
        }
    }

    func testAnsweringADocumentRunsTheDeskPath() async throws {
        let game = makeGame(seed: 2)
        await playNight(game)
        let document = injectDocument(into: game, title: "Requisition for the eastern depots")
        TodayService.shared.startDay(game: game)
        let issue = try XCTUnwrap(TodayService.shared.agenda(game: game).first { $0.sourceId == document.id.uuidString })
        XCTAssertEqual(issue.source, .document)
        let answer = try XCTUnwrap(TodayService.shared.answer(issueId: issue.id, optionId: "approve", game: game, context: context))
        XCTAssertEqual(document.statusEnum, .acted)
        XCTAssertEqual(document.chosenOptionId, "approve")
        XCTAssertEqual(answer.statChanges["treasury"], -4)
        XCTAssertFalse(TodayService.shared.agenda(game: game).contains { $0.id == issue.id })
    }

    // MARK: - The end of the day

    func testCloseDayFilesTheUnshownDocuments() async throws {
        let game = makeGame(seed: 2)
        await playNight(game)
        let shown = injectDocument(into: game, title: "Critical cable from the border")
        TodayService.shared.startDay(game: game)
        XCTAssertTrue(TodayService.shared.agenda(game: game).contains { $0.sourceId == shown.id.uuidString },
                      "The critical document is the day's document")

        // Two that arrive after the day was planned are never shown.
        let late = [injectDocument(into: game, title: "A late memo", urgency: .routine),
                    injectDocument(into: game, title: "Another late memo", urgency: .routine)]
        let shownIds = Set(TodayService.shared.agenda(game: game).filter { $0.source == .document }.map(\.sourceId))
        let before = DocumentQueueService.shared.getActiveDocuments(for: game)

        TodayService.shared.closeDay(game: game)

        for document in before where !shownIds.contains(document.id.uuidString) {
            XCTAssertEqual(document.statusEnum, .filed, "\(document.title) was never shown and should be filed")
        }
        for document in late { XCTAssertEqual(document.statusEnum, .filed) }
        // Shown and left unanswered: the Desk's neglect penalty, under its cause.
        XCTAssertEqual(shown.statusEnum, .expired)
        let neglect = game.causalLedger.entries(turn: game.turnNumber)
            .filter { $0.cause.id == "neglect:document:\(AgendaBuilder.stableDocumentKey(shown))" }
        XCTAssertFalse(neglect.isEmpty, "The neglect penalty landed without its cause")
        XCTAssertTrue(game.events.contains { $0.isConsequence && $0.summary.contains(shown.title) })
        XCTAssertTrue(DocumentQueueService.shared.getActiveDocuments(for: game).isEmpty)

        // Closing twice changes nothing, and a closed day takes no answers.
        let variables = game.variables
        TodayService.shared.closeDay(game: game)
        XCTAssertEqual(game.variables, variables)
        XCTAssertTrue(TodayService.shared.isDayClosed(game: game))
        if let issue = TodayService.shared.agenda(game: game).first, let option = issue.options.first {
            XCTAssertNil(TodayService.shared.answer(issueId: issue.id, optionId: option.id, game: game, context: context))
        }
    }

    func testAnUnsignedScenarioTakesTheDeskPenalty() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let record = try XCTUnwrap(TodayService.shared.scenarioRecord(game: game))
        TodayService.shared.closeDay(game: game)
        let entries = game.causalLedger.entries(turn: game.turnNumber).filter { $0.cause.id == "neglect:scenario:\(record.turn)" }
        XCTAssertFalse(entries.isEmpty, "The unsigned scenario cost nothing")
        XCTAssertTrue(entries.allSatisfy { $0.cause.kind == .consequence })
    }

    // MARK: - Fronts and the Morning

    func testFrontsAreFiveInOrder() async {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        var fronts = TodayService.shared.fronts(game: game)
        XCTAssertEqual(fronts.map(\.kind), FrontKind.allCases)
        XCTAssertTrue(fronts.allSatisfy { (0...100).contains($0.danger) && !$0.status.isEmpty })
        XCTAssertTrue(fronts[0].status.contains("with you"), "The Committee counts who is with you: \(fronts[0].status)")

        await playNight(game)
        TodayService.shared.startDay(game: game)
        fronts = TodayService.shared.fronts(game: game)
        XCTAssertEqual(fronts.map(\.kind), FrontKind.allCases)
        let lines = fronts.flatMap(\.lines)
        for front in fronts {
            XCTAssertEqual(Set(front.lines.map(\.id)).count, front.lines.count, "\(front.kind) has duplicate line ids")
        }
        XCTAssertTrue(lines.contains { $0.turn != nil }, "No front explains why it moved after a night")
    }

    func testMorningFromTurnTwoHasCardsWithBecauseLines() async {
        let game = makeGame(seed: 7)
        TodayService.shared.startDay(game: game)
        let welcome = TodayService.shared.morning(game: game)
        XCTAssertEqual(welcome.map(\.id).filter { $0 == "welcome" }.count, 1)
        if let patron = game.patron {
            XCTAssertTrue(welcome.first { $0.id == "welcome" }?.because?.contains(patron.name) == true)
        }
        if let rival = game.primaryRival {
            XCTAssertTrue(welcome.first { $0.id == "welcome" }?.because?.contains(rival.name) == true)
        }

        for _ in 2...4 {
            await playNight(game)
            TodayService.shared.startDay(game: game)
            let cards = TodayService.shared.morning(game: game)
            XCTAssertFalse(cards.isEmpty, "Turn \(game.turnNumber): an empty Morning")
            XCTAssertLessThanOrEqual(cards.count, MorningService.maxCards)
            for card in cards where card.id.hasPrefix("ledger:") {
                XCTAssertFalse((card.because ?? "").isEmpty, "\(card.id) has no because line")
                XCTAssertFalse(card.changes.isEmpty)
            }
            XCTAssertEqual(cards, MorningService.sorted(cards), "Cards are not in (importance, turn, id) order")
        }
    }

    // MARK: - Determinism

    func testTheSameSeedPlaysTheSameDays() async {
        func play() async -> [String] {
            let game = makeGame(seed: 41)
            var trace: [String] = []
            for _ in 1...3 {
                TodayService.shared.startDay(game: game)
                let agenda = TodayService.shared.agenda(game: game)
                // Names, not templateIds: contacts carry random UUID ids.
                func name(_ id: String) -> String { game.characters.first { $0.templateId == id }?.name ?? "?" }
                trace.append(agenda.map { issue in
                    let options = issue.options.map { option in
                        "\(option.id):" + option.stakeholders.map { "\(name($0.characterId))\($0.stanceDelta)" }.joined(separator: ",")
                    }
                    return "\(issue.source.rawValue)/\(issue.title)|" + options.joined(separator: " ")
                }.joined(separator: ";"))
                if let issue = agenda.first, let option = issue.options.first {
                    _ = TodayService.shared.answer(issueId: issue.id, optionId: option.id, game: game, context: context)
                }
                trace.append("stats \(game.treasury) \(game.stability) \(game.standing) \(game.patronFavor) \(game.rivalThreat)")
                trace.append("morning \(TodayService.shared.morning(game: game).map(\.id))")
                await playNight(game)
            }
            return trace
        }
        let first = await play()
        let second = await play()
        XCTAssertEqual(first, second)
    }

    // MARK: - Stakeholders follow what an answer does

    /// The general's budget request: granting it pleases the arms makers and
    /// costs the reformers' treasury; denying it pleases the Old Guard and
    /// angers the Red Families, whatever the options' archetypes say.
    func testStakeholdersFollowTheAnswersEffects() {
        let grant = StakeholderTable.factions(forEffects:
            ["industrialOutput": -10, "militaryLoyalty": 20, "standing": 5, "treasury": -25])
        XCTAssertEqual(grant?.map(\.factionId), ["princelings", "reformists"])
        XCTAssertEqual(grant?.map(\.stance), [.approve, .disapprove])
        XCTAssertEqual(grant?.first?.reason, "Military Loyalty +20")

        let deny = StakeholderTable.factions(forEffects:
            ["eliteLoyalty": 5, "militaryLoyalty": -20, "reputationRuthless": 5, "rivalThreat": 15, "treasury": 10])
        XCTAssertEqual(deny?.map(\.factionId), ["old_guard", "princelings"])
        XCTAssertEqual(deny?.map(\.stance), [.approve, .disapprove])

        XCTAssertNil(StakeholderTable.factions(forEffects: ["network": -5]),
                     "an answer that touches no faction's interests falls back to its archetype")
        XCTAssertEqual(StakeholderTable.factions(forEffects: ["treasury": -4])?.map(\.stance), [.concerned])
    }

    /// "Do not pursue" shelves the matter even when its author tagged it as
    /// surveillance; "Profile" and "stable" are not "file" and "table".
    func testInactionAnswersShelveTheMatter() {
        func option(_ id: String, _ text: String) -> DocumentOption {
            DocumentOption(id: id, text: text, shortDescription: text, effects: [:], archetype: .surveil)
        }
        XCTAssertTrue(AgendaBuilder.isInaction(option("maintain", "MAINTAIN COVER - Do not pursue")))
        XCTAssertTrue(AgendaBuilder.isInaction(option("file", "FILE - Note for records")))
        XCTAssertFalse(AgendaBuilder.isInaction(option("profile", "PROFILE - Keep the region stable")))
        XCTAssertFalse(AgendaBuilder.isInaction(option("pursue", "AUTHORIZE - Pursue the lead")))
    }

    // MARK: - Helpers

    @discardableResult
    private func injectDocument(into game: Game, title: String, urgency: DocumentUrgency = .critical) -> DeskDocument {
        let document = DeskDocument(
            templateId: "aaa_today_test_\(title.count)",
            documentType: .memo,
            title: title,
            sender: "Ministry of Supply",
            turnReceived: game.turnNumber,
            urgency: urgency,
            category: .political,
            bodyText: "The depots ask for a decision.",
            requiresDecision: true,
            options: [
                DocumentOption(id: "approve", text: "APPROVE - Release the stores", shortDescription: "Released the stores",
                               effects: ["treasury": -4, "stability": 2], archetype: .allocate),
                DocumentOption(id: "deny", text: "DENY - Hold the stores", shortDescription: "Held the stores",
                               effects: ["stability": -1], archetype: .regulate),
            ]
        )
        document.game = game
        game.deskDocuments.append(document)
        return document
    }
}
