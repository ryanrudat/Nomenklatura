//
//  OpinionTests.swift
//  NomenklaturaTests
//
//  Core-loop redesign, step 1 (plan "the playable slice" §3): opinions built
//  on memories. A character's opinion IS their stanceScore, and its
//  breakdown sums to it exactly; a cause frame remembers each change once,
//  under its cause; night steps fold into one memory per character per
//  turn; memories survive the trip through `variables`; and the classic
//  loop records nothing.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class OpinionTests: XCTestCase {

    // MARK: - Fixtures

    /// The in-memory stores the test's games live in, kept until the test
    /// body has finished (a SwiftData model dies with its container).
    private var containers: [ModelContainer] = []

    override func setUp() async throws {
        OpinionRecorder.invalidateCaches()
    }

    override func tearDown() async throws {
        containers.removeAll()
        OpinionRecorder.invalidateCaches()
    }

    private func newGame(seed: UInt64 = 7, loop: TurnLoop = .today) throws -> Game {
        let container = try SimulationFixtures.makeContainer()
        containers.append(container)
        return GameBootstrapService.shared.createNewGame(
            campaignId: "opinion_\(seed)", factionId: "old_guard",
            modelContext: container.mainContext, generateCodexWelcome: false,
            rngSeed: seed, turnLoop: loop
        )
    }

    private func cause(_ id: String, kind: CauseKind = .decision, label: String? = nil, game: Game) -> Cause {
        Cause(kind: kind, id: id, label: label ?? "Test \(id)", actorId: nil, turn: game.turnNumber)
    }

    /// Principals whose feelings can move a few points either way without
    /// touching a clamp, in the cast's order.
    private func movable(_ game: Game, count: Int, file: StaticString = #filePath, line: UInt = #line) -> [GameCharacter] {
        let picked = game.todayPrincipals().filter {
            (12...85).contains($0.disposition) && $0.gratitudeLevel <= 85 && $0.fearLevel <= 85
        }
        XCTAssertGreaterThanOrEqual(picked.count, count, "the fixture needs \(count) movable principals", file: file, line: line)
        return Array(picked.prefix(count))
    }

    private func score(_ character: GameCharacter, _ game: Game) -> Int {
        let board = NomenklaturaService.shared.board(in: game) ?? NomenklaturaBoard()
        return NomenklaturaService.shared.stanceScore(of: character, board: board, game: game)
    }

    /// Every principal's breakdown sums exactly to their stanceScore.
    private func assertBreakdownsSum(_ game: Game, _ when: String, file: StaticString = #filePath, line: UInt = #line) {
        let principals = game.todayPrincipals()
        XCTAssertFalse(principals.isEmpty, "a new game has principals", file: file, line: line)
        for character in principals {
            let breakdown = OpinionService.shared.breakdown(of: character, game: game)
            let expected = score(character, game)
            XCTAssertEqual(breakdown.score, expected, "\(when): \(character.name)'s opinion is their stanceScore", file: file, line: line)
            XCTAssertEqual(breakdown.lines.reduce(0) { $0 + $1.value }, expected,
                           "\(when): \(character.name)'s lines sum to the score (\(breakdown.lines.map { "\($0.label) \($0.value)" }))",
                           file: file, line: line)
            XCTAssertEqual(breakdown.band, OpinionBand(score: expected), file: file, line: line)
            XCTAssertEqual(breakdown.lines.first?.label, "Baseline", file: file, line: line)
            XCTAssertEqual(breakdown.lines.first?.value, 54, "stanceScore's 50 + office baseline", file: file, line: line)
            XCTAssertEqual(Set(breakdown.lines.map(\.id)).count, breakdown.lines.count, "line ids are unique", file: file, line: line)
        }
    }

    /// When every change sits inside a frame, "Older history" holds only
    /// rounding: half a point per rounded line, plus the score's own.
    private func assertOnlyRoundingLeftOver(_ character: GameCharacter, _ game: Game, file: StaticString = #filePath, line: UInt = #line) {
        let breakdown = OpinionService.shared.breakdown(of: character, game: game)
        guard breakdown.score > 0 && breakdown.score < 100 else { return }
        let exact: Set<String> = ["baseline", "client", "faction", "rivalClient", "ambition", "rival", "remainder"]
        let rounded = breakdown.lines.filter { !exact.contains($0.id) }.count
        let remainder = breakdown.lines.first { $0.kind == .remainder }?.value ?? 0
        XCTAssertLessThanOrEqual(Double(abs(remainder)), 0.5 * Double(rounded + 1),
                                 "\(character.name): the memories explain the change (lines: \(breakdown.lines.map { "\($0.label) \($0.value)" }))",
                                 file: file, line: line)
    }

    // MARK: - The breakdown sums to stanceScore

    func testBreakdownSumsToStanceScoreAtStartAndAfterChanges() throws {
        let game = try newGame()
        XCTAssertTrue(game.isTodayLoop)
        assertBreakdownsSum(game, "at the start")
        for character in game.todayPrincipals() {
            assertOnlyRoundingLeftOver(character, game)
            // Nothing has happened yet, so nothing is older history: the
            // rounding is taken up by the lines themselves.
            let breakdown = OpinionService.shared.breakdown(of: character, game: game)
            if breakdown.score > 0 && breakdown.score < 100 {
                XCTAssertNil(breakdown.lines.first { $0.kind == .remainder },
                             "\(character.name) at the start: \(breakdown.lines.map { "\($0.label) \($0.value)" })")
            }
        }

        let people = movable(game, count: 4)
        guard people.count == 4 else { return }
        let decision = cause("defend", game: game)
        game.withCause(decision) {
            people[0].disposition += 7
            people[1].gratitudeLevel += 5
            people[2].fearLevel += 6
            people[3].grudgeLevel -= 8
        }
        assertBreakdownsSum(game, "after a decision")
        for character in people { assertOnlyRoundingLeftOver(character, game) }

        // A night of steps, a nested storyline beat, and a change made with
        // no frame open at all (unrecorded drift: Older history absorbs it).
        game.beginCauseBatch()
        game.withCause(cause("processEconomy", kind: .night, game: game)) {
            people[0].disposition -= 3
            game.withCause(cause("beat", kind: .storyline, game: game)) { people[1].disposition -= 5 }
        }
        game.withCause(cause("processSociety", kind: .night, game: game)) { people[2].fearLevel += 3 }
        game.endCauseBatch()
        people[3].disposition += 9
        assertBreakdownsSum(game, "after a night and unrecorded drift")
        for character in people.prefix(3) { assertOnlyRoundingLeftOver(character, game) }

        // The rival's breakdown names the rivalry.
        if let rival = game.primaryRival, game.todayPrincipals().contains(where: { $0.id == rival.id }) {
            let lines = OpinionService.shared.breakdown(of: rival, game: game).lines
            XCTAssertEqual(lines.first { $0.id == "rival" }?.value, -25, "Your rival −25")
            XCTAssertEqual(lines.first { $0.id == "rival" }?.label, "Your rival")
        }
    }

    // MARK: - One frame, one memory

    func testFrameRecordsOneMemoryWithTheStanceEquivalentDelta() throws {
        let game = try newGame()
        guard let target = movable(game, count: 1).first else { return }
        let rngBefore = game.variables["rng_seed"]
        let others = game.todayPrincipals().filter { $0.id != target.id }
        let before = score(target, game)

        let defend = cause("defend_target", label: "You defended \(target.name)", game: game)
        game.withCause(defend) { target.disposition += 6 }

        let memories = OpinionService.shared.memories(of: target, game: game)
        let underCause = memories.filter { $0.cause == defend }
        XCTAssertEqual(underCause.count, 1, "one memory under the frame's cause")
        XCTAssertEqual(underCause.first?.stanceDelta ?? 0, OpinionRecorder.stanceDelta(disposition: 6), accuracy: 1e-9)
        XCTAssertEqual(underCause.first?.stanceDelta ?? 0, 3, accuracy: 1e-9, "disposition +6 is worth 3 stance points")
        XCTAssertEqual(underCause.first?.id, "\(target.templateId)#\(game.turnNumber)#decision#defend_target")
        XCTAssertEqual(underCause.first?.turn, game.turnNumber)
        for other in others {
            XCTAssertTrue(OpinionService.shared.memories(of: other, game: game).filter { $0.cause == defend }.isEmpty,
                          "\(other.name) did not move, so remembers nothing")
        }
        XCTAssertEqual(OpinionService.shared.stanceChanges(cause: defend, game: game), [target.templateId: 3])
        XCTAssertEqual(score(target, game) - before, 3, "the vote moves with the memory")

        let line = OpinionService.shared.breakdown(of: target, game: game).lines.first { $0.kind == .memory }
        XCTAssertEqual(line?.label, "You defended \(target.name)")
        XCTAssertEqual(line?.value, 3)
        XCTAssertEqual(line?.turn, game.turnNumber)

        // The outermost frame closing flushed it.
        XCTAssertTrue(game.opinionBuffer.isEmpty)
        XCTAssertTrue(game.opinionFrameStack.isEmpty)
        XCTAssertNotNil(game.variables[OpinionRecorder.memoriesKey])
        XCTAssertNotNil(OpinionRecorder.baseline(of: target.templateId, game: game), "the frame recorded where they started")
        XCTAssertEqual(game.variables["rng_seed"], rngBefore, "recording draws no RNG")

        // A change below the threshold is not remembered.
        let nudge = cause("nudge", game: game)
        target.grudgeLevel = min(target.grudgeLevel, 0)   // so a step down deepens the grudge
        game.withCause(nudge) { target.disposition += 1; target.grudgeLevel -= 1 }   // +0.5 − 0.333
        XCTAssertTrue(OpinionService.shared.stanceChanges(cause: nudge, game: game).isEmpty)
        XCTAssertTrue(OpinionService.shared.memories(of: target, game: game).filter { $0.cause == nudge }.isEmpty)
    }

    // MARK: - Nested frames record once

    func testNestedFramesRecordEachChangeOnce() throws {
        let game = try newGame()
        let people = movable(game, count: 2)
        guard people.count == 2 else { return }
        let (x, y) = (people[0], people[1])
        let feelingX = OpinionRecorder.feelingTerm(of: x)
        let feelingY = OpinionRecorder.feelingTerm(of: y)
        let outer = cause("outer", game: game)
        let inner = cause("inner", kind: .consequence, game: game)

        game.withCause(outer) {
            x.disposition += 4
            game.withCause(inner) {
                x.disposition += 6
                y.gratitudeLevel += 4
            }
            y.fearLevel += 4
        }

        XCTAssertEqual(OpinionService.shared.stanceChanges(cause: outer, game: game), [x.templateId: 2, y.templateId: 1])
        XCTAssertEqual(OpinionService.shared.stanceChanges(cause: inner, game: game), [x.templateId: 3, y.templateId: 2])
        for (character, feeling) in [(x, feelingX), (y, feelingY)] {
            let memories = OpinionService.shared.memories(of: character, game: game)
            XCTAssertEqual(memories.count, 2, "\(character.name): one memory per cause, none twice")
            XCTAssertEqual(Set(memories.map(\.id)).count, memories.count)
            XCTAssertEqual(memories.reduce(0) { $0 + $1.stanceDelta }, OpinionRecorder.feelingTerm(of: character) - feeling,
                           accuracy: 1e-9, "\(character.name): the memories add up to the change, no more")
        }
        // Newest first: the inner frame closed first, so the outer memory is newer.
        XCTAssertEqual(OpinionService.shared.memories(of: x, game: game).map(\.cause.id), ["outer", "inner"])
        assertBreakdownsSum(game, "after nested frames")
    }

    // MARK: - Night steps fold into one memory

    func testNightBatchFoldsIntoOneMemoryPerCharacter() throws {
        let game = try newGame()
        let people = movable(game, count: 3)
        guard people.count == 3 else { return }
        let (x, y, z) = (people[0], people[1], people[2])
        let turn = game.turnNumber
        let economy = cause("processEconomicSystem", kind: .night, label: "The economy", game: game)
        let society = cause("processSociety", kind: .night, label: "Society", game: game)
        let beat = cause("rival_courts", kind: .storyline, label: "The rival courted \(z.name)", game: game)

        game.beginCauseBatch()
        game.withCause(economy) { x.disposition += 2 }
        game.withCause(society) {
            x.disposition += 2
            x.gratitudeLevel += 1
            y.fearLevel += 2
            game.withCause(beat) { z.disposition -= 4 }
        }
        XCTAssertNil(game.variables[OpinionRecorder.memoriesKey], "the batch holds the write")
        XCTAssertFalse(game.opinionBuffer.isEmpty)
        game.endCauseBatch()
        XCTAssertTrue(game.opinionBuffer.isEmpty, "the batch's end flushed")

        let night = OpinionRecorder.nightCause(turn: turn)
        for (character, expected) in [(x, 2.5), (y, 0.5)] {
            let memories = OpinionService.shared.memories(of: character, game: game)
            XCTAssertEqual(memories.count, 1, "\(character.name): one night memory")
            XCTAssertEqual(memories.first?.cause, night)
            XCTAssertEqual(memories.first?.cause.label, "Time and the apparatus")
            XCTAssertEqual(memories.first?.cause.id, "night")
            XCTAssertEqual(memories.first?.turn, turn)
            XCTAssertEqual(memories.first?.stanceDelta ?? 0, expected, accuracy: 1e-9)
        }
        let zMemories = OpinionService.shared.memories(of: z, game: game)
        XCTAssertEqual(zMemories.map(\.cause), [beat], "a storyline beat inside a night step keeps its own cause")
        XCTAssertEqual(zMemories.first?.stanceDelta ?? 0, -2, accuracy: 1e-9)

        // A night step's cause reads the night's fold.
        XCTAssertEqual(OpinionService.shared.stanceChanges(cause: economy, game: game), [x.templateId: 3, y.templateId: 1])
        XCTAssertEqual(OpinionService.shared.breakdown(of: x, game: game).lines.first { $0.id == "night" }?.label,
                       "Time and the apparatus")

        // A second night folds into its own turn's memory.
        game.turnNumber += 1
        game.beginCauseBatch()
        game.withCause(cause("processEconomicSystem", kind: .night, game: game)) { x.disposition += 2 }
        game.withCause(cause("processSociety", kind: .night, game: game)) { x.disposition += 2 }
        game.endCauseBatch()
        let xNights = OpinionService.shared.memories(of: x, game: game)
        XCTAssertEqual(xNights.map(\.turn), [turn + 1, turn], "one night memory a turn, newest first")
        XCTAssertEqual(xNights.first?.stanceDelta ?? 0, 2, accuracy: 1e-9)
        let nightLines = OpinionService.shared.breakdown(of: x, game: game).lines.filter { $0.id == "night" }
        XCTAssertEqual(nightLines.count, 1, "the breakdown folds the nights into one line")
        XCTAssertEqual(nightLines.first?.value, 5, "2.5 + 2 rounds to 5")
        assertBreakdownsSum(game, "after two nights")
    }

    // MARK: - Memories survive a flush round trip

    func testMemoriesSurviveTheFlushRoundTrip() throws {
        let game = try newGame()
        let people = movable(game, count: 2)
        guard people.count == 2 else { return }
        let (x, y) = (people[0], people[1])
        game.withCause(cause("first", game: game)) { x.disposition += 6; y.fearLevel += 4 }
        game.withCause(cause("second", kind: .move, game: game)) { x.gratitudeLevel += 3 }
        let before = [x, y].map { OpinionService.shared.memories(of: $0, game: game) }
        let breakdownsBefore = [x, y].map { OpinionService.shared.breakdown(of: $0, game: game) }

        // The stored JSON holds them.
        let raw = try XCTUnwrap(game.variables[OpinionRecorder.memoriesKey])
        let decoded = try JSONDecoder().decode([String: [OpinionMemory]].self, from: Data(raw.utf8))
        XCTAssertEqual(decoded[x.templateId]?.count, 2)
        XCTAssertEqual(decoded[y.templateId]?.count, 1)

        // A reload decodes the same memories and breakdowns.
        OpinionRecorder.invalidateCaches()
        XCTAssertEqual([x, y].map { OpinionService.shared.memories(of: $0, game: game) }, before)
        XCTAssertEqual([x, y].map { OpinionService.shared.breakdown(of: $0, game: game) }, breakdownsBefore)

        // And keeps recording on top of them.
        game.withCause(cause("third", game: game)) { x.fearLevel += 4 }
        XCTAssertEqual(OpinionService.shared.memories(of: x, game: game).map(\.cause.id), ["third", "second", "first"])

        // Only the newest 40 a character are kept; the rest is older history.
        for index in 0..<45 {
            game.withCause(cause("many_\(index)", game: game)) { y.disposition += index.isMultiple(of: 2) ? 1 : -1 }
        }
        let kept = OpinionService.shared.memories(of: y, game: game)
        XCTAssertEqual(kept.count, OpinionRecorder.memoriesKeptPerCharacter)
        XCTAssertEqual(kept.first?.cause.id, "many_44", "newest first")
        XCTAssertFalse(kept.contains { $0.cause.id == "many_4" }, "the oldest are dropped")
        assertBreakdownsSum(game, "after pruning")
    }

    // MARK: - Real nights

    /// The real night pipeline (every step a night frame inside one batch):
    /// one "Time and the apparatus" memory a character a turn at most, the
    /// frames all closed, the breakdowns exact, and the same seed writing
    /// the same records.
    func testRealNightsFoldAndAreDeterministic() async throws {
        func play(seed: UInt64) async throws -> Game {
            let game = try newGame(seed: seed)
            let context = try XCTUnwrap(game.modelContext)
            for _ in 0..<3 {
                await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: [], context: context)
                XCTAssertTrue(game.opinionFrameStack.isEmpty, "every frame closed")
                XCTAssertTrue(game.opinionBuffer.isEmpty, "the night's batch flushed")
                assertBreakdownsSum(game, "after night \(game.turnNumber)")
                _ = TurnCoordinator.shared.advanceToNextTurn(game: game, ladder: [])
            }
            return game
        }
        let game = try await play(seed: 11)
        // (Left alone, the cast's feelings barely drift in three nights; the
        // folding itself is pinned by testNightBatchFoldsIntoOneMemoryPerCharacter.)
        let all = OpinionRecorder.allMemories(game: game)
        for characterId in all.keys.sorted() {
            let nights = (all[characterId] ?? []).filter { $0.cause.kind == .night }
            XCTAssertEqual(Set(nights.map(\.turn)).count, nights.count, "\(characterId): one night memory a turn")
            XCTAssertTrue(nights.allSatisfy { $0.cause == OpinionRecorder.nightCause(turn: $0.turn) })
        }
        XCTAssertNotNil(game.variables[OpinionRecorder.baselineKey], "the night's frames saw the principals")

        let twin = try await play(seed: 11)
        XCTAssertEqual(twin.variables[OpinionRecorder.memoriesKey], game.variables[OpinionRecorder.memoriesKey],
                       "the same seed remembers the same things")
        XCTAssertEqual(twin.variables[OpinionRecorder.baselineKey], game.variables[OpinionRecorder.baselineKey])
    }

    // MARK: - The classic loop records nothing

    func testClassicGameRecordsNothing() throws {
        let game = try newGame(loop: .classic)
        XCTAssertFalse(game.isTodayLoop)
        guard let target = movable(game, count: 1).first else { return }
        let decision = cause("classic_decision", game: game)

        game.withCause(decision) { target.disposition += 6 }
        game.beginCauseBatch()
        game.withCause(cause("processSociety", kind: .night, game: game)) { target.fearLevel += 4 }
        game.endCauseBatch()

        XCTAssertTrue(game.opinionFrameStack.isEmpty)
        XCTAssertTrue(game.opinionBuffer.isEmpty)
        XCTAssertNil(game.variables[OpinionRecorder.memoriesKey])
        XCTAssertNil(game.variables[OpinionRecorder.baselineKey])
        XCTAssertTrue(OpinionService.shared.memories(of: target, game: game).isEmpty)
        XCTAssertTrue(OpinionService.shared.stanceChanges(cause: decision, game: game).isEmpty)
        // The breakdown still adds up (People is the new loop's, but it reads anywhere).
        assertBreakdownsSum(game, "in the classic loop")
    }

    // MARK: - Wants

    func testWantsHideBehindTheFileUntilPulled() throws {
        let game = try newGame()
        if let rival = game.primaryRival {
            XCTAssertEqual(OpinionService.shared.want(of: rival, game: game).text, "Wants your chair.")
        }
        for character in game.todayPrincipals() where !character.isRival {
            let want = OpinionService.shared.want(of: character, game: game)
            if !want.isKnown { XCTAssertEqual(want.text, OpinionService.unknownWant) }
            game.markFilePulled(character.templateId)
            let pulled = OpinionService.shared.want(of: character, game: game)
            XCTAssertTrue(pulled.isKnown, "\(character.name): a pulled file shows the want")
            XCTAssertNotEqual(pulled.text, OpinionService.unknownWant)
        }
    }
}
