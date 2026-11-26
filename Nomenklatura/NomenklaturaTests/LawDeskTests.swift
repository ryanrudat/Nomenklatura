//
//  LawDeskTests.swift
//  NomenklaturaTests
//
//  One law, end to end, in the new loop (LawDeskService): the Appointment
//  Confirmation Process. It is filed at the desk for an Hour, heard at the
//  Standing Committee's next sitting, reported on the next Morning with
//  what it set in motion, and followed by the next senior appointment.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class LawDeskTests: XCTestCase {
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
            campaignId: "lawdesk_\(loop.rawValue)_\(seed)",
            factionId: "old_guard",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed,
            turnLoop: loop
        )
        defer { GameEngine.shared.completeTurnPipeline(game: game) }
        return game
    }

    private func appointmentLaw(_ game: Game) throws -> Law {
        try XCTUnwrap(game.laws.first { $0.lawId == LawDeskService.appointmentLawId },
                      "The campaign has the Appointment Confirmation Process")
    }

    /// Filing the abolition needs power consolidation of 45
    /// (`BalanceConfig.appointmentLawAbolitionPower`), not the institutional
    /// 95; a new Chairman has 20. The tests file at exactly the gate.
    private static var powerToAbolish: Int { BalanceConfig.appointmentLawAbolitionPower }

    /// A day with Hours to spend and the power to file, the law filed for abolition.
    private func fileAbolition(_ game: Game) throws -> Law {
        TodayService.shared.startDay(game: game)
        game.actionPoints = TodayLoop.hoursPerTurn
        game.powerConsolidationScore = Self.powerToAbolish
        let law = try appointmentLaw(game)
        XCTAssertTrue(LawDeskService.file(law: law, newState: .abolished, game: game))
        return law
    }

    /// Hold the sitting on what is filed, you voting for each item, with the
    /// verdict set by `passed` (the count is read through the projection).
    private func sit(_ game: Game, passed: Bool) throws {
        let committee = try XCTUnwrap(game.standingCommittee)
        let service = StandingCommitteeMeetingService.shared
        let results = committee.pendingAgenda.map { item -> SCMeetingVoteResult in
            let vote = service.resolveVote(item: item, playerVote: .for, game: game)
            return SCMeetingVoteResult(item: vote.item, passed: passed, votesFor: vote.votesFor,
                                       votesAgainst: vote.votesAgainst, abstentions: vote.abstentions,
                                       playerInfluenceApplied: vote.playerInfluenceApplied)
        }
        XCTAssertTrue(results.contains { $0.item.relatedLawId == LawDeskService.appointmentLawId },
                      "The filed change is on the sitting's agenda")
        service.completeMeeting(results: results, game: game)
    }

    // MARK: - At the desk

    func testFilingCostsAnHourAndNamesTheSitting() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let law = try appointmentLaw(game)
        let committee = try XCTUnwrap(game.standingCommittee)
        committee.lastMeetingTurn = game.turnNumber - 1
        game.actionPoints = TodayLoop.hoursPerTurn
        game.powerConsolidationScore = Self.powerToAbolish

        let interval = LawDeskService.sittingInterval(game: game)
        XCTAssertEqual(LawDeskService.nextSittingTurn(game: game), max(game.turnNumber, game.turnNumber - 1 + interval))
        XCTAssertNil(LawDeskService.filingBlockReason(law: law, newState: .abolished, game: game))

        XCTAssertTrue(LawDeskService.file(law: law, newState: .abolished, game: game))
        XCTAssertEqual(game.actionPoints, TodayLoop.hoursPerTurn - LawDeskService.filingCost, "Filing costs its Hour")
        XCTAssertNotNil(LawDeskService.pendingItem(for: law, game: game))
        XCTAssertEqual(LawDeskService.boardLine(law: law, game: game)?.hasPrefix("Before the Committee"), true)

        XCTAssertNotNil(LawDeskService.filingBlockReason(law: law, newState: .modifiedWeak, game: game),
                        "One change per law before the Committee, said in words")
        XCTAssertFalse(LawDeskService.file(law: law, newState: .modifiedWeak, game: game))
        XCTAssertEqual(game.actionPoints, TodayLoop.hoursPerTurn - LawDeskService.filingCost, "A refused filing spends nothing")
    }

    func testTheDeskSaysWhatPowerAnAbolitionNeeds() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let law = try appointmentLaw(game)
        game.actionPoints = TodayLoop.hoursPerTurn
        game.powerConsolidationScore = Self.powerToAbolish - 1
        let reason = try XCTUnwrap(LawDeskService.filingBlockReason(law: law, newState: .abolished, game: game))
        XCTAssertTrue(reason.contains("power consolidation of \(Self.powerToAbolish)"), reason)
        XCTAssertFalse(LawDeskService.file(law: law, newState: .abolished, game: game))
        XCTAssertEqual(game.actionPoints, TodayLoop.hoursPerTurn, "A refused filing spends nothing")
        XCTAssertNil(LawDeskService.pendingItem(for: law, game: game))

        game.powerConsolidationScore = Self.powerToAbolish
        XCTAssertNil(LawDeskService.filingBlockReason(law: law, newState: .abolished, game: game),
                     "The abolition opens at its own gate")
        XCTAssertNotNil(LawDeskService.filingBlockReason(law: law, newState: .modifiedWeak, game: game),
                        "Other changes keep the institutional gate")
        XCTAssertEqual(LawDeskService.lowestPowerToChange(law: law, game: game), Self.powerToAbolish,
                       "The law board opens the sheet at the lowest gate of any change")
    }

    /// The gate sits where abolishing still matters: below it the Chairman
    /// cannot file; at it, signing past the Committee still costs elite
    /// loyalty, and the Chairman's own votes are short of a majority.
    func testTheAbolitionOpensWhileTheLawStillCostsSomething() throws {
        let game = makeGame()
        game.variables.removeValue(forKey: "official_chairmanship_tier")
        game.powerConsolidationScore = Self.powerToAbolish
        XCTAssertNotEqual(game.chairmanshipTier, .supremeChairman)
        XCTAssertLessThan(game.committeeBypassCost.elite, 0,
                          "At the gate, a senior appointment past the Committee still has a price")

        let law = try appointmentLaw(game)
        let projection = try XCTUnwrap(LawDeskService.projectedVote(law: law, newState: .abolished, game: game))
        let members = projection.members.filter(\.countsInTally).count
        XCTAssertLessThanOrEqual(2 * projection.playerVoteWeight, projection.playerVoteWeight + members,
                                 "The Chairman's \(projection.playerVoteWeight) votes alone do not carry a sitting of \(members)")
    }

    func testASittingDueTodayIsNamedAsToday() throws {
        let game = makeGame()
        let committee = try XCTUnwrap(game.standingCommittee)
        committee.lastMeetingTurn = game.turnNumber - LawDeskService.sittingInterval(game: game)
        XCTAssertEqual(LawDeskService.nextSittingTurn(game: game), game.turnNumber)
        XCTAssertEqual(LawDeskService.sittingText(game: game), "today, when you end the day")
    }

    func testTheDeskShowsTheCountAndWhatPassingDoes() throws {
        let game = makeGame()
        TodayService.shared.startDay(game: game)
        let law = try appointmentLaw(game)

        let projection = try XCTUnwrap(LawDeskService.projectedVote(law: law, newState: .abolished, game: game))
        XCTAssertFalse(projection.members.isEmpty, "The count names the members")
        XCTAssertTrue(LawDeskService.countText(projection).hasPrefix("Likely "))

        let effects = LawDeskService.effects(law: law, newState: .abolished, game: game)
        XCTAssertEqual(effects.first?.text.hasPrefix("Senior appointments stop going to the Committee"), true,
                       "The rule it changes comes first: \(effects.map(\.text))")
        let backlash = try XCTUnwrap(effects.first { $0.text.contains("Elite backlash") }, "\(effects.map(\.text))")
        XCTAssertEqual(backlash.changes, ["eliteLoyalty": 3 * BalanceConfig.chairmanLawBacklashElitePerSeverity],
                       "Abolishing has a named cost")
    }

    // MARK: - At the Committee, and after

    func testAnAbolitionThatPassesReachesTheMorningAndTheNextAppointment() throws {
        let game = makeGame()
        let senior = try XCTUnwrap(NomenklaturaCatalog.posts.first { $0.isSenior })
        let board = NomenklaturaService.shared
        XCTAssertTrue(board.appointmentBypassesCommittee(senior, game: game),
                      "While the law stands, a senior appointment you sign goes round the Committee")

        let law = try fileAbolition(game)
        let sitting = game.turnNumber
        try sit(game, passed: true)

        XCTAssertEqual(law.lawCurrentState, .abolished)
        XCTAssertFalse(board.appointmentsNeedCommitteeApproval(game: game))
        XCTAssertFalse(board.appointmentBypassesCommittee(senior, game: game), "After abolition it costs nothing extra")
        XCTAssertNil(LawDeskService.pendingItem(for: law, game: game), "The sitting cleared the agenda")

        let verdict = try XCTUnwrap(LawDeskService.lastVerdict(for: law, game: game))
        XCTAssertTrue(verdict.passed)
        XCTAssertEqual(verdict.fromState, LawState.defaultState.rawValue, "The verdict keeps the state the law was in")
        XCTAssertNil(verdict.sponsorId, "You filed it")
        XCTAssertEqual(LawDeskService.boardLine(law: law, game: game)?.hasPrefix("Abolished by the Committee"), true)

        let backlash = try XCTUnwrap(law.pendingConsequences.first { $0.type == .eliteBacklash })
        XCTAssertEqual(backlash.triggerTurn, sitting + 2)
        XCTAssertEqual(backlash.statEffects, ["eliteLoyalty": 3 * BalanceConfig.chairmanLawBacklashElitePerSeverity],
                       "The sitting schedules what the desk named")

        // The next Morning: the verdict, and the backlash coming due.
        game.turnNumber = sitting + 1
        let cards = LawDeskService.morningCards(game: game, night: sitting)
        let verdictCard = try XCTUnwrap(cards.first { $0.id.hasPrefix("law:verdict:") })
        XCTAssertTrue(verdictCard.headline.contains("abolished the Appointment Confirmation Process"), verdictCard.headline)
        XCTAssertEqual(verdictCard.because, LawDeskService.ruleNow(law, game: game))
        let due = try XCTUnwrap(cards.first { $0.id.hasPrefix("law:due:") }, "Coming due, the night before it lands")
        XCTAssertTrue(due.headline.hasPrefix("Next quarter"), due.headline)
        XCTAssertEqual(due.changes, backlash.statEffects)
        XCTAssertTrue(MorningService.cards(game: game).contains { $0.id == verdictCard.id },
                      "The Morning carries the verdict")

        // The night it lands, under the change that caused it.
        game.turnNumber = sitting + 2
        XCTAssertTrue(LawDeskService.morningCards(game: game, night: sitting + 1)
            .contains { $0.id == due.id && $0.headline.hasPrefix("Tonight") })
        _ = ConsequenceEngine.shared.processConsequences(game: game)
        let charged = game.causalLedger.entries
            .filter { $0.turn == sitting + 2 && $0.stat == "eliteLoyalty" && $0.cause.kind == .consequence
                && $0.cause.label.contains(law.name) }
            .map(\.delta).reduce(0, +)
        XCTAssertEqual(charged, 3 * BalanceConfig.chairmanLawBacklashElitePerSeverity, "The backlash lands with its cause")
        XCTAssertTrue(law.pendingConsequences.isEmpty)
    }

    func testAChangeVotedDownLeavesTheLawAndSaysSo() throws {
        let game = makeGame()
        let law = try fileAbolition(game)
        let sitting = game.turnNumber
        try sit(game, passed: false)

        XCTAssertEqual(law.lawCurrentState, .defaultState)
        XCTAssertTrue(NomenklaturaService.shared.appointmentsNeedCommitteeApproval(game: game))
        XCTAssertTrue(law.pendingConsequences.isEmpty, "A defeated change schedules nothing")
        XCTAssertEqual(LawDeskService.lastVerdict(for: law, game: game)?.passed, false)
        XCTAssertEqual(LawDeskService.boardLine(law: law, game: game)?.hasPrefix("A change was voted down"), true)

        game.turnNumber = sitting + 1
        let card = try XCTUnwrap(LawDeskService.morningCards(game: game, night: sitting).first { $0.id.hasPrefix("law:verdict:") })
        XCTAssertTrue(card.headline.contains("voted down your change to the Appointment Confirmation Process"), card.headline)
    }

    // MARK: - The room

    /// The Committee room shows each member's position on the item: how they
    /// lean (the projection the positions card reads) and how they voted.
    func testTheRoomShowsEachMembersVote() throws {
        let game = makeGame()
        let law = try appointmentLaw(game)
        let item = StandingCommitteeService.shared.lawChangeItem(law: law, newState: .abolished, sponsor: nil, game: game)
        let service = StandingCommitteeMeetingService.shared
        let seats = CommitteeRoomStage.seats(game: game)
        let committee = try XCTUnwrap(game.standingCommittee)
        XCTAssertEqual(seats.count, committee.fullMemberIds.count + committee.candidateMemberIds.count,
                       "The room seats every member, the candidates too")
        XCTAssertEqual(seats.count, 7, "Seven at the desk")
        XCTAssertEqual(seats.filter(\.isCandidate).map(\.id), committee.candidateMemberIds)
        let generic = seats.map(\.cutout).filter { $0.hasPrefix("committee_cut_cadre") }
        XCTAssertEqual(Set(generic).count, generic.count, "No two members without art share a face")

        let projection = service.projectVote(item: item, playerVote: .for, game: game)
        let leaning = CommitteeRoomStage.votes(projection: projection)
        for member in projection.members {
            let shown = try XCTUnwrap(leaning[member.characterId])
            XCTAssertFalse(shown.isCast, "Before the vote the room shows only leanings")
            if !member.countsInTally { XCTAssertEqual(shown, .abstains, "An advisory member abstains, as the count records") }
        }
        for seat in seats { XCTAssertNotNil(leaning[seat.id], "\(seat.name) has a position above their seat") }

        let result = service.resolveVote(item: item, playerVote: .for, game: game)
        let cast = CommitteeRoomStage.votes(result: result)
        for vote in result.votesFor { XCTAssertEqual(cast[vote.characterId], .votedFor) }
        for vote in result.votesAgainst { XCTAssertEqual(cast[vote.characterId], .votedAgainst) }
        for vote in result.abstentions { XCTAssertEqual(cast[vote.characterId], .abstained) }
        XCTAssertTrue(cast.values.allSatisfy(\.isCast))
    }

    // MARK: - Who pays

    func testOnlyTheChairmansOwnChangeCostsEliteLoyaltyInTheNewLoop() throws {
        let today = makeGame()
        let law = try appointmentLaw(today)
        let committee = StandingCommitteeService.shared
        func backlash(_ game: Game, chairman: Bool) -> [String: Int]? {
            committee.scheduledLawConsequences(law: law, newState: .abolished, chairmanSponsored: chairman,
                                               turn: game.turnNumber, game: game)
                .first { $0.type == .eliteBacklash }?.statEffects
        }
        XCTAssertNotNil(backlash(today, chairman: true))
        XCTAssertNil(backlash(today, chairman: false), "A member's change is not held against you")

        let classic = makeGame(seed: 12, loop: .classic)
        let classicLaw = try appointmentLaw(classic)
        XCTAssertNil(committee.scheduledLawConsequences(law: classicLaw, newState: .abolished, chairmanSponsored: true,
                                                        turn: classic.turnNumber, game: classic)
            .first { $0.type == .eliteBacklash }?.statEffects,
                     "The classic loop's windows were measured without it")
    }
}
