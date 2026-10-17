//
//  NomenklaturaBoardTests.swift
//  NomenklaturaTests
//
//  Pins phase 1 of the nomenklatura board (docs/plans/NOMENKLATURA_BOARD_DESIGN.md):
//  the designed opening seating, the Predecessor conversion, the Central
//  Committee projection, the four moves, the per-turn reconcile that
//  catches removals from every other system, and the board-backed bureau
//  chief lookup. Board logic draws no RNG.
//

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
        XCTAssertEqual(mitchell.positionIndex, 7, "No NPC holds the General Secretary's rank")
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
}
