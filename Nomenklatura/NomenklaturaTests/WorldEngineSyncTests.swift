//
//  WorldEngineSyncTests.swift
//  NomenklaturaTests
//
//  The state engines act on the thing that triggered them:
//    - a regional crisis response acts on its region (and its national side
//      totals exactly what the card shows),
//    - an international crisis response moves the country that raised the
//      crisis more than it moves world tension,
//    - relationships drift in one pass, bloc reactions ripple once,
//    - trade is one ledger behind a hostility gate,
//    - the Desk and the sim harness go through the same dispatcher.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class WorldEngineSyncTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!
    private var previousAISetting: Any?
    private static let aiKey = "settings.ai.enabled"

    override func setUp() async throws {
        container = try SimulationFixtures.makeContainer()
        context = ModelContext(container)
        previousAISetting = UserDefaults.standard.object(forKey: Self.aiKey)
        UserDefaults.standard.set(false, forKey: Self.aiKey)
    }

    override func tearDown() async throws {
        if let previousAISetting {
            UserDefaults.standard.set(previousAISetting, forKey: Self.aiKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.aiKey)
        }
        context = nil
        container = nil
    }

    // MARK: - Fixtures

    /// National stats a response card can move, read straight off the Game.
    private static let nationalStats: [String: KeyPath<Game, Int>] = [
        "stability": \.stability, "popularSupport": \.popularSupport,
        "militaryLoyalty": \.militaryLoyalty, "eliteLoyalty": \.eliteLoyalty,
        "treasury": \.treasury, "internationalStanding": \.internationalStanding,
        "worldTension": \.worldTension, "militaryReadiness": \.militaryReadiness,
        "standing": \.standing, "patronFavor": \.patronFavor, "network": \.network,
        "reputationLoyal": \.reputationLoyal, "foodSupply": \.foodSupply,
        "industrialOutput": \.industrialOutput,
    ]

    private func snapshot(_ game: Game) -> [String: Int] {
        Self.nationalStats.mapValues { game[keyPath: $0] }
    }

    /// A full bootstrapped world (regions, countries, starter trade pacts)
    /// with every national stat mid-range, so no card effect gets clamped.
    private func makeGame(seed: UInt64 = 7) -> Game {
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "world_sync_\(seed)",
            factionId: "old_guard",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed
        )
        game.stability = 50; game.popularSupport = 50; game.militaryLoyalty = 50
        game.eliteLoyalty = 50; game.treasury = 50; game.internationalStanding = 50
        game.worldTension = 40; game.militaryReadiness = 50; game.standing = 50
        game.patronFavor = 50; game.network = 50; game.reputationLoyal = 50
        game.foodSupply = 50; game.industrialOutput = 50
        return game
    }

    /// The national side of a response must be exactly its card.
    private func assertNationalDelta(
        from before: [String: Int],
        in game: Game,
        equals card: [String: Int],
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        var expected: [String: Int] = [:]
        for (key, value) in card
        where key != EventResponseRoute.diplomaticTensionKey && key != EventResponseRoute.relationshipKey {
            let stat = key == "reputation" ? "internationalStanding" : (Game.statKeyAliases[key] ?? key)
            expected[stat, default: 0] += value
        }
        for (stat, value) in snapshot(game) {
            XCTAssertEqual(value - (before[stat] ?? 0), expected[stat] ?? 0, "\(label): \(stat) moved off-card", file: file, line: line)
        }
    }

    /// A restive region with its own culture (one that can secede), set to
    /// known mid-range meters, and a crisis of `type` raised in it.
    private func regionalCrisis(_ type: RegionEventType, in game: Game) -> (Region, DynamicEvent) {
        let region = game.regions.first { $0.hasDistinctCulture && $0.type != .capital }!
        region.autonomyDesire = 70
        region.secessionProgress = 40
        region.partyControl = 50
        region.popularLoyalty = 50
        region.militaryPresence = 30
        region.infrastructureQuality = 50
        region.status = .crisis
        let crisis = RegionalCrisisEvent(
            id: "crisis-\(type.rawValue)",
            regionId: region.regionId,
            eventType: type,
            severity: type.severity,
            turn: game.turnNumber
        )
        return (region, RegionSecessionService.shared.createDynamicEvent(from: crisis, region: region, currentTurn: game.turnNumber))
    }

    private func option(_ event: DynamicEvent, _ action: String) -> EventResponse {
        event.responseOptions!.first { $0.id.contains(":\(action):") }!
    }

    private func internationalCrisis(_ type: InternationalCrisisType, with country: ForeignCountry, in game: Game) -> DynamicEvent {
        let crisis = InternationalCrisisEvent(
            id: "crisis-\(type.rawValue)",
            countryId: country.countryId,
            crisisType: type,
            severity: type.baseSeverity,
            turn: game.turnNumber,
            headline: type.generateHeadline(for: country.name),
            description: type.generateDescription(for: country.name)
        )
        return InternationalEventService.shared.createDynamicEvent(from: crisis, country: country, currentTurn: game.turnNumber)
    }

    // MARK: - Routing

    func testResponseRouteRoundTripsAndReadsLegacyTradeIds() {
        let regional = EventResponseRoute.regional(action: "martialLaw", regionId: "zone_4")
        XCTAssertEqual(EventResponseRoute(responseId: regional.responseId(suffix: "5F3A-91")), regional)
        let intl = EventResponseRoute.international(action: "negotiate", countryId: "atlantic_union")
        XCTAssertEqual(EventResponseRoute(responseId: intl.responseId()), intl)
        XCTAssertEqual(EventResponseRoute(responseId: "accept_trade_meridia"), .trade(action: "accept", countryId: "meridia"))
        XCTAssertEqual(EventResponseRoute(responseId: "reject_trade_meridia"), .trade(action: "decline", countryId: "meridia"))
        // Unrouted ids (old queued crisis cards, position offers, acknowledgements).
        XCTAssertNil(EventResponseRoute(responseId: "martial_5F3A-91"))
        XCTAssertNil(EventResponseRoute(responseId: "accept_OFFER1"))
        XCTAssertNil(EventResponseRoute(responseId: "note"))
    }

    // MARK: - Regional responses

    func testMartialLawResponseActsOnTheRegion() {
        let game = makeGame()
        let (region, event) = regionalCrisis(.secessionMovement, in: game)
        let martial = option(event, "martialLaw")
        let before = snapshot(game)

        DynamicEventResponseService.shared.apply(martial, game: game)

        XCTAssertEqual(region.status, .martial)
        XCTAssertEqual(region.partyControl, 70, "martial law: +20 party control")
        XCTAssertEqual(region.militaryPresence, 60, "martial law: +30 troops")
        XCTAssertEqual(region.secessionProgress, 30, "the first sweep detains the leadership: -10")
        XCTAssertEqual(region.autonomyDesire, 80, "occupation hardens autonomy desire: +10")
        assertNationalDelta(from: before, in: game, equals: martial.effects, "martial law")
        XCTAssertGreaterThan(game.worldTension, before["worldTension"]!, "occupying a distinct-culture region draws a reaction")
    }

    func testAutonomyTalksGrantTheConcessionAndSlowSecession() {
        let game = makeGame()
        let (region, event) = regionalCrisis(.secessionMovement, in: game)
        let others = game.regions.filter { $0.hasDistinctCulture && $0.regionId != region.regionId }
        let othersBefore = Dictionary(uniqueKeysWithValues: others.map { ($0.regionId, $0.autonomyDesire) })
        let talks = option(event, "autonomyTalks")
        let before = snapshot(game)

        DynamicEventResponseService.shared.apply(talks, game: game)

        XCTAssertEqual(region.autonomyDesire, 60, "cultural autonomy: -10 autonomy desire")
        XCTAssertEqual(region.partyControl, 45, "cultural autonomy: -5 party control")
        XCTAssertEqual(region.popularLoyalty, 65, "cultural autonomy: +15 loyalty")
        XCTAssertEqual(region.secessionProgress, 25, "the movement gets a stake in the system: -15")
        for other in others {
            XCTAssertEqual(other.autonomyDesire, min(100, othersBefore[other.regionId]! + 3), "\(other.name) notices the concession")
        }
        assertNationalDelta(from: before, in: game, equals: talks.effects, "autonomy talks")
    }

    func testInfiltrationRollsOnTheGameRNGAndIsDeterministic() {
        func outcome(seed: UInt64) -> Int {
            let game = makeGame(seed: seed)
            let (region, event) = regionalCrisis(.secessionMovement, in: game)
            var before = game.rng
            DynamicEventResponseService.shared.apply(option(event, "infiltrate"), game: game)
            var after = game.rng
            XCTAssertNotEqual(after.next(), before.next(), "infiltration must draw from game.rng")
            return region.secessionProgress
        }
        let first = outcome(seed: 11)
        XCTAssertEqual(outcome(seed: 11), first, "same seed, same infiltration outcome")
        XCTAssertTrue([20, 50].contains(first), "success -20 or backfire +10 from 40, got \(first)")
    }

    /// Every regional card is honest on both sides: the nation moves by its
    /// effects, the region by the numbers its hint prints.
    func testEveryRegionalResponseIsHonestAndTouchesTheRegion() {
        var covered: Set<String> = []
        for type in [RegionEventType.laborStrike, .demonstration, .secessionMovement, .ethnicTension] {
            let kinds = regionalCrisis(type, in: makeGame()).1.responseOptions!.map(\.id)
            for id in kinds {
                let game = makeGame()
                let (region, event) = regionalCrisis(type, in: game)
                let response = event.responseOptions!.first { $0.id == id }!
                guard case .regional(let action, let regionId)? = EventResponseRoute(responseId: response.id) else {
                    return XCTFail("\(type.rawValue) response \(id) is not routed to its region")
                }
                XCTAssertEqual(regionId, region.regionId)
                let meters = { [region.autonomyDesire, region.secessionProgress, region.partyControl, region.popularLoyalty, region.militaryPresence, region.infrastructureQuality] }
                let regionBefore = meters()
                let before = snapshot(game)

                DynamicEventResponseService.shared.apply(response, game: game)

                assertNationalDelta(from: before, in: game, equals: response.effects, "\(type.rawValue)/\(action)")
                XCTAssertNotEqual(meters(), regionBefore, "\(type.rawValue)/\(action) left the region untouched")
                XCTAssertTrue(game.flags.contains { $0.hasPrefix("regional_response_") && $0.hasSuffix("_\(region.regionId)_\(game.turnNumber)") })

                let kind = RegionalCrisisResponse(rawValue: action)!
                let failed = game.flags.contains { $0.hasPrefix("regional_response_\(RegionSecessionService.infiltrationFailedKey)_") }
                let shift = RegionSecessionService.shared.regionShift(for: kind, failed: failed)
                XCTAssertEqual(
                    zip(meters(), regionBefore).map { $0 - $1 },
                    [shift.autonomyDesire, shift.secessionProgress, shift.partyControl, shift.popularLoyalty, shift.militaryPresence, shift.infrastructureQuality],
                    "\(type.rawValue)/\(action): the region moved off its card"
                )
                XCTAssertTrue(response.followUpHint?.contains(RegionSecessionService.shared.regionShift(for: kind).summary) ?? false,
                              "\(type.rawValue)/\(action): the card doesn't print its regional effect")
                covered.insert(action)
            }
        }
        XCTAssertEqual(covered, Set(RegionalCrisisResponse.allCases.map(\.rawValue)), "every regional response kind is offered somewhere")
    }

    // MARK: - International responses

    func testNegotiatingCoolsTheCountryThatRaisedTheCrisis() {
        let game = makeGame()
        let country = game.country(withId: "atlantic_union")!
        country.diplomaticTension = 78
        let relationshipBefore = country.relationshipScore
        let worldBefore = game.worldTension
        let negotiate = option(internationalCrisis(.borderIncident, with: country, in: game), "negotiate")

        DynamicEventResponseService.shared.apply(negotiate, game: game)

        let countryDrop = 78 - country.diplomaticTension
        let worldDrop = worldBefore - game.worldTension
        XCTAssertGreaterThan(worldDrop, 0, "some of the calm reaches the world")
        XCTAssertGreaterThan(countryDrop, worldDrop, "most of the calm lands on the country")
        XCTAssertLessThanOrEqual(country.diplomaticTension, 70, "negotiating takes the country below the crisis trigger (> 70)")
        XCTAssertGreaterThan(country.relationshipScore, relationshipBefore)
        XCTAssertEqual(game.internationalStanding, 47, "the card's reputation cost is national")
    }

    func testEveryInternationalCardSplitsTensionTowardTheCountry() {
        let game = makeGame()
        let country = game.country(withId: "atlantic_union")!
        for type in InternationalCrisisType.allCases {
            for response in internationalCrisis(type, with: country, in: game).responseOptions ?? [] {
                guard case .international(_, let countryId)? = EventResponseRoute(responseId: response.id) else {
                    XCTFail("\(type.rawValue) response \(response.id) is not routed to its country"); continue
                }
                XCTAssertEqual(countryId, country.countryId)
                let local = response.effects[EventResponseRoute.diplomaticTensionKey] ?? 0
                let world = response.effects["worldTension"] ?? 0
                XCTAssertGreaterThanOrEqual(abs(local), abs(world), "\(type.rawValue)/\(response.id): world tension takes the larger share")
                if world != 0 {
                    XCTAssertEqual(local.signum(), world.signum(), "\(response.id): the split keeps the direction")
                }
            }
        }
    }

    func testEscalationHeatsTheCountryNotJustTheWorld() {
        let game = makeGame()
        let country = game.country(withId: "atlantic_union")!
        country.diplomaticTension = 60
        let relationshipBefore = country.relationshipScore
        DynamicEventResponseService.shared.apply(option(internationalCrisis(.borderIncident, with: country, in: game), "escalate"), game: game)
        XCTAssertEqual(country.diplomaticTension, 68)
        XCTAssertEqual(game.worldTension, 42)
        XCTAssertEqual(country.relationshipScore, max(-100, relationshipBefore - 4))
        XCTAssertEqual(game.militaryReadiness, 55)
    }

    // MARK: - Drift

    /// WorldSimulationService used to run a second drift pass every turn.
    /// Now a country's relationship moves there only through the world
    /// events that touch it.
    func testWorldSimulationAddsNoRelationshipDriftOfItsOwn() {
        let game = makeGame()
        var checked = 0
        for _ in 0..<12 {
            let before = Dictionary(uniqueKeysWithValues: game.foreignCountries.map { ($0.countryId, $0.relationshipScore) })
            let events = WorldSimulationService.shared.simulateTurn(game: game)
            let touched = Set(events.map(\.countryId) + events.flatMap { $0.consequences.compactMap(\.targetId) })
            for country in game.foreignCountries where !touched.contains(country.countryId) {
                XCTAssertEqual(country.relationshipScore, before[country.countryId], "\(country.name) drifted outside the drift pass on turn \(game.turnNumber)")
                checked += 1
            }
            game.turnNumber += 1
        }
        XCTAssertGreaterThan(checked, 60, "too few untouched country-turns to show anything")
    }

    func testTheOneDriftPassSettlesInsteadOfSliding() {
        let game = makeGame()
        game.stability = 60
        let us = game.country(withId: "atlantic_union")!
        us.relationshipScore = -25; us.tradeVolume = 15; us.diplomaticTension = 70
        let japan = game.country(withId: "vestmark")!
        japan.relationshipScore = -30; japan.tradeVolume = 5
        let soviet = game.country(withId: "zimograd")!
        soviet.relationshipScore = 55; soviet.tradeVolume = 65

        for _ in 0..<60 {
            InternationalEventService.shared.processRelationshipChanges(game: game)
        }

        XCTAssertEqual(us.relationshipScore, -40, "a Concord power rests at strained, not hostile")
        XCTAssertEqual(japan.relationshipScore, -60, "barely any trade lets it cool further, to a floor")
        XCTAssertEqual(soviet.relationshipScore, 80, "heavy trade warms an ally to the ceiling")
        XCTAssertEqual(us.diplomaticTension, BalanceConfig.diplomaticTensionRestingLevel, "tension still eases to its resting level")
    }

    // MARK: - Ripple

    func testRippleWorldTensionFollowsTheTensionChange() {
        let game = makeGame()
        let france = game.country(withId: "brechtland")!
        // A protest: no relationship change, +tension. It used to lower world tension.
        DiplomaticRippleService.shared.processRipples(relationshipChange: 0, tensionChange: 6, targetCountry: france, wasHostile: false, game: game)
        XCTAssertGreaterThan(game.worldTension, 40)
        // A friendlier target with rising tension (a defense pact) also raises it.
        let afterProtest = game.worldTension
        DiplomaticRippleService.shared.processRipples(relationshipChange: 25, tensionChange: 15, targetCountry: france, wasHostile: false, game: game)
        XCTAssertGreaterThan(game.worldTension, afterProtest)
        // De-escalation lowers it.
        let afterPact = game.worldTension
        DiplomaticRippleService.shared.processRipples(relationshipChange: 10, tensionChange: -15, targetCountry: france, wasHostile: false, game: game)
        XCTAssertLessThan(game.worldTension, afterPact)
    }

    func testRippleClampsTradeVolumeAndAppliesTheBlocReactionOnce() {
        let game = makeGame()
        let soviet = game.country(withId: "zimograd")!
        soviet.tradeVolume = 95
        DiplomaticRippleService.shared.processRipples(relationshipChange: 5, tensionChange: 0, targetCountry: soviet, wasHostile: false, game: game)
        DiplomaticRippleService.shared.processRipples(relationshipChange: 5, tensionChange: 0, targetCountry: soviet, wasHostile: false, game: game)
        XCTAssertEqual(soviet.tradeVolume, 100)

        // Sanctions on a capitalist power: its bloc partners close ranks by
        // the authored -10, once (not -10 from the action plus 30% of -40).
        let us = game.country(withId: "atlantic_union")!
        let uk = game.country(withId: "commonwealth_islands")!
        let ukBefore = uk.relationshipScore
        DiplomaticRippleService.shared.processRipples(relationshipChange: -40, blocRelationshipChange: -10, tensionChange: 35, targetCountry: us, wasHostile: true, game: game)
        XCTAssertEqual(uk.relationshipScore, max(-100, ukBefore - 10))
    }

    // MARK: - Trade

    func testHostilityGateSuspendsTradeAndItsCommodityFlows() {
        let game = makeGame()
        let soviet = game.country(withId: "brechtland")!
        let pact = game.tradeAgreements.first { $0.partnerCountryId == "brechtland" }!

        TradeService.shared.processTurn(game: game)
        EconomySupplyChainEngine.shared.processSupplyChain(game: game)
        XCTAssertTrue(pact.isActive)
        XCTAssertEqual(game.lastSupplyChainResult?.tradeImportsByPartner["brechtland"]?["components"], 3)

        soviet.relationshipScore = -60
        TradeService.shared.processTurn(game: game)
        EconomySupplyChainEngine.shared.processSupplyChain(game: game)
        XCTAssertEqual(pact.status, .suspended)
        XCTAssertNil(game.lastSupplyChainResult?.tradeImportsByPartner["brechtland"], "no imports from a hostile partner")
        XCTAssertNil(game.lastSupplyChainResult?.tradeExportsByPartner["brechtland"], "no exports to a hostile partner")

        soviet.relationshipScore = -45
        TradeService.shared.processTurn(game: game)
        XCTAssertEqual(pact.status, .suspended, "hysteresis: not yet recovered enough to resume")
        soviet.relationshipScore = -35
        TradeService.shared.processTurn(game: game)
        XCTAssertEqual(pact.status, .active, "trade resumes once relations recover")
    }

    func testWarStopsTradeWithAFriendlyPartner() {
        let game = makeGame()
        let accord = game.tradeAgreements.first { $0.partnerCountryId == "korvath" }!
        game.flags.append("war_with_korvath")
        TradeService.shared.processTurn(game: game)
        XCTAssertEqual(accord.status, .suspended)
    }

    func testAcceptingATradeProposalOpensAGatedLedgerAgreement() {
        let game = makeGame()
        let india = game.country(withId: "federated_states")!
        let volumeBefore = india.tradeVolume
        let relationshipBefore = india.relationshipScore
        // An accept card as WorldSimulationService builds it (legacy id form,
        // as an old save would have queued it).
        let accept = EventResponse(
            id: "accept_trade_federated_states",
            text: "Accept",
            effects: ["internationalStanding": 3, "treasury": 2, EventResponseRoute.relationshipKey: BalanceConfig.tradeAcceptRelationshipGain]
        )

        DynamicEventResponseService.shared.apply(accept, game: game)

        XCTAssertTrue(india.hasTreaty(of: .tradeAgreement), "accepting signs the treaty")
        XCTAssertEqual(india.tradeVolume, min(100, volumeBefore + BalanceConfig.tradeAgreementVolumeGain))
        XCTAssertEqual(india.relationshipScore, relationshipBefore + BalanceConfig.tradeAcceptRelationshipGain)
        XCTAssertEqual(game.treasury, 52)
        let ledger = game.tradeAgreements.filter { $0.partnerCountryId == "federated_states" }
        XCTAssertEqual(ledger.count, 1, "exactly one ledger agreement for the treaty")
        let agreement = ledger[0]
        XCTAssertTrue(agreement.agreementId.hasPrefix(TradeService.treatyAgreementPrefix))

        // It pays every turn…
        XCTAssertGreaterThan(agreement.treasuryEffect, 0)
        var treasury = game.treasury
        TradeService.shared.processTurn(game: game)
        XCTAssertEqual(game.treasury, treasury + agreement.treasuryEffect)

        // …but not to a hostile partner…
        india.relationshipScore = -80
        treasury = game.treasury
        TradeService.shared.processTurn(game: game)
        XCTAssertEqual(game.treasury, treasury)
        XCTAssertEqual(agreement.status, .suspended)

        // …and closes with its treaty.
        india.treaties = []
        TradeService.shared.processTurn(game: game)
        XCTAssertEqual(agreement.status, .terminated)
    }

    func testOldSaveTradeTreatyGetsItsLedgerAgreement() {
        let game = makeGame()
        let mexico = game.country(withId: "meridia")!
        mexico.addTreaty(ActiveTreaty(type: .tradeAgreement, signedTurn: 0, expirationTurn: nil, terms: "Trade", isSecret: false))
        TradeService.shared.processTurn(game: game)
        TradeService.shared.processTurn(game: game)
        XCTAssertEqual(game.tradeAgreements.filter { $0.partnerCountryId == "meridia" && $0.isActive }.count, 1)
    }

    func testTradeDisruptionHitsTheTreasury() {
        let game = makeGame()
        let us = game.country(withId: "atlantic_union")!
        let volumeBefore = us.tradeVolume
        let loss = TradeService.shared.applyTradeDisruption(from: us, game: game)
        XCTAssertEqual(loss, max(1, us.economicPower / BalanceConfig.tradeDisruptionTreasuryDivisor))
        XCTAssertEqual(game.treasury, 50 - loss)
        XCTAssertEqual(us.tradeVolume, max(0, volumeBefore - BalanceConfig.tradeDisruptionVolumeLoss))
    }

    // MARK: - Bare game, fallbacks

    func testWorldEnginesNoOpOnABareGame() {
        let game = Game(campaignId: "world_sync_bare")
        context.insert(game)
        let before = snapshot(game)
        TradeService.shared.processTurn(game: game)
        InternationalEventService.shared.processRelationshipChanges(game: game)
        XCTAssertEqual(snapshot(game), before)
        XCTAssertTrue(game.tradeAgreements.isEmpty)

        // A routed response whose subject doesn't exist falls back to its card.
        let orphan = EventResponse(
            id: EventResponseRoute.regional(action: "martialLaw", regionId: "zone_99").responseId(),
            text: "", effects: ["stability": -5]
        )
        DynamicEventResponseService.shared.apply(orphan, game: game)
        XCTAssertEqual(game.stability, before["stability"]! - 5)
        // So does an unrouted (old-save) card.
        DynamicEventResponseService.shared.apply(EventResponse(id: "martial_OLD", text: "", effects: ["treasury": -3]), game: game)
        XCTAssertEqual(game.treasury, before["treasury"]! - 3)
    }

    // MARK: - Harness parity

    /// The sim harness applies dynamic-event responses through the same
    /// dispatcher as the Desk: a regional response it picks acts on the region.
    func testHarnessRoutesRegionalResponsesThroughTheDispatcher() async throws {
        let log = ResponseLog()
        let runner = try SimulationRunner()
        _ = await runner.run(seed: 7, strategy: FirstResponseStrategy(log: log), maxTurns: 15)
        let game = try XCTUnwrap(log.game)
        XCTAssertFalse(log.regional.isEmpty, "no regional crisis surfaced in 15 turns — lengthen the run")
        for pick in log.regional {
            XCTAssertTrue(
                game.flags.contains { $0.hasPrefix("regional_response_") && $0.hasSuffix("_\(pick.regionId)_\(pick.turn)") },
                "harness response \(pick.action) in \(pick.regionId) on turn \(pick.turn) never reached the region"
            )
        }
    }
}

// MARK: - Harness probe strategy

@MainActor
private final class ResponseLog {
    var game: Game?
    var regional: [(action: String, regionId: String, turn: Int)] = []
}

/// Passive except for dynamic events: takes the first response of every
/// routed card and records the regional ones.
@MainActor
private struct FirstResponseStrategy: PlayerStrategy {
    let name = "first-response"
    let log: ResponseLog

    func chooseScenarioOption(scenario: Scenario, game: Game, rng: inout SeededRNG) -> ScenarioOption? { nil }
    func voteOn(item: CommitteeAgendaItem, game: Game, rng: inout SeededRNG) -> PlayerVote { .abstain }
    func decideDocument(_ document: DeskDocument, game: Game, rng: inout SeededRNG) -> DocumentOption? { nil }
    func nextDirective(available: [BureauTask], game: Game, rng: inout SeededRNG) -> BureauTask? { nil }
    func nextPersonalAction(available: [PersonalAction], game: Game, rng: inout SeededRNG) -> PersonalAction? { nil }

    func respondToDynamicEvent(_ event: DynamicEvent, game: Game, rng: inout SeededRNG) -> EventResponse? {
        log.game = game
        guard let first = event.responseOptions?.first,
              let route = EventResponseRoute(responseId: first.id) else { return nil }
        if case .regional(let action, let regionId) = route {
            log.regional.append((action, regionId, game.turnNumber))
        }
        return first
    }
}
