//
//  PlenumGambitTests.swift
//  NomenklaturaTests
//
//  Pins phase 3 of the nomenklatura board (docs/plans/NOMENKLATURA_BOARD_DESIGN.md
//  §7 and "Phase 3 — as built"): the extraordinary plenum an NPC
//  challenger calls (challengers, the count, openings, the leak and its four
//  answers, the vote and its staged removal), the conspiracy's plenum route
//  and its board-based recruitment and strength, sidelined officials who keep
//  a voice through their tails, the price of sidelining the rival, rival
//  threat that grows with the rival's machine, and purges that sweep tails.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class PlenumGambitTests: XCTestCase {

    private let service = NomenklaturaService.shared

    // MARK: - Helpers

    private func makeGame(seed: UInt64 = 42, faction: String = "youth_league", in context: ModelContext) -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "gambit_test_\(seed)_\(faction)",
            factionId: faction,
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

    private func board(_ game: Game) -> NomenklaturaBoard {
        guard let board = service.board(in: game) else {
            XCTFail("board not seated")
            fatalError()
        }
        return board
    }

    private func edit(_ game: Game, _ change: (inout NomenklaturaBoard) -> Void) {
        var board = board(game)
        change(&board)
        service.save(board, in: game)
    }

    /// Push every official firmly toward (or against) the General Secretary
    /// so a Central Committee count is decided well clear of the noise.
    private func rallyCommittee(_ game: Game, behindYou: Bool) {
        game.eliteLoyalty = behindYou ? 95 : 5
        for character in game.characters {
            character.disposition = behindYou ? 100 : -100
            character.gratitudeLevel = behindYou ? 100 : 0
            character.grudgeLevel = behindYou ? 0 : -100
        }
        edit(game) { board in
            for (postId, var assignment) in board.assignments where assignment.holderId != nil {
                assignment.alignment = 0.9
                board.assignments[postId] = assignment
            }
        }
    }

    private func makeRival(_ game: Game) throws -> GameCharacter {
        try XCTUnwrap(GameEngine.shared.designatePrimaryRival(game: game), "the cast has a credible rival")
    }

    /// A plenum the challenger has called and your network has uncovered.
    private func callPlenum(by organizers: [GameCharacter], in game: Game, convenesIn turns: Int = 2) {
        edit(game) { board in
            board.scheduledPlenum = PlenumGambit(
                organizerIds: organizers.map(\.id.uuidString),
                calledTurn: game.turnNumber,
                convenesTurn: game.turnNumber + turns,
                opening: "with the country in disorder",
                projectedAgainst: 90,
                leaked: true
            )
        }
    }

    /// A regional first secretary who is neither the rival nor one of theirs.
    private func independentSecretary(_ game: Game, apartFrom rival: GameCharacter) throws -> GameCharacter {
        let board = board(game)
        return try XCTUnwrap(NomenklaturaCatalog.posts(in: .regions).compactMap { post -> GameCharacter? in
            guard case .held(let holder) = service.occupancy(of: post.id, board: board, game: game),
                  holder.id != rival.id, board.patronOf[holder.id.uuidString] != rival.id.uuidString else { return nil }
            return holder
        }.first)
    }

    /// Win delegations back one by one until no challenger's count is
    /// overwhelming (the hostile count stays above the trigger).
    private func bringCountBelowOverwhelming(_ game: Game, keepHostile: [GameCharacter]) {
        let keep = Set(keepHostile.map(\.id))
        func worstCount() -> Int {
            let board = board(game)
            return service.plenumChallengers(board: board, game: game)
                .map { service.projectedVotesAgainst(organizers: [$0], board: board, game: game) }
                .max() ?? 0
        }
        for post in NomenklaturaCatalog.posts where post.ccVotes > 0 {
            if worstCount() < BalanceConfig.gambitOverwhelmingVotes { return }
            guard case .held(let holder) = service.occupancy(of: post.id, board: board(game), game: game),
                  !keep.contains(holder.id) else { continue }
            holder.disposition = 100
            holder.gratitudeLevel = 100
            holder.grudgeLevel = 0
        }
    }

    /// A random stream whose next 1...100 draw satisfies `accept`.
    private func stream(where accept: (Int) -> Bool) throws -> SeededRNG {
        for seed: UInt64 in 1...10_000 {
            var probe = SeededRNG(seed: seed)
            if accept(Int.random(in: 1...100, using: &probe)) { return SeededRNG(seed: seed) }
        }
        throw XCTSkip("no seed found")
    }

    private var ladder: [LadderPosition] { CampaignLoader.shared.getColdWarCampaign().ladder }

    // MARK: - The gambit: calling

    func testChallengerCallsAPlenumWhenTheCountAndAnOpeningAlign() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        rallyCommittee(game, behindYou: false)
        game.turnNumber = 12
        game.stability = 20

        XCTAssertEqual(service.plenumOpening(game: game), "with the country in disorder")
        let challengers = service.plenumChallengers(board: board(game), game: game)
        XCTAssertTrue(challengers.contains { $0.id == rival.id }, "The rival is a challenger")
        XCTAssertTrue(challengers.contains { $0.templateId == NomenklaturaCatalog.predecessorTemplateId },
                      "A hostile Predecessor is a challenger")

        service.processPlenumGambit(game: game)
        let plan = try XCTUnwrap(board(game).scheduledPlenum, "Eighty votes and an opening: the plenum is called")
        XCTAssertEqual(plan.calledTurn, 12)
        XCTAssertEqual(plan.convenesTurn, 12 + BalanceConfig.gambitLeadTurns)
        XCTAssertGreaterThanOrEqual(plan.projectedAgainst, BalanceConfig.gambitTriggerVotes)
        XCTAssertTrue(challengers.contains { $0.id.uuidString == plan.organizerIds.first })
        XCTAssertFalse(game.hasStagedRemoval, "Calling a plenum is not yet holding one")
    }

    func testNoPlenumWithoutAnOpeningOrBeforeTurnTen() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        rallyCommittee(game, behindYou: false)
        bringCountBelowOverwhelming(game, keepHostile: [rival])
        let count = service.projectedVotesAgainst(organizers: [rival], board: board(game), game: game)
        XCTAssertTrue((BalanceConfig.gambitTriggerVotes..<BalanceConfig.gambitOverwhelmingVotes).contains(count),
                      "count \(count): enough to call a plenum, not enough to need no opening")

        game.turnNumber = 12
        game.stability = 80
        XCTAssertNil(service.plenumOpening(game: game))
        service.processPlenumGambit(game: game)
        XCTAssertNil(board(game).scheduledPlenum, "Votes alone are not enough: the challenger waits for an opening")

        game.turnNumber = BalanceConfig.gambitMinTurn - 1
        game.stability = 20
        service.processPlenumGambit(game: game)
        XCTAssertNil(board(game).scheduledPlenum, "Too early in the reign")
    }

    func testAnOverwhelmingCountNeedsNoOpeningAndCannotBeBoughtOff() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        rallyCommittee(game, behindYou: false)
        game.turnNumber = 12
        game.stability = 80
        XCTAssertNil(service.plenumOpening(game: game))
        XCTAssertGreaterThanOrEqual(service.projectedVotesAgainst(organizers: [rival], board: board(game), game: game),
                                    BalanceConfig.gambitOverwhelmingVotes)

        // Make sure the canvass leaks so the warning can be read.
        game.network = 100
        game.rng = try stream { $0 <= 5 }
        service.processPlenumGambit(game: game)
        let plan = try XCTUnwrap(board(game).scheduledPlenum, "An overwhelming count is its own opening")
        XCTAssertEqual(plan.opening, "with five votes in six already counted")
        XCTAssertTrue(plan.leaked)

        let warning = try XCTUnwrap(game.pendingDynamicEvents.first { $0.title == "An Extraordinary Plenum" })
        XCTAssertTrue(NomenklaturaService.isTimeCritical(warning), "The Desk shows it whatever the event pacing")
        let flags = warning.responseOptions?.compactMap(\.setsFlag) ?? []
        XCTAssertFalse(flags.contains(NomenklaturaService.gambitConcedeFlag), "Nothing left to offer them")
        XCTAssertTrue(flags.contains(NomenklaturaService.gambitPreemptFlag))
        XCTAssertTrue(flags.contains(NomenklaturaService.gambitLobbyFlag))

        // A concession arriving by flag is refused, and the plenum stands.
        service.answerPlenumLeak(flag: NomenklaturaService.gambitConcedeFlag, game: game)
        XCTAssertNotNil(board(game).scheduledPlenum)
    }

    func testOpeningsIncludeTheSummitAndAFailedPlan() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.turnNumber = 12
        game.stability = 80
        XCTAssertNil(service.plenumOpening(game: game))

        // A summit in progress: the General Secretary is out of the capital.
        let summit = DiplomaticActionRecord(actionId: "summit_diplomacy", actionName: "Summit Diplomacy",
                                            initiatedTurn: 11, completionTurn: 14, initiatedBy: "player")
        game.pendingDiplomaticActionsData = try JSONEncoder().encode([summit])
        XCTAssertTrue(DiplomaticActionService.shared.isGeneralSecretaryAbroad(game: game))
        XCTAssertEqual(service.plenumOpening(game: game), "while you are abroad at the summit")
        game.pendingDiplomaticActionsData = nil

        // A failed Five-Year Plan opens a window.
        game.setIntVariable(NomenklaturaService.fiveYearPlanFailedTurnKey, 10)
        XCTAssertEqual(service.plenumOpening(game: game), "after the failure of the Five-Year Plan")
        game.turnNumber = 10 + BalanceConfig.gambitOpeningWindowTurns + 1
        XCTAssertNil(service.plenumOpening(game: game), "The window closes")
    }

    func testCommitteeWithYouGivesAChallengerNothingToCount() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        rallyCommittee(game, behindYou: true)
        rival.disposition = -100
        rival.gratitudeLevel = 0
        rival.grudgeLevel = -100
        game.turnNumber = 12
        game.stability = 20

        XCTAssertLessThan(service.projectedVotesAgainst(organizers: [rival], board: board(game), game: game),
                          BalanceConfig.gambitTriggerVotes)
        service.processPlenumGambit(game: game)
        XCTAssertNil(board(game).scheduledPlenum, "Your majority is your defense")
    }

    // MARK: - The gambit: the vote

    func testPlenumRemovalIsStagedSoTheHeirCanInherit() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)

        // Name an heir first.
        let law = try XCTUnwrap(game.laws.first { $0.lawId == "appointment_approval" })
        law.modify(to: .abolished, by: "test", forced: true, turn: game.turnNumber)
        game.actionPoints = 20
        XCTAssertTrue(service.dismiss(character("ozols", in: game), game: game).success)
        let heir = try XCTUnwrap(service.candidates(for: NomenklaturaService.heirPostId, game: game).first).character
        XCTAssertTrue(service.appoint(heir, to: NomenklaturaService.heirPostId, game: game).success)

        rallyCommittee(game, behindYou: false)
        game.turnNumber = 12
        game.stability = 20
        service.processPlenumGambit(game: game)
        let plan = try XCTUnwrap(board(game).scheduledPlenum)

        game.turnNumber = plan.convenesTurn
        service.processPlenumGambit(game: game)
        XCTAssertNil(board(game).scheduledPlenum)
        XCTAssertTrue(game.hasStagedRemoval, "A hostile Central Committee relieves you")
        XCTAssertEqual(board(game).lastPlenum?.carried, false)

        let check = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
        XCTAssertTrue(check.gameOver)
        XCTAssertEqual(check.result, .lost)
        XCTAssertTrue(check.reason?.contains("extraordinary plenum") == true, check.reason ?? "")
        XCTAssertTrue(check.allowsHeirSuccession, "The plenum's removal passes to the named heir like any personal loss")
    }

    func testDefeatedPlenumExposesTheOrganizersForTheSweep() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let sheridan = character("sheridan", in: game)
        game.turnNumber = 12
        let plan = PlenumGambit(organizerIds: [sheridan.id.uuidString], calledTurn: 10, convenesTurn: 12,
                                opening: "with the country in disorder", projectedAgainst: 80, leaked: true)
        let standingBefore = game.standing

        service.applyGambitVerdict(plan, organizers: [sheridan], withYou: 90, against: 60, game: game)
        XCTAssertFalse(game.hasStagedRemoval)
        XCTAssertEqual(service.exposedPlotters(game: game).map(\.id), [sheridan.id])
        XCTAssertEqual(board(game).gambitCooldowns[sheridan.id.uuidString], 12 + BalanceConfig.gambitDefeatCooldownTurns)
        XCTAssertEqual(game.standing, min(100, standingBefore + BalanceConfig.gambitSustainedStandingGain))
        XCTAssertEqual(board(game).lastPlenum?.carried, true)

        // The sweep, chosen on the popup through the shared response path.
        let event = try XCTUnwrap(game.pendingDynamicEvents.first { $0.title == "The Plenum Sustains You" })
        XCTAssertTrue(NomenklaturaService.isTimeCritical(event))
        let sweep = try XCTUnwrap(event.responseOptions?.first { $0.setsFlag == NomenklaturaService.sweepGroupFlag })
        TurnCoordinator.shared.applyDynamicEventResponse(sweep, game: game)
        XCTAssertNil(service.post(heldBy: sheridan, in: game), "Swept from their post")
        XCTAssertFalse(sheridan.isActive)
        XCTAssertFalse(game.flags.contains(NomenklaturaService.sweepGroupFlag))
    }

    func testRecountShortOfAMajorityLetsThePlenumLapse() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        game.turnNumber = 12
        callPlenum(by: [rival], in: game, convenesIn: 0)
        rallyCommittee(game, behindYou: true)

        service.processPlenumGambit(game: game)
        XCTAssertNil(board(game).scheduledPlenum)
        XCTAssertFalse(game.hasStagedRemoval)
        XCTAssertNil(board(game).lastPlenum, "No vote is held")
        XCTAssertEqual(board(game).gambitCooldowns[rival.id.uuidString], 12 + BalanceConfig.gambitWithdrawCooldownTurns)
    }

    func testFallenOrganizerCallsThePlenumOff() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        game.turnNumber = 12
        callPlenum(by: [rival], in: game)
        rival.markRemovedFromPosition(reason: .imprisoned, turn: 12)

        service.processPlenumGambit(game: game)
        XCTAssertNil(board(game).scheduledPlenum)
        XCTAssertFalse(game.hasStagedRemoval)
    }

    // MARK: - The leak and its answers

    func testLeakChanceUsesTheConspiracyFormula() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)

        rallyCommittee(game, behindYou: true)
        game.network = 0
        let board = board(game)
        let clients = NomenklaturaCatalog.posts.filter { post in
            guard post.ccVotes > 0, case .held(let holder) = service.occupancy(of: post.id, board: board, game: game) else { return false }
            return holder.id != rival.id && board.patronOf[holder.id.uuidString] == rival.id.uuidString
        }.count
        XCTAssertEqual(service.gambitLeakChance(organizers: [rival], board: board, game: game),
                       (1 + clients) * BalanceConfig.conspiracyLeakChancePerMember,
                       "With everyone behind you, only the organizer and their clients can talk")
        game.network = 100
        XCTAssertEqual(service.gambitLeakChance(organizers: [rival], board: board, game: game),
                       (1 + clients) * BalanceConfig.conspiracyLeakChancePerMember + 100 / BalanceConfig.conspiracyLeakNetworkDivisor)

        rallyCommittee(game, behindYou: false)
        XCTAssertEqual(service.gambitLeakChance(organizers: [rival], board: self.board(game), game: game),
                       BalanceConfig.gambitLeakChanceCap,
                       "A canvass of a hostile committee leaks almost surely, never certainly")
    }

    func testLobbyCourtsTheWaveringForActionPoints() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        callPlenum(by: [rival], in: game)

        // Make a regional secretary waver: their stance on the motion just under the line.
        let waverer = try independentSecretary(game, apartFrom: rival)
        for disposition in stride(from: -100, through: 100, by: 2) {
            waverer.disposition = disposition
            if (40...50).contains(service.stanceScore(of: waverer, board: board(game), game: game)) { break }
        }
        let targets = service.lobbyTargets(organizers: [rival], board: board(game), game: game)
        XCTAssertFalse(targets.isEmpty)
        XCTAssertLessThanOrEqual(targets.count, BalanceConfig.gambitLobbyHolders)
        let before = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0.gratitudeLevel) })

        game.actionPoints = 5
        XCTAssertNotNil(service.answerPlenumLeak(flag: NomenklaturaService.gambitLobbyFlag, game: game))
        XCTAssertEqual(game.actionPoints, 5 - BalanceConfig.gambitLobbyAPCost)
        for target in targets {
            XCTAssertEqual(target.gratitudeLevel, min(100, (before[target.id] ?? 0) + BalanceConfig.gambitLobbyGratitude))
        }
        XCTAssertEqual(board(game).scheduledPlenum?.lobbied, true)

        // Out of time: no lobbying.
        game.actionPoints = 0
        let gratitude = targets.map(\.gratitudeLevel)
        service.answerPlenumLeak(flag: NomenklaturaService.gambitLobbyFlag, game: game)
        XCTAssertEqual(targets.map(\.gratitudeLevel), gratitude)
    }

    func testLobbyThroughTheEventResponsePathSpendsActionPointsNow() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        callPlenum(by: [rival], in: game)
        game.actionPoints = 4

        let lobby = EventResponse(id: "gambit_lobby", text: "Lobby", effects: [:], setsFlag: NomenklaturaService.gambitLobbyFlag)
        TurnCoordinator.shared.applyDynamicEventResponse(lobby, game: game)
        XCTAssertEqual(game.actionPoints, 4 - BalanceConfig.gambitLobbyAPCost, "Answered at once, while the AP are there")
        XCTAssertFalse(game.flags.contains(NomenklaturaService.gambitLobbyFlag), "Handled, not left for the pipeline")
    }

    func testPreemptArrestsTheOrganizersOrMisfires() throws {
        let container = try SimulationFixtures.makeContainer()

        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        callPlenum(by: [rival], in: game)
        game.rng = try stream { $0 <= 5 }
        service.answerPlenumLeak(flag: NomenklaturaService.gambitPreemptFlag, game: game)
        XCTAssertEqual(rival.currentStatus, .imprisoned, "The arrests come off")
        XCTAssertNil(board(game).scheduledPlenum)

        let second = makeGame(seed: 43, in: container.mainContext)
        let secondRival = try makeRival(second)
        callPlenum(by: [secondRival], in: second)
        second.rng = try stream { $0 > 90 }
        service.answerPlenumLeak(flag: NomenklaturaService.gambitPreemptFlag, game: second)
        XCTAssertTrue(secondRival.isActive, "The arrests misfire")
        XCTAssertEqual(board(second).scheduledPlenum?.convenesTurn, second.turnNumber, "The plenum meets at once")
    }

    func testPreemptOddsFollowStateProtection() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        let director = try XCTUnwrap(service.holder(of: NomenklaturaService.stateProtectionPostId, in: game))
        XCTAssertNotEqual(director.id, rival.id)

        director.disposition = 100
        director.gratitudeLevel = 100
        let backed = service.preemptChance(organizers: [rival], board: board(game), game: game)
        director.disposition = -100
        director.gratitudeLevel = 0
        director.grudgeLevel = -100
        let hostile = service.preemptChance(organizers: [rival], board: board(game), game: game)
        XCTAssertGreaterThan(backed, hostile, "A loyal Director of State Protection makes the arrests work")
    }

    func testConcedeCallsOffThePlenumAndGrowsTheirTail() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        callPlenum(by: [rival], in: game)
        let tailBefore = service.tailVotes(of: rival, board: board(game), game: game)

        service.answerPlenumLeak(flag: NomenklaturaService.gambitConcedeFlag, game: game)
        XCTAssertNil(board(game).scheduledPlenum)
        XCTAssertEqual(board(game).gambitCooldowns[rival.id.uuidString], game.turnNumber + BalanceConfig.gambitConcedeCooldownTurns)

        // The opening's weightiest vacancy (the Northern committee, 7 votes) goes to one of theirs.
        let appointee = try XCTUnwrap(service.holder(of: "region_northern", in: game))
        XCTAssertEqual(board(game).patronOf[appointee.id.uuidString], rival.id.uuidString)
        XCTAssertEqual(service.tailVotes(of: rival, board: board(game), game: game), tailBefore + 7)
        XCTAssertFalse(service.plenumChallengers(board: board(game), game: game).contains { $0.id == rival.id },
                       "Bought off, for now")
    }

    func testPostponeSpendsADecreeChargeOnce() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        callPlenum(by: [rival], in: game)
        game.decreeChargesRemaining = 2
        let date = try XCTUnwrap(board(game).scheduledPlenum?.convenesTurn)

        service.answerPlenumLeak(flag: NomenklaturaService.gambitPostponeFlag, game: game)
        XCTAssertEqual(game.decreeChargesRemaining, 1)
        XCTAssertEqual(board(game).scheduledPlenum?.convenesTurn, date + BalanceConfig.gambitPostponeTurns)
        XCTAssertEqual(board(game).scheduledPlenum?.postponed, true)

        service.answerPlenumLeak(flag: NomenklaturaService.gambitPostponeFlag, game: game)
        XCTAssertEqual(game.decreeChargesRemaining, 1, "Only once")
        XCTAssertEqual(board(game).scheduledPlenum?.convenesTurn, date + BalanceConfig.gambitPostponeTurns)

        // The next turn the choice comes round again (without postponement).
        game.pendingDynamicEvents = []
        service.processPlenumGambit(game: game)
        let reoffer = try XCTUnwrap(game.pendingDynamicEvents.first { $0.title == "The Plenum Is Set Again" })
        XCTAssertFalse(reoffer.responseOptions?.contains { $0.setsFlag == NomenklaturaService.gambitPostponeFlag } ?? true)
    }

    // MARK: - The conspiracy's plenum route

    private func plant(_ conspiracy: Conspiracy, in game: Game) throws {
        let data = try JSONEncoder().encode(conspiracy)
        game.variables["active_conspiracy"] = String(data: data, encoding: .utf8)
    }

    func testConspiracyClimaxGoesToThePlenumWhenThePlottersCommandTheVotes() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        rallyCommittee(game, behindYou: false)
        game.militaryLoyalty = 100
        game.turnNumber = 20

        let members = ["mason", "sheridan", "armstrong", "bodine"].map { character($0, in: game) }
        // Hand the instigator the ministries: a bloc well past the threshold.
        edit(game) { board in
            for postId in ["heavy_industry", "agriculture", "finance", "internal_affairs", "energy", "defense_industry"] {
                if let holder = board.assignments[postId]?.holderId { board.patronOf[holder] = members[0].id.uuidString }
            }
        }
        XCTAssertGreaterThanOrEqual(service.blocVotes(of: members, board: board(game), game: game),
                                    BalanceConfig.conspiracyPlenumRouteVotes)
        try plant(Conspiracy(instigatorId: members[0].templateId, memberIds: members.map(\.templateId),
                             formedTurn: game.turnNumber - BalanceConfig.conspiracyClimaxMaxTurns, exposed: true), in: game)

        ConspiracyService.shared.processTurn(game: game)
        XCTAssertNil(ConspiracyService.shared.activeConspiracy(in: game))
        XCTAssertTrue(game.hasStagedRemoval, "Telegrams, not tanks")
        XCTAssertTrue(game.variables[Game.pendingRemovalKey]?.contains("telegrams") == true)
        XCTAssertEqual(board(game).lastPlenum?.carried, false)
    }

    func testSmallConspiracyStillGoesToTheBarracks() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.militaryLoyalty = 100   // a coup cannot end the game
        game.turnNumber = 20
        let plotter = character("bodine", in: game)
        XCTAssertLessThan(service.blocVotes(of: [plotter], board: board(game), game: game),
                          BalanceConfig.conspiracyPlenumRouteVotes)
        try plant(Conspiracy(instigatorId: plotter.templateId, memberIds: [plotter.templateId],
                             formedTurn: game.turnNumber - BalanceConfig.conspiracyClimaxMaxTurns, exposed: true), in: game)

        ConspiracyService.shared.processTurn(game: game)
        XCTAssertNil(ConspiracyService.shared.activeConspiracy(in: game))
        XCTAssertNil(board(game).lastPlenum, "No plenum: the coup went ahead")
        XCTAssertFalse(game.hasStagedRemoval)
    }

    func testConspiracyStrengthIsTheVotesItsMembersCommand() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let morozova = character("morozova", in: game)
        let sheridan = character("sheridan", in: game)
        let brenner = character("brenner", in: game)
        let board = board(game)

        // The Second Secretary's 2 votes plus her client at Party Control.
        XCTAssertEqual(service.commandedVotes(of: morozova, board: board, game: game),
                       2 + service.tailVotes(of: morozova, board: board, game: game))
        XCTAssertGreaterThanOrEqual(service.tailVotes(of: morozova, board: board, game: game), 4)
        // The Predecessor's chair carries no votes; his clients still do.
        XCTAssertEqual(service.commandedVotes(of: brenner, board: board, game: game),
                       service.tailVotes(of: brenner, board: board, game: game))

        let conspiracy = Conspiracy(instigatorId: morozova.templateId,
                                    memberIds: [morozova.templateId, sheridan.templateId], formedTurn: 1)
        XCTAssertEqual(ConspiracyService.shared.strength(of: conspiracy, in: game),
                       service.commandedVotes(of: morozova, board: board, game: game)
                           + service.commandedVotes(of: sheridan, board: board, game: game)
                           + 2 * BalanceConfig.conspiracyStrengthPerMember)
    }

    func testConspiracyRecruitsThroughPatronageFirst() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let morozova = character("morozova", in: game)
        // Nobody has a grievance and nobody is against you: only patronage recruits.
        rallyCommittee(game, behindYou: true)
        let clients = game.characters.filter { board(game).patronOf[$0.id.uuidString] == morozova.id.uuidString }
        XCTAssertFalse(clients.isEmpty)
        let conspiracy = Conspiracy(instigatorId: morozova.templateId, memberIds: [morozova.templateId], formedTurn: 1)

        var rng = SeededRNG(seed: 3)
        for _ in 0..<8 {
            let recruit = try XCTUnwrap(ConspiracyService.shared.recruitCandidate(for: morozova, conspiracy: conspiracy, game: game, using: &rng))
            XCTAssertTrue(clients.contains { $0.id == recruit.id }, "\(recruit.name) is not one of hers")
        }

        // An official openly against you is asked first too — before the merely disgruntled.
        let sheridan = character("sheridan", in: game)
        sheridan.disposition = -100
        sheridan.gratitudeLevel = 0
        sheridan.grudgeLevel = -100
        var picked = Set<UUID>()
        for _ in 0..<30 {
            if let recruit = ConspiracyService.shared.recruitCandidate(for: morozova, conspiracy: conspiracy, game: game, using: &rng) {
                picked.insert(recruit.id)
            }
        }
        XCTAssertTrue(picked.contains(sheridan.id))
        XCTAssertTrue(picked.isSubset(of: Set(clients.map(\.id) + [sheridan.id])))
    }

    // MARK: - Sidelined officials keep a voice

    func testSidelinedOfficialWithATailCanStillInstigate() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let brenner = character("brenner", in: game)
        let chambers = character("chambers", in: game)   // an ambassador with no clients
        edit(game) { board in board.patronOf[self.character("sheridan", in: game).id.uuidString] = brenner.id.uuidString }

        for official in [brenner, chambers] {
            official.personalityAmbitious = 80
            official.disposition = -50
        }
        XCTAssertTrue(service.hasSidelinedVoice(brenner, in: game), "The Advisory Council chair, with a regional committee behind him")
        XCTAssertFalse(service.hasSidelinedVoice(chambers, in: game))
        let candidates = ConspiracyService.shared.instigatorCandidates(game: game)
        XCTAssertTrue(candidates.contains { $0.id == brenner.id })
        XCTAssertFalse(candidates.contains { $0.id == chambers.id }, "An embassy with no tail is exile")
    }

    func testSidelinedRivalNursesTheGrievance() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        game.actionPoints = 5
        XCTAssertTrue(service.kickUpstairs(rival, to: "presidium_chair", game: game).success)
        rival.isRival = false   // processRivalEmergence would do this
        game.invalidateCharacterRoleCaches()
        // Their clients still answer to them.
        let client = try independentSecretary(game, apartFrom: rival)
        edit(game) { board in board.patronOf[client.id.uuidString] = rival.id.uuidString }
        rival.personalityAmbitious = 80
        rival.disposition = 5      // not hostile enough on its own
        rival.grudgeLevel = -15

        XCTAssertTrue(service.hasSidelinedVoice(rival, in: game))
        XCTAssertTrue(ConspiracyService.shared.instigatorCandidates(game: game).contains { $0.id == rival.id })
    }

    func testSideliningTheRivalCostsTheirFactionAndResentment() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        let faction = game.factions.first { $0.factionId == rival.factionId }
        let standingBefore = faction?.playerStanding
        let resentmentBefore = game.intVariable("elite_resentment")
        let baron = service.postId(heldBy: rival, board: board(game), game: game)
            .map { service.isBaron(postId: $0, board: board(game), game: game) } ?? false
        game.actionPoints = 5

        XCTAssertTrue(service.kickUpstairs(rival, to: "presidium_chair", game: game).success)
        if let faction, let standingBefore {
            XCTAssertEqual(faction.playerStanding, max(0, standingBefore + BalanceConfig.boardSidelineRivalFactionStanding))
        }
        XCTAssertEqual(game.intVariable("elite_resentment"),
                       resentmentBefore + BalanceConfig.boardSidelineRivalResentment
                           + (baron ? BalanceConfig.boardBaronMoveResentment : 0))

        // Sidelining anyone else is not a declaration.
        let resentment = game.intVariable("elite_resentment")
        _ = service.kickUpstairs(character("kennedy", in: game), to: "presidium_vice_chair", game: game)
        XCTAssertEqual(game.intVariable("elite_resentment"), resentment)
    }

    // MARK: - Rival threat from structure

    func testRivalThreatGrowsWithTheRivalsMachine() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try makeRival(game)
        // Start from the rival's own post alone.
        edit(game) { board in
            for (client, patron) in board.patronOf where patron == rival.id.uuidString { board.patronOf[client] = nil }
        }
        func expected() -> Int {
            min(BalanceConfig.rivalThreatStructuralMax,
                BalanceConfig.rivalThreatStructuralMin
                    + service.commandedVotes(of: rival, board: board(game), game: game) / BalanceConfig.rivalThreatVotesPerPoint)
        }
        let before = try XCTUnwrap(service.rivalThreatGrowth(for: rival, game: game))
        XCTAssertEqual(before, expected())

        // Hand the rival the regional committees: a machine, and a faster-growing threat.
        edit(game) { board in
            for post in NomenklaturaCatalog.posts(in: .regions) {
                if let holder = board.assignments[post.id]?.holderId, holder != rival.id.uuidString {
                    board.patronOf[holder] = rival.id.uuidString
                }
            }
        }
        let after = try XCTUnwrap(service.rivalThreatGrowth(for: rival, game: game))
        XCTAssertEqual(after, expected())
        XCTAssertGreaterThan(after, before)
        XCTAssertEqual(after, BalanceConfig.rivalThreatStructuralMax)

        XCTAssertNil(service.rivalThreatGrowth(for: rival, game: Game(campaignId: "bare_rival_test")),
                     "Without a board the legacy roll applies")
    }

    // MARK: - Purges sweep tails

    func testPurgeImplicationSweepsTheTailFirst() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let morozova = character("morozova", in: game)   // patron: the Predecessor; client: Party Control
        let board = board(game)
        let tail = game.characters.filter {
            board.patronOf[$0.id.uuidString] == morozova.id.uuidString
                || $0.id.uuidString == board.patronOf[morozova.id.uuidString]
        }
        XCTAssertGreaterThanOrEqual(tail.count, 2)
        let fearBefore = Dictionary(uniqueKeysWithValues: tail.map { ($0.id, $0.fearLevel) })

        let saved = BalanceConfig.implicationTailChance
        BalanceConfig.implicationTailChance = 100
        defer { BalanceConfig.implicationTailChance = saved }
        var rng = SeededRNG(seed: 7)
        let implicated = SecurityActionService.shared.generateImplicatedCharacters(from: morozova, game: game, using: &rng)

        let named = Array(implicated.prefix(min(3, tail.count)))
        XCTAssertTrue(named.allSatisfy { id in tail.contains { $0.id.uuidString == id } },
                      "Her clients and her patron are named first")
        for person in tail where implicated.contains(person.id.uuidString) {
            XCTAssertEqual(person.fearLevel, min(100, (fearBefore[person.id] ?? 0) + BalanceConfig.implicationFear))
        }
    }

    // MARK: - Safety

    func testBareGameGambitIsANoOp() {
        let game = Game(campaignId: "bare_gambit_test")
        service.processPlenumGambit(game: game)
        XCTAssertNil(service.board(in: game))
        XCTAssertNil(service.plenumOpening(game: game))
        XCTAssertFalse(game.hasStagedRemoval)
    }

    func testPhaseTwoBoardsStillDecode() throws {
        var board = NomenklaturaBoard()
        board.assignments["second_secretary"] = PostAssignment(holderId: "x", appointedTurn: 1, appointedBy: "bootstrap",
                                                               alignment: 0.7, vacantSince: nil)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(board)) as? [String: Any])
        json.removeValue(forKey: "scheduledPlenum")
        json.removeValue(forKey: "gambitCooldowns")
        let decoded = try JSONDecoder().decode(NomenklaturaBoard.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(decoded.scheduledPlenum)
        XCTAssertEqual(decoded.gambitCooldowns, [:])
        XCTAssertEqual(decoded.assignments["second_secretary"]?.holderId, "x")
    }
}
