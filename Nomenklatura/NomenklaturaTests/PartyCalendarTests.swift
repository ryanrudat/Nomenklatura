//
//  PartyCalendarTests.swift
//  NomenklaturaTests
//
//  The Party's calendar in the game's own dates (PartyCalendar): a Congress
//  every 20 turns in the Fourth Quarter; seven plenums of each Central
//  Committee, at least one a year; the People's Congress every First
//  Quarter, after the plenum that names whom it installs. The night holds
//  what the calendar lists (PartyCalendarService), and the Morning says so.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class PartyCalendarTests: XCTestCase {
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

    private func makeGame(seed: UInt64 = 7) -> Game {
        BureauActionRegistry.ensureRegistered()
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "calendar_\(seed)",
            factionId: "old_guard",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed,
            turnLoop: .today
        )
        defer { GameEngine.shared.completeTurnPipeline(game: game) }
        return game
    }

    // MARK: - The cycle

    func testACongressMeetsEveryFiveYearsInTheFourthQuarter() {
        XCTAssertEqual(PartyCalendar.congressTurn(onOrAfter: 1), 20)
        XCTAssertEqual(PartyCalendar.congressTurn(onOrAfter: 20), 20, "A Congress due tonight is the next one")
        XCTAssertEqual(PartyCalendar.congressTurn(onOrAfter: 21), 40)
        for turn in [20, 40, 60] {
            XCTAssertTrue(PartyCalendar.isCongressTurn(turn))
            XCTAssertEqual(RevolutionaryCalendar.quarterFromTurn(turn), 4, "Congresses meet in the Fourth Quarter")
        }
        XCTAssertFalse(PartyCalendar.isCongressTurn(0), "The 21st met before the opening")
        XCTAssertEqual(RevolutionaryCalendar.yearFromTurn(0), 103, "Turn 0, the 21st Congress's quarter, is in Year 103")
        XCTAssertEqual(RevolutionaryCalendar.yearFromTurn(20), 108)
        XCTAssertEqual(PartyCalendar.congressNumber(meetingAt: 0), 21)
        XCTAssertEqual(PartyCalendar.congressNumber(meetingAt: 20), 22)
        XCTAssertEqual(PartyCalendar.congressNumber(meetingAt: 20), RevolutionaryCalendar.partyCongressNumber(atTurn: 20))
    }

    func testEachCentralCommitteeHoldsSevenPlenumsAtLeastOneAYear() {
        for congress in [0, 20, 40] {
            let plenums = PartyCalendar.plenums(ofCommitteeElectedAt: congress)
            XCTAssertEqual(plenums.map(\.number), Array(1...PartyCalendar.plenumsPerTerm))
            XCTAssertEqual(plenums.map(\.turn), [0, 1, 4, 8, 12, 16, 20].map { $0 + congress })
            XCTAssertEqual(Set(plenums.map(\.centralCommittee)), [PartyCalendar.congressNumber(meetingAt: congress)])
        }
        for year in 104...118 {
            let turns = (1...80).filter { RevolutionaryCalendar.yearFromTurn($0) == year }
            XCTAssertTrue(turns.contains { turn in PartyCalendar.sessions(at: turn).contains { $0.kind == .plenum } },
                          "Year \(year) has a plenum")
        }
    }

    func testACongressNightMeetsInOrder() {
        let night = PartyCalendar.sessions(at: 20)
        XCTAssertEqual(night.map(\.title), [
            "7th Plenum of the 21st Central Committee",
            "22nd Party Congress",
            "1st Plenum of the 22nd Central Committee"
        ])
        XCTAssertTrue(night[0].purpose.contains("convenes the 22nd Party Congress"), night[0].purpose)
        XCTAssertTrue(night[2].purpose.contains("Standing Committee"), night[2].purpose)
    }

    func testThePeoplesCongressInstallsWhomTheSecondPlenumNamed() {
        for congress in [0, 20, 40] {
            let second = PartyCalendar.plenums(ofCommitteeElectedAt: congress)[1]
            let night = PartyCalendar.sessions(at: second.turn)
            XCTAssertEqual(night.map(\.kind), [.plenum, .peoplesCongress], "The plenum names them; then the People's Congress installs them")
            XCTAssertTrue(second.purpose.contains("the same night"), second.purpose)
            XCTAssertTrue(night[1].purpose.hasPrefix("It installs the officers the 2nd plenum named"), night[1].purpose)
        }
        for turn in 1...40 {
            XCTAssertEqual(PartyCalendar.isPeoplesCongressTurn(turn), RevolutionaryCalendar.quarterFromTurn(turn) == 1,
                           "The People's Congress sits every First Quarter, and only then (turn \(turn))")
        }
        XCTAssertEqual(PartyCalendar.peoplesCongressSessionNumber(at: 1), 1)
        XCTAssertEqual(PartyCalendar.peoplesCongressSessionNumber(at: 5), 2)
    }

    func testOnePlenumATermProposesTheNextPlanInThePlansLastYear() throws {
        XCTAssertEqual(PartyCalendar.planNumber(inYear: 104), BalanceConfig.openingFiveYearPlan)
        XCTAssertEqual(PartyCalendar.planYears(20), 102...106)
        XCTAssertEqual(PartyCalendar.planYears(21), 107...111)
        for congress in [0, 20, 40] {
            let planPlenums = PartyCalendar.plenums(ofCommitteeElectedAt: congress).filter { $0.purpose.contains("Five-Year Plan") }
            XCTAssertEqual(planPlenums.count, 1, "One plenum a term proposes the next plan")
            let plenum = try XCTUnwrap(planPlenums.first)
            XCTAssertTrue(PartyCalendar.planBegins(inYear: RevolutionaryCalendar.yearFromTurn(plenum.turn) + 1))
        }
        let fifth = PartyCalendar.plenums(ofCommitteeElectedAt: 0)[4]
        XCTAssertTrue(fifth.purpose.contains("21st Five-Year Plan, Years 107–111"), fifth.purpose)
        let firstSession = try XCTUnwrap(PartyCalendar.sessions(at: 13).first { $0.kind == .peoplesCongress })
        XCTAssertTrue(firstSession.purpose.contains("approves the 21st Five-Year Plan"), firstSession.purpose)
    }

    func testTheTermListsItsPlenumsAndTheCongressThatEndsIt() {
        let term = PartyCalendar.term(during: 1)
        XCTAssertEqual(term.count, PartyCalendar.plenumsPerTerm + 1)
        XCTAssertEqual(term.last?.title, "22nd Party Congress")
        XCTAssertEqual(PartyCalendar.term(during: 20).first?.centralCommittee, 21, "On a Congress day the old Committee is in office")
        XCTAssertEqual(PartyCalendar.term(during: 21).first?.centralCommittee, 22)
        XCTAssertEqual(PartyCalendar.nextPlenum(from: 2)?.title, "3rd Plenum of the 21st Central Committee")
    }

    // MARK: - The night, and the Morning

    func testTheCongressNightElectsTheCommitteeAndTheMorningSaysSo() throws {
        let game = makeGame()
        game.turnNumber = 20
        let eventsBefore = game.events.count
        PartyCalendarService.holdTonightsSessions(game: game)

        let titles = game.historicalSessions.map(\.title)
        for title in ["7th Plenum of the 21st Central Committee", "22nd Party Congress", "1st Plenum of the 22nd Central Committee"] {
            XCTAssertTrue(titles.contains(title), "The archive records the \(title)")
        }
        let eventsAfter = game.events.count
        XCTAssertGreaterThan(eventsAfter, eventsBefore, "The 1st plenum's election is logged")

        PartyCalendarService.holdTonightsSessions(game: game)
        XCTAssertEqual(game.events.count, eventsAfter, "A night held twice elects nothing more")
        XCTAssertEqual(game.historicalSessions.filter { $0.title == "22nd Party Congress" }.count, 1)

        game.turnNumber = 21
        let cards = PartyCalendarService.morningCards(game: game, night: 20)
        XCTAssertTrue(cards.contains { $0.headline == "The 22nd Party Congress met and elected the 22nd Central Committee." },
                      "\(cards.map(\.headline))")
        XCTAssertTrue(cards.contains { $0.headline == "Tonight: the 2nd Plenum of the 22nd Central Committee meets." },
                      "\(cards.map(\.headline))")
        XCTAssertTrue(MorningService.cards(game: game).contains { $0.id.hasPrefix("calendar:held:partyCongress") },
                      "The Morning carries the Congress")
    }

    func testThePeoplesCongressSitsAndRisesInItsNight() throws {
        let game = makeGame()
        game.turnNumber = 5
        XCTAssertTrue(game.shouldConveneCongress)
        let before = game.congressSessions.count
        PartyCalendarService.holdTonightsSessions(game: game)

        let session = try XCTUnwrap(game.congressSessions.first { $0.turnConvened == 5 })
        XCTAssertEqual(game.congressSessions.count, before + 1)
        XCTAssertEqual(session.sessionNumber, 2)
        XCTAssertEqual(session.currentStatus, .concluded, "A ceremonial session opens and closes in its night")
        XCTAssertFalse(session.broadcastText.isEmpty)

        PartyCalendarService.holdTonightsSessions(game: game)
        XCTAssertEqual(game.congressSessions.count, before + 1, "A night held twice adds nothing")

        game.turnNumber = 6
        XCTAssertFalse(game.shouldConveneCongress)
        XCTAssertTrue(PartyCalendarService.morningCards(game: game, night: 5)
            .contains { $0.headline.hasPrefix("The People's Congress sat its 2nd session") })
    }

    func testTheEngineHoldsAPlenumOnItsNight() {
        let game = makeGame()
        game.turnNumber = 4
        GameEngine.shared.endTurnUpdates(game: game, ladder: [], recordHistory: false)
        XCTAssertTrue(game.historicalSessions.contains { $0.title == "3rd Plenum of the 21st Central Committee" && $0.revolutionaryYear == 104 },
                      "The 3rd plenum met in the Fourth Quarter of Year 104")
    }

    // MARK: - The Politburo

    func testEveryoneOnTheStandingCommitteeIsOnThePolitburo() throws {
        let game = makeGame()
        let committee = try XCTUnwrap(game.standingCommittee)
        let members = PolitburoService.members(game: game)
        let ids = members.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "No one holds two seats")
        XCTAssertEqual(members.count + PolitburoService.vacantSeats(game: game), PolitburoService.size - 1,
                       "Twenty-three seats beside the Chairman's")
        XCTAssertEqual(Array(ids.prefix(committee.memberIds.count)), committee.fullMemberIds + committee.candidateMemberIds,
                       "The Standing Committee's seven lead the Politburo")
        for member in members.prefix(committee.fullMemberIds.count) { XCTAssertEqual(member.role, .standingCommittee) }
        let byOffice = members.filter { $0.role == .member }
        XCTAssertFalse(byOffice.isEmpty, "The rest hold their seats by office")
        let order = byOffice.compactMap { member in member.postId.flatMap { PolitburoService.seatPosts.firstIndex(of: $0) } }
        XCTAssertEqual(order, order.sorted(), "Seats pass down the offices in seniority")
        XCTAssertEqual(order.count, byOffice.count, "Every member by office holds a seat-carrying post")

        // Both rooms draw the same people.
        let committeeRoom = Set(CommitteeRoomStage.seats(game: game).map(\.id))
        let politburoRoom = PolitburoRoomStage.seats(game: game)
        XCTAssertTrue(committeeRoom.isSubset(of: Set(politburoRoom.map(\.id))), "Everyone in the Committee room is in the Politburo's")
        XCTAssertEqual(Set(politburoRoom.filter(\.isOnStandingCommittee).map(\.id)), committeeRoom)
        XCTAssertEqual(Set(politburoRoom.map(\.cutout)).count, politburoRoom.count, "No two members share a face")
        let committeeFaces = Dictionary(uniqueKeysWithValues: CommitteeRoomStage.seats(game: game).map { ($0.id, $0.cutout) })
        for seat in politburoRoom where seat.isOnStandingCommittee {
            XCTAssertEqual(seat.cutout, committeeFaces[seat.id], "\(seat.fullName) looks the same in both rooms")
        }
    }

    func testAnAppointmentChangesThePolitburo() throws {
        let game = makeGame()
        let board = NomenklaturaService.shared
        game.actionPoints = 20
        let leaving = try XCTUnwrap(PolitburoService.members(game: game).last { $0.role == .member })
        let postId = try XCTUnwrap(leaving.postId)
        let holder = try XCTUnwrap(board.holder(of: postId, in: game))
        XCTAssertTrue(board.dismiss(holder, game: game).success)
        XCTAssertFalse(PolitburoService.members(game: game).contains { $0.id == leaving.id },
                       "Dismissed from the office, out of the Politburo")
        XCTAssertFalse(PolitburoRoomStage.seats(game: game).contains { $0.id == leaving.id }, "And out of its room")

        let seated = Set(PolitburoService.members(game: game).map(\.id))
        let appointee = try XCTUnwrap(board.candidates(for: postId, game: game)
            .first { !seated.contains($0.character.templateId) }).character
        XCTAssertTrue(board.appoint(appointee, to: postId, game: game).success)
        let member = try XCTUnwrap(PolitburoService.members(game: game).first { $0.id == appointee.templateId },
                                   "Appointed to the office, onto the Politburo")
        XCTAssertEqual(member.postId, postId)
        XCTAssertTrue(PolitburoRoomStage.seats(game: game).contains { $0.id == appointee.templateId }, "And into its room")
    }

    func testAChangeOnTheStandingCommitteeShowsInBothRooms() throws {
        let game = makeGame()
        let committee = try XCTUnwrap(game.standingCommittee)
        let rising = try XCTUnwrap(PolitburoService.members(game: game).first { $0.role == .member })
        let stepping = try XCTUnwrap(committee.fullMemberIds.last)
        committee.fullMemberIds.removeAll { $0 == stepping }
        committee.fullMemberIds.append(rising.id)

        XCTAssertTrue(CommitteeRoomStage.seats(game: game).contains { $0.id == rising.id }, "The new member sits in the Committee room")
        XCTAssertFalse(CommitteeRoomStage.seats(game: game).contains { $0.id == stepping })
        let politburo = PolitburoService.members(game: game)
        XCTAssertEqual(politburo.first { $0.id == rising.id }?.role, .standingCommittee, "And in the Politburo's front rows")
        XCTAssertNotEqual(politburo.first { $0.id == stepping }?.role, .standingCommittee,
                          "Whoever left the Committee no longer sits there as its member")
        let committeeRoom = Set(CommitteeRoomStage.seats(game: game).map(\.id))
        XCTAssertTrue(committeeRoom.isSubset(of: Set(PolitburoRoomStage.seats(game: game).map(\.id))))
    }

    func testThePolitburoSitsEveryQuarter() {
        XCTAssertEqual(PolitburoService.sitting(at: 1).kind, .study, "The First Quarter is collective study")
        for turn in [2, 3, 4, 6, 7, 8] {
            XCTAssertEqual(PolitburoService.sitting(at: turn).kind, .economy, "Quarter \(RevolutionaryCalendar.quarterFromTurn(turn)) turns on the economy")
        }
        XCTAssertEqual(PolitburoService.sitting(at: 5).kind, .study)
        XCTAssertEqual(Set((1...4).map { PolitburoService.sitting(at: $0).business }).count, 4, "Each quarter has its own business")
    }
}
