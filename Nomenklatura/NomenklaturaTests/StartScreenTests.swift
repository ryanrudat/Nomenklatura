//
//  StartScreenTests.swift
//  NomenklaturaTests
//
//  What the two start screens are given to show: the named candidates for
//  the chair, read from the campaign's cast (LeaderCandidate); the choice
//  the menu reports (LeaderSelectView.choice); and the Party card for a term
//  on file (PartyCard).
//

import XCTest
import SwiftData
import UIKit
@testable import Nomenklatura

@MainActor
final class StartScreenTests: XCTestCase {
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

    private var campaign: CampaignConfig { CampaignLoader.shared.currentCampaign() }
    private var factions: [PlayerFactionConfig] { campaign.playerFactions ?? PlayerFactionConfig.allFactions }

    private func named() -> [LeaderCandidate] {
        LeaderCandidate.candidates(["morozova", "kowalski"], in: campaign, factions: factions)
    }

    // MARK: - The candidates

    func testTheNamedCandidatesComeFromTheCast() throws {
        let candidates = named()
        XCTAssertEqual(candidates.map(\.name), ["Ilka Morvesk", "Vantor Kovarn"], "in the order asked for")

        let morvesk = try XCTUnwrap(candidates.first)
        XCTAssertEqual(morvesk.factionId, "youth_league")
        XCTAssertEqual(morvesk.vacates, "Second Secretary of the Central Committee")
        XCTAssertEqual(morvesk.patron, "Teodar Brennane")

        let kovarn = try XCTUnwrap(candidates.last)
        XCTAssertEqual(kovarn.factionId, "reformists")
        XCTAssertEqual(kovarn.vacates, "Director of the Central Plan Office")
        XCTAssertEqual(kovarn.patron, "Edrik Valesk")

        for candidate in candidates {
            XCTAssertTrue(factions.contains { $0.id == candidate.factionId }, "\(candidate.name)'s faction can be played")
            XCTAssertNotEqual(candidate.pitch, candidate.office, "\(candidate.name) has a pitch of their own")
            XCTAssertTrue(candidate.pitch.hasPrefix("You "), "the pitch is said to the player")
            let portrait = try XCTUnwrap(candidate.officialPortrait, "\(candidate.name) has an official portrait")
            XCTAssertNotNil(UIImage(named: portrait), "\(portrait) is in the asset catalog")
        }
    }

    func testEachPlayableFactionHasOneNamedCandidateAndAnOfficialPortrait() throws {
        let candidates = LeaderCandidate.candidates(PlayableChair.allCases.map(\.rawValue),
                                                    in: campaign, factions: factions)
        let expected = [
            "reformists": "kowalski", "youth_league": "morozova", "princelings": "ozols",
            "old_guard": "wallace", "regional": "bodine"
        ]
        XCTAssertEqual(candidates.count, factions.count)
        XCTAssertEqual(Set(candidates.map(\.factionId)), Set(factions.map(\.id)))
        for candidate in candidates {
            XCTAssertEqual(candidate.id, expected[candidate.factionId])
            let portrait = try XCTUnwrap(candidate.officialPortrait)
            XCTAssertNotNil(UIImage(named: portrait), "\(candidate.name)'s official portrait")
            XCTAssertEqual(PortraitView.assetName(for: candidate.id), portrait)
        }
    }

    func testNewNamedStartsLeaveTheirBoardPostsOpenAndReachTheRoomRoster() throws {
        let expected: [(chair: PlayableChair, faction: String, post: String)] = [
            (.ozvane, "princelings", "deputy_gs"),
            (.valesk, "old_guard", "state_protection"),
            (.bodeth, "regional", "region_coastal")
        ]
        for selection in expected {
            let template = try XCTUnwrap(selection.chair.template(in: campaign))
            let game = GameBootstrapService.shared.createNewGame(
                campaignId: RepublicContent.campaignId, factionId: "reformists", modelContext: context,
                generateCodexWelcome: false, rngSeed: 7, turnLoop: .today,
                playerCharacterTemplateId: selection.chair.rawValue
            )

            XCTAssertEqual(game.playerFactionId, selection.faction)
            XCTAssertEqual(game.playerFormerPostId, selection.post)
            XCTAssertFalse(game.characters.contains { $0.templateId == template.id })
            let service = NomenklaturaService.shared
            let board = try XCTUnwrap(service.board(in: game))
            guard case .vacant = service.occupancy(of: selection.post, board: board, game: game) else {
                XCTFail("\(template.name)'s previous post must be open for appointment")
                continue
            }

            let roster = try XCTUnwrap(CastPrototypeRoster.snapshot(for: game, rehearsing: false))
            let chair = try XCTUnwrap(roster.seats["plenum.chair"]?.person)
            XCTAssertEqual(chair.templateID, template.id)
            XCTAssertEqual(chair.name, template.name)
            let members = try XCTUnwrap(roster.committee)
            let matching = members.filter { $0.person.templateID == template.id }
            XCTAssertEqual(matching.count, 1, "\(template.name) appears once in the shared committee roster")
            XCTAssertEqual(matching.first?.person, chair)
            XCTAssertEqual(matching.first?.rank, .chairman)
        }
    }

    func testATemplateTheCampaignLacksIsLeftOut() {
        let candidates = LeaderCandidate.candidates(["nobody", "kowalski"], in: campaign, factions: factions)
        XCTAssertEqual(candidates.map(\.id), ["kowalski"])
        XCTAssertTrue(LeaderCandidate.candidates(["kowalski"], in: campaign, factions: []).isEmpty,
                      "a candidate whose faction cannot be played is left out")
    }

    // MARK: - The choice

    func testANamedCandidateKeepsTheirOwnFaction() {
        let candidates = named()
        let choice = LeaderSelectView.choice(pick: .candidate("kowalski"), comradeFactionId: "old_guard",
                                             candidates: candidates)
        XCTAssertEqual(choice, LeaderChoice(templateId: "kowalski", factionId: "reformists"),
                       "a faction picked earlier for the comrade does not follow a named candidate")
    }

    func testTheComradeNeedsAFactionBeforeTheTermCanBegin() {
        let candidates = named()
        XCTAssertNil(LeaderSelectView.choice(pick: nil, comradeFactionId: nil, candidates: candidates))
        XCTAssertNil(LeaderSelectView.choice(pick: .comrade, comradeFactionId: nil, candidates: candidates))
        XCTAssertEqual(LeaderSelectView.choice(pick: .comrade, comradeFactionId: "regional", candidates: candidates),
                       LeaderChoice(templateId: nil, factionId: "regional"))
        XCTAssertNil(LeaderSelectView.choice(pick: .candidate("nobody"), comradeFactionId: nil, candidates: candidates),
                     "a candidate who is not at the table cannot be chosen")
    }

    // MARK: - The menu's buttons

    func testTheButtonsFollowTheOrderOfTheFactions() {
        let candidates = LeaderCandidate.candidates(PlayableChair.allCases.map(\.rawValue),
                                                    in: campaign, factions: factions)
        let seated = LeaderSelectView.seating(candidates, factions: factions)
        XCTAssertEqual(seated.map(\.factionId), factions.map(\.id), "one candidate for each faction, in the factions' order")
        XCTAssertEqual(seated.map(\.surname), ["Morvesk", "Ozvane", "Kovarn", "Valesk", "Bodeth"],
                       "the order of the approved chooser")
        XCTAssertEqual(LeaderSelectView.seating(candidates, factions: []).map(\.id), candidates.map(\.id),
                       "with no factions to go by, the order they were given in stands")
    }

    func testTheMenuOpensOnTheFirstCandidateItIsGiven() {
        let candidates = LeaderCandidate.candidates(PlayableChair.allCases.map(\.rawValue),
                                                    in: campaign, factions: factions)
        XCTAssertEqual(LeaderSelectView.openingPick(candidates: candidates), .candidate("kowalski"))
        XCTAssertNil(LeaderSelectView.openingPick(candidates: []), "with nobody to choose, nothing is chosen")
    }

    // MARK: - The Party card

    func testThePartyCardShowsTheTermOnFile() throws {
        BureauActionRegistry.ensureRegistered()
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "start_screens", factionId: "old_guard", modelContext: context,
            generateCodexWelcome: false, rngSeed: 7, turnLoop: .today
        )
        GameEngine.shared.completeTurnPipeline(game: game)

        let card = PartyCard(game: game, campaign: campaign)
        XCTAssertEqual(card.holder, SuccessionHandoverService.shared.record(in: game).currentRulerName)
        XCTAssertEqual(card.office, "General Secretary")
        XCTAssertEqual(card.faction, "The Old Guard")
        XCTAssertEqual(card.date, "First Quarter, Year 104")
        XCTAssertEqual(card.year, 104, "the year the title screen shows")
        XCTAssertEqual(card.serial, PartyCard(game: game, campaign: campaign).serial, "the same game keeps its number")
        XCTAssertTrue(card.serial.hasPrefix("104-"))

        // A ruler from the cast is shown with their portrait.
        var record = SuccessionHandoverService.shared.record(in: game)
        record.currentRulerName = "Vantor Kovarn"
        SuccessionHandoverService.shared.save(record, in: game)
        XCTAssertEqual(PartyCard(game: game, campaign: campaign).portraitTemplateId, "kowalski")
    }
}
