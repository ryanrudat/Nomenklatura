//
//  NomenklaturaBoardTests.swift
//  NomenklaturaTests
//
//  Pins phases 1–2 of the nomenklatura board (docs/plans/NOMENKLATURA_BOARD_DESIGN.md).
//  Phase 1: the designed opening seating, the Predecessor conversion, the
//  Central Committee projection, the four moves, the per-turn reconcile
//  that catches removals from every other system, and the board-backed
//  bureau chief lookup.
//  Phase 2: appointment debt decay, barons, the Party Congress (realignment
//  and the Central Committee electing the Standing Committee), plenum
//  motions and the no-confidence referral, the appointment_approval law,
//  naming the heir, the cadre reserve, and acting holders. Randomness
//  (reserve cadres, plenum noise) comes from game.rng only.
//

import Foundation
import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class NomenklaturaBoardTests: XCTestCase {

    private let service = NomenklaturaService.shared

    private func makeGame(seed: UInt64 = 42, faction: String = "youth_league", in context: ModelContext) -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "board_test_\(seed)_\(faction)",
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

    // MARK: - Opening

    func testOpeningSeatsDesignedPostsAndLeavesThreeRegionsVacant() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let board = board(game)

        // Every holder is unique.
        let holders = board.assignments.values.compactMap(\.holderId)
        XCTAssertEqual(holders.count, Set(holders).count, "No one may hold two posts")

        for regionPost in ["region_northern", "region_mountain", "region_border"] {
            guard case .vacant = service.occupancy(of: regionPost, board: board, game: game) else {
                return XCTFail("\(regionPost) should open vacant")
            }
        }
        XCTAssertEqual(service.vacantPosts(in: game).map(\.id).sorted(),
                       ["region_border", "region_mountain", "region_northern"],
                       "The only working vacancies at the start are the three regional committees")

        // Ranks, tracks and titles are mirrored from the post.
        let sheridan = character("sheridan", in: game)
        XCTAssertEqual(service.holder(of: "region_industrial", in: game)?.id, sheridan.id)
        XCTAssertEqual(sheridan.positionIndex, 5)
        XCTAssertEqual(sheridan.positionTrack, "regional")
        XCTAssertEqual(sheridan.title, NomenklaturaCatalog.post("region_industrial")?.title)

        // Regional first secretaries govern their regions; vacant regions have no governor.
        XCTAssertEqual(game.regions.first { $0.regionId == "zone_2" }?.governor?.characterId, sheridan.id.uuidString)
        XCTAssertNil(game.regions.first { $0.regionId == "zone_4" }?.governor)

        // Opening patronage comes from the cast's history.
        XCTAssertEqual(board.patronOf[character("morozova", in: game).id.uuidString],
                       character("brenner", in: game).id.uuidString)
    }

    func testFormerGeneralSecretaryBecomesThePredecessor() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let mitchell = character("brenner", in: game)

        XCTAssertEqual(service.holder(of: "advisory_council", in: game)?.id, mitchell.id)
        XCTAssertEqual(mitchell.positionIndex, 3, "Honorary office carries prestige, not rank")
        XCTAssertFalse(game.characters.contains { $0.positionIndex == 8 })
        XCTAssertTrue(mitchell.hasCeremonialRole(in: game))

        let committee = try XCTUnwrap(game.standingCommittee)
        XCTAssertNil(committee.chairId, "The player chairs; no NPC chair steers patronage")
        XCTAssertFalse(committee.memberIds.contains(mitchell.templateId), "The Predecessor is not on the working committee")
    }

    // MARK: - Projection

    func testProjectionIsDeterministicAndSumsToTheWholeCommittee() throws {
        let container = try SimulationFixtures.makeContainer()
        for faction in ["youth_league", "princelings", "reformists", "old_guard", "regional"] {
            let first = try XCTUnwrap(service.projection(game: makeGame(seed: 7, faction: faction, in: container.mainContext)))
            let second = try XCTUnwrap(service.projection(game: makeGame(seed: 7, faction: faction, in: container.mainContext)))
            XCTAssertEqual(first, second, "Same seed, same faction, same Central Committee")
            XCTAssertEqual(first.withYou + first.undecided + first.against, NomenklaturaCatalog.totalVotes)
            // Design intent: you inherit your predecessor's Central
            // Committee — short of a majority, but not lost — whichever
            // faction you rose from.
            XCTAssertEqual(first.band, .contested, "faction \(faction) opens \(first.band.rawValue) with \(first.withYou)")
            print("=== board opening faction=\(faction) with=\(first.withYou) undecided=\(first.undecided) against=\(first.against) band=\(first.band.rawValue) ===")
        }
    }

    // MARK: - Moves

    func testAppointmentMakesAClientAndMovesVotes() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let before = try XCTUnwrap(service.projection(game: game))
        let apBefore = game.actionPoints

        let candidate = try XCTUnwrap(service.candidates(for: "region_northern", game: game)
            .first { $0.kind == .loyalist })
        let appointee = candidate.character
        let previousPost = candidate.currentPostId
        let gratitudeBefore = appointee.gratitudeLevel

        let result = service.appoint(appointee, to: "region_northern", game: game)
        XCTAssertTrue(result.success, result.message)

        let board = board(game)
        XCTAssertEqual(service.holder(of: "region_northern", in: game)?.id, appointee.id)
        XCTAssertEqual(board.patronOf[appointee.id.uuidString], NomenklaturaService.playerPatron)
        XCTAssertEqual(board.assignments["region_northern"]?.alignment, BalanceConfig.ccNewAppointeeAlignment)
        XCTAssertEqual(appointee.gratitudeLevel, min(100, gratitudeBefore + BalanceConfig.boardAppointmentGratitudeGain))
        XCTAssertEqual(appointee.positionIndex, 5)
        XCTAssertEqual(game.actionPoints, apBefore - BalanceConfig.boardMoveAPCost)
        XCTAssertEqual(game.regions.first { $0.regionId == "zone_4" }?.governor?.characterId, appointee.id.uuidString)
        if let previousPost, let left = NomenklaturaCatalog.post(previousPost), !left.isSidelining {
            guard case .vacant = service.occupancy(of: previousPost, board: board, game: game) else {
                return XCTFail("The appointee's old post should be vacant")
            }
        }
        let after = try XCTUnwrap(service.projection(game: game))
        XCTAssertGreaterThanOrEqual(after.withYou, before.withYou + candidate.deltaNow - 1,
                                    "The projected gain shown on the card is what the appointment delivers")
        XCTAssertTrue(game.events.contains { $0.details["kind"] == "appointment_made" },
                      "Appointments emit the marker PersonalityDriftService reads")
    }

    func testAppointmentNeedsActionPoints() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.actionPoints = 0
        let candidate = try XCTUnwrap(service.candidates(for: "region_mountain", game: game).first)
        XCTAssertFalse(service.appoint(candidate.character, to: "region_mountain", game: game).success)
        XCTAssertNil(service.holder(of: "region_mountain", in: game))
    }

    func testDismissalSendsHolderToTheReserveWithAGrudge() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let sheridan = character("sheridan", in: game)
        let grudgeBefore = sheridan.grudgeLevel
        let resentmentBefore = game.intVariable("elite_resentment")

        XCTAssertTrue(service.dismiss(sheridan, game: game).success)
        XCTAssertNil(sheridan.positionIndex)
        XCTAssertEqual(sheridan.previousPositionIndex, 5)
        XCTAssertEqual(sheridan.grudgeLevel, max(-100, grudgeBefore + BalanceConfig.boardDismissalGrudge))
        XCTAssertEqual(game.intVariable("elite_resentment"), resentmentBefore + BalanceConfig.boardSeniorDismissalResentment)
        XCTAssertNil(service.holder(of: "region_industrial", in: game))
        XCTAssertNil(game.regions.first { $0.regionId == "zone_2" }?.governor)
    }

    func testRotationAndSidelining() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.actionPoints = 5
        let sheridan = character("sheridan", in: game)

        XCTAssertTrue(service.rotate(sheridan, to: "region_border", game: game).success)
        XCTAssertEqual(service.holder(of: "region_border", in: game)?.id, sheridan.id)
        XCTAssertNil(service.holder(of: "region_industrial", in: game), "Rotation leaves the old post vacant")
        XCTAssertLessThan(sheridan.grudgeLevel, 0, "Twelve votes to six is a demotion, and resented")

        let networkBefore = game.network
        XCTAssertTrue(service.kickUpstairs(sheridan, to: "presidium_chair", game: game).success)
        XCTAssertEqual(service.holder(of: "presidium_chair", in: game)?.id, sheridan.id)
        XCTAssertTrue(sheridan.hasCeremonialRole(in: game))
        XCTAssertEqual(game.network, max(0, networkBefore + BalanceConfig.boardSidelineNetworkCost))
    }

    // MARK: - Reconcile

    func testReconcileVacatesPostsOfTheRemoved() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let armstrong = character("armstrong", in: game)

        armstrong.markRemovedFromPosition(reason: .exiled, turn: game.turnNumber)
        XCTAssertNil(service.holder(of: "region_agricultural", in: game), "Read paths never show a removed holder")

        service.processTurn(game: game)
        XCTAssertNil(board(game).assignments["region_agricultural"]?.holderId)
        XCTAssertNil(game.regions.first { $0.regionId == "zone_3" }?.governor)
        XCTAssertTrue(game.events.contains { $0.details["kind"] == "post_vacated" })
    }

    func testDetainedHolderIsSuspendedUntilReplaced() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let bodine = character("bodine", in: game)
        bodine.status = CharacterStatus.detained.rawValue

        guard case .suspended = service.occupancy(of: "region_coastal", board: board(game), game: game) else {
            return XCTFail("A detained holder keeps a suspended claim")
        }
        service.processTurn(game: game)
        XCTAssertEqual(board(game).assignments["region_coastal"]?.holderId, bodine.id.uuidString)

        let replacement = try XCTUnwrap(service.candidates(for: "region_coastal", game: game).first)
        XCTAssertTrue(service.appoint(replacement.character, to: "region_coastal", game: game).success)
        XCTAssertNil(bodine.positionIndex, "Appointing a replacement ends the detainee's claim")
    }

    func testAlignmentGrowsEachTurnUpToTheCap() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        for _ in 0..<10 { service.processTurn(game: game) }
        XCTAssertEqual(board(game).assignments["second_secretary"]?.alignment ?? 0, BalanceConfig.ccAlignmentCap, accuracy: 0.0001)
    }

    // MARK: - Hooks

    func testBureauChiefIsTheLeadershipPostHolder() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let wallace = character("wallace", in: game)
        XCTAssertEqual(bureauChief(for: "securityServices", in: game)?.id, wallace.id)

        wallace.markRemovedFromPosition(reason: .exiled, turn: game.turnNumber)
        service.processTurn(game: game)
        let acting = bureauChief(for: "securityServices", in: game)
        XCTAssertNotNil(acting, "With the post vacant, the senior officer on the track acts as chief")
        XCTAssertNotEqual(acting?.id, wallace.id)
    }

    func testBureauPromotionMovesIntoAVacantPost() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let kennedy = character("kennedy", in: game)   // Editor of the Party Daily, rank 3

        let post = try XCTUnwrap(service.promote(kennedy, game: game))
        XCTAssertEqual(post.group, .regions, "The only open working posts above rank 3 are regional committees")
        XCTAssertEqual(kennedy.positionIndex, post.rank)
        XCTAssertNil(service.holder(of: "party_daily", in: game))
    }

    func testSavesWithoutABoardAreSeatedLazily() throws {
        let container = try SimulationFixtures.makeContainer()
        let context = container.mainContext
        let game = Game(campaignId: "legacy_board_test")
        context.insert(game)
        let chief = GameCharacter(templateId: "legacy_chief", name: "Legacy Chief", title: "Director", role: .neutral)
        chief.positionIndex = 6
        chief.positionTrack = "securityServices"
        context.insert(chief)
        chief.game = game
        game.characters.append(chief)

        XCTAssertNil(service.board(in: game))
        service.processTurn(game: game)
        XCTAssertEqual(service.holder(of: "state_protection", in: game)?.id, chief.id)
    }

    func testBareGameIsANoOp() {
        let game = Game(campaignId: "bare_board_test")
        service.processTurn(game: game)
        XCTAssertNil(service.board(in: game), "No characters, no board")
    }

    // MARK: - Phase 2 helpers

    private func setAlignment(_ value: Double, in game: Game) {
        var board = board(game)
        for (postId, var assignment) in board.assignments where assignment.holderId != nil {
            assignment.alignment = value
            board.assignments[postId] = assignment
        }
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
        setAlignment(0.9, in: game)
    }

    private func pinTier(_ game: Game) {
        game.variables["official_chairmanship_tier"] = "\(ChairmanshipTier.firstAmongEquals.rawValue)"
    }

    private func abolishAppointmentApproval(_ game: Game) throws {
        let law = try XCTUnwrap(game.laws.first { $0.lawId == "appointment_approval" })
        law.modify(to: .abolished, by: "test", forced: true, turn: game.turnNumber)
    }

    private func makeEveryoneSenior(_ game: Game) {
        for character in game.characters { character.turnsAtSeniorPosition = 20 }
    }

    // MARK: - Appointment debt

    func testAppointmentDebtDecaysByAmbitionAndBase() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let steady = character("sheridan", in: game)     // a patron other than you, no tail
        let climber = character("armstrong", in: game)   // same, but ambitious
        let pliant = character("bodine", in: game)       // your client, no tail: no one else to turn to

        var board = board(game)
        let patron = character("mason", in: game).id.uuidString
        board.patronOf[steady.id.uuidString] = patron
        board.patronOf[climber.id.uuidString] = patron
        board.patronOf[pliant.id.uuidString] = NomenklaturaService.playerPatron
        service.save(board, in: game)
        XCTAssertEqual(service.tailVotes(of: pliant, board: board, game: game), 0)

        steady.personalityAmbitious = 40
        climber.personalityAmbitious = 80
        pliant.personalityAmbitious = 40
        for character in [steady, climber, pliant] { character.gratitudeLevel = 50 }

        for _ in 0..<2 {
            service.processTurn(game: game)
            game.turnNumber += 1
        }
        XCTAssertEqual(steady.gratitudeLevel, 48, "Debt fades a point a turn")
        XCTAssertEqual(climber.gratitudeLevel, 46, "Ambition burns debt twice as fast")
        XCTAssertEqual(pliant.gratitudeLevel, 49, "A cadre with no base of their own forgets at half speed")
    }

    // MARK: - Barons

    func testBaronsEntrenchAndMovingThemIsResented() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.actionPoints = 10
        let sheridan = character("sheridan", in: game)    // Industrial Zone, zone_2

        var board = board(game)
        board.assignments["region_industrial"]?.appointedTurn = game.turnNumber - BalanceConfig.boardBaronTenureTurns
        board.assignments["region_industrial"]?.alignment = 0.93
        service.save(board, in: game)
        XCTAssertTrue(service.isBaron(postId: "region_industrial", board: self.board(game), game: game))

        game.setStatDistortion(0, for: "zone_2")
        let corruptBefore = sheridan.personalityCorrupt
        service.processTurn(game: game)
        XCTAssertEqual(self.board(game).assignments["region_industrial"]?.alignment ?? 0, BalanceConfig.ccBaronAlignmentCap, accuracy: 0.0001,
                       "A baron's delegation follows them past the ordinary cap")
        XCTAssertEqual(sheridan.personalityCorrupt, min(100, corruptBefore + BalanceConfig.boardBaronCorruptionPerTurn))
        XCTAssertEqual(game.statDistortion(for: "zone_2"), BalanceConfig.boardBaronDistortionPerTurn, "A regional baron pads the region's figures")
        XCTAssertTrue(game.events.contains { $0.details["kind"] == "baron_entrenched" })

        // Rotating the baron breaks the machine — and unsettles the rest.
        let resentmentBefore = game.intVariable("elite_resentment")
        XCTAssertTrue(service.rotate(sheridan, to: "region_border", game: game).success)
        XCTAssertEqual(game.intVariable("elite_resentment"), resentmentBefore + BalanceConfig.boardBaronMoveResentment)
        XCTAssertFalse(service.isBaron(postId: "region_border", board: self.board(game), game: game), "Rotation resets tenure")

        // Dismissing a baron: the baron charge on top of the senior-dismissal charge.
        let armstrong = character("armstrong", in: game)
        board = self.board(game)
        board.assignments["region_agricultural"]?.appointedTurn = game.turnNumber - BalanceConfig.boardBaronTenureTurns
        service.save(board, in: game)
        let beforeDismissal = game.intVariable("elite_resentment")
        XCTAssertTrue(service.dismiss(armstrong, game: game).success)
        XCTAssertEqual(game.intVariable("elite_resentment"),
                       beforeDismissal + BalanceConfig.boardBaronMoveResentment + BalanceConfig.boardSeniorDismissalResentment)
    }

    // MARK: - Party Congress

    func testCongressRealignsEveryDelegation() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let candidate = try XCTUnwrap(service.candidates(for: "region_northern", game: game).first)
        XCTAssertTrue(service.appoint(candidate.character, to: "region_northern", game: game).success)
        var board = board(game)
        board.assignments["second_secretary"]?.alignment = 0.9
        service.save(board, in: game)

        service.applyCongressRealignment(game: game)
        board = self.board(game)
        XCTAssertEqual(board.assignments["region_northern"]?.alignment ?? 0, BalanceConfig.ccCongressAlignmentFloor, accuracy: 0.0001,
                       "The Congress re-elects a new appointee's delegation behind them")
        XCTAssertEqual(board.assignments["second_secretary"]?.alignment ?? 0, 0.9, accuracy: 0.0001, "Stronger grips are kept")
        XCTAssertEqual(board.assignments["region_mountain"]?.alignment ?? 1, 0, accuracy: 0.0001, "Vacant posts have no one to follow")
    }

    func testCentralCommitteeElectsYourSlateWhenItIsWithYou() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        makeEveryoneSenior(game)
        rallyCommittee(game, behindYou: true)
        let board = board(game)

        let candidates = service.congressCandidates(board: board, game: game)
        XCTAssertGreaterThan(candidates.count, BalanceConfig.congressSeats, "Enough eligible post holders to contest seats")
        for candidate in candidates {
            let postId = try XCTUnwrap(service.postId(heldBy: candidate, board: board, game: game))
            XCTAssertFalse(NomenklaturaCatalog.post(postId)?.isSidelining ?? true, "Only holders of working posts stand")
        }

        // Endorse only two; the rest of the seats go to the best-supported off the slate.
        let chosen = Array(candidates.prefix(2))
        for candidate in service.congressSlate(board: board, game: game) where !chosen.contains(where: { $0.id == candidate.id }) {
            XCTAssertTrue(service.setEndorsement(candidate, endorsed: false, game: game))
        }
        for candidate in chosen where !service.congressSlate(board: self.board(game), game: game).contains(where: { $0.id == candidate.id }) {
            XCTAssertTrue(service.setEndorsement(candidate, endorsed: true, game: game))
        }

        let rngBefore = game.rng.currentState
        let result = StandingCommitteeService.shared.runPartyCongressElection(game: game)
        XCTAssertEqual(game.rng.currentState, rngBefore, "The Congress is decided on the projected count — no dice")

        let committee = try XCTUnwrap(game.standingCommittee)
        XCTAssertEqual(committee.memberIds.count, BalanceConfig.congressSeats)
        for candidate in chosen {
            XCTAssertTrue(committee.memberIds.contains(candidate.templateId), "\(candidate.name) was endorsed by a Central Committee that is with you")
        }
        XCTAssertTrue(result.narrative.contains("seat by seat"))
        XCTAssertNil(self.board(game).congressSlate, "The slate is spent at the Congress")
    }

    func testHostileCentralCommitteeDefeatsYourSlate() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        makeEveryoneSenior(game)
        rallyCommittee(game, behindYou: false)

        let projection = try XCTUnwrap(service.projectCongress(game: game))
        XCTAssertFalse(projection.defeated.isEmpty, "A hostile Central Committee votes your endorsed candidates down")
        XCTAssertLessThan(projection.slateSeats, BalanceConfig.congressSeats)

        let first = projection.seats.map(\.winner.id)
        let second = try XCTUnwrap(service.projectCongress(game: game)).seats.map(\.winner.id)
        XCTAssertEqual(first, second, "The projection is deterministic")
    }

    // MARK: - Plenum

    func testPlenumReportIsARealCentralCommitteeVote() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        rallyCommittee(game, behindYou: true)
        let report = try XCTUnwrap(service.availableMotions(game: game).first { $0.kind == .endorseReport })
        let standingBefore = game.standing

        let rngBefore = game.rng.currentState
        let carried = try XCTUnwrap(service.convenePlenum(motion: report, game: game))
        XCTAssertNotEqual(game.rng.currentState, rngBefore, "The show of hands draws its noise from game.rng")
        XCTAssertTrue(carried.sustained)
        XCTAssertGreaterThanOrEqual(carried.withYou, NomenklaturaCatalog.majority)
        XCTAssertEqual(carried.withYou + carried.against, NomenklaturaCatalog.totalVotes)
        // The report buys a mandate, not stats (§10.3.2 hook 3).
        XCTAssertEqual(game.standing, standingBefore, "A carried report moves no standing")
        XCTAssertEqual(game.intVariable(PartyActionService.plenumMandateKey),
                       game.turnNumber + BalanceConfig.partyPlenumMandateTurns)
        XCTAssertEqual(board(game).lastPlenum?.carried, true)

        rallyCommittee(game, behindYou: false)
        let standingBeforeDefeat = game.standing
        let defeated = try XCTUnwrap(service.convenePlenum(motion: report, game: game))
        XCTAssertFalse(defeated.sustained)
        XCTAssertLessThan(defeated.withYou, NomenklaturaCatalog.majority)
        XCTAssertEqual(game.standing, max(0, standingBeforeDefeat + BalanceConfig.plenumDefeatStandingCost), "A defeat is public")
    }

    func testPlenumCarriesAPolicyTheCommitteeBlocked() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let blocker = try XCTUnwrap(game.standingCommittee?.fullMemberIds.first)
        let item = CommitteeAgendaItem(
            title: "Grain Reserve Release", description: "Open the strategic reserves.",
            category: .economic, priority: .important, sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber, effects: ["foodSupply": 7]
        )
        let vote = SCMeetingVoteResult(
            item: item, passed: false,
            votesFor: [SCMemberVote(characterId: "player", characterName: "You", factionId: nil, isChair: true)],
            votesAgainst: [SCMemberVote(characterId: blocker, characterName: "Blocker", factionId: nil, isChair: false)],
            abstentions: [], playerInfluenceApplied: false
        )
        service.recordBlockedPolicies(results: [vote], game: game)
        XCTAssertEqual(board(game).blockedPolicies.first?.blockerIds, [blocker])

        let motion = try XCTUnwrap(service.availableMotions(game: game).first { $0.kind == .passBlockedPolicy })
        XCTAssertEqual(service.defaultMotion(game: game), motion, "A blocked policy is the plenum's default business")
        rallyCommittee(game, behindYou: true)
        game.foodSupply = 50
        let result = try XCTUnwrap(service.convenePlenum(motion: motion, game: game))
        XCTAssertTrue(result.sustained)
        XCTAssertEqual(game.foodSupply, 57, "The plenum enacts what the committee blocked")
        XCTAssertTrue(board(game).blockedPolicies.isEmpty)
    }

    func testPlenumRemovesACommitteeMemberAndCensuresAnOfficial() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        rallyCommittee(game, behindYou: true)
        let committee = try XCTUnwrap(game.standingCommittee)
        let memberTemplate = try XCTUnwrap(committee.fullMemberIds.first)
        let member = character(memberTemplate, in: game)

        let removal = try XCTUnwrap(service.availableMotions(game: game).first {
            $0.kind == .removeFromCommittee && $0.targetIds == [member.id.uuidString]
        })
        XCTAssertTrue(try XCTUnwrap(service.convenePlenum(motion: removal, game: game)).sustained)
        XCTAssertFalse(committee.memberIds.contains(memberTemplate), "The plenum that elects the committee can unseat its members")

        let sheridan = character("sheridan", in: game)
        let censure = try XCTUnwrap(service.availableMotions(game: game).first {
            $0.kind == .censure && $0.targetIds == [sheridan.id.uuidString]
        })
        let grudgeBefore = sheridan.grudgeLevel
        XCTAssertTrue(try XCTUnwrap(service.convenePlenum(motion: censure, game: game)).sustained)
        XCTAssertLessThan(sheridan.grudgeLevel, grudgeBefore)
        XCTAssertTrue(ProsecutionPipelineService.shared.hasActive(for: sheridan.id, in: game), "A carried censure opens a prosecution")
    }

    func testConvenePartyPlenumActionPutsTheMotionToTheVote() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        rallyCommittee(game, behindYou: true)
        let action = try XCTUnwrap(PartyAction.allActions.first { $0.id == PartyActionService.plenumActionId })
        let report = try XCTUnwrap(service.availableMotions(game: game).first { $0.kind == .endorseReport })

        let result = PartyActionService.shared.executeAction(
            action, plenumMotion: report,
            for: game, modelContext: container.mainContext
        )
        XCTAssertTrue(result.succeeded)
        XCTAssertTrue(result.tookEffect)
        XCTAssertEqual(result.roll, board(game).lastPlenum?.withYou, "The plenum's 'roll' is the count")
        XCTAssertEqual(board(game).lastPlenum?.title, report.title)
        // The report buys a mandate, not stats (§10.3.2 hook 3).
        XCTAssertEqual(game.intVariable(PartyActionService.plenumMandateKey),
                       game.turnNumber + BalanceConfig.partyPlenumMandateTurns,
                       "A carried report sets plenum_mandate_until")
        XCTAssertTrue(PartyActionService.shared.isPlenumMandateLive(in: game))

        // The directive path (no motion chosen) still holds a real vote.
        let cooled = PartyActionService.shared.executeAction(
            action,
            for: game, modelContext: container.mainContext
        )
        XCTAssertFalse(cooled.succeeded, "On cooldown after the first plenum")
        XCTAssertFalse(cooled.tookEffect, "A refusal spends nothing")
    }

    func testNoConfidenceGoesToThePlenumAndExposesThePlotters() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let committee = try XCTUnwrap(game.standingCommittee)
        let plotters = committee.fullMemberIds.prefix(2).map { character($0, in: game) }

        // A Central Committee that is with you throws the motion out.
        rallyCommittee(game, behindYou: true)
        let verdict = try XCTUnwrap(service.resolveNoConfidencePlenum(plotters: plotters, game: game))
        XCTAssertTrue(verdict.sustained)
        XCTAssertEqual(Set(service.exposedPlotters(game: game).map(\.id)), Set(plotters.map(\.id)))

        let eliteBefore = game.eliteLoyalty
        XCTAssertNotNil(service.sweepAntiPartyGroup(game: game))
        for plotter in plotters {
            XCTAssertFalse(committee.memberIds.contains(plotter.templateId), "\(plotter.name) loses the committee seat")
            XCTAssertNil(service.post(heldBy: plotter, in: game), "\(plotter.name) loses the post")
        }
        XCTAssertEqual(game.eliteLoyalty, eliteBefore + BalanceConfig.plenumSweepEliteCost, "The sweep is cheap: the plenum has already condemned them")
        XCTAssertNil(service.sweepAntiPartyGroup(game: game), "The sweep is one-time")

        // A Central Committee that is against you agrees with the committee.
        let second = makeGame(seed: 43, in: container.mainContext)
        let secondPlotters = try XCTUnwrap(second.standingCommittee).fullMemberIds.prefix(2).map { character($0, in: second) }
        rallyCommittee(second, behindYou: false)
        let removal = try XCTUnwrap(service.resolveNoConfidencePlenum(plotters: secondPlotters, game: second))
        XCTAssertFalse(removal.sustained)
        XCTAssertGreaterThanOrEqual(removal.against, NomenklaturaCatalog.majority)
        XCTAssertTrue(service.exposedPlotters(game: second).isEmpty)
    }

    // MARK: - appointment_approval

    func testAppointmentApprovalLawDecidesTheBypassCost() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        pinTier(game)
        game.actionPoints = 20
        XCTAssertTrue(service.dismiss(character("kirillova", in: game), game: game).success)   // Party Control, secretariat
        XCTAssertTrue(service.dismiss(character("graham", in: game), game: game).success)      // Youth League, secretariat

        func bypassEvents() -> Int {
            game.events.filter { $0.summary.contains("without Standing Committee approval") }.count
        }

        let firstPick = try XCTUnwrap(service.candidates(for: "party_control", game: game).first).character
        let eliteBefore = game.eliteLoyalty
        let eventsBefore = bypassEvents()
        XCTAssertTrue(service.appoint(firstPick, to: "party_control", game: game).success)
        XCTAssertEqual(bypassEvents(), eventsBefore + 1, "While the confirmation process stands, a senior appointment bypasses the committee")
        XCTAssertLessThan(game.eliteLoyalty, eliteBefore)

        try abolishAppointmentApproval(game)
        let post = try XCTUnwrap(NomenklaturaCatalog.post("youth_league"))
        XCTAssertFalse(service.appointmentBypassesCommittee(post, game: game))
        let secondPick = try XCTUnwrap(service.candidates(for: "youth_league", game: game).first).character
        let eliteBeforeAbolished = game.eliteLoyalty
        let eventsBeforeAbolished = bypassEvents()
        XCTAssertTrue(service.appoint(secondPick, to: "youth_league", game: game).success)
        XCTAssertEqual(bypassEvents(), eventsBeforeAbolished, "Abolished: senior appointments need no one's approval")
        XCTAssertEqual(game.eliteLoyalty, eliteBeforeAbolished)
    }

    // MARK: - Name the Heir

    func testNamingTheHeirCreatesASuccessionRelationship() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        try abolishAppointmentApproval(game)
        game.actionPoints = 20
        XCTAssertTrue(service.dismiss(character("ozols", in: game), game: game).success)
        XCTAssertTrue(game.successorRelationships.isEmpty)

        let heir = try XCTUnwrap(service.candidates(for: NomenklaturaService.heirPostId, game: game).first).character
        let eliteBefore = game.eliteLoyalty
        XCTAssertTrue(service.appoint(heir, to: NomenklaturaService.heirPostId, game: game).success)

        let relationship = try XCTUnwrap(game.successorRelationships.first { $0.isActive })
        XCTAssertEqual(relationship.protegeId, heir.id)
        XCTAssertEqual(relationship.currentMentorshipType, .designated)
        XCTAssertEqual(game.eliteLoyalty, min(100, eliteBefore + BalanceConfig.boardHeirEliteGain), "Naming the heir settles the elite")
        XCTAssertEqual(service.heir(in: game)?.id, heir.id)

        // An heir removed from the chair is no longer the heir.
        XCTAssertTrue(service.dismiss(heir, game: game).success)
        XCTAssertFalse(relationship.isActive)
        XCTAssertNil(service.heir(in: game))
    }

    // MARK: - Cadre reserve

    func testThinVacancyDrawsOnTheCadreReserve() throws {
        let container = try SimulationFixtures.makeContainer()

        func thinOut(_ game: Game) {
            // Everyone who could take a rank-5 post is gone.
            for character in game.characters where (character.positionIndex ?? 0) < 6 {
                character.status = CharacterStatus.imprisoned.rawValue
            }
        }

        let game = makeGame(seed: 5, in: container.mainContext)
        thinOut(game)
        let castBefore = game.characters.count
        let rowsBefore = game.npcRelationships.count
        XCTAssertTrue(service.candidates(for: "region_northern", game: game).isEmpty)

        service.prepareCandidates(for: "region_northern", game: game)
        let reserve = game.characters.filter { service.isUnpostedReserve($0, in: game) }
        XCTAssertEqual(game.characters.count, castBefore + BalanceConfig.boardReserveMinCandidates)
        XCTAssertEqual(reserve.count, BalanceConfig.boardReserveMinCandidates)
        XCTAssertEqual(service.candidates(for: "region_northern", game: game).count, BalanceConfig.boardReserveMinCandidates)
        XCTAssertEqual(game.npcRelationships.count, rowsBefore, "Reserve cadres get no relationship rows until they hold a post")
        for cadre in reserve {
            XCTAssertTrue((30...80).contains(cadre.personalityCompetent))
            XCTAssertNil(board(game).patronOf[cadre.id.uuidString], "No patron, no tail")
        }

        // Same seed, same reserve.
        let twin = makeGame(seed: 5, in: container.mainContext)
        thinOut(twin)
        service.prepareCandidates(for: "region_northern", game: twin)
        XCTAssertEqual(twin.characters.filter { service.isUnpostedReserve($0, in: twin) }.map(\.name).sorted(),
                       reserve.map(\.name).sorted())

        // Seated: into the relationship web.
        game.actionPoints = 5
        let cadre = try XCTUnwrap(reserve.first)
        XCTAssertTrue(service.appoint(cadre, to: "region_northern", game: game).success)
        XCTAssertFalse(service.isUnpostedReserve(cadre, in: game))
        XCTAssertTrue(game.npcRelationships.contains { $0.sourceCharacterId == cadre.templateId })
        XCTAssertTrue(game.npcRelationships.contains { $0.targetCharacterId == cadre.templateId })
    }

    func testReserveRespectsTheCharacterCap() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        for character in game.characters where (character.positionIndex ?? 0) < 6 {
            character.status = CharacterStatus.imprisoned.rawValue
        }
        let savedCap = BalanceConfig.boardReserveCharacterCap
        defer { BalanceConfig.boardReserveCharacterCap = savedCap }
        BalanceConfig.boardReserveCharacterCap = game.characters.count

        let castBefore = game.characters.count
        service.prepareCandidates(for: "region_northern", game: game)
        XCTAssertEqual(game.characters.count, castBefore, "No reserve cadres past the cap")
    }

    // MARK: - Acting holders

    func testNeglectedVacanciesGetActingHoldersFromTheOrganizationDepartment() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.actionPoints = 20
        let orgHead = character("steinmetz", in: game)
        XCTAssertTrue(service.dismiss(character("ozols", in: game), game: game).success)   // the heir's chair, vacant

        service.processTurn(game: game)
        XCTAssertNil(service.holder(of: "region_northern", in: game), "One turn of neglect is not yet a vacancy problem")

        game.turnNumber += BalanceConfig.boardActingVacancyTurns
        service.processTurn(game: game)
        let board = board(game)
        for postId in ["region_northern", "region_mountain", "region_border"] {
            let acting = try XCTUnwrap(service.holder(of: postId, in: game), "\(postId) should have an acting holder")
            XCTAssertTrue(service.isActing(postId: postId, board: board))
            XCTAssertEqual(board.patronOf[acting.id.uuidString], orgHead.id.uuidString, "Acting holders owe the Organization Department, not you")
            XCTAssertEqual(board.assignments[postId]?.appointedBy, orgHead.id.uuidString)
        }
        XCTAssertNil(service.holder(of: NomenklaturaService.heirPostId, in: game), "Only the General Secretary names the heir")
        XCTAssertTrue(game.events.contains { $0.details["kind"] == "acting_appointment" })

        // Your own appointee displaces the stopgap.
        let acting = try XCTUnwrap(service.holder(of: "region_northern", in: game))
        let replacement = try XCTUnwrap(service.candidates(for: "region_northern", game: game).first).character
        XCTAssertTrue(service.appoint(replacement, to: "region_northern", game: game).success)
        XCTAssertEqual(service.holder(of: "region_northern", in: game)?.id, replacement.id)
        XCTAssertFalse(service.isActing(postId: "region_northern", board: self.board(game)))
        XCTAssertNil(acting.positionIndex, "The acting holder returns to the reserve")
    }

    // MARK: - Saves

    func testPhaseOneBoardsStillDecode() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let raw = try XCTUnwrap(game.variables[NomenklaturaService.storageKey])
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        for key in ["reserveIds", "reserveSerial", "congressSlate", "blockedPolicies", "exposedPlotters",
                    "exposedTurn", "heirRelationshipId", "lastPlenum"] {
            json.removeValue(forKey: key)
        }
        var assignments = try XCTUnwrap(json["assignments"] as? [String: [String: Any]])
        for key in assignments.keys { assignments[key]?.removeValue(forKey: "isActing") }
        json["assignments"] = assignments
        let phaseOne = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        game.variables[NomenklaturaService.storageKey] = String(decoding: phaseOne, as: UTF8.self)

        let decoded = try XCTUnwrap(service.board(in: game), "A phase 1 save must not be re-seated")
        XCTAssertEqual(decoded.assignments.count, NomenklaturaCatalog.posts.count)
        XCTAssertTrue(decoded.reserveIds.isEmpty)
        XCTAssertFalse(decoded.assignments.values.contains { $0.isActing })
    }
}

extension NomenklaturaBoardTests {
    func testLegacyRosterAppearanceDecodesWithoutFaceOrBody() throws {
        let data = Data(#"{"variant":2,"version":1}"#.utf8)
        let appearance = try JSONDecoder().decode(CastPrototypeRoster.Appearance.self, from: data)
        XCTAssertEqual(appearance.version, 1)
        XCTAssertEqual(appearance.variant, 2)
        XCTAssertNil(appearance.face)
        XCTAssertNil(appearance.body)
        XCTAssertNil(appearance.portraitIndex)
        XCTAssertNil(appearance.authoredArt)
    }


    func testTwoGeneratedOfficialsKeepDistinctAppearancesAfterReload() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CastAppearance-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let schema = Schema(SimulationFixtures.schemaTypes)
        let configuration = ModelConfiguration(schema: schema, url: directory.appendingPathComponent("Campaign.store"))
        let rosterURL = directory.appendingPathComponent("Committee.json")

        let original: Data = try {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let context = ModelContext(container)
            let game = GameBootstrapService.shared.createNewGame(
                campaignId: RepublicContent.campaignId,
                factionId: "youth_league",
                modelContext: context,
                generateCodexWelcome: false,
                rngSeed: 42,
                turnLoop: .today,
                playerCharacterTemplateId: "morozova"
            )
            game.actionPoints = 10

            let priorDirector = try XCTUnwrap(service.holder(of: "gosplan_chair", in: game))
            XCTAssertTrue(service.dismiss(priorDirector, game: game).success)

            var board = try XCTUnwrap(service.board(in: game))
            let reserves = service.generateReserveCadres(count: 2, for: nil, board: &board, game: game)
            XCTAssertEqual(reserves.count, 2)
            guard reserves.count == 2 else { throw XCTSkip("The cadre pool is unavailable") }
            service.save(board, in: game)

            XCTAssertTrue(service.appoint(reserves[0], to: "gosplan_chair", game: game).success)
            XCTAssertTrue(service.appoint(reserves[1], to: "second_secretary", game: game).success)
            XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: rosterURL))

            let data = try Data(contentsOf: rosterURL)
            let roster = try JSONDecoder().decode(CastPrototypeRoster.self, from: data)
            let director = try XCTUnwrap(roster.seats["committee.central_plan"]?.person)
            let secretary = try XCTUnwrap(roster.seats["committee.second_secretary"]?.person)
            XCTAssertEqual(director.id, reserves[0].id.uuidString)
            XCTAssertEqual(secretary.id, reserves[1].id.uuidString)
            XCTAssertNotEqual(director.appearance.face, secretary.appearance.face)
            XCTAssertNotEqual(director.appearance.body, secretary.appearance.body)
            XCTAssertEqual(director.appearance.version, 3)
            XCTAssertEqual(secretary.appearance.version, 3)
            let directorPortrait = try XCTUnwrap(director.appearance.portraitIndex)
            let secretaryPortrait = try XCTUnwrap(secretary.appearance.portraitIndex)
            XCTAssertNotEqual(directorPortrait, secretaryPortrait)
            XCTAssertEqual(director.appearance.authoredArt, false)
            XCTAssertEqual(secretary.appearance.authoredArt, false)
            return data
        }()

        let reloadedContainer = try ModelContainer(for: schema, configurations: [configuration])
        let reloadedContext = ModelContext(reloadedContainer)
        let reloadedGame = try XCTUnwrap(reloadedContext.fetch(FetchDescriptor<Game>()).first)
        XCTAssertTrue(try CastPrototypeRoster.publish(for: reloadedGame, to: rosterURL))
        let reloaded = try Data(contentsOf: rosterURL)
        XCTAssertEqual(reloaded, original)
        attachRoster(reloaded, named: "generated-cadres-reloaded")
    }

    func testPortraitCatalogPreservesLegacyLooksAndNeverRecyclesPortraits() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: RepublicContent.campaignId,
            factionId: "reformists",
            modelContext: container.mainContext,
            generateCodexWelcome: false,
            rngSeed: 42,
            turnLoop: .today,
            playerCharacterTemplateId: "kowalski"
        )
        let committee = try XCTUnwrap(game.standingCommittee)
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortraitRotation-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: output) }
        let rosterURL = output.appendingPathComponent("Roster.json")
        let legacyHolder = GameCharacter(templateId: "portrait_legacy", name: "Legacy Official", role: .neutral)
        legacyHolder.game = game
        game.characters.append(legacyHolder)
        let legacyID = legacyHolder.id.uuidString
        game.variables["cast_prototype_appearances_v2"] =
            #"{"\#(legacyID)":{"version":2,"variant":2,"face":1,"body":3}}"#
        let fessane = character("fletcher", in: game)
        committee.fullMemberIds = [legacyHolder.templateId, fessane.templateId]
        committee.candidateMemberIds = []

        let opening = CastPrototypeRoster.resolvedAppearances(for: game, rehearsing: false)
        XCTAssertNil(game.variables["cast_prototype_appearances_v3"])
        let oldLook = try XCTUnwrap(opening[legacyID])
        XCTAssertEqual(oldLook.version, 3)
        XCTAssertEqual(oldLook.variant, 2)
        XCTAssertEqual(oldLook.face, 1)
        XCTAssertEqual(oldLook.body, 3)
        XCTAssertEqual(oldLook.authoredArt, false)
        XCTAssertNotNil(oldLook.portraitIndex)
        XCTAssertEqual(opening[fessane.id.uuidString]?.portraitIndex, 0)
        XCTAssertEqual(opening[fessane.id.uuidString]?.authoredArt, true)
        let playerID = CastPrototypeRoster.playerIdentity(for: game)
        XCTAssertNil(opening[playerID]?.portraitIndex)
        XCTAssertEqual(opening[playerID]?.authoredArt, true)
        XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: rosterURL, rehearsing: false))
        XCTAssertEqual(CastPrototypeRoster.resolvedAppearances(for: game, rehearsing: false), opening)

        // A different person with the same template never borrows the original portrait.
        fessane.status = CharacterStatus.dead.rawValue
        let namesake = GameCharacter(templateId: fessane.templateId, name: "A Different Official", role: .neutral)
        namesake.game = game
        game.characters.append(namesake)
        let nameLook = try XCTUnwrap(
            CastPrototypeRoster.resolvedAppearances(for: game, rehearsing: false)[namesake.id.uuidString]
        )
        XCTAssertEqual(nameLook.authoredArt, false)
        XCTAssertNotNil(nameLook.portraitIndex)
        XCTAssertNotEqual(nameLook.portraitIndex, 0)
        XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: rosterURL, rehearsing: false))

        let reserved = Set([0, 1, 3, 5, 8, 20, 26, 31, 32])
        let generated = opening.values.filter { $0.authoredArt == false }.compactMap(\.portraitIndex)
        var used = Set(generated)
        XCTAssertEqual(used.count, generated.count)
        XCTAssertTrue(used.isDisjoint(with: reserved))
        if let portrait = nameLook.portraitIndex { XCTAssertTrue(used.insert(portrait).inserted) }
        var exhausted = false
        for wave in 0..<8 {
            let members = (0..<7).map { slot in
                let person = GameCharacter(templateId: "portrait_\(wave)_\(slot)",
                                           name: "Official \(wave)-\(slot)", role: .neutral)
                person.game = game
                game.characters.append(person)
                return person
            }
            committee.fullMemberIds = members.map(\.templateId)
            let views = CastPrototypeRoster.resolvedAppearances(for: game, rehearsing: false)
            for person in members {
                let look = try XCTUnwrap(views[person.id.uuidString])
                XCTAssertEqual(look.authoredArt, false)
                if let index = look.portraitIndex {
                    XCTAssertFalse(reserved.contains(index))
                    XCTAssertTrue(used.insert(index).inserted)
                } else {
                    exhausted = true
                }
            }
            XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: rosterURL, rehearsing: false))
        }
        XCTAssertEqual(used.count, 56 - reserved.count)
        XCTAssertTrue(exhausted)
        committee.fullMemberIds = [legacyHolder.templateId]
        XCTAssertEqual(CastPrototypeRoster.snapshot(for: game, rehearsing: false)?
            .committee?.first { $0.person.id == legacyID }?.person.appearance, oldLook)
    }

    func testUnnamedTermPersistsItsNativeCastWithoutPublishingAnUnrealRoster() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        XCTAssertNil(game.playerCharacterTemplateId)
        let publishedRoster = try? Data(contentsOf: CastPrototypeRoster.liveURL)
        let resolved = CastPrototypeRoster.resolvedAppearances(for: game, rehearsing: false)
        let player = try XCTUnwrap(resolved[CastPrototypeRoster.playerIdentity(for: game)])
        XCTAssertEqual(player.authoredArt, false)
        XCTAssertNotNil(player.portraitIndex)
        XCTAssertNil(game.variables["cast_prototype_appearances_v3"])

        XCTAssertTrue(CastPrototypeRoster.publishCommitted(for: game, context: container.mainContext))
        XCTAssertNotNil(game.variables["cast_prototype_appearances_v3"])
        XCTAssertEqual(CastPrototypeRoster.resolvedAppearances(for: game, rehearsing: false), resolved)
        XCTAssertEqual(try? Data(contentsOf: CastPrototypeRoster.liveURL), publishedRoster)
    }

    func testKovarnOpeningAppointmentSurvivesReload() throws {
        try verifyNamedStartAppointment(
            templateID: "kowalski",
            chairName: "Vantor Kovarn",
            factionID: "reformists",
            otherTemplateID: "morozova",
            postID: "gosplan_chair",
            seatID: "committee.central_plan"
        )
    }

    func testMorveskOpeningAppointmentSurvivesReload() throws {
        try verifyNamedStartAppointment(
            templateID: "morozova",
            chairName: "Ilka Morvesk",
            factionID: "youth_league",
            otherTemplateID: "kowalski",
            postID: "second_secretary",
            seatID: "committee.second_secretary"
        )
    }

    func testSharedCommitteeRosterTracksMembershipAcrossSaveAndReload() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SharedCommittee-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let schema = Schema(SimulationFixtures.schemaTypes)
        let configuration = ModelConfiguration(schema: schema, url: directory.appendingPathComponent("Campaign.store"))
        let rosterURL = directory.appendingPathComponent("StandingCommitteeRoster.json")
        let savedRoster: CastPrototypeRoster = try {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let game = GameBootstrapService.shared.createNewGame(
                campaignId: RepublicContent.campaignId,
                factionId: "reformists",
                modelContext: container.mainContext,
                generateCodexWelcome: false,
                rngSeed: 42,
                turnLoop: .today,
                playerCharacterTemplateId: "kowalski"
            )
            let committee = try XCTUnwrap(game.standingCommittee)
            let first = character("wallace", in: game)
            let candidate = character("crawford", in: game)
            let secretary = try XCTUnwrap(service.holder(of: "second_secretary", in: game))
            committee.fullMemberIds = [first.templateId, first.templateId]
            committee.candidateMemberIds = [candidate.templateId, first.templateId, "kowalski"]

            let opening = try XCTUnwrap(CastPrototypeRoster.snapshot(for: game, rehearsing: false))
            let members = try XCTUnwrap(opening.committee)
            XCTAssertEqual(members.map(\.person.templateID), ["kowalski", first.templateId, candidate.templateId])
            XCTAssertEqual(members.map(\.rank), [.chairman, .fullMember, .candidateMember])
            XCTAssertEqual(CommitteeRoomStage.seats(game: game).map(\.id), members.dropFirst().map(\.person.templateID))
            XCTAssertEqual(opening.seats["committee.second_secretary"]?.person?.templateID, secretary.templateId)
            XCTAssertFalse(members.contains { $0.person.templateID == secretary.templateId },
                           "Holding a Board office is independent of committee membership")

            XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: rosterURL, rehearsing: false))
            first.status = CharacterStatus.dead.rawValue
            committee.candidateMemberIds = [candidate.templateId, secretary.templateId]
            StandingCommitteeService.shared.processVacancies(committee: committee, game: game)
            XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: rosterURL, rehearsing: false))
            let committed = try JSONDecoder().decode(CastPrototypeRoster.self, from: Data(contentsOf: rosterURL))
            let committedMembers = try XCTUnwrap(committed.committee)
            XCTAssertFalse(committedMembers.contains { $0.person.templateID == first.templateId })
            let promoted = try XCTUnwrap(committedMembers.first { $0.person.templateID == candidate.templateId })
            XCTAssertEqual(promoted.rank, .fullMember)
            XCTAssertEqual(promoted.person.appearance,
                           members.first { $0.person.templateID == candidate.templateId }?.person.appearance)
            XCTAssertEqual(committedMembers.first { $0.person.templateID == secretary.templateId }?.person,
                           committed.seats["committee.second_secretary"]?.person)
            return committed
        }()

        let reloadedContainer = try ModelContainer(for: schema, configurations: [configuration])
        let reloadedGame = try XCTUnwrap(reloadedContainer.mainContext.fetch(FetchDescriptor<Game>()).first)
        XCTAssertEqual(CastPrototypeRoster.snapshot(for: reloadedGame, rehearsing: false), savedRoster)

        let currentJSON = try Data(contentsOf: rosterURL)
        var legacyJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: currentJSON) as? [String: Any])
        legacyJSON.removeValue(forKey: "committee")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyJSON)
        let legacy = try JSONDecoder().decode(CastPrototypeRoster.self, from: legacyData)
        XCTAssertNil(legacy.committee)
        XCTAssertEqual(legacy.seats, savedRoster.seats)
    }

    private func verifyNamedStartAppointment(
        templateID: String,
        chairName: String,
        factionID: String,
        otherTemplateID: String,
        postID: String,
        seatID: String
    ) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CastPrototype-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let schema = Schema(SimulationFixtures.schemaTypes)
        let storeURL = directory.appendingPathComponent("Campaign.store")
        let configuration = ModelConfiguration(schema: schema, url: storeURL)
        let rosterURL = directory.appendingPathComponent("Preview/RoomRoster.json")

        let committed: (gameID: UUID, appointeeID: UUID, roster: CastPrototypeRoster, data: Data) = try {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let context = ModelContext(container)
            let game = GameBootstrapService.shared.createNewGame(
                campaignId: RepublicContent.campaignId,
                factionId: factionID,
                modelContext: context,
                generateCodexWelcome: false,
                rngSeed: 42,
                turnLoop: .today,
                playerCharacterTemplateId: templateID
            )

            XCTAssertEqual(game.playerCharacterTemplateId, templateID)
            XCTAssertEqual(game.playerFactionId, factionID)
            XCTAssertEqual(game.playerFormerPostId, postID)
            XCTAssertEqual(SuccessionHandoverService.shared.record(in: game).currentRulerName, chairName)
            XCTAssertFalse(game.characters.contains { $0.templateId == templateID })
            XCTAssertTrue(game.characters.contains { $0.templateId == otherTemplateID })
            let committee = try XCTUnwrap(game.standingCommittee)
            XCTAssertTrue(committee.playerIsChair)
            XCTAssertFalse(committee.memberIds.contains(templateID))
            XCTAssertNil(service.holder(of: postID, in: game))

            let opening = try XCTUnwrap(CastPrototypeRoster.snapshot(for: game))
            XCTAssertEqual(opening.seats["plenum.chair"]?.person?.templateID, templateID)
            XCTAssertEqual(opening.seats["plenum.chair"]?.person?.name, chairName)
            XCTAssertEqual(opening.seats[seatID]?.postID, postID)
            XCTAssertEqual(opening.seats[seatID]?.occupancy, "vacant")
            XCTAssertNil(opening.seats[seatID]?.person)
            XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: rosterURL))
            attachRoster(try Data(contentsOf: rosterURL), named: "\(templateID)-opening")

            service.prepareCandidates(for: postID, game: game)
            let appointee = try XCTUnwrap(service.candidates(for: postID, game: game).first).character
            let result = service.appoint(appointee, to: postID, game: game)
            XCTAssertTrue(result.success, result.message)
            XCTAssertEqual(service.holder(of: postID, in: game)?.id, appointee.id)

            try context.save()
            XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: rosterURL))
            let data = try Data(contentsOf: rosterURL)
            let saved = try JSONDecoder().decode(CastPrototypeRoster.self, from: data)
            XCTAssertEqual(saved, CastPrototypeRoster.snapshot(for: game))
            let occupiedSeat = try XCTUnwrap(saved.seats[seatID])
            let person = try XCTUnwrap(occupiedSeat.person)
            XCTAssertEqual(occupiedSeat.occupancy, "held")
            XCTAssertFalse(occupiedSeat.acting)
            XCTAssertEqual(UUID(uuidString: person.id), appointee.id)
            XCTAssertEqual(person.templateID, appointee.templateId)
            XCTAssertEqual(person.name, appointee.name)
            XCTAssertEqual(person.appearance.version, 3)
            XCTAssertTrue((0..<4).contains(try XCTUnwrap(person.appearance.face)))
            XCTAssertTrue((0..<4).contains(try XCTUnwrap(person.appearance.body)))
            let otherOffice = seatID == "committee.central_plan" ? "committee.second_secretary" : "committee.central_plan"
            let colleague = try XCTUnwrap(saved.seats[otherOffice]?.person)
            XCTAssertNotEqual(person.appearance.face, colleague.appearance.face)
            XCTAssertNotEqual(person.appearance.body, colleague.appearance.body)
            attachRoster(data, named: "\(templateID)-appointed")
            return (game.id, appointee.id, saved, data)
        }()

        let reloadedContainer = try ModelContainer(for: schema, configurations: [configuration])
        let reloadedContext = ModelContext(reloadedContainer)
        let reloadedGame = try XCTUnwrap(reloadedContext.fetch(FetchDescriptor<Game>()).first)
        XCTAssertEqual(reloadedGame.id, committed.gameID)
        XCTAssertEqual(reloadedGame.playerCharacterTemplateId, templateID)
        XCTAssertEqual(reloadedGame.playerFormerPostId, postID)
        XCTAssertEqual(service.holder(of: postID, in: reloadedGame)?.id, committed.appointeeID)
        XCTAssertEqual(CastPrototypeRoster.snapshot(for: reloadedGame), committed.roster)

        XCTAssertTrue(try CastPrototypeRoster.publish(for: reloadedGame, to: rosterURL))
        let reloadedData = try Data(contentsOf: rosterURL)
        XCTAssertEqual(reloadedData, committed.data, "Even the exported face and chair assignment must survive reload")
        attachRoster(reloadedData, named: "\(templateID)-reloaded")
    }

    private func attachRoster(_ data: Data, named name: String) {
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
