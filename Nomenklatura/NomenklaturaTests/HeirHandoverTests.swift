//
//  HeirHandoverTests.swift
//  NomenklaturaTests
//
//  Pins "retire and continue as the heir" (docs/plans/HEIR_HANDOVER_DESIGN.md):
//  the offer needs a seated, designated heir; the Central Committee confirms
//  or refuses; on confirmation the retiring leader becomes the Predecessor
//  with your tail, the heir's tail becomes yours, the reign resets, and the
//  dynasty record gains a chapter.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class HeirHandoverTests: XCTestCase {

    private let board = NomenklaturaService.shared
    private let handover = SuccessionHandoverService.shared

    private func makeGame(seed: UInt64 = 42, in context: ModelContext) -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "handover_test_\(seed)", factionId: "youth_league",
            modelContext: context, generateCodexWelcome: false, rngSeed: seed
        )
    }

    /// Clears the heir's chair and seats the first candidate as heir; also
    /// appoints a regional secretary so the player has a client.
    private func seatHeir(in game: Game) throws -> (heir: GameCharacter, playerClient: GameCharacter) {
        game.actionPoints = 20
        let incumbent = try XCTUnwrap(board.holder(of: NomenklaturaService.heirPostId, in: game))
        XCTAssertTrue(board.dismiss(incumbent, game: game).success)
        let heir = try XCTUnwrap(board.candidates(for: NomenklaturaService.heirPostId, game: game).first).character
        XCTAssertTrue(board.appoint(heir, to: NomenklaturaService.heirPostId, game: game).success)
        let client = try XCTUnwrap(board.candidates(for: "region_northern", game: game)
            .first { $0.character.id != heir.id }).character
        XCTAssertTrue(board.appoint(client, to: "region_northern", game: game).success)
        return (heir, client)
    }

    private func setMood(_ game: Game, disposition: Int, gratitude: Int, grudge: Int, elite: Int) {
        for character in game.characters {
            character.disposition = disposition
            character.gratitudeLevel = gratitude
            character.grudgeLevel = grudge
        }
        game.eliteLoyalty = elite
    }

    func testNoOfferWithoutASeatedHeir() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        XCTAssertNil(handover.handoverHeir(game: game), "A fresh game has no designated heir in the chair")
        guard case .unavailable = handover.performHandover(game: game) else {
            return XCTFail("No heir, no handover")
        }
    }

    func testConfirmedHandoverMakesThePredecessorAndMovesTheTails() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let (heir, playerClient) = try seatHeir(in: game)
        XCTAssertEqual(handover.handoverHeir(game: game)?.id, heir.id)

        // One of the heir's own clients, to check their tail becomes yours.
        var seated = try XCTUnwrap(board.board(in: game))
        let heirClient = try XCTUnwrap(board.holder(of: "region_capital", in: game))
        seated.patronOf[heirClient.id.uuidString] = heir.id.uuidString
        board.save(seated, in: game)

        let founder = handover.record(in: game).currentRulerName
        let mitchell = try XCTUnwrap(game.characters.first { $0.templateId == "brenner" })
        game.setIntVariable("turns_as_leader", 41)
        setMood(game, disposition: 100, gratitude: 100, grudge: 0, elite: 100)

        guard case .confirmed(let confirmedHeir, let predecessor, let withYou, _) = handover.performHandover(game: game) else {
            return XCTFail("A Central Committee that loves you confirms your heir")
        }
        XCTAssertEqual(confirmedHeir.id, heir.id)
        XCTAssertGreaterThanOrEqual(withYou, NomenklaturaCatalog.majority)

        // The heir is you now: off the board.
        XCTAssertEqual(heir.currentStatus, .retired)
        XCTAssertNil(board.holder(of: NomenklaturaService.heirPostId, in: game))

        // The outgoing leader is the Predecessor; the old elder steps aside.
        XCTAssertEqual(board.holder(of: NomenklaturaService.predecessorSeatId, in: game)?.id, predecessor.id)
        XCTAssertEqual(predecessor.name, founder)
        XCTAssertTrue(predecessor.hasCeremonialRole(in: game))
        XCTAssertEqual(mitchell.currentStatus, .retired)

        // Tails: yours went with you into retirement; the heir's became yours.
        let after = try XCTUnwrap(board.board(in: game))
        XCTAssertEqual(after.patronOf[playerClient.id.uuidString], predecessor.id.uuidString)
        XCTAssertEqual(after.patronOf[heirClient.id.uuidString], NomenklaturaService.playerPatron)

        // A new reign.
        XCTAssertEqual(game.intVariable("turns_as_leader"), 0)
        XCTAssertNil(game.variables["official_chairmanship_tier"])
        XCTAssertNotNil(game.primaryRival)
        let record = handover.record(in: game)
        XCTAssertEqual(record.chapters.count, 1)
        XCTAssertEqual(record.chapters.first?.name, founder)
        XCTAssertEqual(record.currentRulerName, heir.name)
        XCTAssertTrue(game.events.contains { $0.details["kind"] == "succession_handover" })

        // The former heir can never be named heir again.
        XCTAssertNil(handover.handoverHeir(game: game))
    }

    func testRefusedHandoverLeavesTheReignAndRecordsTheRefusal() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let (heir, _) = try seatHeir(in: game)
        setMood(game, disposition: -100, gratitude: 0, grudge: -100, elite: 0)

        guard case .rejected(let refused, let withYou, _) = handover.performHandover(game: game) else {
            return XCTFail("A hostile Central Committee refuses your heir")
        }
        XCTAssertEqual(refused.id, heir.id)
        XCTAssertLessThan(withYou, NomenklaturaCatalog.majority)
        XCTAssertEqual(board.holder(of: NomenklaturaService.heirPostId, in: game)?.id, heir.id, "Nothing changes hands")
        XCTAssertTrue(handover.record(in: game).chapters.isEmpty)
        XCTAssertEqual(game.variables[SuccessionHandoverService.rejectedHeirKey], heir.name)
    }

    func testConfirmationCountIsDeterministic() throws {
        let container = try SimulationFixtures.makeContainer()
        var counts: [Int] = []
        for _ in 0..<2 {
            let game = makeGame(seed: 7, in: container.mainContext)
            _ = try seatHeir(in: game)
            setMood(game, disposition: 60, gratitude: 20, grudge: 0, elite: 55)
            switch handover.performHandover(game: game) {
            case .confirmed(_, _, let withYou, _), .rejected(_, let withYou, _): counts.append(withYou)
            case .unavailable: XCTFail("heir was seated")
            }
        }
        XCTAssertEqual(counts.first, counts.last, "Same seed, same handover, same count")
    }

    func testDynastyRecordAndEpilogue() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let founder = handover.record(in: game).currentRulerName
        XCTAssertFalse(founder.isEmpty)

        game.turnNumber = 30
        handover.closeChapter(game: game, ending: "Fell from power", successorName: "Anna Heir", exit: .fell)
        game.turnNumber = 55
        let chapters = handover.epilogueChapters(game: game, finalEnding: "Retired with honor")
        XCTAssertEqual(chapters.map(\.name), [founder, "Anna Heir"])
        XCTAssertEqual(chapters.map(\.turnsRuled), [29, 25])
        let judgment = handover.templateJudgment(chapters: chapters)
        XCTAssertTrue(judgment.contains(founder) && judgment.contains("Anna Heir"))
    }
}
