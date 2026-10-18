//
//  BootstrapCalibrationTests.swift
//  NomenklaturaTests
//
//  The opening state of Year 104 (design §2.12, §8.5's BootstrapCalibration
//  row, and the P1 rulings): the bootstrap recomputes the opening equilibria
//  from `SocietyInputs.opening` — coverage 53/39/22/51/42/24/65, not §2.12's
//  coverage column — and the national figures must land within the design's
//  tolerances: real 42.9 ± 0.5, expressed 57.1 ± 0.5, coverage 38.5 ± 1,
//  risk 35 ± 2, IQ 50 ± 1, popularSupport 57 (§9.1 #8). Per segment, real
//  support is hard within ±2 of §2.12's column; expressed support is
//  printed beside it under a hard ±8 guard.
//
//  The national rows are §8.5's binding figures. §2.3's default tunables do
//  not reach them from these inputs (real 39.6, expressed 48.4, risk 98.8,
//  public number 48); the P1 integration calibrated `societyOrgDecay`,
//  the falsification coverage base and scale, the seven structural bases
//  and the IQ* base (values and residuals: p1-integration.md
//  "Calibration", and the comments beside the tunables).
//
//  P1 ruling: `bootstrap(game:)` writes no game stat. It returns the state;
//  `createNewGame`'s explicit opening seed writes the public number.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class BootstrapCalibrationTests: XCTestCase {

    private let society = SocietyService.shared
    private let inputs = SocietyInputs.opening

    /// §2.12's per-segment opening (real, expressed).
    private static let designTable: [SegmentId: (real: Double, expressed: Double)] = [
        .urbanMiddle: (43.8, 59.9), .workers: (41.9, 56.7), .rural: (44.2, 55.8), .youth: (33.9, 51.6),
        .entrepreneurs: (52.1, 63.4), .retirees: (56.1, 67.8), .periphery: (20.3, 39.7),
    ]

    /// The in-memory stores the test's games live in. A SwiftData model is
    /// destroyed with its container, so each test keeps its containers
    /// until its body has finished; tearDown releases them, because XCTest
    /// keeps every test-case instance alive for the whole run.
    private var containers: [ModelContainer] = []

    override func tearDown() async throws {
        containers.removeAll()
    }

    private func freshGame(seed: UInt64 = 42) throws -> Game {
        let container = try SimulationFixtures.makeContainer()
        containers.append(container)
        return GameBootstrapService.shared.createNewGame(
            campaignId: "bootstrap_\(seed)", factionId: "old_guard",
            modelContext: container.mainContext, generateCodexWelcome: false, rngSeed: seed
        )
    }

    /// Share-weighted national coverage from the inputs (0.18·53 + … = 38.75).
    private var nationalCoverageFromInputs: Double {
        SegmentId.allCases.reduce(0.0) { $0 + Double($1.openingShare) / 100 * (inputs.coverage[$1] ?? 0) }
    }

    func testNationalRealAndExpressedSupportOpenAtTheDesignFigures() throws {
        let state = society.state(in: try freshGame())
        XCTAssertEqual(society.nationalReal(state), 42.9, accuracy: 0.5,
                       "§2.12: national real support opens at 42.9 ± 0.5 (got \(society.nationalReal(state))); the bootstrap solves the equilibria from SocietyInputs.opening")
        XCTAssertEqual(society.nationalExpressed(state), 57.1, accuracy: 0.5,
                       "§2.12: national expressed support opens at 57.1 ± 0.5 (got \(society.nationalExpressed(state)))")
        XCTAssertEqual(society.nationalGap(state), 14.3, accuracy: 1,
                       "§2.12: the opening falsification gap is 14.3 (got \(society.nationalGap(state)))")
        XCTAssertEqual(state.gapBelief, society.nationalGap(state), accuracy: 0.5,
                       "§2.12: people's belief about the gap opens at the gap itself (σ 1.54 from 14.3; gapBelief \(state.gapBelief))")
    }

    /// Coverage is §3's input, not §2.12's column (the P1 ruling): each
    /// segment carries SocietyInputs.opening's figure and the national mean
    /// is 38.5 ± 1.
    func testCoverageComesFromTheInputs() throws {
        let state = society.state(in: try freshGame())
        for segment in SegmentId.allCases {
            XCTAssertEqual(state[segment].coverage, inputs.coverage[segment] ?? -1, accuracy: 0.01,
                           "P1 ruling: \(segment.rawValue) coverage must be SocietyInputs.opening's \(inputs.coverage[segment] ?? -1), not §2.12's column (got \(state[segment].coverage))")
        }
        let national = society.weighted(state) { $0.coverage }
        XCTAssertEqual(national, 38.5, accuracy: 1,
                       "§8.5: national coverage opens at 38.5 ± 1 from the inputs (inputs give \(nationalCoverageFromInputs), state has \(national))")
    }

    func testCascadeRiskAndInformationQualityOpenAtTheDesignFigures() throws {
        let game = try freshGame()
        let state = society.state(in: game)
        XCTAssertEqual(state.cascadeRisk, 35, accuracy: 2,
                       "§2.12: the true cascade risk opens at 35 ± 2 (tipping point 13%; got \(state.cascadeRisk))")
        XCTAssertEqual(state.cascadeRisk, max(0, min(100, 100 * (1 - state.tippingPoint / 20))), accuracy: 0.5,
                       "§2.7: cascadeRisk = clamp(100·(1 − X*/20)) (tipping point \(state.tippingPoint), risk \(state.cascadeRisk))")
        XCTAssertEqual(state.informationQuality, 50, accuracy: 1,
                       "§2.12: informationQuality opens at 50 ± 1 (got \(state.informationQuality))")
        XCTAssertGreaterThan(state.cascadeOutlook, state.cascadeRisk,
                             "§2.12: the outlook (no fear renewed for eight turns) opens above the risk: the inherited fear is a depreciating asset (risk \(state.cascadeRisk), outlook \(state.cascadeOutlook); the design's figure is 49)")
        XCTAssertEqual(state.stage, .quiet, "§2.12: the street is quiet at the opening")
        XCTAssertEqual(state.uprisingTurns, 0, "§2.12: no uprising clock at the opening")
        for regionId in state.cells.keys.sorted() {
            for segment in SegmentId.allCases {
                XCTAssertEqual(state.cells[regionId]?[segment.rawValue] ?? -1, 0, accuracy: 0.001, "§2.12: all cells are 0 at the opening (\(regionId)/\(segment.rawValue))")
            }
        }
        XCTAssertEqual(state.cells.keys.sorted(), game.regions.map(\.regionId).sorted(),
                       "§2.3: one row of cells per region the game has")
        XCTAssertEqual(inputs.credibility, 55, "R1: credibility is read from §4 at 55 and stored nowhere in society_state")
    }

    /// §9.1 #8: the public number opens at the rounded national expressed
    /// support, 57, and society's ledger anchors on it. The new game's
    /// opening seed writes it (not `bootstrap(game:)`, which writes no stat).
    func testThePublicNumberOpensAtFiftySeven() throws {
        let game = try freshGame()
        let state = society.state(in: game)
        XCTAssertEqual(game.popularSupport, 57,
                       "§9.1 #8 / §2.13 #1: a new game opens popularSupport at the rounded national expressed support (57), not the campaign's 50 (got \(game.popularSupport))")
        XCTAssertEqual(game.popularSupport, Int(society.nationalExpressed(state).rounded()),
                       "§2.5: the opening public number is round(expressedNat) (\(society.nationalExpressed(state)))")
        XCTAssertEqual(state.lastPublicWritten, game.popularSupport,
                       "§2.5: the ledger's lastPublicWritten anchors on the opening public number")
        XCTAssertEqual(state.popularSupport0, game.popularSupport,
                       "§2.5: popularSupport0 (sector morale's anchor) is the opening public number")
        XCTAssertEqual(state.publicShock, 0, accuracy: 0.001, "§2.5: no public shock at the opening")
    }

    /// Per segment (P1 integration ruling): real support is fitted to
    /// §2.12's column (the structural bases absorb the live board), so it is
    /// hard within ±2. Expressed support comes from one falsification scale
    /// for all seven segments, so it cannot match every row: it is printed
    /// against §2.12, under a hard ±8 guard against gross errors (the
    /// periphery opens about +6 above the table: coverage 65 with fear 50).
    func testPerSegmentOpeningIsCloseToTheDesignTable() throws {
        let state = society.state(in: try freshGame())
        for segment in SegmentId.allCases {
            guard let row = Self.designTable[segment] else { continue }
            let real = state[segment].realSupport
            let expressed = state[segment].expressedSupport
            print("§2.12 per-segment opening: \(segment.rawValue) real \(String(format: "%.2f", real)) (table \(row.real), \(String(format: "%+.2f", real - row.real))), expressed \(String(format: "%.2f", expressed)) (table \(row.expressed), \(String(format: "%+.2f", expressed - row.expressed)))")
            XCTAssertEqual(real, row.real, accuracy: 2,
                           "§2.12 / §8.5: \(segment.rawValue) real support \(real) is more than 2 from the design's \(row.real); the structural bases are fitted to it")
            XCTAssertEqual(expressed, row.expressed, accuracy: 8,
                           "§2.12: \(segment.rawValue) expressed support \(expressed) is more than 8 from the design's \(row.expressed): a gross falsification error")
            XCTAssertGreaterThanOrEqual(expressed, real, "§2.3: falsification is never negative (\(segment.rawValue))")
            XCTAssertLessThanOrEqual(expressed - real, 35, "§2.3: falsification is capped at 35 (\(segment.rawValue))")
        }
    }

    /// Fear and injustice are inherited above their equilibria (§2.12), and
    /// injustice sits on or above the Year-99 / Year-35 memory floors.
    func testInheritedFearAndInjusticeSitAboveTheirFloors() throws {
        let state = society.state(in: try freshGame())
        let floors: [SegmentId: Double] = [.youth: 12, .urbanMiddle: 10, .workers: 8, .periphery: 20]
        for segment in SegmentId.allCases {
            let fields = state[segment]
            let fearFloor = 0.25 * (inputs.coverage[segment] ?? 0) + 0.1 * fields.injustice
            XCTAssertGreaterThanOrEqual(fields.fear, fearFloor - 0.01,
                                        "§2.12: \(segment.rawValue) fear \(fields.fear) is inherited at or above its floor \(fearFloor) (0.25·coverage + 0.1·injustice)")
            if let floor = floors[segment] {
                XCTAssertGreaterThanOrEqual(fields.injustice, floor, "§2.3: \(segment.rawValue) injustice \(fields.injustice) sits on or above its memory floor \(floor)")
            }
        }
        XCTAssertTrue(state.memoryFloorActive, "§2.12: Year 99 is unreassessed at the opening")
    }

    /// The inherited Year 103 survey (§7.5): one reading per segment, dated
    /// turn 0, biased −2, and not a survey turn (no cooldown, no IQ bonus).
    func testTheInheritedSurveyIsSeededAndNotCountedAsASurveyTurn() throws {
        let state = society.state(in: try freshGame())
        let inherited = state.readings.filter { $0.turn == 0 && $0.instrument == .survey && $0.field == .realSupport }
        XCTAssertEqual(inherited.count, SegmentId.allCases.count,
                       "§2.10: the bootstrap seeds one inherited survey reading per segment, dated turn 0 (got \(inherited.count))")
        for reading in inherited {
            guard let raw = reading.segment, let segment = SegmentId(rawValue: raw) else {
                XCTFail("an inherited reading names its segment"); continue
            }
            XCTAssertEqual(reading.value, state[segment].realSupport - 2, accuracy: 0.01,
                           "§2.10: the inherited survey reads real support plus the survey bias (−2) for \(raw)")
            XCTAssertGreaterThan(reading.halfWidth, 0, "the inherited band is widened ×1.5 for staleness")
        }
        XCTAssertTrue(state.surveyTurns.isEmpty, "§2.10: the inherited survey is not entered in surveyTurns")
    }

    /// The levers at their §2.12 defaults.
    func testTheLeversOpenAtTheirDefaults() throws {
        let state = society.state(in: try freshGame())
        XCTAssertEqual(state.welfareLevel, 2, "§2.12: welfare opens at level 2")
        XCTAssertEqual(state.portalResponsiveness, 1, "R2: Portal responsiveness opens at 1")
        XCTAssertFalse(state.equalHearing, "R2: equal hearing is off at the opening")
        XCTAssertEqual(state.protestLearning, 5, accuracy: 0.001, "R2: protestLearning opens at 5")
        XCTAssertTrue(state.benefits.isEmpty, "§2.12: no targeted benefits at the opening")
        XCTAssertTrue(state.timedTerms.isEmpty, "§2.12: no timed terms at the opening")
        XCTAssertTrue(state.pendingImpulses.isEmpty, "§2.12: nothing queued at the opening")
    }

    /// §2's opening upkeep is 0.8 a turn (the Engine 0.5 and the Portal 0.3 at
    /// responsiveness 1), the "Society" share of the Stability Maintenance
    /// bill that S₀ is computed from.
    func testSocietyOpeningUpkeepIsPointEight() throws {
        let game = try freshGame()
        let lines = society.upkeepBreakdown(game: game)
        let total = lines.reduce(0.0) { $0 + $1.amount }
        XCTAssertEqual(total, 0.8, accuracy: 0.05,
                       "§2.12 / 8.2.6: §2's opening upkeep is 0.8 a turn (Engine 0.5, Portal 0.3 at r = 1); upkeepBreakdown gave \(lines)")
    }

    /// The bootstrap draws no game.rng (§2.10): seeding a game's society twice
    /// from the same stats gives the same state and leaves the RNG alone.
    func testBootstrapDrawsNoRandomness() throws {
        let game = try freshGame(seed: 77)
        let rngBefore = game.variables["rng_seed"]
        let first = society.bootstrap(game: game)
        let second = society.bootstrap(game: game)
        XCTAssertEqual(first, second, "§2.10: the bootstrap is closed form; two seeds from the same game agree")
        XCTAssertEqual(game.variables["rng_seed"], rngBefore, "§2.10 / 8.2.7: the bootstrap draws no game.rng")
    }

    /// P1 ruling: `bootstrap(game:)` is a pure solve that returns the state
    /// and writes no Game stat, so seeding a bare game lazily (or solving
    /// the opening again for a report) never moves a number. The public
    /// number is moved off its opening first, so a write would show.
    func testBootstrapWritesNoGameStat() throws {
        let game = try freshGame(seed: 78)
        game.popularSupport = 50
        let stats = [game.popularSupport, game.stability, game.eliteLoyalty, game.militaryLoyalty,
                     game.treasury, game.industrialOutput, game.internationalStanding]
        let loyalties = game.regions.sorted { $0.regionId < $1.regionId }.map(\.popularLoyalty)
        _ = society.bootstrap(game: game)
        XCTAssertEqual([game.popularSupport, game.stability, game.eliteLoyalty, game.militaryLoyalty,
                        game.treasury, game.industrialOutput, game.internationalStanding], stats,
                       "P1 ruling: bootstrap(game:) must write no game stat (popularSupport, stability, eliteLoyalty, militaryLoyalty, treasury, industrialOutput, internationalStanding went \(stats) → \([game.popularSupport, game.stability, game.eliteLoyalty, game.militaryLoyalty, game.treasury, game.industrialOutput, game.internationalStanding])); createNewGame's opening seed writes the public number")
        XCTAssertEqual(game.regions.sorted { $0.regionId < $1.regionId }.map(\.popularLoyalty), loyalties,
                       "P1 ruling: bootstrap(game:) anchors the regions to their loyalty and writes none")
    }
}
