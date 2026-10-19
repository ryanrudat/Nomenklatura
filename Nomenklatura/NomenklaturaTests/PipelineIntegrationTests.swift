//
//  PipelineIntegrationTests.swift
//  NomenklaturaTests
//
//  The turn pipeline around the control state (design §8.2, §8.5): the seven
//  inserted steps run in slot order with their fixed names; a save
//  interrupted on layout "2" resumes under layout "3" without running the
//  inserted steps; and the double-counting rules of 8.2.5 hold — conditions
//  reach the public number only through processSociety, no new step touches
//  the treasury, applyStatDrift leaves popularSupport alone, and the opening
//  treasury path is today's (the Stability levy, R6).
//
//  Each message says what §8.2.5 expects. The food cases mark the
//  harvest-failure crisis as already under way: its onset is an event (a
//  fading public shock, §2.5), its ongoing tick is the condition.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class PipelineIntegrationTests: XCTestCase {

    /// The six control steps of slots 19a–19f, in slot order (8.2.1). The
    /// seventh inserted step is the texture step, slot 34a.
    static let controlSteps = ["processSurveillance", "processThoughtWork", "processSocialCredit",
                               "processTechFirms", "processControlTech", "processSociety"]
    static let textureStep = "generateGridTexture"

    // MARK: - Fixtures

    /// The in-memory stores the test's games live in. A SwiftData model is
    /// destroyed with its container, so each test keeps its containers
    /// until its body has finished; tearDown releases them, because XCTest
    /// keeps every test-case instance alive for the whole run.
    private var containers: [ModelContainer] = []

    override func tearDown() async throws {
        containers.removeAll()
    }

    private func newContext() throws -> ModelContext {
        let container = try SimulationFixtures.makeContainer()
        containers.append(container)
        return container.mainContext
    }

    private func freshGame(seed: UInt64 = 42, tag: String = "pipeline") throws -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "\(tag)_\(seed)", factionId: "old_guard",
            modelContext: try newContext(), generateCodexWelcome: false, rngSeed: seed
        )
    }

    private func bareGame(seed: UInt64 = 42, in context: ModelContext) -> Game {
        let game = Game(campaignId: "pipeline_bare_\(seed)")
        game.variables["rng_seed"] = String(seed)
        context.insert(game)
        return game
    }

    /// GameEngine.swift's text, located from this file (the step order is a
    /// property of the source, and `runStep` is private).
    private func gameEngineSource() throws -> String {
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let url = testsDir.deletingLastPathComponent()
            .appendingPathComponent("Nomenklatura/Services/GameEngine.swift")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// Source text with its `//` comments removed, so a check on code is not
    /// fooled by a comment that names what the code no longer does.
    private func strippingComments(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
            guard let range = line.range(of: "//") else { return line }
            return line[..<range.lowerBound]
        }.joined(separator: "\n")
    }

    /// The `runStep("…")` names of `endTurnUpdates`, in file order.
    private func endTurnStepNames() throws -> [String] {
        let source = try gameEngineSource()
        guard let start = source.range(of: "func endTurnUpdates(game: Game, ladder: [LadderPosition], recordHistory: Bool = true)"),
              let end = source.range(of: "// MARK: - Turn pipeline scaffolding", range: start.upperBound..<source.endIndex) else {
            XCTFail("endTurnUpdates or the scaffolding mark was not found in GameEngine.swift")
            return []
        }
        let text = strippingComments(String(source[start.upperBound..<end.lowerBound]))
        let pattern = try NSRegularExpression(pattern: #"runStep(?:Async)?\("([A-Za-z0-9_]+)"\)"#)
        return pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    // MARK: - Step order and names (8.2.1)

    /// The six control steps follow recordEconomyTreasuryDelta in slot order
    /// (19a–19f) and precede processPoliticalAI; processSociety runs before
    /// processRegionalDynamics; generateGridTexture (34a) follows
    /// processAchievementChecks and precedes the history record.
    func testStepOrderAndNames() throws {
        let names = try endTurnStepNames()
        XCTAssertFalse(names.isEmpty, "endTurnUpdates has runStep calls")
        XCTAssertEqual(Set(names).count, names.count, "8.2.1: every pipeline step has its own name (duplicates: \(names))")
        guard let bracket = names.firstIndex(of: "recordEconomyTreasuryDelta") else {
            return XCTFail("8.2.1: recordEconomyTreasuryDelta (slot 19) is missing from endTurnUpdates")
        }
        XCTAssertEqual(names[safe: bracket - 2], "processEconomicSystem", "8.2.1: slot 17 processEconomicSystem precedes the feedback and the bracket")
        XCTAssertEqual(names[safe: bracket - 1], "applyEconomicPoliticalFeedback", "8.2.1: slot 18 applyEconomicPoliticalFeedback sits right before the bracket")
        let afterBracket = Array(names[(bracket + 1)...].prefix(Self.controlSteps.count))
        XCTAssertEqual(afterBracket, Self.controlSteps,
                       "8.2.1: slots 19a–19f must follow recordEconomyTreasuryDelta in order; found \(afterBracket)")
        XCTAssertEqual(names[safe: bracket + Self.controlSteps.count + 1], "processPoliticalAI",
                       "8.2.1: processPoliticalAI (slot 20) follows processSociety")

        let society = names.firstIndex(of: "processSociety")
        let regional = names.firstIndex(of: "processRegionalDynamics")
        XCTAssertNotNil(regional, "processRegionalDynamics (slot 30) is in endTurnUpdates")
        if let society, let regional {
            XCTAssertLessThan(society, regional, "spine 0.7: processSociety runs before processRegionalDynamics, which reads its card candidates")
        }

        let texture = names.firstIndex(of: Self.textureStep)
        let achievements = names.firstIndex(of: "processAchievementChecks")
        XCTAssertNotNil(texture, "8.2.1: generateGridTexture (slot 34a) is in endTurnUpdates")
        if let texture, let achievements {
            XCTAssertGreaterThan(texture, achievements, "8.2.1: generateGridTexture follows processAchievementChecks")
        }
        if let texture, let history = names.firstIndex(of: "recordAllStatHistory") {
            XCTAssertLessThan(texture, history, "8.2.1: generateGridTexture runs inside endTurnUpdates, before the history record")
        }

        // The layout table names the same steps.
        XCTAssertEqual(GameEngine.stepsInserted(after: "2").subtracting(GameEngine.stepsInserted(after: "3")),
                       Set(Self.controlSteps + [Self.textureStep]),
                       "8.2.2: layout \"3\" inserted exactly the seven control-state steps")
        XCTAssertEqual(GameEngine.stepsInserted(after: "3"), ["advanceStorylines"],
                       "core-loop step 1: layout \"4\" inserted exactly the storyline step")
        XCTAssertTrue(GameEngine.stepsInserted(after: "4").isEmpty, "nothing is inserted after layout \"4\"")
        XCTAssertTrue(GameEngine.stepsInserted(after: nil).isSuperset(of: Set(Self.controlSteps + [Self.textureStep, "processNomenklatura"])),
                      "8.2.2: a save from the first layout skips every inserted step")
    }

    // MARK: - Resume safety (8.2.2)

    /// A game saved mid-turn on layout "2" (processPoliticalAI done) resumes
    /// under layout "3": the inserted steps at positions it already passed
    /// are skipped, so processSociety never runs this turn; the save then
    /// carries layout "3". A step that ran leaves one `realHistory` entry
    /// (the core's bookkeeping), so its absence is the proof.
    func testLayoutThreeResumeSkipsTheInsertedSteps() async throws {
        let names = try endTurnStepNames()
        guard let bracket = names.firstIndex(of: "recordEconomyTreasuryDelta") else {
            return XCTFail("recordEconomyTreasuryDelta is missing")
        }
        // endTurnUpdatesWithContext counts processBureauOperations first; under
        // layout "2" processPoliticalAI sat right after the bracket.
        let completedUnderLayoutTwo = 1 + (bracket + 1) + 1

        let context = try newContext()
        let resumed = bareGame(seed: 5, in: context)
        resumed.variables["pipeline_in_flight"] = "1"
        resumed.variables["pipeline_layout"] = "2"
        resumed.setIntVariable("pipeline_completed_steps", completedUnderLayoutTwo)
        XCTAssertNil(resumed.variables[SocietyService.stateKey], "a bare Game starts without society_state")

        await GameEngine.shared.endTurnUpdatesWithContext(game: resumed, ladder: [], context: context)
        GameEngine.shared.completeTurnPipeline(game: resumed)

        let resumedHistory = resumed.variables[SocietyService.stateKey] == nil
            ? 0 : SocietyService.shared.state(in: resumed).realHistory.count
        XCTAssertEqual(resumedHistory, 0,
                       "8.2.2: a layout-\"2\" resume past the bracket must skip processSociety (an inserted step at a position the saved count already passed); society recorded \(resumedHistory) step(s)")
        XCTAssertEqual(resumed.variables["pipeline_layout"], "4", "8.2.2: the resumed save carries the current layout")

        // Control: the same bare game run from the start reaches processSociety.
        let fresh = bareGame(seed: 5, in: context)
        await GameEngine.shared.endTurnUpdatesWithContext(game: fresh, ladder: [], context: context)
        GameEngine.shared.completeTurnPipeline(game: fresh)
        XCTAssertNotNil(fresh.variables[SocietyService.stateKey],
                        "control: a turn run from the start reaches processSociety, which seeds society_state lazily (§2.10 \"One model\")")
        XCTAssertEqual(SocietyService.shared.state(in: fresh).realHistory.count, 1,
                       "control: one processSociety step records one realHistory entry")
    }

    // MARK: - Double counting (8.2.5)

    /// Rule 1: with society on, a severe food shortage changes popularSupport
    /// only through processSociety (grievance → real → expressed), never as a
    /// direct write such as applyEconomicPoliticalFeedback's food term or the
    /// harvest-failure crisis's ongoing tick. Every direct write is folded
    /// into `publicShock` at the next society step, so a shortage that wrote
    /// the stat would show there.
    func testFoodShortageMovesThePublicNumberOnlyThroughProcessSociety() throws {
        let fed = try freshGame(seed: 42, tag: "fed")
        let starved = try freshGame(seed: 42, tag: "starved")
        starved.foodSupply = 10
        // foodSupply ≤ 30 is also the harvest-failure crisis
        // (checkForEconomicCrisis). Its onset (popularSupport −15) is an
        // event, which §2.5 keeps as a fading shock; the tick it repeats every
        // turn the food stays low is the condition. Mark the crisis as already
        // under way on both games (the fed game's flag clears at once, its
        // condition being false), so the case measures the condition only.
        let harvestFailureKey = "economic_crisis_active_\(EconomicCrisisType.harvestFailure.rawValue)"
        for game in [fed, starved] { game.setIntVariable(harvestFailureKey, 1) }
        let ladder: [LadderPosition] = []
        GameEngine.shared.endTurnUpdates(game: fed, ladder: ladder, recordHistory: true)
        GameEngine.shared.endTurnUpdates(game: starved, ladder: ladder, recordHistory: true)

        XCTAssertEqual(starved.popularSupport, fed.popularSupport, accuracy: 1,
                       "8.2.5 rule 1: a severe food shortage (foodSupply 10) must not move popularSupport on the turn it bites (fed \(fed.popularSupport), starved \(starved.popularSupport)); it reaches the public number only through society's lag, never as a direct write (applyEconomicPoliticalFeedback's −3, or the harvest-failure crisis's ongoing tick −15/\(BalanceConfig.crisisOngoingTickDivisor) a turn)")

        // A second turn folds the first turn's direct writes into the shock.
        for game in [fed, starved] { game.turnNumber += 1 }
        starved.foodSupply = min(starved.foodSupply, 10)
        GameEngine.shared.endTurnUpdates(game: fed, ladder: ladder, recordHistory: true)
        GameEngine.shared.endTurnUpdates(game: starved, ladder: ladder, recordHistory: true)
        let fedShock = SocietyService.shared.state(in: fed).publicShock
        let starvedShock = SocietyService.shared.state(in: starved).publicShock
        XCTAssertEqual(starvedShock, fedShock, accuracy: 1,
                       "8.2.5 rule 1: the shortage must add nothing to publicShock (the ledger of other systems' direct writes): fed \(fedShock), starved \(starvedShock)")
        XCTAssertLessThan(SocietyService.shared.nationalReal(SocietyService.shared.state(in: starved)),
                          SocietyService.shared.nationalReal(SocietyService.shared.state(in: fed)),
                          "8.2.5 rule 1: the shortage must reach society as grievance, lowering national real support (fed \(SocietyService.shared.nationalReal(SocietyService.shared.state(in: fed))), starved \(SocietyService.shared.nationalReal(SocietyService.shared.state(in: starved))))")
    }

    /// Rule 2: processSociety writes the final public number,
    /// clamp(round(expressedNat + publicShock)), after folding the writes it
    /// did not make into publicShock.
    func testProcessSocietyWritesThePublicNumberFromExpressedSupportAndTheShock() throws {
        let game = try freshGame(tag: "ledger")
        game.applyStat("popularSupport", change: -8)          // another system's event
        SocietyService.shared.processTurn(game: game)
        let state = SocietyService.shared.state(in: game)
        XCTAssertEqual(game.popularSupport, state.lastPublicWritten,
                       "8.2.5 rule 2: processSociety records what it wrote (popularSupport \(game.popularSupport), lastPublicWritten \(state.lastPublicWritten))")
        let expected = max(0, min(100, Int((SocietyService.shared.nationalExpressed(state) + state.publicShock).rounded())))
        XCTAssertEqual(game.popularSupport, expected,
                       "8.2.5 rule 2: popularSupport = clamp(round(expressedNat + publicShock)) = \(expected), got \(game.popularSupport)")
        XCTAssertLessThan(state.publicShock, -6,
                          "8.2.5 rule 2: the −8 written outside the step must be folded into publicShock (then fade 10% a turn); publicShock is \(state.publicShock)")
    }

    /// Rule 5 / R5: the society step writes no treasury (its flows are
    /// charged inside processEconomy a turn later), so nothing after the
    /// bracket can touch the surplus streak. The other five inserted steps
    /// are no-ops until P2–P6, so processSociety is the one to snapshot.
    func testNoNewStepChangesTheTreasury() throws {
        let game = try freshGame(tag: "treasury")
        game.turnNumber = 5
        for _ in 0..<4 {
            let treasury = game.treasury
            let streak = game.consecutiveSurplusTurns
            let delta = game.variables["last_economy_treasury_delta"]
            SocietyService.shared.processTurn(game: game)
            XCTAssertEqual(game.treasury, treasury, "R5: processSociety wrote treasury on turn \(game.turnNumber) (\(treasury) → \(game.treasury)); its flows belong in processEconomy's bracket")
            XCTAssertEqual(game.consecutiveSurplusTurns, streak, "R5: processSociety must not touch the surplus streak (turn \(game.turnNumber))")
            XCTAssertEqual(game.variables["last_economy_treasury_delta"], delta, "R5: processSociety must not touch the bracket's recorded delta (turn \(game.turnNumber))")
            XCTAssertNil(SocietyService.shared.state(in: game).statCarry.values["treasury"],
                         "§2.6: the society carry holds no treasury (turn \(game.turnNumber))")
            game.turnNumber += 1
        }
    }

    /// Rule 2: applyStatDrift skips popularSupport and keeps stability.
    func testApplyStatDriftLeavesPopularSupportAlone() throws {
        let source = try gameEngineSource()
        guard let start = source.range(of: "private func applyStatDrift(game: Game)") else {
            return XCTFail("applyStatDrift was not found in GameEngine.swift")
        }
        let tail = source[start.upperBound...]
        let end = tail.range(of: "private func ")?.lowerBound ?? tail.endIndex
        let body = strippingComments(String(tail[..<end]))
        XCTAssertTrue(body.contains("\"stability\""), "8.2.5 rule 2: applyStatDrift keeps drifting stability")
        XCTAssertFalse(body.contains("\"popularSupport\""),
                       "8.2.5 rule 2 / §2.5: applyStatDrift must skip popularSupport, which processSociety alone writes (the public number follows expressed support; a drift would count conditions twice)")
    }

    // MARK: - The opening budget (R6, 8.2.6)

    /// The pre-redesign economy path, recorded first as §8.5 asks: seed 42,
    /// five DoNothing turns, measured at 860ee3e with the society step still
    /// a stub. Each entry is the opening treasury (55) plus the economy
    /// bracket's cumulative change (`last_economy_treasury_delta`, +1 +1 +1
    /// +1 +2). The raw treasury of the same run was 56, 58, 21, 19, 26: the
    /// turn-3 fall of 37 is a non-economy event outside the bracket, and the
    /// society step's new draws move such events to other turns, so the raw
    /// series cannot carry a ±1 check.
    static let preRedesignEconomyPath: [Int] = [56, 57, 58, 59, 61]

    /// R6 / 8.2.6: the inherited Stability levy pays the opening bill, so the
    /// control-state lines step 2c″ charges net to zero every DoNothing turn
    /// (no capital flight at seed 42; welfare at level 2 costs nothing
    /// extra), and the economy bracket runs as today's.
    ///
    /// Updated at the P1 integration: the bracket is compared with the
    /// pre-redesign run on turns 1–4 only. The bracket is not independent of
    /// the non-economy events: GDP growth reads the raw treasury's level
    /// (≤ 35 −1, ≤ 20 −2, ≥ 60 +1) and industrial output, so once the society
    /// step's draws move the −37 event (the raw treasury now runs 56, 43, 44,
    /// 45, 49 instead of 56, 58, 21, 19, 26), turn 5's GDP and base revenue
    /// differ (+4 instead of +2) with the control-state lines still netting
    /// zero. The levy contract itself is checked directly, every turn.
    func testOpeningTreasuryOverFiveDoNothingTurnsMatchesThePreRedesignRun() async throws {
        var opening: Int?
        var path: [Int] = []
        var controlNet: [Int] = []
        var welfareCarry: [String?] = []
        let result = try await SimulationRunner().run(
            seed: 42, strategy: DoNothingStrategy(), maxTurns: 5,
            setup: { game in opening = game.treasury },
            observe: { game in
                let previous = path.last ?? opening ?? game.treasury
                path.append(previous + game.intVariable("last_economy_treasury_delta"))
                // "turn:maintenance:levy:capitalFlight", this turn's 2c″ charge.
                let parts = (game.variables[EconomyService.controlLinesChargedKey] ?? "")
                    .split(separator: ":").compactMap { Int($0) }
                if parts.count == 4, parts[0] == game.turnNumber {
                    controlNet.append(parts[2] - parts[1] - parts[3])
                } else {
                    controlNet.append(Int.min)
                }
                welfareCarry.append(game.variables["society_welfare_carry"])
            }
        )
        print("=== opening economy path (DoNothing, seed 42, 5 turns): \(path), raw treasury \(result.curves["treasury"] ?? []), control-state net \(controlNet) ===")
        XCTAssertEqual(opening, 55, "the campaign opens with treasury 55 (§2.3's stress indices assume it)")
        XCTAssertEqual(path.count, Self.preRedesignEconomyPath.count, "five turns were played: \(path)")
        for (turn, net) in controlNet.enumerated() {
            XCTAssertEqual(net, 0, "R6 / 8.2.6: on DoNothing turn \(turn + 1) the Stability levy must pay the opening bill exactly (levy − maintenance − capital flight = \(net == Int.min ? "not charged" : String(net)))")
        }
        for (turn, carry) in welfareCarry.enumerated() {
            XCTAssertEqual(Double(carry ?? "0") ?? 0, 0, accuracy: 0.001, "§2.9: welfare level 2 costs nothing beyond today's social programs line (turn \(turn + 1))")
        }
        for (turn, (now, then)) in zip(path.prefix(4), Self.preRedesignEconomyPath.prefix(4)).enumerated() {
            XCTAssertEqual(now, then, accuracy: 1,
                           "R6 / 8.2.6: the opening treasury path through the economy bracket must be today's within ±1 (turn \(turn + 1): pre-redesign \(then), now \(now)). Path now \(path), then \(Self.preRedesignEconomyPath)")
        }
    }

    // MARK: - Consequences carry their cause (core-loop redesign, step 0)

    /// A delayed document consequence used to move stats and say nothing.
    /// It now logs a consequence event that says how long after which
    /// decision it came and what it changed, linked to that decision so the
    /// journal's decision card and the overnight digest can show it.
    func testAFiredDocumentConsequenceNamesItsDecisionAndWhatItChanged() throws {
        let game = try freshGame(tag: "consequence_cause")
        game.turnNumber = 5
        let documentId = UUID().uuidString
        let decision = GameEvent(turnNumber: 3, eventType: .decision, summary: "Authorize the operation")
        decision.decisionContext = "Border Sweep in the March"
        decision.details["documentId"] = documentId
        decision.game = game
        game.events.append(decision)
        game.scheduleDocumentConsequence(ScheduledConsequence(
            triggerTurn: 5, type: .operationalSuccess, magnitude: 30,
            description: "The operation authorized in 'Border Sweep in the March' has achieved its objectives.",
            relatedDocumentId: documentId, relatedOptionId: "A",
            statEffects: ["militaryLoyalty": 5, "stability": 3]
        ))

        let fired = ConsequenceEngine.shared.processConsequences(game: game)
        XCTAssertEqual(fired.count, 1, "the scheduled consequence fires on its turn")
        let logged = try XCTUnwrap(game.events.first { $0.isConsequence && $0.sourceDecisionId == decision.id.uuidString },
                                   "a fired consequence logs an event linked to the decision that caused it")
        XCTAssertTrue(logged.summary.hasPrefix("2 quarters after your decision: "),
                      "the log says how long after the decision it came (got \(logged.summary))")
        XCTAssertTrue(logged.summary.contains("Military Loyalty +5") || logged.summary.contains("Military loyalty +5"),
                      "the log says what it changed, in words (got \(logged.summary))")
        XCTAssertTrue(logged.summary.contains("Stability +3"), "every change is listed (got \(logged.summary))")
        XCTAssertGreaterThanOrEqual(logged.importance, 5, "important enough for the overnight digest")
        XCTAssertNotEqual(logged.currentEventType, .decision, "a consequence is not filtered out of the digest as one of the player's own actions")
        XCTAssertTrue(decision.linkedEventIds.contains(logged.id.uuidString), "the decision lists its consequence")
    }

}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
