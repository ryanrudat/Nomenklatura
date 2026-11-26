//
//  TodayBalanceTests.swift
//  NomenklaturaTests
//
//  Core-loop redesign, step 2: balance windows for the new loop, the game
//  players play (Today's Agenda, two Hours of moves, the rival's challenge).
//  SimulationBalanceTests keeps guarding the engine under the classic loop.
//  Like those windows, each one here was measured before it was set, on a
//  fixed seed list (1...12, not picked for passing). When one fails the loop
//  is misbehaving: fix the loop, don't loosen the window.
//
//  Measured with the eve-of-vote corridor pass (StorylineService.Tuning.
//  eveCaseDisposition 20), the test player's audits (`TodayGreedyStrategy.
//  auditTarget`) and the new loop's lapse scale (an economic paper left
//  open costs ×2 in treasury, `BalanceConfig.todayDocPenaltyToTreasury
//  Multiplier`):
//  - today-greedy: 37, 43, 40, 40, 21, 40, 60, 36, 60, 40, 40, 40 turns.
//    All 12 reach turn 40 or win first, 5 survive to 60 or win, and the
//    rival's challenge never removes it. At its second Congress (turn 40)
//    the test player stands for a third term (TermLimitService), as it
//    rules on at the retirement offer. The Central Committee refuses it on
//    6 of the 9 seeds that stand, and relieves it; on seeds 2, 7 and 9 it
//    carries. Before the term limit, with the Party's calendar, 9 survived
//    (seed 3 retired at 47); before the calendar, 8. The limit stays at 9.
//  - today-passive: 7, 7, 7, 7, 21, 7, 15, 7, 20, 20, 28, 7 (median 7). The
//    challenge removes it on 7 seeds, at turn 7: the window's floor. On the
//    other 5 the bloc never forms or the vote falls short, and it loses
//    later. Under the classic ×10 lapse scale, whose ignored papers emptied
//    its treasury by turn 2 on some seeds, the challenge removed it on 9.
//  - today-random: the earliest loss is turn 6.
//  - at least 95% of stat change has a cause on every run; in the two
//    Mornings before every greedy and passive loss a front reads 65 or more.
//  Before the eve pass (3319b77) the challenge removed today-passive on
//  only 2 seeds, and its median loss was turn 17.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class TodayBalanceTests: XCTestCase {
    static let seeds: [UInt64] = Array(1...12)

    /// One game, with what the windows read from it.
    struct Run {
        var result: SimulationResult
        var log: TodayRunLog
        /// |change| with a cause, and all |change|, summed from the ledger
        /// each night.
        var attributed = 0
        var total = 0
        /// The highest front danger after each night, by turn: what the next
        /// Morning's fronts show.
        var peakDanger: [Int: Int] = [:]
        /// The lowest treasury and network after a night, through turn 30.
        var treasuryLow = Int.max
        var networkLow = Int.max

        var reachedFortieth: Bool {
            result.survivedToEnd || result.turnsPlayed >= 40 || result.endStatus == "won"
        }
        var survived: Bool { result.survivedToEnd || result.endStatus == "won" }
        var label: String { "\(result.seed):\(result.turnsPlayed)" }
    }

    /// Each (strategy, seed) is played once and shared by every window.
    private static var cache: [String: Run] = [:]

    static func run(_ strategy: TodayStrategy, seed: UInt64, maxTurns: Int = 60) async throws -> Run {
        let key = "\(strategy.name)#\(seed)#\(maxTurns)"
        if let cached = cache[key] { return cached }
        let runner = try SimulationRunner()
        var attributed = 0
        var total = 0
        var peakDanger: [Int: Int] = [:]
        var treasuryLow = Int.max
        var networkLow = Int.max
        let result = await runner.run(seed: seed, strategy: strategy, maxTurns: maxTurns, observe: { game in
            let turn = game.turnNumber
            if turn <= 30 {
                treasuryLow = min(treasuryLow, game.treasury)
                networkLow = min(networkLow, game.network)
            }
            for entry in game.causalLedger.entries where entry.turn == turn {
                total += abs(entry.delta)
                if entry.cause.kind != .other { attributed += abs(entry.delta) }
            }
            peakDanger[turn] = FrontsService.fronts(game: game).map(\.danger).max() ?? 0
        })
        withExtendedLifetime(runner) {}
        let log = try XCTUnwrap(TodayHarness.log(strategy: strategy.name, seed: seed))
        let run = Run(result: result, log: log, attributed: attributed, total: total, peakDanger: peakDanger,
                      treasuryLow: treasuryLow, networkLow: networkLow)
        cache[key] = run
        return run
    }

    static func runs(_ strategy: TodayStrategy, maxTurns: Int = 60) async throws -> [Run] {
        var runs: [Run] = []
        for seed in seeds { runs.append(try await run(strategy, seed: seed, maxTurns: maxTurns)) }
        return runs
    }

    // MARK: - Survival

    /// A competent player must usually reach the survival horizon (turn 40),
    /// beat the rival's challenge, and still be killable late. The classic
    /// window asks the same (7 of 11 seeds reach turn 40, at most 8 survive).
    func testGreedySurvivalWindow() async throws {
        let runs = try await Self.runs(TodayGreedyStrategy())
        let turns = runs.map(\.label).joined(separator: " ")
        let reached = runs.filter(\.reachedFortieth).count
        let survived = runs.filter(\.survived).count
        print("=== today-greedy: \(reached)/\(runs.count) reached turn 40, \(survived) survived to 60 [\(turns)] ===")
        XCTAssertGreaterThanOrEqual(reached, 7, "today-greedy reached turn 40 on only \(reached) of \(runs.count) seeds [\(turns)]")
        XCTAssertLessThanOrEqual(survived, 9, "today-greedy survived to 60 on \(survived) of \(runs.count) seeds [\(turns)]: the late game has no teeth")
        for run in runs {
            XCTAssertNotEqual(run.log.storyline?.ending, .removed,
                              "seed \(run.result.seed): the rival's challenge removed a competent player; it must be beatable")
        }
    }

    /// Good play keeps the purse and the network off the floor: through turn
    /// 30 neither reaches 0 on any seed. Before the fix (bureau chiefs no
    /// longer act on orders the new loop cannot give; a meeting builds
    /// network), sampled every 5 turns, the treasury had reached 0 by turn
    /// 30 on 2 seeds and the network on 3. Measured every turn, good play
    /// also needs the Country screen's audits (`TodayGreedyStrategy.
    /// auditTarget`): without them seed 10's padded returns blew up in four
    /// statistics scandals (turns 22-27) and the treasury reached 0 by turn
    /// 29. With them the lowest treasury through turn 30 is 3 (seed 11).
    func testGoodPlayKeepsTheTreasuryAndNetwork() async throws {
        let runs = try await Self.runs(TodayGreedyStrategy())
        let lows = runs.map { "\($0.result.seed):\($0.treasuryLow)/\($0.networkLow)" }.joined(separator: " ")
        print("=== today-greedy lows through turn 30, treasury/network: [\(lows)] ===")
        for run in runs {
            XCTAssertGreaterThan(run.treasuryLow, 0, "seed \(run.result.seed): good play emptied the treasury by turn 30 [\(lows)]")
            XCTAssertGreaterThan(run.networkLow, 0, "seed \(run.result.seed): good play spent the network to 0 by turn 30 [\(lows)]")
        }
    }

    /// The rival's challenge must be answered: ignored, it removes you on
    /// most seeds (the eve of the vote's corridor work carries the count),
    /// while the greedy player beats it on every seed (the survival window).
    func testIgnoringTheChallengeGetsYouRemoved() async throws {
        let runs = try await Self.runs(TodayPassiveStrategy())
        let endings = runs.map { "\($0.result.seed):\($0.log.storyline?.ending?.rawValue ?? "-")" }.joined(separator: " ")
        let removed = runs.filter { $0.log.storyline?.ending == .removed }.count
        print("=== today-passive and the challenge: removed on \(removed)/\(runs.count) [\(endings)] ===")
        XCTAssertGreaterThanOrEqual(removed, 7,
                                    "ignoring the rival's challenge removed you on only \(removed) of \(runs.count) seeds [\(endings)]: it must be answered")
    }

    /// Neglect collapses, but not before the rival's challenge can come to a
    /// vote (called on turn 5, on the Agenda on 6, the vote on 7), and never
    /// as late as the survival horizon.
    func testPassiveCollapseWindow() async throws {
        let runs = try await Self.runs(TodayPassiveStrategy())
        let turns = runs.map(\.label).joined(separator: " ")
        let sorted = runs.map(\.result.turnsPlayed).sorted()
        let median = Double(sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        print("=== today-passive: median \(median) [\(turns)] ===")
        for run in runs {
            XCTAssertFalse(run.result.survivedToEnd, "seed \(run.result.seed): doing nothing survived 60 turns")
            XCTAssertLessThan(run.result.turnsPlayed, 40, "seed \(run.result.seed): doing nothing reached turn \(run.result.turnsPlayed)")
            XCTAssertGreaterThanOrEqual(run.result.turnsPlayed, 7,
                                        "seed \(run.result.seed): doing nothing lost on turn \(run.result.turnsPlayed), before the challenge could reach a vote")
        }
        XCTAssertLessThanOrEqual(median, 22, "doing nothing collapses too slowly: median turn \(median) [\(turns)]")
    }

    /// Playing must outlast doing nothing, seed for seed.
    func testEngagementOutlastsNeglect() async throws {
        for seed in Self.seeds {
            let greedy = try await Self.run(TodayGreedyStrategy(), seed: seed)
            let passive = try await Self.run(TodayPassiveStrategy(), seed: seed)
            XCTAssertGreaterThanOrEqual(greedy.result.turnsPlayed, passive.result.turnsPlayed,
                                        "seed \(seed): today-greedy lost on turn \(greedy.result.turnsPlayed), before doing nothing (\(passive.result.turnsPlayed))")
        }
    }

    /// Flailing is not instant death.
    func testRandomPlayClearsTheOpening() async throws {
        let runs = try await Self.runs(TodayRandomStrategy(), maxTurns: 10)
        print("=== today-random to turn 10: [\(runs.map(\.label).joined(separator: " "))] ===")
        for run in runs {
            XCTAssertGreaterThan(run.result.turnsPlayed, 5, "seed \(run.result.seed): random play lost on turn \(run.result.turnsPlayed)")
        }
    }

    // MARK: - The design's signals (CORE_LOOP_REDESIGN.md §10)

    /// At least 95% of stat change is shown with a cause.
    func testStatChangeHasACause() async throws {
        for strategy in [TodayGreedyStrategy(), TodayPassiveStrategy()] as [TodayStrategy] {
            for run in try await Self.runs(strategy) {
                XCTAssertGreaterThan(run.total, 0, "\(strategy.name) seed \(run.result.seed): the ledger recorded nothing")
                XCTAssertGreaterThanOrEqual(run.attributed * 100, run.total * 95,
                                            "\(strategy.name) seed \(run.result.seed): only \(run.attributed) of \(run.total) points of change have a cause")
            }
        }
    }

    /// Every loss is telegraphed: on both Mornings before it, a front reads
    /// BREAKING (danger 65, the banner's urgent level). Random play is left
    /// out: its own answers can bring a plenum's vote forward a day.
    func testEveryLossIsTelegraphed() async throws {
        for strategy in [TodayGreedyStrategy(), TodayPassiveStrategy()] as [TodayStrategy] {
            for run in try await Self.runs(strategy) where !run.survived {
                let lost = run.result.turnsPlayed
                // Morning `lost` shows the fronts after night `lost - 1`.
                for night in [lost - 2, lost - 1] where night >= 1 {
                    let peak = run.peakDanger[night] ?? 0
                    XCTAssertGreaterThanOrEqual(peak, 65,
                                                "\(strategy.name) seed \(run.result.seed): lost on turn \(lost), but Morning \(night + 1)'s highest front read \(peak)")
                }
            }
        }
    }

    /// Tempo: every day sets 2–4 issues on the Agenda.
    func testEveryDayHasTwoToFourIssues() async throws {
        for strategy in [TodayGreedyStrategy(), TodayPassiveStrategy()] as [TodayStrategy] {
            for run in try await Self.runs(strategy) {
                for turn in run.log.turns {
                    XCTAssertTrue((2...4).contains(turn.agendaIssues),
                                  "\(strategy.name) seed \(run.result.seed) t\(turn.turn): \(turn.agendaIssues) issues")
                }
            }
        }
    }
}
