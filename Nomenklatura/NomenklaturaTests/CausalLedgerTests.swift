//
//  CausalLedgerTests.swift
//  NomenklaturaTests
//
//  Core-loop redesign, step 1 (plan "the playable slice", §2 "Causes"):
//  every stat change in the new loop is recorded under the cause it happened
//  inside (Cause.swift). The cases:
//
//  - the recorder: the clamped value, the innermost cause, the canonical key,
//    8 turns kept, no RNG drawn, no flush mid-frame, a batch holds, and a
//    classic game records nothing;
//  - the readers the Morning and the fronts use (topCauses, changes, the
//    attributed share);
//  - the night: every pipeline step has a readable label, three nights of a
//    new-loop game attribute at least 95% of |change| to a readable cause,
//    and two runs of one seed record the same ledger;
//  - the engines' wrappers: a consequence, a rival's move and its counter, a
//    board move, an event answer, a Committee item, a crisis response.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class CausalLedgerTests: XCTestCase {

    // MARK: - Fixtures

    /// The in-memory stores the test's games live in, kept until the test
    /// ends (a SwiftData model dies with its container).
    private var containers: [ModelContainer] = []

    override func tearDown() async throws {
        containers.removeAll()
    }

    private func newContext() throws -> ModelContext {
        let container = try SimulationFixtures.makeContainer()
        containers.append(container)
        return container.mainContext
    }

    /// A game with no cast: the recorder's mechanics alone.
    private func bareGame(_ loop: TurnLoop = .today) throws -> Game {
        let game = Game(campaignId: "ledger_bare")
        game.variables["rng_seed"] = "42"
        try newContext().insert(game)
        game.setTurnLoop(loop)
        game.stability = 50
        game.treasury = 50
        game.eliteLoyalty = 50
        game.internationalStanding = 50
        game.personalWealth = 50
        return game
    }

    /// A bootstrapped game, with its cast, board and Committee.
    private func bootstrappedGame(seed: UInt64 = 42, loop: TurnLoop = .today,
                                  in context: ModelContext? = nil) throws -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "ledger_\(loop.rawValue)_\(seed)", factionId: "old_guard",
            modelContext: try context ?? newContext(), generateCodexWelcome: false,
            rngSeed: seed, turnLoop: loop
        )
    }

    private func cause(_ label: String, kind: CauseKind = .decision, turn: Int = 1) -> Cause {
        Cause(kind: kind, id: label.lowercased(), label: label, actorId: nil, turn: turn)
    }

    /// The entries recorded since `count` entries were in the ledger.
    private func newEntries(_ game: Game, since count: Int) -> [CausalEntry] {
        Array(game.causalLedger.entries.dropFirst(count))
    }

    /// Run `body` with the AI off, so the night never reaches the network.
    private func withAIOff<T>(_ body: () async throws -> T) async rethrows -> T {
        let key = "settings.ai.enabled"
        let previous = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.set(false, forKey: key)
        defer {
            if let previous { UserDefaults.standard.set(previous, forKey: key) } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        return try await body()
    }

    // MARK: - The recorder

    /// A change is recorded at what it moved, after clamping: a stat at 98
    /// changed by +10 records +2; one at the bound records nothing.
    func testChangeIsRecordedAtItsClampedValue() throws {
        let game = try bareGame()
        game.stability = 98
        game.withCause(cause("Clamp up")) { game.applyStat("stability", change: 10) }
        XCTAssertEqual(game.stability, 100)
        XCTAssertEqual(game.causalLedger.entries.map(\.delta), [2], "98 + 10 clamps at 100: +2 is what moved")

        game.withCause(cause("At the bound")) { game.applyStat("stability", change: 5) }
        XCTAssertEqual(game.causalLedger.entries.count, 1, "a change that moves nothing records nothing")

        game.treasury = 3
        game.withCause(cause("Clamp down")) { game.applyStat("treasury", change: -10) }
        XCTAssertEqual(game.causalLedger.entries.last?.delta, -3, "3 − 10 clamps at 0: −3")
    }

    /// The innermost open cause takes the change; the outer one takes what
    /// happens outside the inner frame.
    func testInnermostCauseWins() throws {
        let game = try bareGame()
        let outer = cause("Outer"), inner = cause("Inner")
        game.withCause(outer) {
            game.applyStat("stability", change: 1)
            game.withCause(inner) { game.applyStat("stability", change: 4) }
            game.applyStat("treasury", change: -2)
        }
        let byCause = Dictionary(grouping: game.causalLedger.entries, by: { $0.cause.label })
        XCTAssertEqual(byCause["Inner"]?.map(\.delta), [4])
        XCTAssertEqual(byCause["Outer"]?.map(\.stat).sorted(), ["stability", "treasury"])
        XCTAssertEqual(byCause["Outer"]?.first { $0.stat == "stability" }?.delta, 1)
    }

    /// An alias key ("security") records under the stat it moves.
    func testAliasKeysRecordUnderTheCanonicalStat() throws {
        let game = try bareGame()
        game.withCause(cause("Aliases")) {
            game.applyStat("security", change: 3)
            game.applyStat("reputation", change: -2)
            game.applyStat("wealth", change: 4)
        }
        let stats = Dictionary(uniqueKeysWithValues: game.causalLedger.entries.map { ($0.stat, $0.delta) })
        XCTAssertEqual(stats, ["stability": 3, "internationalStanding": -2, "personalWealth": 4])
        XCTAssertEqual(Game.canonicalStatKey("security"), "stability")
        XCTAssertEqual(Game.canonicalStatKey("reputation"), "internationalStanding")
        XCTAssertEqual(Game.canonicalStatKey("treasury"), "treasury")
    }

    /// The ledger keeps the last 8 turns.
    func testLedgerKeepsEightTurns() throws {
        let game = try bareGame()
        for turn in 1...10 {
            game.turnNumber = turn
            game.withCause(cause("Turn \(turn)", turn: turn)) {
                game.applyStat("stability", change: turn.isMultiple(of: 2) ? 1 : -1)
            }
        }
        let turns = Set(game.causalLedger.entries.map(\.turn))
        XCTAssertEqual(turns, Set(3...10), "turns 3–10 are the 8 kept at turn 10")
        XCTAssertEqual(CausalLedger.turnsKept, 8)

        // What is stored decodes to the same.
        let json = try XCTUnwrap(game.variables[Game.causalLedgerKey])
        let stored = try JSONDecoder().decode(CausalLedger.self, from: Data(json.utf8))
        XCTAssertEqual(stored, game.causalLedger)
    }

    /// Recording draws nothing from the game's RNG.
    func testRecordingLeavesTheRNGUntouched() throws {
        let game = try bareGame()
        let before = game.variables["rng_seed"]
        let state = game.rng.currentState
        game.beginCauseBatch()
        for index in 0..<20 {
            game.withCause(cause("Step \(index % 3)", kind: .night)) {
                game.applyStat(index.isMultiple(of: 2) ? "stability" : "security", change: index % 5 - 2)
            }
        }
        game.applyStat("treasury", change: 1)
        game.endCauseBatch()
        XCTAssertFalse(game.causalLedger.entries.isEmpty)
        XCTAssertEqual(game.variables["rng_seed"], before)
        XCTAssertEqual(game.rng.currentState, state)
    }

    /// Nothing is written while a frame is open; the outermost close writes.
    func testNothingFlushesMidFrameAndTheOutermostPopFlushes() throws {
        let game = try bareGame()
        game.pushCause(cause("Outer"))
        game.pushCause(cause("Inner"))
        game.applyStat("stability", change: 2)
        XCTAssertNil(game.variables[Game.causalLedgerKey], "no write inside the inner frame")
        XCTAssertEqual(game.causalBuffer.count, 1)
        XCTAssertEqual(game.causalLedger.entries.count, 1, "the reader sees buffered changes")
        game.popCause()
        XCTAssertNil(game.variables[Game.causalLedgerKey], "closing the inner frame does not write")
        game.applyStat("treasury", change: 1)
        game.popCause()
        XCTAssertNotNil(game.variables[Game.causalLedgerKey], "closing the outermost frame writes")
        XCTAssertTrue(game.causalBuffer.isEmpty)
        XCTAssertTrue(game.causeStack.isEmpty)
        XCTAssertEqual(game.causalLedger.entries.count, 2)
    }

    /// A batch holds every write, even an unattributed change's, until it ends.
    func testBatchHoldsUntilEndCauseBatch() throws {
        let game = try bareGame()
        game.beginCauseBatch()
        game.withCause(cause("The economy", kind: .night)) { game.applyStat("treasury", change: 3) }
        game.applyStat("stability", change: -1)
        XCTAssertNil(game.variables[Game.causalLedgerKey], "a batch holds the write")
        XCTAssertEqual(game.causalBuffer.count, 2)
        game.endCauseBatch()
        XCTAssertNotNil(game.variables[Game.causalLedgerKey], "ending the batch writes")
        XCTAssertTrue(game.causalBuffer.isEmpty)
        let other = game.causalLedger.entries.first { $0.stat == "stability" }
        XCTAssertEqual(other?.cause.kind, .other, "a change outside every frame is Other")
    }

    /// A classic game records nothing, by day or by night.
    func testClassicGameRecordsNothing() async throws {
        try await withAIOff {
            let context = try newContext()
            let game = try bootstrappedGame(loop: .classic, in: context)
            XCTAssertFalse(game.isTodayLoop)
            game.withCause(cause("Classic")) { game.applyStat("stability", change: 2) }
            game.applyStat("treasury", change: -1)
            await GameEngine.shared.endTurnUpdatesWithContext(
                game: game, ladder: CampaignLoader.shared.currentCampaign().ladder, context: context)
            GameEngine.shared.completeTurnPipeline(game: game)
            XCTAssertTrue(game.causalLedger.entries.isEmpty)
            XCTAssertTrue(game.causalBuffer.isEmpty)
            XCTAssertNil(game.variables[Game.causalLedgerKey])
            XCTAssertTrue(game.causeStack.isEmpty, "every frame the night opened was closed")
        }
    }

    /// Adding a batch of changes merges exactly like adding them one by one.
    func testAddContentsOfMatchesSequentialAdds() {
        let economy = cause("The economy", kind: .night), move = cause("You met Stennar", kind: .move)
        let changes = [
            CausalEntry(turn: 3, stat: "treasury", delta: 4, cause: economy),
            CausalEntry(turn: 3, stat: "treasury", delta: -1, cause: economy),
            CausalEntry(turn: 3, stat: "standing", delta: 2, cause: move),
            CausalEntry(turn: 3, stat: "standing", delta: -2, cause: move),
            CausalEntry(turn: 4, stat: "treasury", delta: 5, cause: economy),
        ]
        var sequential = CausalLedger(), batched = CausalLedger()
        for change in changes {
            sequential.add(turn: change.turn, stat: change.stat, delta: change.delta, cause: change.cause)
        }
        batched.add(contentsOf: changes)
        XCTAssertEqual(batched, sequential)
        XCTAssertEqual(batched.entries.map(\.delta), [3, 5], "a net of zero leaves no entry")
    }

    /// A stat written directly, past `applyStat`, is recorded under the frame
    /// it happened in, once, nested frames each taking their own; outside
    /// every frame it is not seen.
    func testDirectWritesAreRecordedUnderTheirFrame() throws {
        let game = try bareGame()
        game.popularSupport = 50
        game.withCause(cause("Society", kind: .night)) {
            game.popularSupport += 5                       // direct
            game.applyStat("popularSupport", change: 2)    // recorded by applyStat
            game.withCause(cause("Inner")) {
                game.popularSupport -= 3                   // direct, inner
                game.applyStat("stability", change: 1)
            }
        }
        let byCause = Dictionary(grouping: game.causalLedger.entries, by: { $0.cause.label })
        XCTAssertEqual(byCause["Society"]?.map(\.delta), [7], "+2 recorded, +5 caught at the close")
        XCTAssertEqual(byCause["Inner"]?.first { $0.stat == "popularSupport" }?.delta, -3)
        XCTAssertEqual(byCause["Inner"]?.first { $0.stat == "stability" }?.delta, 1, "not counted twice")
        let net = game.causalLedger.entries.filter { $0.stat == "popularSupport" }.reduce(0) { $0 + $1.delta }
        XCTAssertEqual(net, game.popularSupport - 50, "the ledger explains the whole movement")

        game.treasury += 4
        XCTAssertFalse(game.causalLedger.entries.contains { $0.stat == "treasury" },
                       "a direct write outside every frame is not seen")

        let classic = try bareGame(.classic)
        classic.withCause(cause("Classic")) { classic.popularSupport += 5 }
        XCTAssertTrue(classic.causalLedger.entries.isEmpty, "the classic loop records nothing")
    }

    /// The opening can drop what its setup recorded.
    func testDiscardCausalLedger() throws {
        let game = try bareGame()
        game.applyStat("stability", change: 3)
        XCTAssertNotNil(game.variables[Game.causalLedgerKey])
        game.discardCausalLedger()
        XCTAssertNil(game.variables[Game.causalLedgerKey])
        XCTAssertTrue(game.causalLedger.entries.isEmpty)
        game.withCause(cause("After")) { game.applyStat("stability", change: 1) }
        XCTAssertEqual(game.causalLedger.entries.map(\.cause.label), ["After"])
    }

    // MARK: - The readers

    private func sampleLedger() -> CausalLedger {
        var ledger = CausalLedger()
        let economy1 = Cause(kind: .night, id: "processEconomicSystem", label: "The economy", actorId: nil, turn: 5)
        let economy2 = Cause(kind: .night, id: "recordEconomyTreasuryDelta", label: "The economy", actorId: nil, turn: 5)
        let met = Cause(kind: .move, id: "meet:stennar", label: "You met Stennar", actorId: "stennar", turn: 5)
        let speech = Cause(kind: .rivalMove, id: "rival_move:kirane", label: "Kirane's public criticism",
                           actorId: "kirane", turn: 4)
        ledger.add(turn: 4, stat: "popularSupport", delta: -6, cause: speech)
        ledger.add(turn: 5, stat: "treasury", delta: 3, cause: economy1)
        ledger.add(turn: 5, stat: "stability", delta: 2, cause: met)
        ledger.add(turn: 5, stat: "standing", delta: 2, cause: met)
        ledger.add(turn: 5, stat: "treasury", delta: 2, cause: economy2)
        ledger.add(turn: 5, stat: "stability", delta: -1, cause: .unattributed(turn: 5))
        return ledger
    }

    /// topCauses ranks a turn's causes by total |change|; ties keep the order
    /// the causes first appeared in; merging folds night steps by label.
    func testTopCausesRanksByTotalChange() {
        let ledger = sampleLedger()
        let top = ledger.topCauses(turn: 5, limit: 3)
        XCTAssertEqual(top.map(\.cause.label), ["You met Stennar", "The economy", "The economy"])
        XCTAssertEqual(top.map(\.magnitude), [4, 3, 2])
        XCTAssertEqual(top.first?.changes, ["stability": 2, "standing": 2])

        let merged = ledger.topCauses(turn: 5, limit: 2, mergingNight: true)
        XCTAssertEqual(merged.map(\.cause.label), ["The economy", "You met Stennar"],
                       "the economy's two steps read as one cause of 5")
        XCTAssertEqual(merged.first?.changes, ["treasury": 5])
        XCTAssertEqual(merged.first?.cause.id, "night:The economy")
        XCTAssertTrue(ledger.topCauses(turn: 5, limit: 0).isEmpty)
    }

    /// changes(stat:turns:) lists one stat's movers, newest first, read under
    /// the canonical key.
    func testChangesForOneStatOverTurns() {
        let ledger = sampleLedger()
        let stability = ledger.changes(stat: "security", turns: 4...5)
        XCTAssertEqual(stability.map(\.cause.label), ["You met Stennar", "Other"])
        XCTAssertEqual(stability.map(\.stat), ["stability", "stability"])

        let support = ledger.changes(stat: "popularSupport", turns: 1...5)
        XCTAssertEqual(support.map(\.delta), [-6])
        XCTAssertEqual(support.first?.turn, 4)

        let treasury = ledger.changes(stat: "treasury", turns: 5...5, mergingNight: true)
        XCTAssertEqual(treasury.map(\.delta), [5], "merged night steps read as one line")
        XCTAssertTrue(ledger.changes(stat: "treasury", turns: 1...4).isEmpty)
    }

    /// The attributed share is the |change| not under Other.
    func testAttributedShare() throws {
        let ledger = sampleLedger()
        XCTAssertEqual(ledger.totalMagnitude(turn: 5), 10)
        XCTAssertEqual(ledger.attributedShare(turn: 5), 0.9, accuracy: 1e-9)
        XCTAssertEqual(ledger.attributedShare(turn: 4), 1)
        XCTAssertEqual(ledger.attributedShare(turn: 9), 1, "a turn with no change is fully explained")

        let game = try bareGame()
        game.withCause(cause("Named")) { game.applyStat("stability", change: 3) }
        game.applyStat("stability", change: 1)
        XCTAssertEqual(game.attributedShare(turn: game.turnNumber), 0.75, accuracy: 1e-9)
    }

    // MARK: - The night

    /// GameEngine.swift's `runStep` / `runStepAsync` names, in file order
    /// (code only: `//` comments are dropped first).
    private func pipelineStepNames() throws -> [String] {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let url = testsDir.deletingLastPathComponent().appendingPathComponent("Nomenklatura/Services/GameEngine.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> Substring in
                guard let range = line.range(of: "//") else { return line }
                return line[..<range.lowerBound]
            }
            .joined(separator: "\n")
        let pattern = try NSRegularExpression(pattern: #"runStep(?:Async)?\("([A-Za-z0-9_]+)""#)
        return pattern.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap { match in
            Range(match.range(at: 1), in: source).map { String(source[$0]) }
        }
    }

    /// Every night step has its own readable label (none falls back by
    /// accident); the cause keeps the step's name as its id.
    func testEveryNightStepHasAReadableLabel() throws {
        let names = try pipelineStepNames()
        XCTAssertGreaterThanOrEqual(names.count, 45, "the pipeline's steps were found")
        let unmapped = names.filter { StepCauseLabels.groups[$0] == nil }
        XCTAssertEqual(unmapped, [], "add these steps to StepCauseLabels.groups")

        let labels = Set(names.map(StepCauseLabels.label(forStep:)))
        XCTAssertLessThanOrEqual(labels.count, 14, "about a dozen labels: \(labels.sorted())")
        XCTAssertTrue(labels.isSubset(of: Set(StepCauseLabels.Group.allCases.map(\.rawValue))))

        let game = try bareGame()
        let economy = StepCauseLabels.cause(forStep: "processEconomicSystem", game: game)
        XCTAssertEqual(economy.kind, .night)
        XCTAssertEqual(economy.id, "processEconomicSystem")
        XCTAssertEqual(economy.label, "The economy")
        XCTAssertEqual(economy.turn, game.turnNumber)
        XCTAssertEqual(StepCauseLabels.cause(forStep: "someFutureStep", game: game).label, "The apparatus",
                       "an unknown step reads as the apparatus")
    }

    /// The stats `applyStat` writes, read straight from the game (a change
    /// that bypasses `applyStat` moves these without a ledger entry).
    private static let ledgerStats: [String: KeyPath<Game, Int>] = [
        "stability": \.stability, "popularSupport": \.popularSupport, "militaryLoyalty": \.militaryLoyalty,
        "eliteLoyalty": \.eliteLoyalty, "treasury": \.treasury, "industrialOutput": \.industrialOutput,
        "foodSupply": \.foodSupply, "internationalStanding": \.internationalStanding, "standing": \.standing,
        "patronFavor": \.patronFavor, "rivalThreat": \.rivalThreat, "network": \.network,
        "reputationCompetent": \.reputationCompetent, "reputationLoyal": \.reputationLoyal,
        "reputationCunning": \.reputationCunning, "reputationRuthless": \.reputationRuthless,
        "personalWealth": \.personalWealth, "wealthVisibility": \.wealthVisibility,
        "corruptionEvidence": \.corruptionEvidence, "coalitionStrength": \.coalitionStrength,
        "resistanceAccumulation": \.resistanceAccumulation, "gdpIndex": \.gdpIndex,
        "worldTension": \.worldTension, "militaryReadiness": \.militaryReadiness,
    ]

    private func statValues(_ game: Game) -> [String: Int] {
        Self.ledgerStats.mapValues { game[keyPath: $0] }
    }

    /// Run `nights` nights of a new-loop game: the night pipeline, then the
    /// next turn. Returns what each night's ledger turn holds and the stats'
    /// own movement, for the attribution report.
    private func runNights(_ game: Game, nights: Int, context: ModelContext) async
        -> (turns: [Int], moved: [String: Int]) {
        let ladder = CampaignLoader.shared.currentCampaign().ladder
        var turns: [Int] = []
        var moved: [String: Int] = [:]
        for _ in 0..<nights {
            let turn = game.turnNumber
            let before = statValues(game)
            await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: ladder, context: context)
            _ = TurnCoordinator.shared.advanceToNextTurn(game: game, ladder: ladder)
            let after = statValues(game)
            for key in Self.ledgerStats.keys.sorted() {
                moved[key, default: 0] += (after[key] ?? 0) - (before[key] ?? 0)
            }
            turns.append(turn)
        }
        return (turns, moved)
    }

    /// Three nights of a new-loop game: at least 95% of the |change| the
    /// nights record is under a readable cause, not Other, and the ledger
    /// explains every point the stats moved (writes past `applyStat`
    /// included). Prints the share, the biggest causes, and any movement the
    /// ledger missed. The bootstrap's own setup changes (the faction's
    /// bonuses, recorded as Other on turn 1) are not the nights'; they are
    /// set aside, and `discardCausalLedger` is the opening's way to drop them.
    func testNewLoopNightsAttributeAtLeast95Percent() async throws {
        for seed: UInt64 in [42, 7, 913] {
            try await assertNightsAttributed(seed: seed)
        }
    }

    private func assertNightsAttributed(seed: UInt64) async throws {
        try await withAIOff {
            let context = try newContext()
            let game = try bootstrappedGame(seed: seed, loop: .today, in: context)
            XCTAssertTrue(game.isTodayLoop)
            let opening = game.causalLedger
            print("[CausalLedgerTests] seed \(seed): the bootstrap recorded \(opening.entries.count) changes, |change| \(opening.totalMagnitude(turn: game.turnNumber)), as \(Set(opening.entries.map(\.cause.label)).sorted())")
            let (turns, moved) = await runNights(game, nights: 3, context: context)

            // The nights' changes alone: the final ledger less the opening's.
            var ledger = game.causalLedger
            ledger.add(contentsOf: opening.entries.map {
                CausalEntry(turn: $0.turn, stat: $0.stat, delta: -$0.delta, cause: $0.cause)
            })
            var total = 0, attributed = 0
            for turn in turns {
                total += ledger.totalMagnitude(turn: turn)
                for entry in ledger.entries(turn: turn) where entry.cause.kind != .other {
                    attributed += abs(entry.delta)
                }
            }
            let share = total == 0 ? 1 : Double(attributed) / Double(total)
            print(String(format: "[CausalLedgerTests] seed %llu, 3 nights, turns %@: %d of %d |change| attributed (%.2f%%)",
                         seed, turns.map(String.init).joined(separator: ","), attributed, total, share * 100))
            for turn in turns {
                let top = ledger.topCauses(turn: turn, limit: 6, mergingNight: true)
                    .map { "\($0.cause.label) \($0.magnitude)" }.joined(separator: "; ")
                print("[CausalLedgerTests] turn \(turn) top causes: \(top)")
            }

            // Movement the ledger missed: net stat change minus the ledger's net.
            var recordedNet: [String: Int] = [:]
            for turn in turns {
                for entry in ledger.entries(turn: turn) { recordedNet[entry.stat, default: 0] += entry.delta }
            }
            let unrecorded = Self.ledgerStats.keys.sorted().compactMap { key -> String? in
                let gap = (moved[key] ?? 0) - (recordedNet[key] ?? 0)
                return gap == 0 ? nil : "\(key) \(gap > 0 ? "+" : "")\(gap)"
            }
            print("[CausalLedgerTests] net movement the ledger missed: \(unrecorded.isEmpty ? "none" : unrecorded.joined(separator: ", "))")

            XCTAssertGreaterThan(total, 0, "seed \(seed): three nights move something")
            XCTAssertGreaterThanOrEqual(share, 0.95, "seed \(seed): at least 95% of the night's |change| has a readable cause")
            XCTAssertEqual(unrecorded, [], "seed \(seed): the ledger explains every point the stats moved overnight")
            for entry in ledger.entries where entry.cause.kind == .night {
                XCTAssertNotNil(StepCauseLabels.Group(rawValue: entry.cause.label),
                                "night cause \(entry.cause.id) reads as a group label")
            }
            XCTAssertNotNil(game.variables[Game.causalLedgerKey], "the night writes the ledger")
            XCTAssertTrue(game.causalBuffer.isEmpty, "nothing is left unwritten after the night")
            XCTAssertTrue(game.causeStack.isEmpty, "every frame the night opened was closed")
        }
    }

    /// Two runs of one seed record the same ledger (no UUID in any cause).
    func testSameSeedRecordsTheSameLedger() async throws {
        try await withAIOff {
            var ledgers: [CausalLedger] = []
            for _ in 0..<2 {
                let context = try newContext()
                let game = try bootstrappedGame(seed: 7, loop: .today, in: context)
                _ = await runNights(game, nights: 2, context: context)
                ledgers.append(game.causalLedger)
            }
            XCTAssertFalse(ledgers[0].entries.isEmpty)
            XCTAssertEqual(ledgers[0], ledgers[1], "the same seed records the same ledger")
        }
    }

    // MARK: - The engines' wrappers

    /// A document consequence lands under the decision that caused it.
    func testConsequenceIsRecordedUnderItsDecision() throws {
        let game = try bareGame()
        game.turnNumber = 6
        let decision = GameEvent(turnNumber: 4, eventType: .decision, summary: "Approve the quotas")
        decision.decisionContext = "Grain Quotas"
        decision.details["documentId"] = "doc-1"
        decision.game = game
        game.events.append(decision)
        game.documentConsequences = [
            ScheduledConsequence(triggerTurn: 6, type: .bureaucraticBlowback, magnitude: 20,
                                 description: "The audit returns.", relatedDocumentId: "doc-1",
                                 statEffects: ["stability": -3]),
            ScheduledConsequence(triggerTurn: 6, type: .economicEffect, magnitude: 10,
                                 description: "Prices rise.", statEffects: ["treasury": -2]),
        ]
        _ = ConsequenceEngine.shared.processConsequences(game: game)

        let entries = game.causalLedger.entries
        XCTAssertEqual(entries.count, 2)
        XCTAssertTrue(entries.allSatisfy { $0.cause.kind == .consequence })
        XCTAssertEqual(entries.first { $0.stat == "stability" }?.cause.label,
                       "2 quarters after your decision on Grain Quotas")
        XCTAssertEqual(entries.first { $0.stat == "treasury" }?.cause.label, "An earlier decision")
        XCTAssertEqual(Set(entries.map(\.cause.id)),
                       ["consequence:decision:bureaucraticBlowback:6", "consequence:decision:economicEffect:6"],
                       "a consequence's id is built from stable keys, never its UUID")
    }

    private func rivalMove(of rival: GameCharacter, game: Game, deadline: Int,
                           counter successChance: Double = 2) -> RivalMove {
        RivalMove(
            rivalCharacterId: rival.id, rivalName: rival.name, kind: .factionWhisperCampaign,
            headline: "\(rival.name) is scheduling private meetings.", body: "",
            createdTurn: game.turnNumber - 1, deadlineTurn: deadline,
            pendingEffect: PendingEffect(stat: "eliteLoyalty", magnitude: -4),
            counterOptions: [RivalCounterOption(
                label: "[ISOLATE]", description: "",
                cost: CounterCost(actionPoints: 0, network: 0, treasury: 0),
                outcome: CounterOutcome(successChance: successChance,
                                        onSuccess: [StatDelta(stat: "standing", delta: 3)],
                                        onFailure: [StatDelta(stat: "standing", delta: -5)]))]
        )
    }

    /// A rival's expired move does its damage under the rival's name; a
    /// counter is recorded as the player's, failed or not.
    func testRivalMoveAndCounterAreRecordedUnderTheRival() throws {
        let game = try bootstrappedGame()
        let order = NomenklaturaService.shared.castOrder(game)
        let rival = try XCTUnwrap(game.primaryRival
            ?? game.characters.filter(\.isActive).min { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) })
        game.eliteLoyalty = 50
        game.standing = 50

        // Expiry, on the night's path (×1.5).
        let expired = rivalMove(of: rival, game: game, deadline: game.turnNumber - 1)
        game.activeRivalMoves = [expired]
        var count = game.causalLedger.entries.count
        RivalMoveGenerator.shared.processTurn(for: game)
        let damage = newEntries(game, since: count).filter { $0.cause.kind == .rivalMove }
        XCTAssertEqual(damage.map(\.cause.label), ["\(rival.name)'s whisper campaign"])
        XCTAssertEqual(damage.first?.stat, "eliteLoyalty")
        XCTAssertEqual(damage.first?.delta, -6, "−4 × 1.5")
        XCTAssertEqual(damage.first?.cause.actorId, rival.templateId)

        // A counter that works, and one that fails.
        count = game.causalLedger.entries.count
        let won = rivalMove(of: rival, game: game, deadline: game.turnNumber + 2, counter: 2)
        RivalMoveGenerator.shared.resolve(move: won, with: won.counterOptions[0], in: game)
        XCTAssertEqual(newEntries(game, since: count).map(\.cause.label), ["You countered \(rival.name)"])

        count = game.causalLedger.entries.count
        let lost = rivalMove(of: rival, game: game, deadline: game.turnNumber + 2, counter: -1)
        RivalMoveGenerator.shared.resolve(move: lost, with: lost.counterOptions[0], in: game)
        let failed = newEntries(game, since: count)
        XCTAssertEqual(failed.map(\.cause.label), ["Your counter to \(rival.name) failed"])
        XCTAssertEqual(failed.first?.delta, -5)
    }

    /// Sidelining a holder costs network under "You sidelined <name>".
    func testBoardMoveIsRecordedUnderTheMove() throws {
        let game = try bootstrappedGame()
        let service = NomenklaturaService.shared
        let order = service.castOrder(game)
        guard let target = service.vacantPosts(in: game, includeSidelining: true).first(where: \.isSidelining),
              let holder = game.characters
                .filter({ $0.isActive && (service.post(heldBy: $0, in: game).map { !$0.isSidelining } ?? false) })
                .min(by: { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }) else {
            throw XCTSkip("no vacant sidelining post or no serving holder at bootstrap")
        }
        game.network = 50
        game.actionPoints = 2
        let count = game.causalLedger.entries.count
        let result = service.kickUpstairs(holder, to: target.id, game: game)
        XCTAssertTrue(result.success, result.message)
        let entries = newEntries(game, since: count)
        XCTAssertFalse(entries.isEmpty)
        XCTAssertTrue(entries.allSatisfy { $0.cause.label == "You sidelined \(holder.name)" && $0.cause.kind == .board },
                      "\(entries.map(\.cause.label))")
        XCTAssertEqual(entries.first { $0.stat == "network" }?.delta, BalanceConfig.boardSidelineNetworkCost)
        XCTAssertEqual(entries.first?.cause.actorId, holder.templateId)
    }

    /// An event answer is recorded under the answer, unless the caller has
    /// already named it; a default is "Left unanswered: <title>".
    func testEventAnswerIsRecordedUnderTheAnswer() throws {
        let game = try bootstrappedGame()
        game.stability = 50
        var count = game.causalLedger.entries.count
        let answer = EventResponse(id: "test_answer", text: "Send the militia to the square.", effects: ["stability": 2])
        DynamicEventResponseService.shared.apply(answer, game: game)
        XCTAssertEqual(newEntries(game, since: count).map(\.cause.label), ["You answered: Send the militia to the square"])

        count = game.causalLedger.entries.count
        game.withCause(cause("You defended Stennar")) {
            DynamicEventResponseService.shared.apply(answer, game: game)
        }
        XCTAssertEqual(newEntries(game, since: count).map(\.cause.label), ["You defended Stennar"],
                       "the caller's cause names the answer")

        count = game.causalLedger.entries.count
        let quiet = EventResponse(id: "test_default", text: "Let it pass.", effects: ["stability": -1])
        let event = DynamicEvent(eventType: .urgentInterruption, priority: .normal, title: "Bread queue at the depot",
                                 briefText: "", turnGenerated: game.turnNumber, isUrgent: false,
                                 responseOptions: [quiet], defaultResponseId: "test_default")
        XCTAssertNotNil(DynamicEventResponseService.shared.applyDefaultResponse(for: event, game: game))
        XCTAssertEqual(newEntries(game, since: count).map(\.cause.label), ["Left unanswered: Bread queue at the depot"])
        XCTAssertEqual(newEntries(game, since: count).first?.cause.kind, .event)
    }

    /// A passed Committee item's effects are recorded under its title.
    func testCommitteeItemIsRecordedUnderItsTitle() throws {
        let game = try bootstrappedGame()
        game.foodSupply = 50
        game.stability = 50
        let passed = CommitteeAgendaItem(
            title: "Grain Reserve Release", description: "Open the strategic reserves.",
            category: .economic, priority: .important, sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber, effects: ["foodSupply": 7])
        let failed = CommitteeAgendaItem(
            title: "Border Levy", description: "", category: .economic, priority: .routine,
            sponsorId: nil, turnSubmitted: game.turnNumber, effects: ["stability": -4])
        func result(_ item: CommitteeAgendaItem, _ passed: Bool) -> SCMeetingVoteResult {
            SCMeetingVoteResult(item: item, passed: passed, votesFor: [], votesAgainst: [], abstentions: [],
                                playerInfluenceApplied: false)
        }
        let count = game.causalLedger.entries.count
        StandingCommitteeMeetingService.shared.completeMeeting(results: [result(passed, true), result(failed, false)],
                                                               game: game)
        let entries = newEntries(game, since: count)
        XCTAssertEqual(entries.first { $0.stat == "foodSupply" }?.cause.label, "The Standing Committee: Grain Reserve Release")
        XCTAssertFalse(entries.contains { $0.stat == "stability" && $0.cause.label.contains("Border Levy") },
                       "a defeated item changes nothing")
        XCTAssertTrue(entries.allSatisfy { $0.cause.kind == .decision })
        XCTAssertTrue(game.causeStack.isEmpty)
    }

    /// A crisis response's costs and effects are recorded under the answer.
    func testCrisisResponseIsRecordedUnderTheAnswer() throws {
        let game = try bootstrappedGame()
        game.actionPoints = 2
        let service = CrisisResponseService.shared
        let available = CrisisType.allCases.flatMap { service.availableOptions(for: $0, in: game) }
        guard let option = available.first(where: { $0.costTreasury > 0 })
                ?? available.first(where: { !$0.onSuccess.isEmpty && !$0.onFailure.isEmpty }) else {
            throw XCTSkip("no crisis response with a price or effects is available at bootstrap")
        }
        game.treasury = 60
        let count = game.causalLedger.entries.count
        _ = service.executeOption(option, in: game)
        let entries = newEntries(game, since: count)
        let label = "You answered the crisis: \(Cause.sentenceCase(option.crisisType.displayName))"
        XCTAssertFalse(entries.isEmpty, "\(option.id) moved something")
        XCTAssertTrue(entries.allSatisfy { $0.cause.label == label }, "\(entries.map(\.cause.label))")
        XCTAssertTrue(game.causeStack.isEmpty)
    }
}
