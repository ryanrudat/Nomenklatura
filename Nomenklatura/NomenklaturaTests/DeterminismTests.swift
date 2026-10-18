//
//  DeterminismTests.swift
//  NomenklaturaTests
//
//  Asserts that two Game instances seeded with the same RNG seed produce
//  identical stat outcomes when driven through 50 turns of `endTurnUpdates`.
//  Closes the determinism gap so player bug reports become reproducible
//  given a save's seed and tests can assert exact stat values rather than
//  just "no exception thrown."
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class DeterminismTests: XCTestCase {

    private static let schemaTypes: [any PersistentModel.Type] = [
        Game.self,
        GameCharacter.self,
        GameFaction.self,
        GameEvent.self,
        Policy.self,
        PositionHolder.self,
        SuccessionRelationship.self,
        PurgeCampaign.self,
        UnlockedAchievement.self,
        Region.self,
        ForeignCountry.self,
        Law.self,
        PositionOffer.self,
        TradeAgreement.self,
        NPCRelationship.self,
        CongressSession.self,
        WorldEventRecord.self,
        HistoricalSession.self
    ]

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(Self.schemaTypes)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// Build a fresh Game with an explicit RNG seed so the same seed drives
    /// the same outcomes regardless of `replaySeed` UUID generation.
    private func makeGame(seed: UInt64, in context: ModelContext) -> Game {
        let game = Game(campaignId: "determinism_test_\(seed)")
        game.variables["rng_seed"] = String(seed)
        context.insert(game)
        return game
    }

    /// Two games with the same RNG seed must produce identical stat trajectories
    /// over 50 turns. This is the central determinism contract.
    ///
    /// NOTE: passes today because GameEngine drives the dominant random source
    /// inside the turn pipeline. Will need expansion when EconomyService et al.
    /// are migrated — those services currently still touch the system PRNG, so
    /// any outcome divergence after that migration would surface here first.
    func testSameSeedProducesIdenticalOutcomes() throws {
        // Run 1: seed=42, 50 turns
        let container1 = try makeContainer()
        let context1 = ModelContext(container1)
        let game1 = makeGame(seed: 42, in: context1)
        let ladder: [LadderPosition] = []
        for _ in 0..<50 {
            GameEngine.shared.endTurnUpdates(game: game1, ladder: ladder, recordHistory: true)
            game1.turnNumber += 1
        }
        let snapshot1 = (
            stability: game1.stability,
            popularSupport: game1.popularSupport,
            treasury: game1.treasury,
            turnNumber: game1.turnNumber,
            militaryLoyalty: game1.militaryLoyalty,
            eliteLoyalty: game1.eliteLoyalty,
            rivalThreat: game1.rivalThreat,
            patronFavor: game1.patronFavor,
            internationalStanding: game1.internationalStanding
        )

        // Run 2: fresh container/game, same seed, same number of turns
        let container2 = try makeContainer()
        let context2 = ModelContext(container2)
        let game2 = makeGame(seed: 42, in: context2)
        for _ in 0..<50 {
            GameEngine.shared.endTurnUpdates(game: game2, ladder: ladder, recordHistory: true)
            game2.turnNumber += 1
        }
        let snapshot2 = (
            stability: game2.stability,
            popularSupport: game2.popularSupport,
            treasury: game2.treasury,
            turnNumber: game2.turnNumber,
            militaryLoyalty: game2.militaryLoyalty,
            eliteLoyalty: game2.eliteLoyalty,
            rivalThreat: game2.rivalThreat,
            patronFavor: game2.patronFavor,
            internationalStanding: game2.internationalStanding
        )

        XCTAssertEqual(snapshot1.turnNumber, snapshot2.turnNumber, "turnNumber diverged")
        XCTAssertEqual(snapshot1.stability, snapshot2.stability, "stability diverged")
        XCTAssertEqual(snapshot1.popularSupport, snapshot2.popularSupport, "popularSupport diverged")
        XCTAssertEqual(snapshot1.treasury, snapshot2.treasury, "treasury diverged")
        XCTAssertEqual(snapshot1.militaryLoyalty, snapshot2.militaryLoyalty, "militaryLoyalty diverged")
        XCTAssertEqual(snapshot1.eliteLoyalty, snapshot2.eliteLoyalty, "eliteLoyalty diverged")
        XCTAssertEqual(snapshot1.rivalThreat, snapshot2.rivalThreat, "rivalThreat diverged")
        XCTAssertEqual(snapshot1.patronFavor, snapshot2.patronFavor, "patronFavor diverged")
        XCTAssertEqual(snapshot1.internationalStanding, snapshot2.internationalStanding, "internationalStanding diverged")
    }

    /// Sanity-check the underlying SeededRNG primitive: same seed -> same stream.
    /// This guards against future regressions to SplitMix64 itself.
    func testSeededRNGPrimitiveIsDeterministic() {
        var rngA = SeededRNG(seed: 0xDEADBEEF)
        var rngB = SeededRNG(seed: 0xDEADBEEF)

        // 1000 draws is more than the turn pipeline burns in 50 turns; if the
        // primitive breaks, this test catches it before testSameSeedProducesIdenticalOutcomes
        // does — diagnostics are clearer here.
        for _ in 0..<1000 {
            XCTAssertEqual(rngA.next(), rngB.next(), "SeededRNG diverged between identically-seeded instances")
        }
    }

    /// Different seeds must yield different streams (sanity-check the seed
    /// actually matters — would catch an accidental "ignore seed" regression).
    func testDifferentSeedsDiverge() {
        var rngA = SeededRNG(seed: 1)
        var rngB = SeededRNG(seed: 2)

        // The first draw alone will diverge for SplitMix64; we just need any
        // pair-of-draws not to match.
        XCTAssertNotEqual(rngA.next(), rngB.next(), "Different seeds produced identical first draws — seed is being ignored")
    }

    /// Wave 4 (cross-service): the previous test (testSameSeedProducesIdenticalOutcomes)
    /// passes today largely because GameEngine drives the dominant random source.
    /// After Wave 4 migrated ~30 game-state-mutating services from system PRNG to
    /// `game.rng`, deeper turn-counts should still produce byte-identical stats.
    ///
    /// 100 turns is long enough to exercise EconomyService, PoliticalAIService,
    /// InternationalEventService, RegionSecessionService, IntelligenceLeakService,
    /// MemoryIntegrationService, AmbientActivityService, NPCLifeEventsService,
    /// WorldSimulationService, GoalDrivenAgencyService, NPCWorldActionService,
    /// StandingCommitteeMeetingService, and PositionOfferService — every service in
    /// the basic `endTurnUpdates` pipeline that mutates game state.
    ///
    /// If this fails, a service is still touching the system PRNG inside the turn
    /// pipeline. Bisect by skipping individual `runStep` calls in GameEngine, or by
    /// grepping for `.random(in:` / `.randomElement()` (without `using: &rng`) in
    /// the call graph below `endTurnUpdates`.
    func testCrossServiceDeterminismOver100Turns() throws {
        let container1 = try makeContainer()
        let context1 = ModelContext(container1)
        let game1 = makeGame(seed: 12345, in: context1)
        let ladder: [LadderPosition] = []
        for _ in 0..<100 {
            GameEngine.shared.endTurnUpdates(game: game1, ladder: ladder, recordHistory: true)
            game1.turnNumber += 1
        }
        let snapshot1: [Int] = [
            game1.stability,
            game1.popularSupport,
            game1.militaryLoyalty,
            game1.eliteLoyalty,
            game1.internationalStanding,
            game1.treasury,
            game1.industrialOutput,
            game1.foodSupply,
            game1.gdpIndex,
            game1.turnNumber
        ]

        let container2 = try makeContainer()
        let context2 = ModelContext(container2)
        let game2 = makeGame(seed: 12345, in: context2)
        for _ in 0..<100 {
            GameEngine.shared.endTurnUpdates(game: game2, ladder: ladder, recordHistory: true)
            game2.turnNumber += 1
        }
        let snapshot2: [Int] = [
            game2.stability,
            game2.popularSupport,
            game2.militaryLoyalty,
            game2.eliteLoyalty,
            game2.internationalStanding,
            game2.treasury,
            game2.industrialOutput,
            game2.foodSupply,
            game2.gdpIndex,
            game2.turnNumber
        ]

        XCTAssertEqual(
            snapshot1,
            snapshot2,
            "After Wave 4 service RNG migration, two 100-turn runs from seed 12345 must produce identical stats. " +
            "snapshot1=\(snapshot1) snapshot2=\(snapshot2)"
        )
    }

    /// Character ids are fresh UUIDs in every game, so two runs of one seed
    /// name the same people differently, and a JSON dictionary keyed by
    /// them sorts differently. Replace each character's UUID by its cast
    /// template, any other UUID (a contact) by its order of first
    /// appearance, then re-serialize with sorted keys, so equal structure
    /// compares equal.
    private static func canonicalIds(_ raw: String, game: Game) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}") else { return raw }
        var names: [String: String] = [:]
        for character in game.characters {
            // A generated contact's template can itself be a UUID: name it.
            let template = character.templateId
            let stable = regex.firstMatch(in: template, range: NSRange(template.startIndex..., in: template)) == nil
            names[character.id.uuidString.uppercased()] = stable ? "char:\(template)" : "char:name:\(character.name)"
        }
        var others: [String: Int] = [:]
        var result = ""
        var cursor = raw.startIndex
        for match in regex.matches(in: raw, range: NSRange(raw.startIndex..., in: raw)) {
            guard let range = Range(match.range, in: raw) else { continue }
            result += raw[cursor..<range.lowerBound]
            let id = String(raw[range]).uppercased()
            if let name = names[id] {
                result += name
            } else {
                let index = others[id] ?? others.count
                others[id] = index
                result += "id#\(index)"
            }
            cursor = range.upperBound
        }
        result += raw[cursor...]
        guard let data = result.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let canonical = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .fragmentsAllowed]),
              let text = String(data: canonical, encoding: .utf8) else { return result }
        return text
    }

    /// §8.5 / 8.2.7: the same seed gives byte-identical control-state keys
    /// after 40 turns of GreedyControl, the strategy that exercises the
    /// society levers, the Grid and the Square. (P2–P5 add their keys to the
    /// list as their services land.)
    func testGreedyControlIsDeterministicOverFortyTurns() async throws {
        let keys = ["society_state", "rng_seed", "grid_directive_points", "nomenklatura_board",
                    "society_levers", "end_kind"]
        var finals: [[String?]] = []
        for _ in 0..<2 {
            var final: [String?] = []
            _ = try await SimulationRunner().run(seed: 11, strategy: GreedyControlStrategy(), maxTurns: 40,
                                                 observe: { game in final = keys.map { key in game.variables[key].map { Self.canonicalIds($0, game: game) } } })
            finals.append(final)
        }
        XCTAssertFalse(finals[0].isEmpty, "the observer ran")
        XCTAssertNotNil(finals[0].first ?? nil, "8.2.7: the society state exists after the run")
        XCTAssertEqual(finals[0], finals[1], "8.2.7: same seed, same GreedyControl run (keys \(keys))")
    }
}
