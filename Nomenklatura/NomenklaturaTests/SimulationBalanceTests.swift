//
//  SimulationBalanceTests.swift
//  NomenklaturaTests
//
//  Full-game balance assertions on top of SimulationHarness. Every test
//  plays complete games through the real TurnCoordinator/GameEngine path
//  with AI off and a pinned seed, then asserts on the resulting stat
//  trajectories. Trajectories are printed as CSV evidence — when an
//  assertion here fails, the engine is misbehaving; fix the engine,
//  don't loosen the assertion.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class SimulationBalanceTests: XCTestCase {

    private func dump(_ result: SimulationResult) {
        print("=== sim strategy=\(result.strategyName) seed=\(result.seed) turns=\(result.turnsPlayed) end=\(result.endReason ?? "survived") status=\(result.endStatus ?? "-") ===")
        print(result.csv())
    }

    // MARK: - Determinism

    /// Same seed + same strategy twice → bit-identical stat trajectories.
    /// This is the contract everything else in the harness rests on.
    func testFullGameDeterminism() async throws {
        let first = try await SimulationRunner().run(seed: 42, strategy: GreedyStrategy(), maxTurns: 25)
        let second = try await SimulationRunner().run(seed: 42, strategy: GreedyStrategy(), maxTurns: 25)

        XCTAssertEqual(first.turnsPlayed, second.turnsPlayed, "run length diverged")
        XCTAssertEqual(first.endReason, second.endReason, "end reason diverged")
        for stat in SimulationRunner.trackedStats {
            XCTAssertEqual(first.curves[stat], second.curves[stat], "trajectory diverged for \(stat)")
        }
        if first.curves != second.curves {
            dump(first)
            dump(second)
        }
    }

    /// Different seeds must actually produce different games — otherwise the
    /// seed isn't reaching the simulation and determinism is vacuous.
    func testSeedsProduceDistinctRuns() async throws {
        let a = try await SimulationRunner().run(seed: 1, strategy: RandomStrategy(), maxTurns: 15)
        let b = try await SimulationRunner().run(seed: 2, strategy: RandomStrategy(), maxTurns: 15)
        XCTAssertNotEqual(a.curves, b.curves, "seeds 1 and 2 produced identical games — seed plumbing is broken")
    }

    // MARK: - Invariants

    /// Every tracked stat stays clamped to 0...100 across a full active game.
    func testStatsStayClampedOverFullGame() async throws {
        let result = try await SimulationRunner().run(seed: 7, strategy: RandomStrategy(), maxTurns: 40)
        for (stat, curve) in result.curves where SimulationRunner.percentStats.contains(stat) {
            for (i, value) in curve.enumerated() {
                XCTAssertTrue((0...100).contains(value), "\(stat) left 0...100 on turn \(i + 1): \(value)")
            }
        }
        dump(result)
    }

    /// Multiple seeds, active random play: full games complete without
    /// crashing, and flailing isn't instant death (every seed clears turn 5).
    func testRandomPlayAcrossSeeds() async throws {
        for seed: UInt64 in [7, 11, 23, 31] {
            let result = try await SimulationRunner().run(seed: seed, strategy: RandomStrategy(), maxTurns: 40)
            XCTAssertGreaterThan(result.turnsPlayed, 5, "seed \(seed): game over by turn \(result.turnsPlayed) — flailing shouldn't be near-instant death")
            dump(result)
        }
    }

    // MARK: - Balance shape

    /// The passive-collapse baseline: a Chairman who signs nothing and orders
    /// nothing. The design intent is decline — not instant death, not
    /// comfortable coasting: death lands in turns 12...22.
    ///
    /// Multi-seed (2026-10): the two pinned seeds proved as brittle as the
    /// old greedy pin — any feature that reorders RNG draws re-rolls a
    /// trajectory. Fixed seed list; every seed must collapse before the
    /// retirement horizon (turn 40) and none may die before turn 10.
    /// Measured after board phase 3: 19, 28, 17, 12, 16, 12. After the
    /// sector-economy pass (on its own branch): 27, 16, 19, 18, 13, 19.
    ///
    /// Median, not a window count (2026-10, after merging the sector
    /// economy): the steady-state inherited economy gives do-nothing play a
    /// long tail. Most seeds still fall by turn 22, but a seed whose
    /// treasury holds can last into the 30s — and dies at the next plan
    /// review. Measured on the merged code: 27, 21, 16, 16, 16, 32
    /// (ten seeds: 15–32, median 21, none reached turn 40).
    ///
    /// Design §8.4 target 4 (the society model, P1): passive play still
    /// collapses with every system on, and two more things hold — at turn
    /// 12 the median cascadeOutlook − cascadeRisk is ≥ 10 (fear that is not
    /// renewed is a debt), and no passive game ends through Founders'
    /// Square before turn 10. P1 has landed, so those asserts run
    /// unconditionally (the earlier `societyLive` guard, "cells
    /// non-empty", was always true once the skeleton seeded empty cells, so
    /// it gated nothing); the run instead checks that the society step
    /// really ran, so the two asserts cannot pass on stored opening figures.
    /// Measured at 860ee3e (P0 merged, society stubbed): 30, 31, 15, 16, 12,
    /// 19 (median 17.5); turn-12 outlook − risk 14 on every seed, the
    /// skeleton's stored opening figures.
    /// True: fear is renewed each turn. Target 4's turn-12 fear-debt pin
    /// depends on it. Since the post-merge balance pass (2026-10-18) P1
    /// ships §2.1's fearImpulse_s as `SocietyInputs.fearRenewal`, frozen at
    /// the flow that holds §2.3's equilibria (32, 29, 28, 28, 29, 36, 37)
    /// at the opening floor;
    /// P2's flag funnel replaces the frozen row with its live output. The
    /// outlook still projects with no renewal (§2.7), so the debt is the
    /// renewed fear the outlook takes away. Measured with the renewal in
    /// the investigators' snapshot: turn-12 outlook − risk 11.25–12.5 on
    /// all six passive seeds (without it, about 5).
    static let surveillanceRenewsFear = true

    func testPassiveCollapseBaseline() async throws {
        let seeds: [UInt64] = [42, 99, 1, 2, 3, 4]
        var collapseTurns: [Int] = []
        var turns: [String] = []
        var societySteps: [String] = []
        var outlookGapsAtTwelve: [Double] = []
        var squareEndsBeforeTen: [String] = []
        for seed in seeds {
            // The runner keeps the store alive, so the game can be read after
            // the run: a Square answered at the start of a turn ends the game
            // before `observe` sees that turn.
            let runner = try SimulationRunner()
            var played: Game?
            let result = await runner.run(seed: seed, strategy: DoNothingStrategy(), maxTurns: 60, setup: { game in
                played = game
            }, observe: { game in
                let truth = SocietyTruth.state(game)
                if game.turnNumber == 12 {
                    outlookGapsAtTwelve.append(truth.cascadeOutlook - truth.cascadeRisk)
                    // One realHistory entry per processSociety step.
                    societySteps.append("\(seed):\(truth.realHistory.count)")
                }
            })
            if let played, result.turnsPlayed < 10, SocietyTruth.endedAtTheSquare(played) {
                squareEndsBeforeTen.append("\(seed):\(result.turnsPlayed):\(played.variables["end_kind"] ?? "")")
            }
            withExtendedLifetime(runner) {}
            turns.append("\(seed):\(result.turnsPlayed)")
            collapseTurns.append(result.turnsPlayed)
            XCTAssertFalse(
                result.survivedToEnd,
                "seed \(seed): do-nothing survived all 60 turns — total neglect must eventually end the game"
            )
            XCTAssertLessThan(result.turnsPlayed, 40, "seed \(seed): do-nothing reached the retirement horizon (turn \(result.turnsPlayed))")
            XCTAssertGreaterThanOrEqual(result.turnsPlayed, 10, "seed \(seed): do-nothing died turn \(result.turnsPlayed) — collapse too fast to teach the player")
        }
        let sorted = collapseTurns.sorted()
        let median = Double(sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        print("=== passive collapse: median \(median) [\(turns.joined(separator: " "))] ===")
        XCTAssertLessThanOrEqual(median, 22, "do-nothing collapses too slowly: median turn \(median) [\(turns.joined(separator: " "))]")

        // §8.4 target 4, the society model's two passive asserts.
        let gaps = outlookGapsAtTwelve.sorted()
        print("=== passive society: turn-12 outlook − risk \(gaps), society steps by turn 12 [\(societySteps.joined(separator: " "))] ===")
        XCTAssertFalse(gaps.isEmpty, "§8.4 target 4: no passive seed reached turn 12, so the outlook debt was never measured [\(turns.joined(separator: " "))]")
        for entry in societySteps {
            let steps = Int(entry.split(separator: ":").last ?? "") ?? 0
            XCTAssertGreaterThanOrEqual(steps, 12,
                                        "§8.4 target 4: the society step must run every turn, one realHistory entry each (seed:entries at the end of turn 12: \(entry)); otherwise the outlook and risk read at turn 12 are the bootstrap's")
        }
        if !gaps.isEmpty {
            let medianGap = gaps.count % 2 == 0
                ? (gaps[gaps.count / 2 - 1] + gaps[gaps.count / 2]) / 2
                : gaps[gaps.count / 2]
            // The debt measures fear that is not renewed: the outlook drops
            // §3.4's renewal (`SocietyInputs.fearRenewal`), the step keeps
            // it. Before the renewal row (171f4bc) nothing renewed fear
            // under passive play and the opening debt simply decayed, 13.75
            // at the seed to a median 5.0 at turn 12.
            if Self.surveillanceRenewsFear {
                XCTAssertGreaterThanOrEqual(
                    medianGap, 10,
                    "§8.4 target 4: at turn 12 the median cascadeOutlook − cascadeRisk under passive play is \(medianGap) [\(gaps)] — fear that is not renewed must read as a debt of at least 10 points"
                )
            }
        }
        XCTAssertTrue(
            squareEndsBeforeTen.isEmpty,
            "§8.4 target 4: passive games ended through Founders' Square before turn 10 [\(squareEndsBeforeTen.joined(separator: " "))] — the street must not take the regime that fast"
        )
    }

    /// A competent player proxy must reach the Survival-victory horizon
    /// (turn 40) on most seeds — and the late game must still be able to
    /// kill it. Greedy counters rival moves, tends the patron, keeps its
    /// network shield up, de-escalates flashpoints, fills the board with
    /// loyalists and answers plenum warnings; it should live to see the
    /// retirement offer, but not coast to turn 60.
    ///
    /// Multi-seed by design (2026-10 rebalance): a single pinned seed proved
    /// brittle — any feature that changes the order of RNG draws re-rolls one
    /// trajectory, and the old seed-99 pin was the only seed of 9 that ever
    /// reached turn 40. The seed list is fixed (1...10 plus 99), not picked
    /// for passing. Board phase 3 (the extraordinary plenum) restored the
    /// late-game threat: before it, all 11 seeds survived to turn 60 (one by
    /// winning early). Measured after phase 3: 10 of 11 reach turn 40, 3
    /// survive to 60. The sector-economy pass (on its own branch, before
    /// phase 3) measured 7 of 11 here and 49 of 60 over seeds 1...60.
    func testGreedySurvivalWindow() async throws {
        let seeds: [UInt64] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 99]
        var reached: [UInt64] = []
        var survived: [UInt64] = []
        var turns: [String] = []
        // Sector engine guard (2026-10): sectors settle toward a steady state.
        // The old engine stacked focus modifiers every turn, so sectors either
        // collapsed into sector crisis or pinned at 100.
        var sectorTurns = 0
        var pinned = 0
        var crisisFlags = 0
        for seed in seeds {
            let result = try await SimulationRunner().run(seed: seed, strategy: GreedyStrategy(), maxTurns: 60, observe: { game in
                guard (5...40).contains(game.turnNumber) else { return }
                for sector in EconomicSector.allCases {
                    sectorTurns += 1
                    if game.sectorPerformance(for: sector).actualOutput >= 100 { pinned += 1 }
                }
            })
            crisisFlags += result.sectorCrisisFlags
            turns.append("\(seed):\(result.turnsPlayed)")
            // A victory before turn 40 is success too (Legacy / Reformer endings).
            if result.survivedToEnd || result.turnsPlayed >= 40 || result.endStatus == "won" {
                reached.append(seed)
            } else {
                dump(result)
            }
            if result.survivedToEnd || result.endStatus == "won" {
                survived.append(seed)
            }
        }
        print("=== greedy survival window: \(reached.count)/\(seeds.count) reached turn 40, \(survived.count) survived to 60 [\(turns.joined(separator: " "))] ===")
        print("=== greedy sector outputs: \(pinned)/\(sectorTurns) sector-turns pinned at 100, \(crisisFlags) sector crises ===")
        XCTAssertEqual(crisisFlags, 0, "a sector fell into crisis under competent play — the sector engine is ratcheting down")
        XCTAssertLessThan(pinned * 20, max(1, sectorTurns), "over 5% of sector-turns pinned at 100 — the sector engine is ratcheting up")

        XCTAssertGreaterThanOrEqual(
            reached.count, 7,
            "greedy reached turn 40 on only \(reached.count) of \(seeds.count) seeds [\(turns.joined(separator: " "))] — a competent player must usually reach the survival horizon"
        )
        XCTAssertLessThanOrEqual(
            survived.count, 8,
            "greedy survived to turn 60 on \(survived.count) of \(seeds.count) seeds [\(turns.joined(separator: " "))] — the late game has no teeth"
        )
    }

    /// Playing the board well is the defense against the plenum. Patronage
    /// (greedy elsewhere; rotates barons, appoints the most loyal candidate,
    /// answers plenum warnings) must survive the late game on most seeds —
    /// the threat has counterplay. Measured after board phase 3: 10 of 11
    /// survive to turn 60 or win.
    func testPatronageSurvivesTheLateGame() async throws {
        let seeds: [UInt64] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 99]
        var survived: [UInt64] = []
        var turns: [String] = []
        for seed in seeds {
            let result = try await SimulationRunner().run(seed: seed, strategy: PatronageStrategy(), maxTurns: 60)
            turns.append("\(seed):\(result.turnsPlayed)\(result.endStatus == "won" ? "W" : "")")
            if result.survivedToEnd || result.endStatus == "won" {
                survived.append(seed)
            } else {
                dump(result)
            }
        }
        print("=== patronage late game: \(survived.count)/\(seeds.count) survived to 60 or won [\(turns.joined(separator: " "))] ===")
        XCTAssertGreaterThanOrEqual(
            survived.count, 7,
            "patronage survived only \(survived.count) of \(seeds.count) seeds [\(turns.joined(separator: " "))] — tending the Central Committee must be a real defense"
        )
    }

    /// Engaged play must outlast catatonia. If random flailing dies faster
    /// than doing literally nothing, action costs outweigh action value and
    /// the game punishes participation.
    func testEngagementOutlastsNeglect() async throws {
        let passive = try await SimulationRunner().run(seed: 99, strategy: DoNothingStrategy(), maxTurns: 60)
        let greedy = try await SimulationRunner().run(seed: 99, strategy: GreedyStrategy(), maxTurns: 60)
        dump(passive)
        dump(greedy)

        XCTAssertGreaterThanOrEqual(
            greedy.turnsPlayed, passive.turnsPlayed,
            "greedy play (\(greedy.turnsPlayed) turns) died before do-nothing (\(passive.turnsPlayed) turns) — engagement is net-negative"
        )
    }
}
