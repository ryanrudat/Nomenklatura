//
//  SocietyServiceTests.swift
//  NomenklaturaTests
//
//  The society model's contract (design §2.10's twelve cases, plus §8.5's
//  adapter, timed-term and Portal checks, the P1 merge's one-writer rulings
//  and the harness hook). Every case states what §2 expects; a failure
//  message names the design's figure. The cases drive `SocietyService`
//  directly — the step alone, or its parts — against the frozen Year 104
//  inputs (`SocietyInputs.opening`), so nothing but the society model moves
//  the numbers. Assertions read the truth (`SocietyService.state(in:)`),
//  which only tests and `observe` may do.
//
//  The one-writer cases pin the P1 rulings: the visible-incident
//  organization bump and quietPreemption's pent are the Dynamics lane's
//  (Incidents enqueues, and adds neither); the stage drain is charged once,
//  in the stability change; an informationShock lands once; every cell
//  reader takes dev[r][s] from `cells[r]["<segment>.dev"]`.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class SocietyServiceTests: XCTestCase {

    private let society = SocietyService.shared
    private let inputs = SocietyInputs.opening

    // §2.3: the memory floors (the Year-99 file and the Removal of Year 35).
    private static let memoryFloors: [SegmentId: Double] = [.youth: 12, .urbanMiddle: 10, .workers: 8, .periphery: 20]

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

    /// A bootstrapped Year 104 game in its own in-memory store.
    private func freshGame(seed: UInt64 = 42, tag: String = "society") throws -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "\(tag)_\(seed)", factionId: "old_guard",
            modelContext: try newContext(), generateCodexWelcome: false, rngSeed: seed
        )
    }

    /// Run the society step alone for `turns` turns, advancing the turn
    /// counter as the engine's caller does. One turn is one quarter.
    private func step(_ game: Game, turns: Int = 1) {
        for _ in 0..<turns {
            society.processTurn(game: game)
            game.turnNumber += 1
        }
    }

    private func truth(_ game: Game) -> SocietyState { SocietyTruth.state(game) }

    /// §2.3's fear floor: 0.25·coverage + 0.1·injustice + §5's term (+ timed terms).
    private func fearFloor(_ fields: SegmentState, _ segment: SegmentId) -> Double {
        let coverage: Double = inputs.coverage[segment] ?? 0
        let credit: Double = inputs.creditTerms[segment]?.fear ?? 0
        return 0.25 * coverage + 0.1 * fields.injustice + credit
    }

    /// Where §2.3's fear settles for the current floor F: the fixed point of
    /// one turn's decay toward F followed by §3.4's renewal r·(1 − fear/100)
    /// on the decayed value (`SocietyInputs.fearRenewal`, frozen in P1):
    /// x = (r + d·F·(1 − r/100)) / (d·(1 − r/100) + r/100). With r = 0 it is
    /// the floor itself.
    private func fearEquilibrium(_ fields: SegmentState, _ segment: SegmentId) -> Double {
        let floor = fearFloor(fields, segment)
        let r = inputs.fearRenewal[segment] ?? 0
        let d = BalanceConfig.societyFearDecay[segment.rawValue] ?? 0.06
        return (r + d * floor * (1 - r / 100)) / (d * (1 - r / 100) + r / 100)
    }

    /// A national visible-repression impulse on every segment at unit weight.
    private func crackdown(_ intensity: Double) -> SocietyImpulse {
        SocietyImpulse(
            kind: .visibleRepression,
            segmentWeights: Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0.rawValue, 1.0) }),
            regionId: nil, intensity: intensity, visible: true, source: "crackdown"
        )
    }

    private func incident(_ type: IncidentType, _ regionId: String, _ segment: SegmentId, magnitude: Int,
                          outcome: IncidentOutcome, turn: Int) -> SocietyIncident {
        SocietyIncident(id: "test_\(regionId)_\(segment.rawValue)_\(turn)", turn: turn, regionId: regionId,
                        segment: segment.rawValue, type: type, magnitude: magnitude, outcome: outcome,
                        regimeKnows: outcome != .suppressed)
    }

    /// One cascade round with these sparks, then the stage and the Square (§2.7).
    private func round(_ state: inout SocietyState, sparks: [SocietyIncident], game: Game) {
        society.runCascadeRound(&state, incidents: sparks, inputs: inputs, game: game)
        society.updateStageAndSquare(&state, inputs: inputs, game: game)
    }

    private func isSquare(_ event: DynamicEvent) -> Bool {
        event.responseOptions?.contains { option in
            if case .society(let action, _)? = EventResponseRoute(responseId: option.id) {
                return action.hasPrefix("square_")
            }
            return false
        } ?? false
    }

    /// Pop queued events until the Founders' Square card comes up; nil when
    /// none is queued. Its responses route to `society:square_<answer>:<zone>`.
    private func popSquareEvent(from game: Game) -> DynamicEvent? {
        while let event = game.popNextDynamicEvent() {
            if isSquare(event) { return event }
        }
        return nil
    }

    private func squareAction(of response: EventResponse?) -> String? {
        guard let response, case .society(let action, _)? = EventResponseRoute(responseId: response.id) else { return nil }
        return action
    }

    /// The Square answer a card applies when dismissed (§7.4.4).
    private func defaultAction(of card: DynamicEvent) -> String? {
        squareAction(of: card.responseOptions?.first { $0.id == card.defaultResponseId })
    }

    /// Put `participation` % of every cell in the streets and save, so the
    /// next step's round starts from it (the persistence floor keeps 0.4 of
    /// it). With every cell equal, national participation and every
    /// region's mobilization equal it.
    private func setStreet(_ game: Game, participation: Double) {
        var state = truth(game)
        for regionId in state.cells.keys.sorted() {
            for segment in SegmentId.allCases { state.cells[regionId]?[segment.rawValue] = participation }
        }
        society.save(state, in: game)
    }

    /// Enough of the street out that the step ends at the uprising stage
    /// (the capital's 15% route), with or without a Hold's curfew.
    private func fillTheStreet(_ game: Game) {
        setStreet(game, participation: 50)
    }

    // MARK: - 1. Frozen inputs hold (§2.10 case 1)

    /// With every input frozen at the opening, grievance and real support are
    /// at their equilibria (§2.12) and stay within ±1 over four turns.
    func testFrozenInputsHoldGrievanceAndRealSupportSteady() throws {
        let game = try freshGame()
        let opening = truth(game)
        step(game, turns: 4)
        let after = truth(game)
        for segment in SegmentId.allCases {
            XCTAssertEqual(after[segment].grievance, opening[segment].grievance, accuracy: 1,
                           "§2.10 case 1: \(segment.rawValue) grievance moved \(opening[segment].grievance) → \(after[segment].grievance) over 4 frozen turns; the opening is an equilibrium and must hold within ±1")
            XCTAssertEqual(after[segment].realSupport, opening[segment].realSupport, accuracy: 1,
                           "§2.10 case 1: \(segment.rawValue) real support moved \(opening[segment].realSupport) → \(after[segment].realSupport) over 4 frozen turns; it must hold within ±1")
        }
        XCTAssertEqual(after.realHistory.count, 4, "the core records one realHistory entry a step")
    }

    // MARK: - 2. Visible repression (§2.10 case 2)

    /// Six turns of a national crackdown (I 7.5 at unit gains, §2.7's heavy
    /// run) raise expressed support and lower real support against the same
    /// seed left alone; once it stops, fear decays (half-life about 11
    /// turns), never through its floor, and injustice never falls below an
    /// active memory floor.
    ///
    /// Updated at the post-merge balance pass (2026-10-18): P1 now carries
    /// §2.1's fearImpulse_s (`SocietyInputs.fearRenewal`), so with the
    /// crackdown over fear settles at `fearEquilibrium` (the level the
    /// renewal holds above the floor), not at the bare floor. The floor-
    /// relative bounds are kept exactly as they were (excess over the floor
    /// non-increasing within +0.05 a turn, ×0.9 after 20 turns, never below
    /// floor − 0.5); the same two decay bounds are now also asserted on the
    /// excess over that equilibrium, in addition.
    func testVisibleRepressionRaisesExpressedLowersRealFearDecaysInjusticeFloors() throws {
        let game = try freshGame(tag: "repressed")
        let control = try freshGame(tag: "control")
        let opening = truth(game)

        for _ in 0..<6 {
            society.enqueue(crackdown(7.5), game: game)
            step(game)
            step(control)
        }
        let repressed = truth(game)
        let passive = truth(control)
        XCTAssertGreaterThan(society.nationalExpressed(repressed), society.nationalExpressed(passive) + 1,
                             "§2.10 case 2: six turns of visible repression must raise national expressed support above the passive run (passive \(society.nationalExpressed(passive)), repressed \(society.nationalExpressed(repressed))); §2.7's heavy run lifts the public number about 7 in four turns")
        XCTAssertLessThan(society.nationalReal(repressed), society.nationalReal(passive) - 0.5,
                          "§2.10 case 2: six turns of visible repression must lower national real support below the passive run (passive \(society.nationalReal(passive)), repressed \(society.nationalReal(repressed))); §2.7's heavy run is at 40.3 against 43.1 by turn 8")
        for segment in SegmentId.allCases {
            XCTAssertGreaterThan(repressed[segment].fear, opening[segment].fear,
                                 "§2.10 case 2: a crackdown must raise \(segment.rawValue) fear above its opening \(opening[segment].fear) (now \(repressed[segment].fear))")
            XCTAssertGreaterThan(repressed[segment].injustice, passive[segment].injustice,
                                 "§2.10 case 2: visible repression must add \(segment.rawValue) injustice (passive \(passive[segment].injustice), repressed \(repressed[segment].injustice))")
        }

        // The repression stops: fear decays, never through the floor, and
        // toward the renewal's equilibrium above it.
        var excessBefore = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map {
            ($0, repressed[$0].fear - fearFloor(repressed[$0], $0))
        })
        var aboveEquilibriumBefore = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map {
            ($0, repressed[$0].fear - fearEquilibrium(repressed[$0], $0))
        })
        for _ in 0..<20 {
            step(game)
            let now = truth(game)
            for segment in SegmentId.allCases {
                let excess = now[segment].fear - fearFloor(now[segment], segment)
                XCTAssertLessThanOrEqual(excess, (excessBefore[segment] ?? 0) + 0.05,
                                         "§2.10 case 2: turn \(game.turnNumber) \(segment.rawValue) fear above its floor grew (\(excessBefore[segment] ?? 0) → \(excess)) with no new repression; fear must decay toward 0.25·coverage + 0.1·injustice plus what §3.4's renewal holds above it")
                let aboveEquilibrium = now[segment].fear - fearEquilibrium(now[segment], segment)
                XCTAssertLessThanOrEqual(aboveEquilibrium, (aboveEquilibriumBefore[segment] ?? 0) + 0.05,
                                         "§2.10 case 2: turn \(game.turnNumber) \(segment.rawValue) fear above its renewed equilibrium grew (\(aboveEquilibriumBefore[segment] ?? 0) → \(aboveEquilibrium)) with no new repression; fear must decay toward the level §3.4's renewal holds it at")
                XCTAssertGreaterThanOrEqual(now[segment].fear, fearFloor(now[segment], segment) - 0.5,
                                            "§2.10 case 2: \(segment.rawValue) fear \(now[segment].fear) fell below its floor \(fearFloor(now[segment], segment))")
                excessBefore[segment] = excess
                aboveEquilibriumBefore[segment] = aboveEquilibrium
                if let floor = Self.memoryFloors[segment], now.memoryFloorActive {
                    XCTAssertGreaterThanOrEqual(now[segment].injustice, floor - 0.01,
                                                "§2.10 case 2: \(segment.rawValue) injustice \(now[segment].injustice) fell below its active memory floor \(floor) (the Year-99 file / the Removal of Year 35)")
                }
            }
        }
        let settled = truth(game)
        for segment in SegmentId.allCases {
            let excessNow = settled[segment].fear - fearFloor(settled[segment], segment)
            let excessAtStop = repressed[segment].fear - fearFloor(repressed[segment], segment)
            XCTAssertLessThan(excessNow, excessAtStop * 0.9,
                              "§2.10 case 2: \(segment.rawValue) fear above its floor barely decayed in 20 quiet turns (\(excessAtStop) → \(excessNow)); it halves in about 11")
            let aboveNow = settled[segment].fear - fearEquilibrium(settled[segment], segment)
            let aboveAtStop = repressed[segment].fear - fearEquilibrium(repressed[segment], segment)
            XCTAssertLessThan(aboveNow, aboveAtStop * 0.9,
                              "§2.10 case 2: \(segment.rawValue) fear above its renewed equilibrium barely decayed in 20 quiet turns (\(aboveAtStop) → \(aboveNow)); it halves in about 11")
        }
    }

    /// §2.3's equilibria hold (32, 29, 28, 28, 29, 36, 37 in table order,
    /// `societyFearEquilibrium`): with every input frozen at the opening and
    /// no act sending a fear impulse, §3.4's standing renewal (`fearRenewal`,
    /// §2.1's fearImpulse_s) keeps fear there instead of letting it sink to
    /// the floor (about 15, 11, 6.5, 15, 11.5, 6.5, 21). Two readings:
    ///
    /// 1. Held. Fear seated at its equilibrium, with injustice held at the
    ///    opening (the floor the renewal is derived from), stays within ±0.5
    ///    of it every turn for 40 turns. The derivation reads the saturation
    ///    at the equilibrium rather than at the decayed value, so the step's
    ///    own fixed point sits 0.1–0.3 above it (32.2, 29.2, 28.3, 28.2,
    ///    29.2, 36.3, 37.1); without the renewal fear would leave the band
    ///    in the first turn.
    /// 2. Over the horizon. From the real opening (fear above its
    ///    equilibrium, injustice depreciating), after 40 society steps, §2.7's
    ///    last passive checkpoint, each segment's fear is within ±1.5 of its
    ///    equilibrium. This is not a long-run claim: as injustice reaches its
    ///    memory floors the floor, and with it the level fear settles at,
    ///    keeps falling (the periphery's to about 34.7 after some 200 turns,
    ///    2.3 below its 37; every other segment ends within 1 of its own),
    ///    which is §2.3's depreciating asset; at turn 40 the periphery is
    ///    still coming down from its opening 50.
    ///
    /// Added at the post-merge balance pass (2026-10-18).
    func testFrozenFearRenewalHoldsTheStatedEquilibria() throws {
        for segment in SegmentId.allCases {
            XCTAssertGreaterThan(inputs.fearRenewal[segment] ?? 0, 0,
                                 "§2.1: SocietyInputs.opening must carry a positive \(segment.rawValue) fear renewal (fearImpulse_s); got \(inputs.fearRenewal[segment] ?? 0)")
        }
        func equilibrium(_ segment: SegmentId) -> Double {
            BalanceConfig.societyFearEquilibrium[segment.rawValue] ?? 0
        }

        // 1. Held at the opening floor.
        let held = try freshGame(tag: "fear_renewal_held")
        var seated = truth(held)
        let openingInjustice = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, seated[$0].injustice) })
        for segment in SegmentId.allCases {
            var fields = seated[segment]
            fields.fear = equilibrium(segment)
            seated[segment] = fields
        }
        society.save(seated, in: held)
        for _ in 0..<40 {
            step(held)
            var now = truth(held)
            for segment in SegmentId.allCases {
                XCTAssertEqual(now[segment].fear, equilibrium(segment), accuracy: 0.5,
                               "§2.3: turn \(held.turnNumber) \(segment.rawValue) fear \(now[segment].fear) left ±0.5 of its equilibrium \(equilibrium(segment)) with injustice held at the opening \(openingInjustice[segment] ?? 0); §3.4's renewal must hold it there (the bare floor is \(fearFloor(now[segment], segment)))")
                var fields = now[segment]
                fields.injustice = openingInjustice[segment] ?? fields.injustice
                now[segment] = fields
            }
            society.save(now, in: held)
        }

        // 2. From the real opening, at §2.7's turn-40 checkpoint.
        let game = try freshGame(tag: "fear_renewal")
        step(game, turns: 40)
        let settled = truth(game)
        for segment in SegmentId.allCases {
            XCTAssertEqual(settled[segment].fear, equilibrium(segment), accuracy: 1.5,
                           "§2.3: after 40 frozen society steps \(segment.rawValue) fear is \(settled[segment].fear); §3.4's renewal must hold it within ±1.5 of its stated equilibrium \(equilibrium(segment)) over §2.7's 40-turn horizon (the bare floor is \(fearFloor(settled[segment], segment)))")
        }
    }

    // MARK: - 3. Preemption (§2.10 case 3)

    /// A preempted incident never happens: it sends `quietPreemption` with
    /// I = m, which feeds the pent stock (+0.25·I, §2.4's row) once, when the
    /// impulse lands, and it removes no organization directly (the
    /// organizers leave through §3's disruption rate, R4). The P1 ruling:
    /// the Dynamics lane's impulse row owns the pent add, so
    /// `resolveIncidentEffects` adds none itself; it only enqueues.
    func testPreemptedIncidentFeedsPentStockAndRemovesNoOrganizationDirectly() throws {
        let game = try freshGame()
        var state = truth(game)
        // Below organization's clamp, so a direct removal would show.
        var workers = state[.workers]
        workers.organization = 30
        state[.workers] = workers
        let pentBefore = state.pent["zone_2"] ?? 0
        let caught = incident(.strike, "zone_2", .workers, magnitude: 6, outcome: .preempted, turn: game.turnNumber)

        society.resolveIncidentEffects(&state, incidents: [caught], inputs: inputs, game: game)

        XCTAssertEqual(state[.workers].organization, 30, accuracy: 0.001,
                       "§2.10 case 3: preemption removes no organization directly (30 → \(state[.workers].organization)); arrests reach organization only through §3's disruption rate (R4)")
        // The stock decays 10% a turn before the turn's additions (§2.6); a
        // preempted incident adds nothing to it here.
        let decayedBefore = pentBefore * (1 - BalanceConfig.societyPentDecay)
        XCTAssertEqual(state.pent["zone_2"] ?? 0, decayedBefore, accuracy: 0.001,
                       "§2.10 case 3 / P1 ruling: resolveIncidentEffects must not add a preempted incident's pent itself (zone_2 \(decayedBefore) → \(state.pent["zone_2"] ?? 0)); the quietPreemption impulse's §2.4 row adds 0.25·I when it lands, so a second add counts it twice")

        // Outside the step `enqueue` saves the impulse into the game's queue;
        // inside it, into the step's working copy. Either way it waits.
        let pending = (state.pendingImpulses + truth(game).pendingImpulses).filter {
            $0.kind == .quietPreemption && $0.regionId == "zone_2" && abs($0.intensity - 6) < 0.01
                && ($0.segmentWeights[SegmentId.workers.rawValue] ?? 0) > 0
        }
        XCTAssertEqual(pending.count, 1,
                       "§2.10 case 3: a preempted incident must enqueue exactly one quietPreemption with I = m (6) on the organizers' segment in zone_2 (found \(pending.count))")

        // Landing it adds the pent once, and the kin injustice 0.05·I at the
        // quiet reach d (workers in zone_2: about 41%).
        var landed = state
        for impulse in pending { society.landImpulse(impulse, in: &landed, inputs: inputs, game: game) }
        XCTAssertEqual((landed.pent["zone_2"] ?? 0) - decayedBefore, 0.25 * 6, accuracy: 0.1,
                       "§2.10 case 3: a preempted magnitude-6 incident must add 0.25·m = 1.5 to zone_2's pent stock, once, through its quietPreemption impulse (was \(decayedBefore), now \(landed.pent["zone_2"] ?? 0))")
        XCTAssertGreaterThan(landed[.workers].injustice, state[.workers].injustice + 0.01,
                             "§2.4: quietPreemption gives the organizers' kin injustice +0.05·I at the quiet reach (\(state[.workers].injustice) → \(landed[.workers].injustice))")
        XCTAssertEqual(landed[.workers].organization, 30, accuracy: 0.001,
                       "§2.10 case 3 / R4: the impulse itself removes no organization either (30 → \(landed[.workers].organization))")
    }

    /// The P1 ruling: a visible incident raises its segment's organization
    /// once, at the next step, through the Dynamics lane's organization
    /// update (+0.3·m/5 from last turn's visible incidents, at most +2 a
    /// turn, §2.3). `resolveIncidentEffects` must not apply the bump again.
    func testAVisibleIncidentRaisesOrganizationOnceAtTheNextStep() throws {
        let game = try freshGame(tag: "org_bump")
        func atThirty(_ state: SocietyState) -> SocietyState {
            var copy = state
            var workers = copy[.workers]
            workers.organization = 30   // below the clamp, so a bump would show
            copy[.workers] = workers
            return copy
        }

        var resolved = atThirty(truth(game))
        let spark = incident(.protest, "zone_2", .workers, magnitude: 8, outcome: .visible, turn: game.turnNumber)
        society.resolveIncidentEffects(&resolved, incidents: [spark], inputs: inputs, game: game)
        XCTAssertEqual(resolved[.workers].organization, 30, accuracy: 0.001,
                       "P1 ruling: resolveIncidentEffects must not raise organization for a visible incident (30 → \(resolved[.workers].organization)); the next step's organization update adds the +0.3·m/5, and a second bump counts it twice")

        // The next step reads the incident from the feed, dated last turn.
        var withSpark = atThirty(truth(game))
        withSpark.incidents.append(incident(.protest, "zone_2", .workers, magnitude: 8, outcome: .visible,
                                            turn: game.turnNumber - 1))
        var without = atThirty(truth(game))
        society.updateOrganization(&withSpark, inputs: inputs, game: game)
        society.updateOrganization(&without, inputs: inputs, game: game)
        let bump = withSpark[.workers].organization - without[.workers].organization
        XCTAssertEqual(bump, min(2, 0.3 * 8 / 5), accuracy: 0.01,
                       "§2.3: last turn's visible magnitude-8 workers' incident adds 0.3·m/5 = 0.48 to workers' organization in the step (got \(bump))")
    }

    // MARK: - 4. No self-feeding (§2.10 case 4)

    /// After one visible magnitude-8 spark at the opening and no new sparks,
    /// national participation falls every round and is below 0.5% (quiet) by
    /// the third round.
    func testNoSelfFeedingAfterAMagnitudeEightSpark() throws {
        let game = try freshGame()
        var state = truth(game)
        let spark = incident(.protest, "zone_2", .workers, magnitude: 8, outcome: .visible, turn: game.turnNumber)

        round(&state, sparks: [spark], game: game)
        let first = SocietyTruth.nationalParticipation(state, game: game)
        XCTAssertGreaterThan(first, 0,
                             "§2.10 case 4: a visible magnitude-8 spark must put some of the street out (national participation stayed 0)")

        round(&state, sparks: [], game: game)
        let second = SocietyTruth.nationalParticipation(state, game: game)
        XCTAssertLessThan(second, first,
                          "§2.10 case 4: with no new spark participation must fall every round (round 1 \(first)% → round 2 \(second)%)")

        round(&state, sparks: [], game: game)
        let third = SocietyTruth.nationalParticipation(state, game: game)
        XCTAssertLessThan(third, second,
                          "§2.10 case 4: with no new spark participation must fall every round (round 2 \(second)% → round 3 \(third)%)")
        XCTAssertLessThan(third, 0.5,
                          "§2.10 case 4: a lone magnitude-8 spark must be below the stirring stage (0.5%) by the third round; it is at \(third)%")
        XCTAssertEqual(state.stage, .quiet, "§2.10 case 4: the street is quiet again by the third round (stage \(state.stage.rawValue))")
    }

    // MARK: - 5. The capital's youth (§2.10 case 5)

    /// A magnitude-12 spark in zone_1 youth at the opening reaches the
    /// uprising stage only after three or more rounds (§2.7: about six);
    /// with fear at its floor and real support 10 lower, within three.
    func testMagnitudeTwelveCapitalYouthSparkReachesUprisingOnlyAfterThreeRounds() throws {
        let game = try freshGame()
        let spark = incident(.protest, "zone_1", .youth, magnitude: 12, outcome: .visible, turn: game.turnNumber)

        func roundsToUprising(_ state: inout SocietyState) -> Int? {
            round(&state, sparks: [spark], game: game)
            if state.stage == .uprising { return 1 }
            for n in 2...12 {
                round(&state, sparks: [], game: game)
                if state.stage == .uprising { return n }
            }
            return nil
        }

        var opening = truth(game)
        let roundsAtOpening = roundsToUprising(&opening)
        XCTAssertNotNil(roundsAtOpening,
                        "§2.10 case 5 / §2.7: a magnitude-12 zone_1 youth spark at the opening keeps growing and reaches the uprising stage (in about 6 rounds); it never did in 12 rounds (stage \(opening.stage.rawValue), national participation \(SocietyTruth.nationalParticipation(opening, game: game))%)")
        if let roundsAtOpening {
            XCTAssertGreaterThanOrEqual(roundsAtOpening, 3,
                                        "§2.10 case 5: at the opening the uprising stage must take 3 or more rounds, not \(roundsAtOpening)")
        }

        // A hollowed regime: fear at its floor, private support 10 lower.
        var hollow = truth(game)
        for segment in SegmentId.allCases {
            var fields = hollow[segment]
            fields.fear = fearFloor(fields, segment)
            fields.realSupport = max(0, fields.realSupport - 10)
            fields.expressedSupport = max(fields.realSupport, fields.expressedSupport - 10)
            hollow[segment] = fields
        }
        society.recomputeCells(&hollow, inputs: inputs, game: game)
        let roundsWhenHollow = roundsToUprising(&hollow)
        XCTAssertNotNil(roundsWhenHollow,
                        "§2.10 case 5: with fear at its floor and real support 10 lower the same spark must reach the uprising stage")
        if let roundsWhenHollow {
            XCTAssertLessThanOrEqual(roundsWhenHollow, 3,
                                     "§2.10 case 5: with fear at its floor and real support 10 lower the uprising stage must come within 3 rounds, not \(roundsWhenHollow)")
        }
    }

    // MARK: - 6. One card a turn (§2.10 case 6)

    /// A society candidate and `RegionSecessionService`'s own cards share one
    /// list, one cap and the per-region cooldown keys (§2.6).
    func testOneCrisisCardAcrossBothSourcesWithSharedCooldownKeys() throws {
        // Every other region is on cooldown, so the society candidate in
        // zone_2 is the card this turn.
        let game = try freshGame(tag: "cards")
        game.turnNumber = 7   // past the onboarding turns (1–4), not an anniversary
        for region in game.regions where region.regionId != "zone_2" {
            game.setIntVariable("regional_event_cooldown_\(region.regionId)", game.turnNumber - 1)
        }
        var state = truth(game)
        state.cardCandidates = [SocietyCardCandidate(regionId: "zone_2", segment: SegmentId.workers.rawValue, type: .strike, magnitude: 7)]
        society.save(state, in: game)

        let cards = RegionSecessionService.shared.generateRegionalEvents(for: game)
        XCTAssertEqual(cards.count, 1,
                       "§2.10 case 6: a turn with a society candidate (zone_2 strike, m 7) must yield exactly one regional card across both sources; got \(cards.count)")
        XCTAssertEqual(cards.first?.regionId, "zone_2",
                       "§2.10 case 6: with every other region on cooldown the one card must be the society candidate's region zone_2, not \(cards.first?.regionId ?? "none")")
        XCTAssertEqual(cards.first?.eventType, .laborStrike,
                       "§2.10 case 6 / §2.6: a society strike candidate becomes a `laborStrike` card (got \(cards.first.map { "\($0.eventType)" } ?? "none"))")
        XCTAssertEqual(game.intVariable("regional_event_cooldown_zone_2"), game.turnNumber,
                       "§2.10 case 6: the society card must set the shared cooldown key regional_event_cooldown_zone_2 to this turn")

        // A society candidate in a region on cooldown raises nothing.
        let cooled = try freshGame(seed: 43, tag: "cards_cooldown")
        cooled.turnNumber = 7
        for region in cooled.regions {
            cooled.setIntVariable("regional_event_cooldown_\(region.regionId)", cooled.turnNumber - 1)
        }
        var cooledState = truth(cooled)
        cooledState.cardCandidates = [SocietyCardCandidate(regionId: "zone_2", segment: SegmentId.workers.rawValue, type: .strike, magnitude: 7)]
        society.save(cooledState, in: cooled)
        let none = RegionSecessionService.shared.generateRegionalEvents(for: cooled)
        XCTAssertTrue(none.isEmpty,
                      "§2.10 case 6: a society candidate in a region on cooldown raises no card (the per-region cooldown key is shared); got \(none.map(\.regionId))")
    }

    // MARK: - 7. The public ledger (§2.10 case 7)

    /// Conditions reach the public number only through society, and a direct
    /// write fades: +10 is still +6 after five turns (10% a turn).
    func testFoodShortageReachesThePublicNumberOnlyThroughSocietyAndDirectWritesFade() throws {
        // A severe food shortage, full pipeline: no −3 on the first turn.
        let fed = try freshGame(seed: 42, tag: "fed")
        let starved = try freshGame(seed: 42, tag: "starved")
        starved.foodSupply = 10
        // foodSupply ≤ 30 is also the harvest-failure crisis. Its onset
        // (checkForEconomicCrisis: popularSupport −15) is an event, which §2.5
        // keeps as a fading shock; its ongoing tick, every turn the food stays
        // low, is the condition. Mark the crisis as already under way on both
        // games (the fed game's flag clears at once, its condition being
        // false), so the case measures the condition and not the onset.
        let harvestFailureKey = "economic_crisis_active_\(EconomicCrisisType.harvestFailure.rawValue)"
        for game in [fed, starved] { game.setIntVariable(harvestFailureKey, 1) }
        let ladder: [LadderPosition] = []
        func turn() {
            GameEngine.shared.endTurnUpdates(game: fed, ladder: ladder, recordHistory: true)
            GameEngine.shared.endTurnUpdates(game: starved, ladder: ladder, recordHistory: true)
            fed.turnNumber += 1
            starved.turnNumber += 1
            starved.foodSupply = min(starved.foodSupply, 10)
        }
        turn()
        XCTAssertEqual(starved.popularSupport, fed.popularSupport, accuracy: 1,
                       "§2.10 case 7: a food shortage must reach popularSupport only through grievance → real → expressed (a lag of turns), never as a direct write: applyEconomicPoliticalFeedback's −3, or the harvest-failure crisis's ongoing tick (−15/\(BalanceConfig.crisisOngoingTickDivisor) a turn) (fed \(fed.popularSupport), starved \(starved.popularSupport) after one turn)")
        turn()
        XCTAssertEqual(truth(starved).publicShock, truth(fed).publicShock, accuracy: 1,
                       "§2.10 case 7: the shortage must write nothing to popularSupport directly, so it adds nothing to publicShock (fed \(truth(fed).publicShock), starved \(truth(starved).publicShock))")

        // Over six turns the shortage shows in private support; over twelve in
        // the public number (§2.10 moves EconomyVerificationTests' ripple here).
        for _ in 0..<4 { turn() }
        XCTAssertLessThan(society.nationalReal(truth(starved)), society.nationalReal(truth(fed)) - 1,
                          "§2.10 case 7: six turns of a severe food shortage must lower national real support (fed \(society.nationalReal(truth(fed))), starved \(society.nationalReal(truth(starved))))")
        for _ in 0..<6 { turn() }
        XCTAssertLessThanOrEqual(starved.popularSupport, fed.popularSupport - 2,
                                 "§2.10 case 7: twelve turns of a severe food shortage must show in the public number (fed \(fed.popularSupport), starved \(starved.popularSupport))")

        // A direct +10 write fades through publicShock: +6 after five turns.
        let shocked = try freshGame(seed: 7, tag: "shock")
        shocked.applyStat("popularSupport", change: 10)
        step(shocked, turns: 5)
        let expressed = Int(society.nationalExpressed(truth(shocked)).rounded())
        XCTAssertEqual(shocked.popularSupport - expressed, 6, accuracy: 1,
                       "§2.10 case 7 / §2.5: a direct +10 write to popularSupport must be worth +6 after five turns (publicShock decays 10% a turn); the public number is \(shocked.popularSupport) against expressed support \(expressed), publicShock \(truth(shocked).publicShock)")
    }

    // MARK: - 8. Anchors (§2.10 case 8)

    /// The instability term and effort_r equal today's values at bootstrap, so
    /// no region changes status at the opening.
    func testInstabilityTermAndEffortEqualTodaysValuesAtBootstrap() throws {
        let game = try freshGame()
        XCTAssertFalse(game.regions.isEmpty, "a bootstrapped game has regions")
        for region in game.regions.sorted(by: { $0.regionId < $1.regionId }) {
            let today = Double((100 - region.popularLoyalty) / 3)
            XCTAssertEqual(society.instabilityTerm(regionId: region.regionId, game: game), today, accuracy: 0.001,
                           "§2.10 case 8: \(region.regionId)'s society instability term must equal today's (100 − popularLoyalty)/3 = \(today) at bootstrap")
            XCTAssertEqual(society.effort(regionId: region.regionId, game: game), Double(region.popularLoyalty), accuracy: 0.001,
                           "§2.10 case 8: \(region.regionId)'s effort_r must equal popularLoyalty \(region.popularLoyalty) at bootstrap")
        }
        // The anchors hold through a step with frozen inputs: loyalty stays put.
        let loyalties = Dictionary(uniqueKeysWithValues: game.regions.map { ($0.regionId, $0.popularLoyalty) })
        step(game)
        for region in game.regions.sorted(by: { $0.regionId < $1.regionId }) {
            XCTAssertEqual(Double(region.popularLoyalty), Double(loyalties[region.regionId] ?? 0), accuracy: 1,
                           "§2.5: with frozen inputs \(region.regionId)'s popularLoyalty must stay at its anchor within ±1 after one step (\(loyalties[region.regionId] ?? 0) → \(region.popularLoyalty))")
        }
    }

    // MARK: - 9. Restricted (§2.10 case 9)

    /// `restricted` is the sum of §3's flags, bans and detentions, §5's listed
    /// share and §2's watch list and register; nothing is counted twice.
    func testRestrictedEqualsTheSumOfItsComponents() throws {
        let game = try freshGame()
        func check(_ state: SocietyState, _ label: String) {
            for segment in SegmentId.allCases {
                let watch: Double = state.benefitWatch[segment.rawValue] ?? 0
                let register: Double = state.lawList[segment.rawValue] ?? 0
                let expected = min(100, externalRestricted(segment) + watch + register)
                XCTAssertEqual(state[segment].restricted, expected, accuracy: 0.05,
                               "§2.10 case 9 (\(label)): \(segment.rawValue) restricted \(state[segment].restricted) must equal the sum of its saved components \(expected) (flagged + travel bans + detained + listed + watch list + register)")
            }
        }
        check(truth(game), "bootstrap")
        step(game)
        check(truth(game), "after one step")

        // §2's own register is a component: +20 on the periphery shows once.
        var state = truth(game)
        state.lawList[SegmentId.periphery.rawValue] = 20
        society.save(state, in: game)
        step(game)
        check(truth(game), "with a periphery register")
        let register: Double = truth(game).lawList[SegmentId.periphery.rawValue] ?? 0
        XCTAssertGreaterThan(register, 15, "§2.9: the register decays 10% a turn, it does not vanish (got \(register))")
    }

    /// §3's and §5's restricted components for a segment from the frozen inputs.
    private func externalRestricted(_ segment: SegmentId) -> Double {
        let flagged: Double = inputs.flaggedShare[segment] ?? 0
        let banned: Double = inputs.travelBanShare[segment] ?? 0
        let detained: Double = inputs.detainedShare[segment] ?? 0
        let listed: Double = inputs.listedShare[segment] ?? 0
        return flagged + banned + detained + listed
    }

    // MARK: - 10. Founders' Square (§2.10 case 10)

    /// §2.7's clock: three consecutive uprising steps end the regime in the
    /// streets, and held turns count toward it. The first two steps each
    /// stage the .critical card, whose dismissal applies Hold; the third
    /// writes `end_kind` = "square_streets". The game is over on that step,
    /// so no card is required there (the Cascade lane stages none).
    func testHeldTurnsCountTowardTheClockAndTheThirdUprisingStepWritesEndKind() throws {
        let game = try freshGame(tag: "square_clock")
        game.turnNumber = 7   // turns 7–9: past onboarding, no anniversary

        for clock in 1...2 {
            fillTheStreet(game)
            step(game)
            let state = truth(game)
            XCTAssertEqual(state.stage, .uprising,
                           "§2.10 case 10: with half of every cell out the step must end at the uprising stage (step \(clock): \(state.stage.rawValue), national participation \(SocietyTruth.nationalParticipation(state, game: game))%)")
            XCTAssertEqual(state.uprisingTurns, clock,
                           "§2.10 case 10: uprisingTurns counts consecutive uprising steps, held turns included (expected \(clock), got \(state.uprisingTurns))")
            XCTAssertNil(game.variables["end_kind"], "§2.10 case 10: no end_kind before the third uprising step (step \(clock))")
            guard let card = popSquareEvent(from: game) else {
                return XCTFail("§2.10 case 10: a step that ends at the uprising stage before the clock runs out must stage and queue the Founders' Square card (step \(clock))")
            }
            XCTAssertEqual(card.priority, .critical, "§2.10 case 10 / §2.7: Founders' Square is a .critical DynamicEvent")
            XCTAssertEqual(defaultAction(of: card), "square_hold",
                           "§7.4.4: while a hold remains the card's dismissal default is Hold (step \(clock), default \(defaultAction(of: card) ?? "none"))")
            let applied = DynamicEventResponseService.shared.applyDefaultResponse(for: card, game: game)
            XCTAssertEqual(squareAction(of: applied), "square_hold", "§2.10 case 10: dismissing the card applies Hold (step \(clock))")
            XCTAssertEqual(truth(game).holdsInRow, clock,
                           "§2.10 case 10: after \(clock) dismissal(s) holdsInRow must be \(clock) (got \(truth(game).holdsInRow))")
        }

        // The third uprising step, two of them held: the clock runs out.
        fillTheStreet(game)
        step(game)
        XCTAssertEqual(truth(game).uprisingTurns, 3,
                       "§2.10 case 10: held turns count toward the clock; the third consecutive uprising step is uprising turn 3 (got \(truth(game).uprisingTurns))")
        XCTAssertEqual(game.variables["end_kind"], "square_streets",
                       "§2.10 case 10: the third consecutive uprising step must write end_kind = \"square_streets\" (the regime fell in the streets); end_kind is \(game.variables["end_kind"] ?? "nil")")
        XCTAssertTrue(SocietyTruth.endedAtTheSquare(game), "the harness reads a Square ending from end_kind")
    }

    /// §7.4.4's dismissal defaults: Hold while a hold remains, at most two in
    /// a row, then Concede. Two held uprising steps, then a step at the mass
    /// stage: the clock stops, but the street has not gone home, so it is
    /// the same crisis and the holds do not reset (only a quiet street,
    /// Force or Concede ends the run). The card that comes back offers no
    /// third Hold, and its dismissal applies Concede.
    func testTheSquareDismissalAppliesHoldHoldThenConcede() throws {
        let game = try freshGame(tag: "square_defaults")
        game.turnNumber = 8   // steps on turns 8, 9 and 11; the dip on 10 runs no round, so no anniversary draw

        var defaults: [String] = []
        for clock in 1...2 {
            fillTheStreet(game)
            step(game)
            XCTAssertEqual(truth(game).stage, .uprising, "§2.10 case 10: the street is at the uprising stage (step \(clock))")
            guard let card = popSquareEvent(from: game) else {
                return XCTFail("§2.10 case 10: an uprising step must queue the Founders' Square card (step \(clock))")
            }
            let applied = DynamicEventResponseService.shared.applyDefaultResponse(for: card, game: game)
            defaults.append(squareAction(of: applied) ?? "none")
        }
        XCTAssertEqual(truth(game).holdsInRow, 2, "§2.10 case 10: two dismissals hold the night twice (holdsInRow \(truth(game).holdsInRow))")

        // A dip to the mass stage (7% everywhere: mass nationally, below the
        // capital's 15% route): the clock stops, the holds stand.
        setStreet(game, participation: 7)
        var dipped = truth(game)
        society.updateStageAndSquare(&dipped, inputs: inputs, game: game)
        society.save(dipped, in: game)
        game.turnNumber += 1
        XCTAssertEqual(truth(game).stage, .mass, "§2.7: 7% of the country out is the mass stage (got \(truth(game).stage.rawValue))")
        XCTAssertEqual(truth(game).uprisingTurns, 0, "§2.7: a step below the uprising stage stops the clock (uprisingTurns \(truth(game).uprisingTurns))")
        XCTAssertEqual(truth(game).holdsInRow, 2,
                       "§2.7 / §7.4.4: a dip to the mass stage is the same crisis, so the holds in a row stand (holdsInRow \(truth(game).holdsInRow))")

        // The street comes back: no hold remains, so the default is Concede.
        fillTheStreet(game)
        step(game)
        XCTAssertEqual(truth(game).stage, .uprising, "§2.10 case 10: the street is back at the uprising stage")
        XCTAssertEqual(truth(game).uprisingTurns, 1, "§2.7: the clock restarts after the dip (uprisingTurns \(truth(game).uprisingTurns))")
        guard let card = popSquareEvent(from: game) else {
            return XCTFail("§2.10 case 10: the uprising step after the dip must queue the Founders' Square card")
        }
        let offersHold = card.responseOptions?.contains { squareAction(of: $0) == "square_hold" } ?? false
        XCTAssertFalse(offersHold, "§2.7: Hold is allowed at most twice in a row; the third card must not offer it")
        XCTAssertEqual(defaultAction(of: card), "square_concede",
                       "§7.4.4: with no hold left the card's dismissal default is Concede (default \(defaultAction(of: card) ?? "none"))")
        let applied = DynamicEventResponseService.shared.applyDefaultResponse(for: card, game: game)
        defaults.append(squareAction(of: applied) ?? "none")
        XCTAssertEqual(defaults, ["square_hold", "square_hold", "square_concede"],
                       "§2.10 case 10 / §7.4.4: dismissing the Square must apply Hold while a hold remains (at most two in a row), then Concede; the defaults applied were \(defaults)")
        // Concede ends the run of holds; so does the Force a refused Concede
        // becomes when no hold remains (§2.7's Concede row).
        XCTAssertEqual(truth(game).holdsInRow, 0,
                       "§2.7: answering with Concede ends the run of holds (holdsInRow \(truth(game).holdsInRow))")
    }

    // MARK: - Ruling R22: Concede and Hold can end an uprising

    /// A youth-led crowd in the capital: `level` % of Kestrane's youth out,
    /// the rest of the capital in proportion (urbanMiddle 0.7, workers 0.35,
    /// entrepreneurs 0.3, periphery 0.15, retirees and rural 0.1), half a
    /// percent of every other cell. At the opening a level of 12 starts the
    /// first step at about 18% of the capital, 16 at about 28%, 55 at about 59%.
    private func setCapitalCrowd(_ game: Game, level: Double) {
        let shape: [SegmentId: Double] = [.youth: 1, .urbanMiddle: 0.7, .workers: 0.35, .entrepreneurs: 0.3,
                                          .retirees: 0.1, .rural: 0.1, .periphery: 0.15]
        var state = truth(game)
        for regionId in state.cells.keys.sorted() {
            for segment in SegmentId.allCases {
                state.cells[regionId]?[segment.rawValue] = regionId == capitalZone ? level * (shape[segment] ?? 0) : 0.5
            }
        }
        society.save(state, in: game)
    }

    private let capitalZone = "zone_1"

    private func capitalMobilization(_ game: Game) -> Double {
        SocietyTruth.mobilization(truth(game), regionId: capitalZone, game: game)
    }

    /// Answer the waiting Square card as a player would: its own response
    /// for `action`, through the event route.
    private func answerSquare(_ card: DynamicEvent, _ action: String, game: Game) throws {
        let response = try XCTUnwrap(card.responseOptions?.first { squareAction(of: $0) == action },
                                     "the Square card must offer \(action)")
        DynamicEventResponseService.shared.apply(response, game: game)
    }

    /// R22: a concession the Standing Committee backs ends the uprising. The
    /// two segments with the most people out go home (their cells ×0.2,
    /// every other cell ×0.5), the clock starts again, and the street is
    /// below the uprising stage at the next step. Their lesson is theirs
    /// alone (no shift on any other segment) and waits two turns: θ −3, an
    /// anniversary's worth, from the turn after next, for four turns.
    func testABackedConcessionSendsTheWinnersHomeAndStartsTheClockAgain() throws {
        let game = try freshGame(tag: "r22_concede")
        game.turnNumber = 11   // the answer lands on turn 12; its lesson runs 14–17
        setCapitalCrowd(game, level: 16)
        step(game)
        XCTAssertEqual(truth(game).stage, .uprising, "R22: a 16-level capital crowd is an uprising after one step (capital \(capitalMobilization(game))%)")
        let card = try XCTUnwrap(popSquareEvent(from: game), "R22: the uprising step queues the Square card")
        let before = truth(game)
        let answerTurn = game.turnNumber

        try answerSquare(card, "square_concede", game: game)
        let after = truth(game)
        XCTAssertEqual(after.holdsInRow, 0,
                       "R22: at the opening the Committee is two for, none against, so the concession is backed and not turned into a Hold (holdsInRow \(after.holdsInRow))")
        XCTAssertEqual(after.uprisingTurns, 0, "R22: a backed concession starts the uprising clock again (uprisingTurns \(after.uprisingTurns))")

        // Who went home: the ratio of each capital cell before and after.
        var winners: Set<String> = []
        for segment in SegmentId.allCases {
            let was = before.cells[capitalZone]?[segment.rawValue] ?? 0
            let now = after.cells[capitalZone]?[segment.rawValue] ?? 0
            guard was > 0.01 else { continue }
            let ratio = now / was
            if abs(ratio - BalanceConfig.societySquareConcedeWinnersParticipation) < 1e-6 {
                winners.insert(segment.rawValue)
            } else {
                XCTAssertEqual(ratio, BalanceConfig.societySquareConcedeParticipation, accuracy: 1e-6,
                               "R22: every cell but the winners' halves (\(segment.rawValue): ×\(ratio))")
            }
        }
        XCTAssertEqual(winners.count, 2, "R22: the two segments with the most people out go home, to a fifth (winners \(winners.sorted()))")

        step(game)
        let next = truth(game)
        XCTAssertNotEqual(next.stage, .uprising,
                          "R22: after a backed concession the street is below the uprising stage at the next step (capital \(capitalMobilization(game))%, stage \(next.stage.rawValue))")
        XCTAssertLessThan(capitalMobilization(game), BalanceConfig.societyUprisingCapitalPct,
                          "R22: the capital falls below its 15% route after the concession")
        XCTAssertNil(game.variables["end_kind"], "R22: a concession is not a Square ending")

        // The lesson: only the winners', capped at 3, from two turns after it landed.
        let lessons = next.thresholdShifts.filter { $0.fromTurn != nil }
        XCTAssertEqual(Set(lessons.compactMap(\.segment)), winners,
                       "R22: the concession's lesson goes to the conceded segments only (lessons on \(lessons.compactMap(\.segment).sorted()), winners \(winners.sorted()))")
        XCTAssertFalse(next.thresholdShifts.contains { $0.segment == nil && $0.amount < 0 },
                       "R22: no concession lowers every segment's threshold any more")
        for lesson in lessons {
            XCTAssertEqual(lesson.amount, -3, accuracy: 1e-9, "R22: the Square's lesson is capped at an anniversary's worth, θ −3 (got \(lesson.amount))")
            XCTAssertEqual(lesson.fromTurn, answerTurn + 2, "R22: the lesson waits two turns after the concession lands")
            XCTAssertEqual(lesson.untilTurn, answerTurn + 5, "R22: the lesson then lasts four turns")
            XCTAssertFalse(lesson.isLive(on: answerTurn + 1), "R22: the lesson is not in force while the crowd goes home")
            XCTAssertTrue(lesson.isLive(on: answerTurn + 2), "R22: the lesson is in force from the turn after next")
        }
    }

    /// R22: the curfew keeps part of the capital's own crowd at home. One
    /// night breaks a crowd just over the capital's 15% route, which without
    /// it grows on its own.
    func testOneCurfewBreaksACrowdJustOverTheEdge() throws {
        // The control: nobody answers, and the crowd grows.
        let control = try freshGame(tag: "r22_hold_control")
        control.turnNumber = 11
        setCapitalCrowd(control, level: 12)
        step(control)
        XCTAssertEqual(truth(control).stage, .uprising, "R22: a 12-level capital crowd is an uprising after one step (capital \(capitalMobilization(control))%)")
        let opening = capitalMobilization(control)
        XCTAssertLessThan(opening, 25, "R22: the case is a crowd just over the edge (capital \(opening)%)")
        _ = popSquareEvent(from: control)
        step(control)
        XCTAssertEqual(truth(control).stage, .uprising, "R22: unanswered, a crowd just over the edge stays out (capital \(capitalMobilization(control))%)")
        XCTAssertGreaterThan(capitalMobilization(control), opening, "R22: unanswered, it grows")

        // The same crowd, held for one night.
        let game = try freshGame(tag: "r22_hold_one")
        game.turnNumber = 11
        setCapitalCrowd(game, level: 12)
        step(game)
        let card = try XCTUnwrap(popSquareEvent(from: game), "R22: the uprising step queues the Square card")
        try answerSquare(card, "square_hold", game: game)
        XCTAssertEqual(truth(game).holdsInRow, 1, "R22: the night is held")
        for night in 1...2 {
            step(game)
            XCTAssertNotEqual(truth(game).stage, .uprising,
                              "R22: one night of curfew breaks a crowd just over the edge (step \(night) after the hold: capital \(capitalMobilization(game))%, stage \(truth(game).stage.rawValue))")
        }
        XCTAssertEqual(truth(game).uprisingTurns, 0, "R22: a broken crowd stops the clock")
        XCTAssertNil(game.variables["end_kind"])
    }

    /// R22: two nights of curfew thin a city that has come out, but do not
    /// send it home: the third uprising step ends the regime in the streets.
    func testTwoCurfewsDoNotBreakACityThatHasComeOut() throws {
        let game = try freshGame(tag: "r22_hold_city")
        game.turnNumber = 11
        setCapitalCrowd(game, level: 55)
        var mobilization: [Double] = []
        for night in 1...2 {
            step(game)
            XCTAssertEqual(truth(game).stage, .uprising, "R22: the city is still out (step \(night): capital \(capitalMobilization(game))%)")
            mobilization.append(capitalMobilization(game))
            let card = try XCTUnwrap(popSquareEvent(from: game), "R22: an uprising step queues the Square card (step \(night))")
            try answerSquare(card, "square_hold", game: game)
        }
        XCTAssertGreaterThan(mobilization[0], 45, "R22: the case is a city that has come out (capital \(mobilization[0])%)")
        XCTAssertLessThan(mobilization[1], mobilization[0], "R22: the first night's curfew thins the crowd (\(mobilization))")
        step(game)
        XCTAssertEqual(game.variables["end_kind"], "square_streets",
                       "R22: two nights do not send a city home; the third uprising step ends the regime in the streets (capital \(capitalMobilization(game))%, end_kind \(game.variables["end_kind"] ?? "nil"))")
    }

    // MARK: - 11. The periphery (§2.10 case 11)

    /// The periphery's file meter fires and resets at cumulative intensity 5;
    /// a periphery restricted share that reaches 25 writes one judgment entry.
    func testPeripheryFileMeterFiresAtFiveAndRestrictedTwentyFiveWritesOneJudgmentEntry() throws {
        let game = try freshGame(tag: "periphery")
        let openingEntries = JudgmentLedger.entries(in: game).count

        society.enqueue(.on(.periphery, kind: .visibleRepression, intensity: 3, visible: true, source: "sweep"), game: game)
        step(game)
        let afterFirst = truth(game).peripheryFileMeter
        XCTAssertEqual(afterFirst, 3, accuracy: 0.5,
                       "§2.10 case 11 / §2.2: a national coercive impulse of intensity 3 on the periphery must add 3 to peripheryFileMeter (got \(afterFirst))")

        society.enqueue(.on(.periphery, kind: .visibleRepression, intensity: 3, visible: true, source: "sweep"), game: game)
        step(game)
        let afterSecond = truth(game).peripheryFileMeter
        XCTAssertLessThan(afterSecond, afterFirst,
                          "§2.10 case 11: at cumulative intensity 6 the meter must have passed 5, queued a victim's file and reset (meter \(afterFirst) → \(afterSecond))")
        XCTAssertLessThanOrEqual(afterSecond, 1.5,
                                 "§2.10 case 11: after passing 5 the meter resets (to 0, or keeping the 1 above 5), got \(afterSecond)")

        // The register lifts the periphery's restricted share past 25.
        let marked = try freshGame(seed: 43, tag: "periphery_restricted")
        let markedOpening = JudgmentLedger.entries(in: marked).filter { JudgmentLedger.kind(of: $0) == "periphery_restricted" }.count
        var state = truth(marked)
        state.lawList[SegmentId.periphery.rawValue] = 22
        society.save(state, in: marked)
        step(marked)
        XCTAssertGreaterThanOrEqual(truth(marked)[.periphery].restricted, 25,
                                    "§2.10 case 11: with a 22-point register the periphery's restricted share must reach 25 (got \(truth(marked)[.periphery].restricted))")
        XCTAssertTrue(JudgmentLedger.has(kind: "periphery_restricted", in: marked),
                      "§2.10 case 11 / 8.1.3: a periphery restricted share of 25 must write a `periphery_restricted` entry into History's Judgment (R10); entries: \(JudgmentLedger.entries(in: marked))")
        step(marked)
        let peripheryEntries = JudgmentLedger.entries(in: marked).filter { JudgmentLedger.kind(of: $0) == "periphery_restricted" }
        XCTAssertEqual(peripheryEntries.count - markedOpening, 1,
                       "§2.10 case 11: the restricted-25 entry is written once, not every turn it holds (got \(peripheryEntries.count - markedOpening))")
        XCTAssertEqual(JudgmentLedger.entries(in: game).count, openingEntries,
                       "§2.10 case 11: the file meter alone writes no judgment entry; entries went \(openingEntries) → \(JudgmentLedger.entries(in: game).count)")
    }

    // MARK: - 12. Determinism and the bare game (§2.10 case 12)

    /// The same seed gives the same society state and RNG after eight steps,
    /// and a bare Game with no society_state is seeded lazily (one
    /// pseudo-region) and runs 100 pipeline turns.
    func testDeterminismUnderAFixedSeedAndALazilySeededBareGameRunsAHundredTurns() throws {
        let first = try freshGame(seed: 1234, tag: "det_a")
        let second = try freshGame(seed: 1234, tag: "det_b")
        step(first, turns: 8)
        step(second, turns: 8)
        XCTAssertEqual(first.variables[SocietyService.stateKey], second.variables[SocietyService.stateKey],
                       "§2.10 case 12 / 8.2.7: two games from seed 1234 must hold byte-identical society_state after eight society steps")
        XCTAssertEqual(first.variables["rng_seed"], second.variables["rng_seed"],
                       "§2.10 case 12: the society step's draws must leave two same-seed games on the same RNG state")
        XCTAssertEqual(first.popularSupport, second.popularSupport, "§2.10 case 12: the same seed writes the same public number")

        // A bare game: no regions, no board, no society_state.
        let bare = Game(campaignId: "society_bare")
        bare.variables["rng_seed"] = "99"
        try newContext().insert(bare)
        XCTAssertNil(bare.variables[SocietyService.stateKey], "a bare Game starts without society_state")
        let ladder: [LadderPosition] = []
        for _ in 0..<100 {
            GameEngine.shared.endTurnUpdates(game: bare, ladder: ladder, recordHistory: true)
            bare.turnNumber += 1
        }
        let seeded = truth(bare)
        XCTAssertEqual(seeded.cells.keys.sorted(), [SocietyService.pseudoRegionId],
                       "§2.10 case 12: a Game with no regions runs on one pseudo-region carrying the national shares; cells are keyed \(seeded.cells.keys.sorted())")
        XCTAssertEqual(seeded.segments.count, SegmentId.allCases.count, "§2.10 case 12: the lazy seed carries all seven segments")
        for (name, value) in [("stability", bare.stability), ("popularSupport", bare.popularSupport), ("eliteLoyalty", bare.eliteLoyalty)] {
            XCTAssertTrue((0...100).contains(value), "§2.10 case 12: \(name) left 0…100 after 100 bare turns: \(value)")
        }
        XCTAssertEqual(seeded.realHistory.count, 100, "§2.10 case 12: one realHistory entry a turn over 100 turns (got \(seeded.realHistory.count))")
        XCTAssertLessThanOrEqual(seeded.incidents.count, SocietyState.incidentCap, "§2.10: the incident feed is capped at 80")
    }

    // MARK: - §8.5's additions

    /// The adapters (8.2.4) are measured from Year 104, so every §4 offset is
    /// 0 at the opening and the four scalars match their stated values.
    func testAdapterOutputsAreZeroAtTheOpeningAndTheScalarsMatch() {
        for segment in SegmentId.allCases {
            XCTAssertEqual(inputs.targetOffsets[segment], .zero, "8.2.4: §4's targetOffsets are 0 at the opening (\(segment.rawValue))")
            XCTAssertEqual(inputs.falsificationPressureMult[segment] ?? 0, 1, accuracy: 0.001, "8.2.4: falsificationPressureMult is 1 at the opening (\(segment.rawValue))")
            XCTAssertEqual(inputs.orgRate[segment] ?? 1, 0, accuracy: 0.0001, "8.2.4: orgRate is 0 at the opening (\(segment.rawValue))")
            XCTAssertEqual(inputs.creditTerms[segment], .zero, "§5.12: §5's standing terms are 0 at the opening (\(segment.rawValue))")
        }
        XCTAssertEqual(inputs.deleteRate, 0.60, accuracy: 0.001, "8.2.4: deleteRate = min(1, censorCoordination/90) = 0.60 at the opening")
        XCTAssertEqual(inputs.infoQualityTerm, -18.7, accuracy: 0.05, "8.2.4: infoQualityTerm is −18.7 at the opening")
        XCTAssertEqual(inputs.sentimentBias[.urbanMiddle] ?? 0, 13.0, accuracy: 0.05, "8.2.4: sentimentBias is 13.0 at platform exposure 1")
        XCTAssertEqual(inputs.cascadeTerm, 0, accuracy: 0.001, "8.2.4: cascadeTerm is 0 at the opening (credibility 55, no cult)")
        XCTAssertEqual(inputs.credibility, 55, accuracy: 0.001, "R1: credibility reads 55 from §4")
        XCTAssertEqual(inputs.surveillanceInformation, 29.5, accuracy: 0.5, "8.2.4: surveillanceInformation is 29.5 at the opening")
        XCTAssertEqual(inputs.assessmentHalfWidth, 16, accuracy: 0.5, "8.2.4: the Data Administration half-width is ±16 at the opening")
        XCTAssertTrue(inputs.zoneBlackout.isEmpty, "§3: no connectivity suspension at the opening")
        XCTAssertTrue(inputs.preemptBonus.isEmpty, "§3: no gathering-alert bonus at the opening")
    }

    /// Timed terms are target terms with an end date (R15): a repeat with the
    /// same source replaces the entry, and expired entries are dropped at the
    /// start of the step.
    func testTimedTermsReplaceBySourceAndExpire() throws {
        let game = try freshGame(tag: "timed")
        let until = game.turnNumber + 1
        society.setTimedTerm(SocietyTimedTerm(source: "test_term", segments: [SegmentId.youth.rawValue: SocietyTermDelta(real: 5)], iq: 0, untilTurn: until), game: game)
        society.setTimedTerm(SocietyTimedTerm(source: "test_term", segments: [SegmentId.youth.rawValue: SocietyTermDelta(real: 3)], iq: -2, untilTurn: until), game: game)
        XCTAssertEqual(truth(game).timedTerms.count, 1, "R15: a second term with the same source replaces the first")
        XCTAssertEqual(truth(game).timedTerms["test_term"]?.segments[SegmentId.youth.rawValue]?.real, 3, "R15: the later term stands")

        step(game)   // turn 1: live
        step(game)   // turn 2 = untilTurn: still live
        XCTAssertNotNil(truth(game).timedTerms["test_term"], "R15: a term with untilTurn ≥ the current turn is live through that turn")
        step(game)   // turn 3: past untilTurn, dropped at the start of this step
        XCTAssertNil(truth(game).timedTerms["test_term"],
                     "R15: a timed term whose untilTurn (\(until)) has passed must be dropped at the start of the step (turn \(game.turnNumber - 1))")
    }

    /// An impulse sent between steps (the door other systems use, §2.1)
    /// waits in the saved queue, and the next step applies and clears it.
    func testAnImpulseSentBetweenStepsWaitsForTheNextStep() throws {
        let game = try freshGame(tag: "doors")
        society.enqueue(.on(.youth, kind: .grievanceShock, intensity: 2, visible: false, source: "test"), game: game)
        XCTAssertEqual(truth(game).pendingImpulses.count, 1, "§2.1: an impulse queues in society_state.pendingImpulses")
        step(game)
        XCTAssertTrue(truth(game).pendingImpulses.isEmpty, "§2.4: the step applies and clears the queue it loaded")
    }

    // MARK: - One writer per quantity (8.2.5 rule 4, the P1 rulings)

    /// The stage drain (§2.7: 0 / 0 / 1 / 2 / 4) is charged once a step, in
    /// the stability change (`applyStabilityChange` reads the stage
    /// `updateStageAndSquare` set). At the spreading stage with no incidents
    /// stability moves by the quiet recovery +0.5 less the drain 1 (§2.6).
    func testTheStageDrainIsChargedOnceAStep() throws {
        let game = try freshGame(tag: "drain")
        setStreet(game, participation: 3)   // 3% everywhere: spreading (2–5%), capital below 15%
        var state = truth(game)
        let before = Double(game.stability) + (state.statCarry.values["stability"] ?? 0)

        // The two places in the step that could charge it, in step order.
        society.updateStageAndSquare(&state, inputs: inputs, game: game)
        XCTAssertEqual(state.stage, .spreading, "§2.7: 3% of the country out is the spreading stage (got \(state.stage.rawValue))")
        society.applyStabilityChange(&state, incidents: [], game: game)

        let after = Double(game.stability) + (state.statCarry.values["stability"] ?? 0)
        XCTAssertEqual(after - before, 0.5 - 1, accuracy: 0.001,
                       "§2.6 / §2.7: at spreading with no incidents stability moves +0.5 − 1 = −0.5 a step (got \(after - before)); −1.5 means the stage drain was charged twice (updateStageAndSquare and applyStabilityChange)")
    }

    /// §2.8 / 8.2.5 rule 4: an `informationShock` moves IQ once, when the
    /// Dynamics lane lands it at the start of the step. §2.8's update is
    /// IQ += (IQ* − IQ)/4 + Σ one-off IQ effects this turn, with the drift
    /// taken from the stock the step started with, so the one-off lands
    /// whole: against a same-seed control, a −10 shock leaves IQ exactly 10
    /// lower after the step (IQ* reads neither). Updated at the P1
    /// integration: the test expected 10·(1 − 1/4) = 7.5, the shock drifting
    /// a quarter away in its own step, which §2.8's formula does not do.
    func testAnInformationShockMovesInformationQualityOnce() throws {
        let shocked = try freshGame(tag: "iq_shock")
        let control = try freshGame(tag: "iq_control")
        society.enqueue(SocietyImpulse(kind: .informationShock, segmentWeights: [:], regionId: nil,
                                       intensity: -10, visible: false, source: "test_blackout"), game: shocked)
        step(shocked)
        step(control)
        let difference = truth(shocked).informationQuality - truth(control).informationQuality
        XCTAssertEqual(difference, -10, accuracy: 0.05,
                       "§2.8: a −10 information shock lands once, whole: IQ must be 10 below the same-seed control after one step (got \(difference)); −7.5 means it drifted in its own step, about −17.5 or −20 that it was applied twice")
    }

    /// dev[r][s] lives in `state.cells[r]["<segment>.dev"]` (the Dynamics
    /// lane writes it each step), and every cell reader takes that one
    /// value: the Incidents lane's cell grievance g[r][s] = grievance_s +
    /// dev, the Cascade lane's dissent pool D = 100 − real_s + dev, and the
    /// Ledgers lane's regional grievance Σ_s mix·(grievance_s + dev) (§2.3).
    func testEveryCellReaderReadsTheOneStoredGrievanceDeviation() throws {
        let game = try freshGame(tag: "dev")
        step(game)
        let state = truth(game)
        let zones = SocietyGeography.zones(in: game)
        let cellGrievance = society.incidentCellGrievances(state, zones: zones)
        var stored = 0
        for zone in zones {
            let mix = SocietyGeography.mix[zone] ?? [:]
            let mixTotal = SegmentId.allCases.reduce(0.0) { $0 + (mix[$1] ?? 0) }
            var regional = 0.0
            for segment in SegmentId.allCases {
                let dev = state.cells[zone]?[segment.rawValue + ".dev"]
                if dev != nil { stored += 1 }
                let deviation = dev ?? 0
                let fields = state[segment]
                XCTAssertEqual(cellGrievance[zone]?[segment] ?? -1, max(0, min(100, fields.grievance + deviation)), accuracy: 0.001,
                               "§2.3: the Incidents lane's g[\(zone)][\(segment.rawValue)] must be grievance + the stored dev \(deviation)")
                XCTAssertEqual(society.cellDissent(state, regionId: zone, segment: segment),
                               max(0, min(100, 100 - fields.realSupport + deviation)), accuracy: 0.001,
                               "§2.7: the Cascade lane's D[\(zone)][\(segment.rawValue)] must be 100 − real + the stored dev \(deviation)")
                if mixTotal > 0 { regional += (mix[segment] ?? 0) / mixTotal * (fields.grievance + deviation) }
            }
            if mixTotal > 0 {
                let anchors = society.regionalAnchorValues(state, regionId: zone, game: game)
                XCTAssertEqual(anchors.grievance, regional, accuracy: 0.01,
                               "§2.3 / §2.5: the Ledgers lane's regional grievance for \(zone) must be Σ mix·(grievance + the stored dev) = \(regional), got \(anchors.grievance)")
            }
        }
        XCTAssertEqual(stored, zones.count * SegmentId.allCases.count,
                       "§2.3: the step stores dev[r][s] for every cell under \"<segment>.dev\" (stored \(stored) of \(zones.count * SegmentId.allCases.count))")
    }

    // MARK: - Levers (§2.9, ruling R2)

    /// The Portal's state is §2's (R2): `.portal(r)` sets responsiveness,
    /// its upkeep line follows 0 / 0.3 / 0.8 / 1.5, billed from the turn
    /// after signing like every order (§8.2.3), and answering teaches that
    /// pressure works (protestLearning +0.5·(r − 1) a turn).
    func testPortalResponsivenessSetsUpkeepAndProtestLearning() throws {
        let game = try freshGame(tag: "portal")
        let directivePoints = game.directivePoints
        func upkeep() -> Double { society.upkeepBreakdown(game: game).reduce(0.0) { $0 + $1.amount } }
        let before = upkeep()
        XCTAssertTrue(society.apply(.portal(3), game: game),
                      "§2.9: `.portal(3)` is available at the opening (1 DP, which GridOrderService.sign takes)")
        XCTAssertEqual(game.directivePoints, directivePoints,
                       "§2.10: apply executes after GridOrderService.sign has taken the point; it must not charge directive points itself")
        let state = truth(game)
        XCTAssertEqual(state.portalResponsiveness, 3, "R2: Portal responsiveness is §2's field (got \(state.portalResponsiveness))")
        XCTAssertEqual(upkeep(), before, accuracy: 0.001,
                       "§8.2.3: an order signed this turn is billed from next turn; this turn's bill still carries the Portal at r 1 (upkeep \(before) → \(upkeep()))")
        let learning = state.protestLearning
        step(game)
        let after = upkeep()
        XCTAssertEqual(after - before, 1.5 - 0.3, accuracy: 0.05,
                       "§2.9: from the next turn the Portal line goes from 0.3 (r 1) to 1.5 (r 3); upkeep \(before) → \(after)")
        XCTAssertEqual(truth(game).protestLearning, learning * 0.95 + 0.5 * 2, accuracy: 0.05,
                       "§2.9: protestLearning ← PL·0.95 + 0.5·max(0, r − 1) a step at r 3 (\(learning) → \(truth(game).protestLearning))")
        XCTAssertFalse(society.apply(.portal(4), game: game), "§2.9: responsiveness runs 0–3")
    }

    /// §8.5: Portal r changes the band. IQ* carries +2 per Portal level
    /// above 1 (§2.8), so an answering Portal raises information quality
    /// and every instrument's band factor 0.4 + 1.2·(1 − IQ/100) narrows.
    /// (Its petition weight is the Incidents lane's draw term and §5's I_r
    /// is P4's; neither is observable here without the draw.)
    func testPortalResponsivenessRaisesInformationQualityAndNarrowsTheBands() throws {
        let answering = try freshGame(tag: "portal_open")
        let token = try freshGame(tag: "portal_token")
        XCTAssertTrue(society.apply(.portal(3), game: answering), "§2.9: `.portal(3)` is available at the opening")
        step(answering, turns: 4)
        step(token, turns: 4)
        let open = truth(answering).informationQuality
        let closed = truth(token).informationQuality
        XCTAssertGreaterThan(open, closed + 1,
                             "§2.8: IQ* is +4 at Portal 3 against Portal 1, so after four turns (IQ moves a quarter of the way a turn) information quality must be about 2.7 higher (Portal 3: \(open), Portal 1: \(closed))")
        let band = { (iq: Double) in 0.4 + 1.2 * (1 - iq / 100) }
        XCTAssertLessThan(band(open), band(closed), "§2.8: a higher IQ narrows every instrument's band (factor \(band(open)) against \(band(closed)))")
    }

    /// The survey (§2.8): 8 treasury and a 4-turn cooldown; the turn it
    /// reports, it is the best estimate of private support.
    func testSurveyChargesItsCostAndBecomesTheEstimate() throws {
        let game = try freshGame(tag: "survey")
        let treasury = game.treasury
        XCTAssertTrue(society.apply(.survey, game: game), "§2.8: a survey can be commissioned at the opening (the inherited one is not a cooldown)")
        XCTAssertEqual(game.treasury, treasury - 8, "§2.8: a survey costs 8 treasury when signed (treasury \(treasury) → \(game.treasury))")
        XCTAssertFalse(society.apply(.survey, game: game), "§2.8: a second survey inside the 4-turn cooldown is refused")
        step(game)
        let estimate = society.estimate(.realSupport, segment: .youth, regionId: nil, game: game)
        XCTAssertEqual(estimate?.source, .survey,
                       "§2.8: the turn a survey reports, it is the best estimate of a segment's private support (source \(estimate.map { "\($0.source)" } ?? "none"))")
        if let estimate {
            XCTAssertEqual(estimate.value, truth(game)[.youth].realSupport - 2, accuracy: 3 * estimate.halfWidth + 0.5,
                           "§2.8: a survey reads real support −2 with its band (estimate \(estimate.value) ± \(estimate.halfWidth), truth \(truth(game)[.youth].realSupport))")
        }
    }

    // MARK: - The harness hook (§2.10, §7.8)

    /// GreedyControl plays society through Grid orders: each move is signed
    /// with `GridOrderService.sign`, which takes 1 point (the Grid's
    /// earmarked points first, then the general pool) and runs
    /// `SocietyService.apply`. The legacy strategies keep the hook nil.
    func testGreedyControlSignsSocietyOrdersSpendingGridPointsFirst() async throws {
        let control = try await SimulationRunner().run(seed: 1, strategy: GreedyControlStrategy(), maxTurns: 2)
        let moves = control.ledgers.flatMap(\.controlMoves).filter { $0.hasPrefix("society:") }
        XCTAssertTrue(moves.contains("society: survey"),
                      "§2.10: on turn 1 (treasury 55 ≥ 30, no survey yet) GreedyControl commissions a survey and GridOrderService.sign → SocietyService.apply executes it; society moves were \(moves)")
        let applied = moves.filter { !$0.hasSuffix("(refused)") }.count
        let spend = control.totalSpentByHook["society"] ?? HookSpend()
        XCTAssertEqual(spend.dp + spend.gridDP, applied,
                       "§2.9 / §7.1.7: every applied society order costs 1 point, booked under the \"society\" hook (moves \(moves), spent \(spend))")
        XCTAssertEqual(control.ledgers.first?.spentByHook["society"]?.gridDP, 1,
                       "§7.1.7: Grid points pay first; turn 1's directive phase regenerates one Grid point and the first society order spends it (turn 1 spent \(control.ledgers.first?.spentByHook["society"].map { "\($0)" } ?? "nothing"))")

        let legacy = try await SimulationRunner().run(seed: 1, strategy: GreedyStrategy(), maxTurns: 2)
        XCTAssertFalse(legacy.ledgers.flatMap(\.controlMoves).contains { $0.hasPrefix("society:") },
                       "§8.4: the legacy Greedy keeps nextSocietyMove nil, so its windows stay comparable")
        XCTAssertEqual(legacy.totalGridDPSpent, 0, "§8.4: the legacy Greedy spends no Grid points")
    }
}
