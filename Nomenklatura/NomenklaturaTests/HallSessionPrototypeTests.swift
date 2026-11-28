import SwiftData
import XCTest
@testable import Nomenklatura

final class HallSessionPrototypeTests: XCTestCase {
    @MainActor
    func testHallCallBoardPromotionAndReload() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HallSession-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let schema = Schema(SimulationFixtures.schemaTypes)
        let configuration = ModelConfiguration(
            schema: schema, url: directory.appendingPathComponent("Campaign.store")
        )
        let output = directory.appendingPathComponent("RoomRoster.json")

        let committed = try runRehearsal(schema: schema, configuration: configuration, output: output)

        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let game = try XCTUnwrap(context.fetch(FetchDescriptor<Game>()).first)
        let reopened = try publish(game, to: output, stage: "hall-reloaded")
        XCTAssertEqual(reopened, committed.roster)
        XCTAssertEqual(NomenklaturaService.shared.holder(of: "gosplan_chair", in: game)?.id.uuidString,
                       committed.personID)
        XCTAssertEqual(reopened.hall?.attendees.first { $0.personID == committed.personID }?.seatID,
                       committed.seatID)
    }

    @MainActor
    private func runRehearsal(schema: Schema, configuration: ModelConfiguration, output: URL) throws
        -> (roster: CastPrototypeRoster, personID: String, seatID: String) {
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: RepublicContent.campaignId, factionId: "reformists", modelContext: context,
            generateCodexWelcome: false, rngSeed: 42, turnLoop: .today,
            playerCharacterTemplateId: "kowalski"
        )

        let empty = try publish(game, to: output, stage: "hall-empty")
        XCTAssertEqual(empty.hall?.session.phase, .idle)
        XCTAssertEqual(empty.hall?.attendees.count, 0)
        XCTAssertTrue(HallSessionPresentation.setRehearsalPhase(.called, in: game))
        let called = try publish(game, to: output, stage: "hall-called")
        XCTAssertEqual(called.hall?.attendees.count, 0)
        XCTAssertTrue(HallSessionPresentation.setRehearsalPhase(.inSession, in: game))
        let opening = try publish(game, to: output, stage: "hall-convened")
        let attendees = try XCTUnwrap(opening.hall?.attendees)
        XCTAssertEqual(opening.hall?.session.id, called.hall?.session.id)
        XCTAssertEqual(attendees.count, 56)
        XCTAssertEqual(Set(attendees.map(\.personID)).count, attendees.count)
        XCTAssertEqual(Set(attendees.map(\.name)).count, attendees.count)
        XCTAssertEqual(Set(attendees.map(\.appearanceIndex)).count, attendees.count)
        XCTAssertTrue(attendees.allSatisfy { $0.factionID != nil && !$0.postTitle.isEmpty })

        let service = NomenklaturaService.shared
        let post = try XCTUnwrap(NomenklaturaCatalog.post("gosplan_chair"))
        XCTAssertNil(service.holder(of: post.id, in: game))
        let rankByID = Dictionary(uniqueKeysWithValues: game.characters.map {
            ($0.id.uuidString, $0.positionIndex ?? 0)
        })
        let before = try XCTUnwrap(attendees.first {
            $0.seatID.hasPrefix("Plenum_WingDelegate_") && (rankByID[$0.personID] ?? post.rank) < post.rank
        })
        let delegate = try XCTUnwrap(game.characters.first { $0.id.uuidString == before.personID })

        XCTAssertTrue(HallSessionPresentation.setRehearsalPhase(.concluded, in: game))
        let closed = try publish(game, to: output, stage: "hall-adjourned")
        XCTAssertEqual(closed.hall?.attendees.count, 0)
        let appointment = service.appoint(delegate, to: post.id, game: game)
        XCTAssertTrue(appointment.success, appointment.message)
        XCTAssertEqual(delegate.positionIndex, post.rank)
        XCTAssertTrue(HallSessionPresentation.setRehearsalPhase(.called, in: game))
        XCTAssertTrue(HallSessionPresentation.setRehearsalPhase(.inSession, in: game))
        let promoted = try publish(game, to: output, stage: "hall-promoted")
        let after = try XCTUnwrap(promoted.hall?.attendees.first { $0.personID == before.personID })
        XCTAssertNotEqual(promoted.hall?.session.id, opening.hall?.session.id)
        XCTAssertNotEqual(after.seatID, before.seatID)
        XCTAssertTrue(after.seatID.hasPrefix("Plenum_FrontDelegate_"))
        XCTAssertEqual(after.postID, post.id)
        XCTAssertEqual(after.factionID, before.factionID)
        XCTAssertEqual(after.name, before.name)
        XCTAssertEqual(after.appearanceIndex, before.appearanceIndex)

        let transfer = Transfer(before: before, after: after)
        let attachment = XCTAttachment(data: try JSONEncoder().encode(transfer), uniformTypeIdentifier: "public.json")
        attachment.name = "hall-promotion"
        attachment.lifetime = .keepAlways
        add(attachment)
        return (promoted, after.personID, after.seatID)
    }

    private struct Transfer: Encodable {
        let before: CastPrototypeRoster.HallAttendee
        let after: CastPrototypeRoster.HallAttendee
    }

    @MainActor
    private func publish(_ game: Game, to output: URL, stage: String) throws -> CastPrototypeRoster {
        XCTAssertTrue(try CastPrototypeRoster.publish(for: game, to: output, rehearsing: true))
        let data = try Data(contentsOf: output)
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = stage
        attachment.lifetime = .keepAlways
        add(attachment)
        return try JSONDecoder().decode(CastPrototypeRoster.self, from: data)
    }
}
