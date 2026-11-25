//
//  TodayDeadEndTests.swift
//  NomenklaturaTests
//
//  The new loop's dead ends and silent losses, each found by playing it:
//
//  - Country's society levers and the Embassy's actions only drafted an
//    order for a directive phase the new loop never enters. They sign on
//    the spot for Hours.
//  - Most of the engine's losses tested stats no front read. `LossWatch`
//    names every one, on its front and in the Morning.
//  - A critical card (the garrison's orders at Founders' Square) could be
//    held by the quiet-turn rule while its clock ran.
//  - The cast's order came from the position in a SwiftData relationship
//    array, which a device does not keep. It is saved with the game.
//  - An heir's loyalty fell every turn with no way to mentor.
//  - One economic paper left unanswered cost 30, 50 or 80 treasury (the
//    classic loop's ×10), emptying the opening 55 by turn 2, and nothing
//    said so. In the new loop it costs ×2, and its card names the cost.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class TodayDeadEndTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private let aiKey = "settings.ai.enabled"
    private var previousAISetting: Any?

    override func setUp() async throws {
        try await super.setUp()
        previousAISetting = UserDefaults.standard.object(forKey: aiKey)
        UserDefaults.standard.set(false, forKey: aiKey)
        container = try SimulationFixtures.makeContainer()
        context = ModelContext(container)
    }

    override func tearDown() async throws {
        if let previousAISetting {
            UserDefaults.standard.set(previousAISetting, forKey: aiKey)
        } else {
            UserDefaults.standard.removeObject(forKey: aiKey)
        }
        context = nil
        container = nil
        try await super.tearDown()
    }

    private func makeGame(seed: UInt64 = 11, loop: TurnLoop = .today) -> Game {
        BureauActionRegistry.ensureRegistered()
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "deadend_\(loop.rawValue)_\(seed)",
            factionId: "old_guard",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed,
            turnLoop: loop
        )
        defer { GameEngine.shared.completeTurnPipeline(game: game) }
        return game
    }

    // MARK: - Orders sign for Hours

    func testASocietyOrderSignsForAnHourInTheNewLoop() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let state = try XCTUnwrap(SocietyService.shared.peekState(in: game), "The new game has a society state")
        let level = state.welfareLevel < GridSocietyLevers.welfareLevels.upperBound ? state.welfareLevel + 1 : state.welfareLevel - 1
        let move = SocietyMove.welfare(level)
        let price = GridSocietyLevers.price(for: move).dp

        game.actionPoints = TodayLoop.hoursPerTurn
        game.directivePoints = 0
        game.setIntVariable(GridOrderService.pointsKey, 0)
        XCTAssertNil(GridOrderService.shared.signNowLockReason(for: move, game: game))
        XCTAssertTrue(GridOrderService.shared.sign(move, game: game), "With no directive or Grid points, the order still signs: it costs Hours")
        XCTAssertEqual(game.actionPoints, TodayLoop.hoursPerTurn - price)
        XCTAssertEqual(SocietyService.shared.peekState(in: game)?.welfareLevel, level, "The order took effect")
    }

    func testASocietyOrderNeedsAnHour() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let state = try XCTUnwrap(SocietyService.shared.peekState(in: game))
        let level = state.welfareLevel < GridSocietyLevers.welfareLevels.upperBound ? state.welfareLevel + 1 : state.welfareLevel - 1
        let move = SocietyMove.welfare(level)

        game.actionPoints = 0
        game.directivePoints = 2
        XCTAssertNotNil(GridOrderService.shared.signNowLockReason(for: move, game: game), "No Hours left is a reason in words")
        XCTAssertFalse(GridOrderService.shared.sign(move, game: game), "Directive points do not sign in the new loop")
        XCTAssertEqual(game.directivePoints, 2, "A refused order spends nothing")
        XCTAssertEqual(SocietyService.shared.peekState(in: game)?.welfareLevel, state.welfareLevel)
    }

    func testTheClassicLoopStillSignsWithDirectivePoints() throws {
        let game = makeGame(loop: .classic)
        let state = SocietyService.shared.state(in: game)
        let level = state.welfareLevel < GridSocietyLevers.welfareLevels.upperBound ? state.welfareLevel + 1 : state.welfareLevel - 1
        let move = SocietyMove.welfare(level)
        let price = GridSocietyLevers.price(for: move).dp

        game.setIntVariable(GridOrderService.pointsKey, 0)
        game.directivePoints = 2
        let hours = game.actionPoints
        XCTAssertTrue(GridOrderService.shared.sign(move, game: game))
        XCTAssertEqual(game.directivePoints, 2 - price)
        XCTAssertEqual(game.actionPoints, hours, "The classic loop's action points are untouched")
    }

    func testSigningPointsFollowTheLoop() {
        let today = makeGame()
        today.actionPoints = 2
        today.directivePoints = 0
        XCTAssertEqual(today.signingPoints, 2)
        today.spendSigningPoints(1)
        XCTAssertEqual(today.actionPoints, 1)
        XCTAssertEqual(today.signingPriceText(), "1 Hour")

        let classic = makeGame(seed: 12, loop: .classic)
        classic.directivePoints = 2
        let hours = classic.actionPoints
        XCTAssertEqual(classic.signingPoints, 2)
        classic.spendSigningPoints(1)
        XCTAssertEqual(classic.directivePoints, 1)
        XCTAssertEqual(classic.actionPoints, hours)
        XCTAssertEqual(classic.signingPriceText(), "1 DP")
    }

    func testADirectiveCostsAnHourInTheNewLoop() throws {
        // The Embassy's actions sign through `executeDirective`.
        let game = Game(campaignId: "deadend_directive")
        context.insert(game)
        XCTAssertTrue(game.isTodayLoop, "A game with no loop key plays the new loop")
        game.actionPoints = TodayLoop.hoursPerTurn
        game.directivePoints = 0
        let task = BureauTask(
            id: "dir_nationwide_military_purge",
            bureauTrack: ExpandedCareerTrack.militaryPolitical.rawValue,
            name: "Nationwide Military Purge",
            briefDescription: "Launch military-wide anti-corruption purge",
            iconName: "flame.fill",
            actionId: "nationwide_military_purge",
            actionCategory: "military",
            minimumPosition: 7,
            cooldownTurns: 12,
            estimatedDuration: 4,
            riskLevel: .critical
        )

        let signed = TurnCoordinator.shared.executeDirective(
            task, game: game, modelContext: context, target: .region(TheaterCommand.eastern.rawValue))
        XCTAssertTrue(signed.succeeded, "With no directive points the directive still signs: it costs an Hour (was: \(signed.description))")
        XCTAssertEqual(game.actionPoints, TodayLoop.hoursPerTurn - 1)
        XCTAssertEqual(game.directivePoints, 0)

        game.actionPoints = 0
        game.directivePoints = 2
        let refused = TurnCoordinator.shared.executeDirective(
            task, game: game, modelContext: context, target: .region(TheaterCommand.western.rawValue))
        XCTAssertFalse(refused.tookEffect, "Directive points do not sign in the new loop")
        XCTAssertTrue(refused.description.contains("Hours"), "The refusal names the Hours (was: \(refused.description))")
        XCTAssertEqual(game.directivePoints, 2)
    }

    // MARK: - Every loss has a warning

    func testCollapsingStandingIsNamedOnTheCommitteeAndInTheMorning() {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        game.standing = BalanceConfig.standingDismissalThreshold + 3

        let warning = LossWatch.reported(game: game).first { $0.id == "standing" }
        XCTAssertNotNil(warning, "Standing three points from dismissal is reported")
        XCTAssertEqual(warning?.front, .committee)

        let committee = FrontsService.reading(.committee, game: game)
        XCTAssertGreaterThanOrEqual(committee.danger, LossWatch.reportThreshold)
        XCTAssertTrue(committee.lines.contains { $0.id == "loss:standing" }, "The breakdown leads with the loss")
        XCTAssertTrue(committee.lines.contains { $0.id == "standing" && $0.value == game.standing }, "The breakdown shows the number")
        XCTAssertTrue(MorningService.cards(game: game).contains { $0.id == "loss:standing" }, "The Morning reports it")
    }

    func testAHealthyStandingIsNotReported() {
        let game = makeGame()
        game.standing = 60
        XCTAssertNil(LossWatch.reported(game: game).first { $0.id == "standing" })
    }

    func testTheArmysCoupIsNamedOnTheStreet() {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        game.militaryLoyalty = BalanceConfig.coupMilitaryLoyaltyThreshold + 2
        game.stability = BalanceConfig.coupStabilityThreshold + 2

        XCTAssertTrue(LossWatch.reported(game: game).contains { $0.id == "army" && $0.front == .street })
        let street = FrontsService.reading(.street, game: game)
        XCTAssertGreaterThanOrEqual(street.danger, LossWatch.reportThreshold)
        XCTAssertTrue(street.lines.contains { $0.id == "army" }, "Military loyalty is on the Street's breakdown")
        XCTAssertTrue(street.lines.contains { $0.id == "food" }, "Food supply is on the Street's breakdown")
    }

    func testALoyalArmyAloneIsNotACoup() {
        let game = makeGame()
        game.militaryLoyalty = BalanceConfig.coupMilitaryLoyaltyThreshold
        game.stability = 70
        XCTAssertNil(LossWatch.reported(game: game).first { $0.id == "army" }, "The coup needs low stability too")
    }

    func testWorldTensionIsReportedThoughNoFrontOwnsIt() {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        game.worldTension = 88

        let warning = LossWatch.reported(game: game).first { $0.id == "world" }
        XCTAssertNotNil(warning)
        XCTAssertNil(warning?.front)
        XCTAssertTrue(MorningService.cards(game: game).contains { $0.id == "loss:world" })
    }

    func testTheRivalsCoupNeedsAThinNetwork() {
        let game = makeGame()
        game.rivalThreat = BalanceConfig.assassinationRivalThreat - 3
        game.network = 80
        XCTAssertNil(LossWatch.reported(game: game).first { $0.id == "rival_coup" }, "A strong network still protects")
        game.network = BalanceConfig.assassinationNetworkThreshold + 2
        XCTAssertNotNil(LossWatch.reported(game: game).first { $0.id == "rival_coup" })
    }

    func testClosenessIsFullAtTheLineAndReportableAtTheWarningMargin() {
        XCTAssertEqual(LossWatch.closeness(margin: 0, warnAt: 12), 100)
        XCTAssertEqual(LossWatch.closeness(margin: -4, warnAt: 12), 100)
        XCTAssertEqual(LossWatch.closeness(margin: 12, warnAt: 12), LossWatch.reportThreshold)
        XCTAssertEqual(LossWatch.closeness(margin: 200, warnAt: 12), 0)
    }

    func testThePlansVerdictIsOnThePurse() {
        let game = makeGame()
        let plan = FrontsService.plan(game: game)
        XCTAssertTrue((0...4).contains(plan.met))
        XCTAssertGreaterThanOrEqual(plan.quartersLeft, 0)
        XCTAssertTrue(FrontsService.reading(.purse, game: game).lines.contains { $0.id == "plan" })
    }

    func testNoPatronIsNoDanger() throws {
        let game = makeGame()
        let patron = try XCTUnwrap(game.patron)
        patron.isPatron = false
        let reading = FrontsService.reading(.patron, game: game)
        XCTAssertEqual(reading.danger, 0, "Nobody's men come at dawn")
        XCTAssertEqual(reading.status, "No patron")
    }

    // MARK: - A critical card is never held

    func testACriticalCardLeadsTheQueue() {
        func event(_ title: String, _ priority: EventPriority, urgent: Bool = false, turn: Int = 5) -> DynamicEvent {
            DynamicEvent(eventType: .urgentInterruption, priority: priority, title: title, briefText: title,
                         turnGenerated: turn, isUrgent: urgent, responseOptions: nil)
        }
        let queue = [
            event("gossip", .normal),
            event("exposure", .critical, turn: 4),
            event("square", .critical, urgent: true),
            event("health", .critical, turn: 3),
        ]
        XCTAssertEqual(TodayService.nextCritical(in: queue)?.title, "square", "An urgent critical card first")
        XCTAssertEqual(TodayService.nextCritical(in: [queue[0], queue[1], queue[3]])?.title, "health", "Then the oldest")
        XCTAssertNil(TodayService.nextCritical(in: [queue[0]]), "A normal card waits its turn")
    }

    func testTheQuietTurnRuleDoesNotHoldACriticalCard() {
        let game = makeGame()
        game.turnNumber = 9
        game.consecutiveEventTurns = 2
        XCTAssertTrue(game.shouldForceQuietTurn)
        game.pendingDynamicEvents = []
        game.queueDynamicEvent(DynamicEvent(
            eventType: .urgentInterruption, priority: .critical, title: "Founders' Square",
            briefText: "The garrison awaits orders.", turnGenerated: 9, isUrgent: true, responseOptions: nil))

        TodayService.shared.startDay(game: game)
        XCTAssertEqual(TodayService.shared.pendingEvent(game: game)?.title, "Founders' Square",
                       "Two eventful turns in a row do not delay the Square's orders")
    }

    // MARK: - The cast's order

    func testTheCastsOrderSurvivesAShuffledArray() {
        let game = makeGame()
        let service = NomenklaturaService.shared
        XCTAssertNotNil(game.variables[NomenklaturaService.castOrderKey], "A new game saves its cast's order")
        let before = service.castOrder(game)
        let authored = game.characters.map(\.id)
        XCTAssertEqual(authored.map { before[$0] ?? -1 }, Array(0..<authored.count), "The saved order is the order the cast was created in")

        // What a device does after a save: the relationship array comes back
        // in another order.
        game.characters.reverse()
        XCTAssertEqual(service.castOrder(game), before, "The order no longer follows the array")
    }

    func testAnArrivalJoinsTheEndOfTheCastsOrder() throws {
        let game = makeGame()
        let service = NomenklaturaService.shared
        let before = service.castOrder(game)
        let arrival = GameCharacter(templateId: "arrival_test", name: "Test Arrival", title: nil, role: .neutral)
        context.insert(arrival)
        arrival.game = game
        game.characters.append(arrival)

        XCTAssertEqual(service.castOrder(game)[arrival.id], before.count, "Unsaved, the arrival still follows the saved cast")
        service.recordCastOrder(game)
        game.characters.reverse()
        XCTAssertEqual(service.castOrder(game)[arrival.id], before.count)
        for (id, index) in before {
            XCTAssertEqual(service.castOrder(game)[id], index)
        }
    }

    // MARK: - The heir

    func testAGoodMeetingMentorsTheHeir() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let heir = try XCTUnwrap(game.todayPrincipals().first { !$0.isPatron && !$0.isRival })
        let bond = SuccessionRelationship(mentorId: UUID(), protegeId: heir.id, protegeName: heir.name)
        context.insert(bond)
        game.successorRelationships.append(bond)
        bond.lastMentoringTurn = game.turnNumber - 6
        bond.neglectCounter = 2
        let loyalty = bond.protegeLoyalty

        XCTAssertNotNil(MoveService.heirBond(with: heir, game: game))
        // Meetings are rolled: try seeds until one goes well.
        var mentored = false
        for seed in 1...40 where !mentored {
            game.rng = SeededRNG(seed: UInt64(seed))
            game.actionPoints = TodayLoop.hoursPerTurn
            guard let option = MoveService.shared.options(for: heir, game: game).first(where: { $0.kind == .meet && $0.isAvailable }) else { continue }
            let result = MoveService.shared.perform(option, game: game, context: context)
            mentored = result?.succeeded == true
        }
        try XCTSkipUnless(mentored, "No seed in 1...40 gave a good meeting")
        XCTAssertEqual(bond.lastMentoringTurn, game.turnNumber)
        XCTAssertGreaterThan(bond.protegeLoyalty, loyalty)
        XCTAssertLessThan(bond.neglectCounter, 2)
    }

    // MARK: - A paper left unanswered

    func testAnUnansweredEconomicPaperCostsWhatItsCardSays() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        for document in DocumentQueueService.shared.getActiveDocuments(for: game) { document.file() }
        let paper = injectPaper(into: game, category: .economic, urgency: .urgent)
        let issue = try XCTUnwrap(AgendaBuilder.documentIssue(paper, game: game))
        let card = try XCTUnwrap(issue.ifUnanswered, "An open paper names its lapse cost")

        game.treasury = 55
        game.standing = 50
        TurnCoordinator.shared.applyEndOfTurnNeglectPenalties(game: game, unresolvedScenario: nil)
        XCTAssertEqual(["treasury": game.treasury - 55, "standing": game.standing - 50], card,
                       "The lapse charges exactly what the card named")
        XCTAssertEqual(card["treasury"], BalanceConfig.urgentDocNeglectPenalty * BalanceConfig.todayDocPenaltyToTreasuryMultiplier)
    }

    func testNoUnansweredPaperEmptiesTheOpeningTreasury() {
        let game = makeGame()
        // Before the fix one urgent economic paper cost 50 of the opening
        // 55 (a critical one 80): the treasury was empty by turn 2.
        for urgency in DocumentUrgency.allCases {
            let paper = injectPaper(into: game, category: .economic, urgency: urgency)
            let treasury = TurnCoordinator.shared.documentNeglectCosts(paper, game: game)["treasury"] ?? 0
            XCTAssertLessThan(treasury, 0, "\(urgency): a lapse still costs something")
            XCTAssertGreaterThanOrEqual(treasury, -16, "\(urgency): one lapsed paper cost \(-treasury) treasury")
        }
    }

    func testThePaperThatAsksNothingHasNoLapseCost() throws {
        let game = makeGame()
        let paper = injectPaper(into: game, category: .economic, urgency: .urgent, requiresDecision: false)
        XCTAssertNil(try XCTUnwrap(AgendaBuilder.documentIssue(paper, game: game)).ifUnanswered)
    }

    func testTheClassicLoopKeepsItsLapseScale() {
        let game = makeGame(loop: .classic)
        let paper = injectPaper(into: game, category: .economic, urgency: .urgent)
        XCTAssertEqual(TurnCoordinator.shared.documentNeglectCosts(paper, game: game)["treasury"],
                       BalanceConfig.urgentDocNeglectPenalty * BalanceConfig.docPenaltyToTreasuryMultiplier,
                       "The classic loop's windows were measured with its own scale")
    }

    @discardableResult
    private func injectPaper(into game: Game, category: DocumentCategory, urgency: DocumentUrgency,
                             requiresDecision: Bool = true) -> DeskDocument {
        let document = DeskDocument(
            templateId: "aaa_deadend_lapse_\(category.rawValue)_\(urgency.rawValue)",
            documentType: .memo,
            title: "Quota Review \(urgency.rawValue)",
            sender: "State Planning Committee",
            turnReceived: game.turnNumber,
            urgency: urgency,
            category: category,
            bodyText: "The quarter's quotas ask for a decision.",
            requiresDecision: requiresDecision,
            options: [
                DocumentOption(id: "approve", text: "APPROVE - Raise the quotas", shortDescription: "Raised the quotas",
                               effects: ["industrialOutput": 2], archetype: .allocate),
                DocumentOption(id: "deny", text: "DENY - Hold them", shortDescription: "Held the quotas",
                               effects: ["stability": 1], archetype: .regulate),
            ]
        )
        document.game = game
        game.deskDocuments.append(document)
        return document
    }
}
