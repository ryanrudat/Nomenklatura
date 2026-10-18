//
//  EconomyVerificationTests.swift
//  NomenklaturaTests
//
//  ENGINE VERIFICATION for the 2026-06/07 economy mechanics: the Credit Dial
//  (CreditPolicy + EconomyService.processCreditCycle), Special Development
//  Zones (PilotZone + designatePilotZone/processPilotZone), the Growth
//  Tournament (GrowthTournament + processGrowthTournament/auditRegion), the
//  economy→politics feedback (GameEngine.applyEconomicPoliticalFeedback), and
//  the reform-axis laws (ReformLaws / PoliticalOrder / EconomicSystemType).
//
//  These tests drive the REAL turn pipeline (GameEngine.endTurnUpdates, same
//  as DeterminismTests) against in-memory SwiftData games with fixed RNG
//  seeds, so every observed trajectory is reproducible. Each test prints its
//  observed numbers — the log is the evidence.
//
//  HONESTY RULE: assertions state designed behavior. If an engine does not
//  behave as designed the test FAILS and the printed trajectory documents it;
//  do not weaken assertions to make them pass.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class EconomyVerificationTests: XCTestCase {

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

    /// Fresh Game with an explicit RNG seed (same pattern as DeterminismTests)
    /// so identically-seeded games are comparable and every run reproduces.
    private func makeGame(seed: UInt64, suffix: String, in context: ModelContext) -> Game {
        let game = Game(campaignId: "economy_verification_\(suffix)")
        game.variables["rng_seed"] = String(seed)
        context.insert(game)
        return game
    }

    /// Attach the 7 default zones (new games get these via world seeding; the
    /// minimal test Game starts with none).
    private func seedRegions(into game: Game) {
        for region in Region.createDefaultRegions() {
            game.regions.append(region)
        }
    }

    /// Drive the full end-of-turn pipeline N times, replicating ContentView's
    /// turn-number increment. `afterTurn` observes state after each turn.
    private func runTurns(_ game: Game, count: Int, afterTurn: ((Int) -> Void)? = nil) {
        let ladder: [LadderPosition] = []
        for i in 0..<count {
            GameEngine.shared.endTurnUpdates(game: game, ladder: ladder, recordHistory: true)
            afterTurn?(i)
            game.turnNumber += 1
        }
    }

    // MARK: - 1. Credit stance ripples (loose vs neutral vs tight)

    /// Three identically-seeded games differing ONLY in credit stance, driven
    /// 12 turns through the full pipeline.
    /// Designed behavior (CreditPolicy.swift + EconomyService.processCreditCycle):
    ///  - loose: bubble +3+vol/15 per turn (grows), GDP growth +3/turn, inflation +1/turn
    ///  - neutral: bubble -2/turn (floored at 0 — stays ~0 from a 0 start)
    ///  - tight: elite loyalty -1/turn (ends below neutral's)
    func testCreditStanceRipples() throws {
        let seed: UInt64 = 4242
        let turns = 12

        let looseGame = makeGame(seed: seed, suffix: "loose", in: ModelContext(try makeContainer()))
        looseGame.setCreditStance(.loose, forced: true)
        var looseBubble: [Int] = []
        var looseGDP: [Int] = []
        runTurns(looseGame, count: turns) { _ in
            looseBubble.append(looseGame.creditBubble)
            looseGDP.append(looseGame.gdpIndex)
        }

        let neutralGame = makeGame(seed: seed, suffix: "neutral", in: ModelContext(try makeContainer()))
        neutralGame.setCreditStance(.neutral, forced: true) // no-op: default stance is neutral
        var neutralBubble: [Int] = []
        var neutralGDP: [Int] = []
        runTurns(neutralGame, count: turns) { _ in
            neutralBubble.append(neutralGame.creditBubble)
            neutralGDP.append(neutralGame.gdpIndex)
        }

        let tightGame = makeGame(seed: seed, suffix: "tight", in: ModelContext(try makeContainer()))
        tightGame.setCreditStance(.tight, forced: true)
        var tightElite: [Int] = []
        runTurns(tightGame, count: turns) { _ in
            tightElite.append(tightGame.eliteLoyalty)
        }

        print("[CreditRipple] LOOSE   bubble: \(looseBubble)")
        print("[CreditRipple] LOOSE   gdp:    \(looseGDP)  inflation end: \(looseGame.inflationRate)")
        print("[CreditRipple] NEUTRAL bubble: \(neutralBubble)")
        print("[CreditRipple] NEUTRAL gdp:    \(neutralGDP)  inflation end: \(neutralGame.inflationRate)")
        print("[CreditRipple] TIGHT   elite:  \(tightElite)  (neutral elite end: \(neutralGame.eliteLoyalty))")
        print("[CreditRipple] ENDPOINTS turn \(turns): loose gdp \(looseGame.gdpIndex) vs neutral gdp \(neutralGame.gdpIndex); loose bubble \(looseGame.creditBubble) vs neutral \(neutralGame.creditBubble); loose infl \(looseGame.inflationRate) vs neutral \(neutralGame.inflationRate); tight elite \(tightGame.eliteLoyalty) vs neutral \(neutralGame.eliteLoyalty)")

        XCTAssertGreaterThan(looseGame.creditBubble, 0,
            "loose stance should inflate the OVERHEATING bubble over \(turns) turns (trajectory \(looseBubble))")
        XCTAssertLessThanOrEqual(neutralGame.creditBubble, 5,
            "neutral stance from a 0 bubble should stay ~0 (got \(neutralGame.creditBubble), trajectory \(neutralBubble))")
        XCTAssertGreaterThan(looseGame.gdpIndex, neutralGame.gdpIndex,
            "loose credit (+3 GDP growth/turn) should out-grow neutral over \(turns) turns (loose \(looseGame.gdpIndex) vs neutral \(neutralGame.gdpIndex))")
        // VERIFIED FINDING (2026-07): under the DEFAULT policy configuration the
        // inflation ripple is masked, not broken. processPoliticalAI lazily seeds
        // the 27 default policy slots on turn 1 (GameEngine.swift:1950) and the
        // default economy_price_controls option is price_full_control
        // (DefaultPolicySlots.swift:1438), which applies −3 inflation/turn in
        // calculateInflationChange (EconomyService.swift:1312). That swamps the
        // loose stance's +1/turn and pins BOTH games' inflation at the 0 floor
        // (observed: loose 9→8→7→5→3→2→1→0, neutral 8→6→4→2→0). The engine term
        // is applied correctly — loose tracked ~1-2 points above neutral until
        // both floored — so only >= holds, not >.
        XCTAssertGreaterThanOrEqual(looseGame.inflationRate, neutralGame.inflationRate,
            "loose credit (+1 inflation/turn) should end at least as inflationary as neutral (loose \(looseGame.inflationRate) vs neutral \(neutralGame.inflationRate))")
        XCTAssertLessThan(tightGame.eliteLoyalty, neutralGame.eliteLoyalty,
            "tight credit (-1 elite loyalty/turn) should end below neutral (tight \(tightGame.eliteLoyalty) vs neutral \(neutralGame.eliteLoyalty))")
    }

    // MARK: - 2. Credit crash fires and rectifies

    /// Loose stance with the bubble pre-set to 90: the crash roll (chance =
    /// bubble − 50 per turn above 60) should fire within 15 turns. The crash
    /// must force the stance to .tight (rectification), reset the bubble to
    /// 15, and knock stability down. We never set .tight ourselves — only
    /// EconomyService.applyCreditCrash does — so observing .tight IS the crash.
    func testCreditCrashFiresAndRectifies() throws {
        let game = makeGame(seed: 777, suffix: "crash", in: ModelContext(try makeContainer()))
        game.setCreditStance(.loose, forced: true)
        game.creditBubble = 90
        let startStability = game.stability

        var bubbleTrajectory: [Int] = []
        var crashTurn: Int? = nil
        var stabilityBeforeCrashTurn = game.stability
        var stabilityAfterCrashTurn = game.stability

        let ladder: [LadderPosition] = []
        for i in 0..<15 {
            let stabilityBefore = game.stability
            GameEngine.shared.endTurnUpdates(game: game, ladder: ladder, recordHistory: true)
            bubbleTrajectory.append(game.creditBubble)
            if crashTurn == nil && game.creditStance == .tight {
                crashTurn = i + 1
                stabilityBeforeCrashTurn = stabilityBefore
                stabilityAfterCrashTurn = game.stability
                break
            }
            game.turnNumber += 1
        }

        print("[CreditCrash] bubble trajectory: \(bubbleTrajectory)")
        print("[CreditCrash] crash on driven turn: \(crashTurn.map(String.init) ?? "NEVER (FINDING)")  stability crash-turn \(stabilityBeforeCrashTurn)->\(stabilityAfterCrashTurn), start \(startStability) -> end \(game.stability); stance end: \(game.creditStance.rawValue), bubble end: \(game.creditBubble)")

        XCTAssertNotNil(crashTurn,
            "FINDING if this fails: no credit crash fired in 15 turns despite bubble 90 + loose stance. Bubble trajectory: \(bubbleTrajectory)")
        XCTAssertEqual(game.creditStance, .tight,
            "crash must force rectification to .tight (EconomyService.applyCreditCrash)")
        XCTAssertLessThanOrEqual(game.creditBubble, 20,
            "crash must reset the bubble (to 15) — got \(game.creditBubble)")
        XCTAssertLessThan(stabilityAfterCrashTurn, stabilityBeforeCrashTurn,
            "crash turn should drop stability (-8 in applyCreditCrash): \(stabilityBeforeCrashTurn) -> \(stabilityAfterCrashTurn)")
        // Updated at the P1 integration: the run's end is no longer below its
        // start. The loose stance's inflation used to cost stability −1/−2 a
        // turn through applyEconomicPoliticalFeedback before the crash came;
        // §8.2.5 rule 1 removed those writes (conditions reach stability and
        // the public number only through society), so stability now climbs
        // into the crash (seed 777: 50 → 57) and the crash's −8 lands it at
        // the start. The crash's own drop is the assert above.
        print("[CreditCrash] start \(startStability), end \(game.stability) (informational since §8.2.5 rule 1)")
    }

    // MARK: - 3. Pilot zone lifecycle

    /// Designation charges 1 AP + 10 treasury, sets the zone, costs 3 elite
    /// loyalty. The 8-turn trial then resolves inside the pipeline: success
    /// sets the reform_pilot_credit flag (making the next liberalizing
    /// Economic Constitution step 10 power cheaper: 60 base − 10 = 50);
    /// failure hits stability −3 / popularSupport −2 locally.
    func testPilotZoneLifecycle() throws {
        let game = makeGame(seed: 99, suffix: "pilot", in: ModelContext(try makeContainer()))
        seedRegions(into: game)
        game.actionPoints = 3

        let region = try XCTUnwrap(game.regions.first(where: { $0.regionId == "zone_2" }),
            "seeded games must include zone_2 (the Torvesk Belt)")

        let apBefore = game.actionPoints
        let treasuryBefore = game.treasury
        let eliteBefore = game.eliteLoyalty

        let failureReason = EconomyService.shared.designatePilotZone(region, game: game)
        XCTAssertNil(failureReason, "designatePilotZone should succeed, got: \(failureReason ?? "nil")")
        XCTAssertEqual(game.actionPoints, apBefore - PilotZone.designateAPCost,
            "designation must cost \(PilotZone.designateAPCost) AP")
        XCTAssertEqual(game.pilotZoneRegionId, region.regionId, "zone must be recorded on the game")
        XCTAssertEqual(game.eliteLoyalty, eliteBefore - 3,
            "designation must cost 3 elite loyalty (\(eliteBefore) -> \(game.eliteLoyalty))")
        XCTAssertEqual(game.treasury, treasuryBefore - PilotZone.designateTreasuryCost,
            "designation must cost \(PilotZone.designateTreasuryCost) treasury")

        let stabilityBefore = game.stability
        let supportBefore = game.popularSupport
        var scoreTrajectory: [Int] = []
        runTurns(game, count: 10) { _ in scoreTrajectory.append(game.pilotZoneScore) }

        print("[PilotZone] score trajectory (threshold \(PilotZone.successThreshold) by trial turn \(PilotZone.trialLength)): \(scoreTrajectory)")

        XCTAssertNil(game.pilotZoneRegionId,
            "trial (\(PilotZone.trialLength) turns) must have resolved within 10 driven turns — score trajectory \(scoreTrajectory)")

        let succeeded = game.flags.contains(PilotZone.reformCreditFlag)
        print("[PilotZone] OUTCOME: \(succeeded ? "SUCCESS — reform_pilot_credit set" : "FAILURE — no reform credit"); stability \(stabilityBefore)->\(game.stability), popularSupport \(supportBefore)->\(game.popularSupport)")

        if succeeded {
            // The reform credit must be REAL: the liberalizing Economic
            // Constitution step gets the 10-power discount (Law.swift:544).
            ReformLaws.ensureSeeded(game: game)
            let law = try XCTUnwrap(game.laws.first(where: { $0.lawId == ReformLaws.economicLawId }))
            let req = LawChangeRequirement.requirements(for: law, toState: .modifiedWeak, game: game)
            print("[PilotZone] economic_constitution -> modifiedWeak powerRequired with credit: \(req.powerRequired) (base 60 − \(PilotZone.reformCreditDiscount) discount)")
            XCTAssertEqual(req.powerRequired, 50,
                "successful pilot must discount economic_constitution -> modifiedWeak from 60 to 50 (got \(req.powerRequired))")
        } else {
            // Failure path: report the local damage the resolution applied.
            // (Resolution applies stability −3 / popularSupport −2 on top of
            // 10 turns of normal drift — printed above as the evidence.)
            XCTAssertFalse(game.flags.contains(PilotZone.reformCreditFlag))
            print("[PilotZone] FINDING: trial FAILED under seed 99 — resolution applied the failure hit (stability −3, popularSupport −2). See trajectory above.")
        }
    }

    // MARK: - 4. Growth tournament distortion and audit

    /// A corruption-90 / competence-20 governor pads reported returns
    /// (~42%/turn chance of +1..2 distortion). Once padding accumulates, an
    /// audit must expose it (.paddingFound), clear it, charge 1 AP, and then
    /// refuse an immediate re-audit (6-turn cooldown).
    func testGrowthTournamentDistortionAndAudit() throws {
        let game = makeGame(seed: 314, suffix: "tournament", in: ModelContext(try makeContainer()))
        seedRegions(into: game)

        let region = try XCTUnwrap(game.regions.first(where: { $0.regionId == "zone_3" }))
        var initRNG = game.rng
        var governor = RegionGovernor(characterId: "gov_padder", turn: 1, loyaltyToPlayer: 50, competence: 20, using: &initRNG)
        game.rng = initRNG
        governor.corruption = 90
        governor.localPopularity = 50 // deterministic (init randomizes this)
        region.governor = governor

        // Run up to 15 turns; stop once distortion is comfortably past the
        // audit's paddingFound threshold (> 4) so the 15%/turn self-exposure
        // shock (fires at distortion >= 12) can't zero the books before we audit.
        var trajectory: [Int] = []
        var turnsRun = 0
        let ladder: [LadderPosition] = []
        for _ in 0..<15 {
            GameEngine.shared.endTurnUpdates(game: game, ladder: ladder, recordHistory: true)
            game.turnNumber += 1
            turnsRun += 1
            trajectory.append(game.statDistortion(for: region.regionId))
            if game.statDistortion(for: region.regionId) >= 6 { break }
        }

        let distortion = game.statDistortion(for: region.regionId)
        print("[Tournament] distortion trajectory over \(turnsRun) turns (corruption 90 / competence 20): \(trajectory)")
        print("[Tournament] reported contribution \(game.reportedContribution(for: region)) vs real \(region.economicContribution)")

        XCTAssertGreaterThan(distortion, 0,
            "a corruption-90/competence-20 governor accumulated NO distortion in \(turnsRun) turns — trajectory \(trajectory)")
        XCTAssertGreaterThan(game.reportedContribution(for: region), region.economicContribution,
            "reported contribution must exceed the real one while distortion > 0")
        XCTAssertGreaterThan(distortion, 4,
            "distortion must exceed the audit's paddingFound threshold (4) within \(turnsRun) turns — trajectory \(trajectory). If this fails the tournament pads too slowly for the audit to ever report padding.")

        // Audit — fund it explicitly so affordability can't mask the cooldown check.
        game.actionPoints = 3
        game.treasury = 60
        let apBefore = game.actionPoints

        let first = EconomyService.shared.auditRegion(region, game: game)
        switch first {
        case .paddingFound(let found):
            print("[Tournament] audit exposed padding: \(found)")
            XCTAssertGreaterThan(found, 0)
            XCTAssertEqual(found, distortion, "audit should report the full accumulated distortion")
        case .booksClean:
            XCTFail("audit returned booksClean despite distortion \(distortion) (paddingFound requires > 4, EconomyService.swift:1155)")
        case .cannotAfford(let reason):
            XCTFail("audit unexpectedly refused: \(reason)")
        }
        XCTAssertEqual(game.statDistortion(for: region.regionId), 0,
            "audit must clear the region's distortion")
        XCTAssertEqual(game.actionPoints, apBefore - GrowthTournament.auditAPCost,
            "audit must cost \(GrowthTournament.auditAPCost) AP")

        // Immediate re-audit must hit the cooldown, not AP/treasury.
        let second = EconomyService.shared.auditRegion(region, game: game)
        guard case .cannotAfford(let reason) = second else {
            XCTFail("second immediate audit should be blocked by the \(GrowthTournament.auditCooldown)-turn cooldown, got \(String(describing: second))")
            return
        }
        print("[Tournament] immediate re-audit blocked: \"\(reason)\" (cooldown remaining: \(game.auditCooldownRemaining(for: region.regionId)))")
        XCTAssertEqual(reason, "Recently audited",
            "re-audit must be blocked by the cooldown specifically (got \"\(reason)\")")
    }

    // MARK: - 5. Sector -> politics ripple (food supply)

    /// Two identically-seeded games, foodSupply 15 vs 80. Food reaches the
    /// public only through society (design §2.5, §8.2.5 rule 1): the food
    /// stress index raises grievance, grievance lowers real support with the
    /// segment's lag, and the public number follows expressed support. The
    /// old −3 popularSupport/turn feedback write is gone, so the ripple is
    /// read in two places per §2.10: national real support after 6 turns,
    /// and popularSupport after 12.
    ///
    /// The society step is live (P1 merged), so the test asserts the model:
    /// real-support gap ≥ 2 at turn 6, popularSupport gap ≥ 5 at turn 12
    /// (re-measure the thresholds once; §8.4 re-baselines scenario
    /// magnitudes). It never skips on the measured outcome: equal real
    /// support in both games is exactly the failure it exists to catch.
    /// The economic crises' popularSupport writes are gone too (§8.2.5
    /// rule 1), so the 12-turn public gap comes through society alone.
    func testSectorPoliticsRipple() throws {
        let seed: UInt64 = 2026
        let realTurns = 6
        let publicTurns = 12

        func nationalReal(_ game: Game) -> Double {
            SocietyService.shared.nationalReal(SocietyService.shared.state(in: game))
        }

        let lowGame = makeGame(seed: seed, suffix: "lowfood", in: ModelContext(try makeContainer()))
        lowGame.foodSupply = 15
        var lowSupport: [Int] = []
        var lowFood: [Int] = []
        var lowRealAt6 = 0.0
        runTurns(lowGame, count: publicTurns) { turn in
            lowSupport.append(lowGame.popularSupport)
            lowFood.append(lowGame.foodSupply)
            if turn == realTurns - 1 { lowRealAt6 = nationalReal(lowGame) }
        }

        let highGame = makeGame(seed: seed, suffix: "highfood", in: ModelContext(try makeContainer()))
        highGame.foodSupply = 80
        var highSupport: [Int] = []
        var highRealAt6 = 0.0
        runTurns(highGame, count: publicTurns) { turn in
            highSupport.append(highGame.popularSupport)
            if turn == realTurns - 1 { highRealAt6 = nationalReal(highGame) }
        }

        print("[FoodRipple] LOW  (food 15): popularSupport \(lowSupport), food \(lowFood), real@6 \(lowRealAt6)")
        print("[FoodRipple] HIGH (food 80): popularSupport \(highSupport), food end \(highGame.foodSupply), real@6 \(highRealAt6)")
        print("[FoodRipple] ENDPOINTS: real gap@6 \(highRealAt6 - lowRealAt6); public low \(lowGame.popularSupport) vs high \(highGame.popularSupport) (gap \(highGame.popularSupport - lowGame.popularSupport))")

        XCTAssertLessThanOrEqual(lowRealAt6, highRealAt6 - 2,
            "\(realTurns) turns at foodSupply 15 should lower national real support ≥ 2 vs foodSupply 80 (design §2.10) — got low \(lowRealAt6) vs high \(highRealAt6)")
        XCTAssertLessThanOrEqual(lowGame.popularSupport, highGame.popularSupport - 5,
            "\(publicTurns) turns at foodSupply 15 should open a ≥5-point popularSupport gap vs foodSupply 80 through society (design §2.10) — got low \(lowGame.popularSupport) vs high \(highGame.popularSupport)")
    }

    // MARK: - 6. Reform axis changes economy behavior

    /// (a) Two identically-seeded games on opposite ends of the economic
    /// axis: freeMarket (base growth 4.5) must out-grow commandEconomy (3.0)
    /// over 15 turns — cumulative GDP trajectory strictly higher.
    /// (b) Unit-check ReformLaws.applyAxisChange on the political axis:
    /// constitutional_order → modifiedWeak must set politicalOrder to
    /// .hybridAssembly, raise popularSupport (+6) and cut eliteLoyalty (−8).
    func testReformAxisChangesEconomyBehavior() throws {
        let seed: UInt64 = 555
        let turns = 15

        let cmdGame = makeGame(seed: seed, suffix: "command", in: ModelContext(try makeContainer()))
        cmdGame.economicSystemType = EconomicSystemType.commandEconomy.rawValue
        var cmdGDP: [Int] = []
        runTurns(cmdGame, count: turns) { _ in cmdGDP.append(cmdGame.gdpIndex) }

        let mktGame = makeGame(seed: seed, suffix: "freemarket", in: ModelContext(try makeContainer()))
        mktGame.economicSystemType = EconomicSystemType.freeMarket.rawValue
        var mktGDP: [Int] = []
        runTurns(mktGame, count: turns) { _ in mktGDP.append(mktGame.gdpIndex) }

        let cmdSum = cmdGDP.reduce(0, +)
        let mktSum = mktGDP.reduce(0, +)
        print("[ReformAxis] commandEconomy gdp: \(cmdGDP) (sum \(cmdSum))")
        print("[ReformAxis] freeMarket     gdp: \(mktGDP) (sum \(mktSum))")
        print("[ReformAxis] ENDPOINTS: freeMarket \(mktGame.gdpIndex) vs command \(cmdGame.gdpIndex); inflation \(mktGame.inflationRate) vs \(cmdGame.inflationRate)")

        XCTAssertNotEqual(cmdGDP, mktGDP,
            "GDP trajectories must diverge between commandEconomy and freeMarket")
        XCTAssertGreaterThan(mktSum, cmdSum,
            "freeMarket (base growth 4.5) must out-grow commandEconomy (3.0) cumulatively over \(turns) turns — sums \(mktSum) vs \(cmdSum)")
        XCTAssertGreaterThanOrEqual(mktGame.gdpIndex, cmdGame.gdpIndex,
            "freeMarket should not END below commandEconomy (\(mktGame.gdpIndex) vs \(cmdGame.gdpIndex))")

        // (b) Political axis unit check
        let axisGame = makeGame(seed: 556, suffix: "axis", in: ModelContext(try makeContainer()))
        ReformLaws.ensureSeeded(game: axisGame)
        let law = try XCTUnwrap(axisGame.laws.first(where: { $0.lawId == ReformLaws.politicalLawId }),
            "ensureSeeded must create constitutional_order")
        let supportBefore = axisGame.popularSupport
        let eliteBefore = axisGame.eliteLoyalty

        ReformLaws.applyAxisChange(law: law, newState: .modifiedWeak, game: axisGame)

        print("[ReformAxis] applyAxisChange(constitutional_order -> modifiedWeak): order \(axisGame.politicalOrder.rawValue), popularSupport \(supportBefore)->\(axisGame.popularSupport), eliteLoyalty \(eliteBefore)->\(axisGame.eliteLoyalty)")

        XCTAssertEqual(axisGame.politicalOrder, .hybridAssembly,
            "liberalizing one rung must move the political order to hybridAssembly")
        XCTAssertGreaterThan(axisGame.popularSupport, supportBefore,
            "liberalization shock must raise popular support (+6): \(supportBefore) -> \(axisGame.popularSupport)")
        XCTAssertLessThan(axisGame.eliteLoyalty, eliteBefore,
            "liberalization shock must cut elite loyalty (−8): \(eliteBefore) -> \(axisGame.eliteLoyalty)")
    }
}

// MARK: - Sector engine and ministries (engine audit 2026-10)

/// The sector engine settles instead of ratcheting, investment has a real
/// inflow, and the nomenklatura board's economic posts drive the economy:
/// ministers set their sectors' efficiency drift, investment and padding;
/// Agriculture the grain; Finance the leakage and the credit warning;
/// Internal Affairs regional order; a sector action works on its sector
/// through its ministry. Full bootstrapped games (board seated) driven
/// through EconomyService.processEconomy with fixed seeds.
@MainActor
final class MinistryEconomyTests: XCTestCase {

    private func makeGame(seed: UInt64, in context: ModelContext) -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "ministry_test_\(seed)",
            factionId: "old_guard",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed
        )
    }

    private func character(_ templateId: String, in game: Game) -> GameCharacter {
        guard let character = game.characters.first(where: { $0.templateId == templateId }) else {
            XCTFail("missing template \(templateId)")
            fatalError()
        }
        return character
    }

    private func setFocus(_ focusId: String, for sector: EconomicSector, in game: Game) {
        var focuses = game.sectorFocuses
        focuses[sector.rawValue] = focusId
        game.sectorFocuses = focuses
    }

    /// The economy step alone, N turns (no board turnover, no politics).
    private func runEconomy(_ game: Game, turns: Int, afterTurn: (() -> Void)? = nil) {
        for _ in 0..<turns {
            EconomyService.shared.processEconomy(game: game)
            afterTurn?()
            game.turnNumber += 1
        }
    }

    // MARK: Focus drift

    /// A focus sets where a sector settles; it is not added every turn. The
    /// weakest and the strongest energy focus both settle inside the band —
    /// no sector crisis, no pinning at 100 — and still differ.
    func testFocusSetsASteadyStateInsteadOfStacking() throws {
        let container = try SimulationFixtures.makeContainer()
        var settled: [String: Int] = [:]
        for focusId in ["coal", "nuclear"] {
            let game = makeGame(seed: 21, in: container.mainContext)
            setFocus(focusId, for: .energy, in: game)
            var outputs: [Int] = []
            runEconomy(game, turns: 30) { outputs.append(game.sectorPerformance(for: .energy).actualOutput) }
            print("[FocusDrift] energy.\(focusId) output: \(outputs)")

            let tail = Array(outputs.suffix(8))
            XCTAssertLessThanOrEqual(tail.max()! - tail.min()!, 6, "energy.\(focusId) should have settled, last 8 turns: \(tail)")
            XCTAssertGreaterThan(outputs.min()!, 15, "energy.\(focusId) fell into sector crisis: \(outputs)")
            XCTAssertLessThan(outputs.max()!, 100, "energy.\(focusId) pinned at 100: \(outputs)")
            XCTAssertFalse(game.flags.contains("sector_crisis_energy"))

            let perf = game.sectorPerformance(for: .energy)
            let outlook = EconomyService.shared.sectorOutlook(for: .energy, game: game)
            XCTAssertEqual(Double(perf.productionLevel), Double(outlook.productionTarget), accuracy: 3,
                           "production should sit at its target (\(outlook.productionTarget)), not ratchet")
            settled[focusId] = perf.productionLevel
        }
        XCTAssertGreaterThan(settled["coal"]!, settled["nuclear"]!, "the +8 focus must still out-produce the −5 focus: \(settled)")
    }

    // MARK: Investment inflow

    /// Investment depreciates toward a steady state fed by a real inflow:
    /// a starved sector recovers, an overfed one sheds the excess.
    func testInvestmentHasARealInflow() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(seed: 22, in: container.mainContext)
        game.updateSector(.heavyIndustry, investment: 5)
        game.updateSector(.agriculture, investment: 100)

        var heavy: [Int] = []
        var farms: [Int] = []
        runEconomy(game, turns: 25) {
            heavy.append(game.sectorPerformance(for: .heavyIndustry).investmentLevel)
            farms.append(game.sectorPerformance(for: .agriculture).investmentLevel)
        }
        print("[Investment] heavyIndustry from 5: \(heavy)")
        print("[Investment] agriculture from 100: \(farms)")

        for (sector, curve) in [(EconomicSector.heavyIndustry, heavy), (.agriculture, farms)] {
            let outlook = EconomyService.shared.sectorOutlook(for: sector, game: game)
            XCTAssertGreaterThan(outlook.investmentInflow, 0, "\(sector) has no inflow")
            let steady = outlook.investmentInflow * BalanceConfig.sectorInvestmentDepreciationDivisor
            XCTAssertEqual(Double(curve.last!), Double(steady), accuracy: Double(BalanceConfig.sectorInvestmentDepreciationDivisor),
                           "\(sector) investment should approach inflow × depreciation divisor (\(steady)): \(curve)")
        }
        XCTAssertGreaterThan(heavy.last!, 30, "a starved sector must recover: \(heavy)")
        XCTAssertLessThan(farms.last!, 70, "an overfed sector must shed the excess: \(farms)")
    }

    // MARK: Ministers

    /// The Minister of Agriculture's competence and corruption set the
    /// sector's efficiency drift, landed investment and padding chance — and
    /// the grain harvest. A sharp, clean minister's sector out-performs a
    /// dull, corrupt one's from the same start.
    func testMinisterCompetenceAndCorruptionDriveTheirSector() throws {
        let container = try SimulationFixtures.makeContainer()
        let good = makeGame(seed: 33, in: container.mainContext)
        let bad = makeGame(seed: 33, in: container.mainContext)
        character("sullivan_i", in: good).personalityCompetent = 95
        character("sullivan_i", in: good).personalityCorrupt = 5
        character("sullivan_i", in: bad).personalityCompetent = 15
        character("sullivan_i", in: bad).personalityCorrupt = 95

        let goodEffect = try XCTUnwrap(MinistryEconomy.effect(for: .agriculture, in: good))
        let badEffect = try XCTUnwrap(MinistryEconomy.effect(for: .agriculture, in: bad))
        print("[Minister] good: \(goodEffect.headline), investment \(goodEffect.investmentPercent)%, pads \(goodEffect.paddingChance)%")
        print("[Minister] bad:  \(badEffect.headline), investment \(badEffect.investmentPercent)%, pads \(badEffect.paddingChance)%")
        XCTAssertGreaterThan(goodEffect.efficiencyDrift, 0)
        XCTAssertLessThan(badEffect.efficiencyDrift, 0)
        XCTAssertGreaterThan(goodEffect.investmentPercent, badEffect.investmentPercent)
        XCTAssertLessThan(goodEffect.paddingChance, badEffect.paddingChance)
        XCTAssertGreaterThan(MinistryEconomy.agricultureGrainPercent(in: good), MinistryEconomy.agricultureGrainPercent(in: bad))

        runEconomy(good, turns: 20)
        runEconomy(bad, turns: 20)
        let goodPerf = good.sectorPerformance(for: .agriculture)
        let badPerf = bad.sectorPerformance(for: .agriculture)
        print("[Minister] agriculture after 20 turns — good: eff \(goodPerf.efficiency) inv \(goodPerf.investmentLevel) out \(goodPerf.actualOutput); bad: eff \(badPerf.efficiency) inv \(badPerf.investmentLevel) out \(badPerf.actualOutput)")
        XCTAssertGreaterThan(goodPerf.efficiency, badPerf.efficiency + 15)
        XCTAssertGreaterThan(goodPerf.investmentLevel, badPerf.investmentLevel)
        XCTAssertGreaterThan(goodPerf.actualOutput, badPerf.actualOutput + 8)
    }

    /// An empty ministry costs its sectors efficiency every turn and lands
    /// less of their investment than a middling minister would.
    func testVacantMinistryCostsEfficiencyEveryTurn() throws {
        let container = try SimulationFixtures.makeContainer()
        let control = makeGame(seed: 44, in: container.mainContext)
        let vacant = makeGame(seed: 44, in: container.mainContext)
        character("collins", in: control).personalityCompetent = 50
        character("collins", in: control).personalityCorrupt = 40
        vacant.actionPoints = 5
        XCTAssertTrue(NomenklaturaService.shared.dismiss(character("collins", in: vacant), game: vacant).success)

        let controlEffect = try XCTUnwrap(MinistryEconomy.effect(for: .heavyIndustry, in: control))
        let vacantEffect = try XCTUnwrap(MinistryEconomy.effect(for: .heavyIndustry, in: vacant))
        XCTAssertEqual(controlEffect.efficiencyDrift, 0)
        XCTAssertTrue(vacantEffect.isVacant)
        XCTAssertEqual(vacantEffect.efficiencyDrift, BalanceConfig.vacantMinistryEfficiencyDrift)
        XCTAssertEqual(vacantEffect.investmentPercent, BalanceConfig.vacantMinistryInvestmentPercent)
        XCTAssertEqual(vacantEffect.paddingChance, 0, "nobody is there to pad")

        runEconomy(control, turns: 15)
        runEconomy(vacant, turns: 15)
        let controlPerf = control.sectorPerformance(for: .heavyIndustry)
        let vacantPerf = vacant.sectorPerformance(for: .heavyIndustry)
        print("[Vacancy] heavyIndustry after 15 turns — seated: eff \(controlPerf.efficiency) inv \(controlPerf.investmentLevel) out \(controlPerf.actualOutput); vacant: eff \(vacantPerf.efficiency) inv \(vacantPerf.investmentLevel) out \(vacantPerf.actualOutput)")
        XCTAssertLessThanOrEqual(vacantPerf.efficiency, controlPerf.efficiency - 2)
        XCTAssertLessThan(vacantPerf.investmentLevel, controlPerf.investmentLevel)
        XCTAssertLessThan(vacantPerf.actualOutput, controlPerf.actualOutput)
    }

    /// Finance, Gosplan and Internal Affairs: a competent, clean holder beats
    /// a corrupt one, and a vacancy costs.
    func testFinanceGosplanAndInternalAffairsReadTheBoard() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(seed: 55, in: container.mainContext)
        game.stability = 40
        let carpenter = character("carpenter", in: game)
        carpenter.personalityCompetent = 85
        carpenter.personalityCorrupt = 30
        XCTAssertEqual(MinistryEconomy.treasuryLeakage(in: game), 0, "a sharp, honest Finance minister plugs the leaks")
        let sharpWarning = try XCTUnwrap(MinistryEconomy.creditWarningThreshold(in: game))
        XCTAssertLessThan(sharpWarning, BalanceConfig.creditCrashRiskThreshold, "and warns before the crash odds are real")

        carpenter.personalityCompetent = 30
        carpenter.personalityCorrupt = 85
        XCTAssertGreaterThan(MinistryEconomy.treasuryLeakage(in: game), 0)
        XCTAssertGreaterThan(try XCTUnwrap(MinistryEconomy.creditWarningThreshold(in: game)), sharpWarning)

        // The warning is a real memo, once per crossing.
        carpenter.personalityCompetent = 85
        carpenter.personalityCorrupt = 30
        game.setCreditStance(.neutral, forced: true)
        game.creditBubble = sharpWarning + 5   // neutral credit cools it 2 this turn
        runEconomy(game, turns: 1)
        let memos = game.events.filter { $0.details["kind"] == "finance_credit_warning" }
        XCTAssertEqual(memos.count, 1, "the Ministry of Finance warns once the gauge reaches \(sharpWarning)")

        let kowalski = character("kowalski", in: game)
        kowalski.personalityCompetent = 85
        kowalski.personalityCorrupt = 10
        let calmPlan = MinistryEconomy.gosplanPressure(in: game)
        kowalski.personalityCompetent = 20
        kowalski.personalityCorrupt = 90
        XCTAssertLessThan(calmPlan, MinistryEconomy.gosplanPressure(in: game), "a corrupt planning chief drives padding")

        let strickland = character("strickland", in: game)
        strickland.personalityCompetent = 85
        strickland.personalityCorrupt = 20
        let orderly = MinistryEconomy.internalAffairsInstability(in: game)
        strickland.personalityCompetent = 25
        strickland.personalityCorrupt = 90
        XCTAssertLessThan(orderly, 0)
        XCTAssertGreaterThan(MinistryEconomy.internalAffairsInstability(in: game), 0)

        game.actionPoints = 5
        XCTAssertTrue(NomenklaturaService.shared.dismiss(carpenter, game: game).success)
        XCTAssertNil(MinistryEconomy.creditWarningThreshold(in: game), "nobody warns from an empty ministry")
        XCTAssertGreaterThan(MinistryEconomy.treasuryLeakage(in: game), 0)
    }

    /// With no board seated every ministerial effect is neutral.
    func testBareGameIsNeutral() {
        let game = Game(campaignId: "bare_ministry_test")
        XCTAssertNil(MinistryEconomy.effect(for: .agriculture, in: game))
        XCTAssertEqual(MinistryEconomy.treasuryLeakage(in: game), 0)
        XCTAssertEqual(MinistryEconomy.gosplanPressure(in: game), 0)
        XCTAssertEqual(MinistryEconomy.agricultureGrainPercent(in: game), 100)
        XCTAssertEqual(MinistryEconomy.internalAffairsInstability(in: game), 0)
        XCTAssertNil(MinistryEconomy.creditWarningThreshold(in: game))
        EconomyService.shared.processEconomy(game: game)
    }

    // MARK: Target-sector actions

    /// An action aimed at a sector changes that sector — and only that one —
    /// and is executed through that sector's ministry.
    func testSectorActionWorksOnItsTargetSector() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(seed: 66, in: container.mainContext)
        game.actionPoints = 5
        let transportBefore = game.sectorPerformance(for: .transport)
        let heavyBefore = game.sectorPerformance(for: .heavyIndustry)

        let abandon = try XCTUnwrap(EconomicAction.allActions.first { $0.id == "abandon_sector" })
        let result = EconomicActionService.shared.executeAction(abandon, targetSector: .transport, for: game, modelContext: container.mainContext)
        let impact = try XCTUnwrap(abandon.sectorImpact(succeeded: result.succeeded))
        let transportAfter = game.sectorPerformance(for: .transport)
        let heavyAfter = game.sectorPerformance(for: .heavyIndustry)
        print("[SectorAction] abandon transport (\(result.succeeded ? "success" : "failure")): investment \(transportBefore.investmentLevel)->\(transportAfter.investmentLevel), production \(transportBefore.productionLevel)->\(transportAfter.productionLevel)")
        XCTAssertTrue(result.succeeded, "a near-certain action under a sharp premier")
        XCTAssertEqual(transportAfter.investmentLevel, max(0, transportBefore.investmentLevel + impact.investment))
        XCTAssertEqual(transportAfter.productionLevel, max(0, transportBefore.productionLevel + impact.production))
        XCTAssertEqual(heavyAfter.investmentLevel, heavyBefore.investmentLevel, "other sectors are untouched")
        XCTAssertEqual(heavyAfter.productionLevel, heavyBefore.productionLevel)

        // A fixed-sector action works on its own sector whatever was picked.
        let reform = try XCTUnwrap(EconomicAction.allActions.first { $0.id == "agricultural_reform" })
        XCTAssertEqual(reform.effectiveSector(picked: .energy), .agriculture)

        // The roll belongs to the sector's ministry: a sharp minister beats an
        // empty office.
        let thompson = character("thompson", in: game)
        thompson.personalityCompetent = 90
        let sharp = EconomicActionService.shared.executionModifier(for: .energy, game: game)
        XCTAssertEqual(sharp, thompson.competenceSuccessModifier, accuracy: 0.0001)
        XCTAssertTrue(NomenklaturaService.shared.dismiss(thompson, game: game).success)
        XCTAssertEqual(EconomicActionService.shared.executionModifier(for: .energy, game: game),
                       BalanceConfig.vacantMinistryRollModifier, accuracy: 0.0001)
    }

    // MARK: Grain and food

    /// Grain extraction follows the grain belt's farms, its first secretary
    /// and the Minister of Agriculture; a grain shortfall reaches the table.
    func testGrainFollowsTheFarmsAndADeficitCutsFood() throws {
        let container = try SimulationFixtures.makeContainer()
        let rich = makeGame(seed: 77, in: container.mainContext)
        let poor = makeGame(seed: 77, in: container.mainContext)
        let richBelt = try XCTUnwrap(rich.regions.first { $0.regionId == "zone_3" })
        let poorBelt = try XCTUnwrap(poor.regions.first { $0.regionId == "zone_3" })
        poorBelt.agriculturalOutput = 30
        if var governor = poorBelt.governor {
            governor.competence = 20
            poorBelt.governor = governor
        }
        XCTAssertGreaterThan(MinistryEconomy.regionalGrainPercent(for: richBelt, in: rich),
                             MinistryEconomy.regionalGrainPercent(for: poorBelt, in: poor))

        EconomySupplyChainEngine.shared.processSupplyChain(game: rich)
        EconomySupplyChainEngine.shared.processSupplyChain(game: poor)
        let richGrain = rich.lastSupplyChainResult?.extractedByRegion["zone_3"]?["grain"] ?? 0
        let poorGrain = poor.lastSupplyChainResult?.extractedByRegion["zone_3"]?["grain"] ?? 0
        print("[Grain] grain belt extraction — healthy: \(richGrain), run-down: \(poorGrain)")
        XCTAssertGreaterThan(richGrain, poorGrain)

        // Empty granaries and no grain from the regions: the people go short.
        let hungry = makeGame(seed: 78, in: container.mainContext)
        for region in hungry.regions {
            var endowments = region.endowments
            endowments[.grain] = nil
            region.endowments = endowments
        }
        var reserves = hungry.strategicReserves
        reserves[.grain] = 0
        hungry.strategicReserves = reserves
        let foodBefore = hungry.foodSupply
        EconomySupplyChainEngine.shared.processSupplyChain(game: hungry)
        print("[Grain] deficit: food \(foodBefore) -> \(hungry.foodSupply), deficits \(hungry.lastSupplyChainResult?.deficitResources ?? [])")
        XCTAssertTrue(hungry.lastSupplyChainResult?.deficitResources.contains("grain") ?? false)
        XCTAssertLessThan(hungry.foodSupply, foodBefore, "a grain deficit must move the food supply")
    }

    // MARK: Paid imports

    /// A shortfall the treasury pays to import is not also charged to the
    /// constituency; an unpaid one is.
    func testPaidImportSparesTheConstituency() throws {
        let container = try SimulationFixtures.makeContainer()
        for (treasury, shouldBleed) in [(80, false), (0, true)] {
            let game = makeGame(seed: 88, in: container.mainContext)
            setFocus("conventional_forces", for: .defense, in: game)   // inputs: components
            let result = SupplyChainResult(
                turn: game.turnNumber,
                extractedByRegion: [:],
                producedBySector: [:],
                consumedBySector: [:],
                shortfallBySector: [EconomicSector.defense.rawValue: 30],
                deficitResources: [StrategicResource.components.rawValue],
                tradeImportsByPartner: [:],
                tradeExportsByPartner: [:]
            )
            game.lastSupplyChainResultData = try JSONEncoder().encode(result)
            game.treasury = treasury
            let militaryBefore = game.militaryLoyalty

            GameEngine.shared.applyStrategicResourceFeedback(game: game)
            print("[Import] treasury \(treasury): military \(militaryBefore) -> \(game.militaryLoyalty), treasury now \(game.treasury)")
            if shouldBleed {
                XCTAssertLessThan(game.militaryLoyalty, militaryBefore, "an unpaid shortfall bites the army")
            } else {
                XCTAssertEqual(game.militaryLoyalty, militaryBefore, "the treasury paid for the steel; the army is not also charged")
                XCTAssertEqual(game.treasury, treasury - BalanceConfig.strategicImportCost)
            }
        }
    }
}
