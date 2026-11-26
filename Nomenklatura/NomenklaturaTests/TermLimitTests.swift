//
//  TermLimitTests.swift
//  NomenklaturaTests
//
//  The two-term convention at the second Congress (TermLimitService): when
//  the limit falls, the question the Agenda asks that day, and what the
//  Congress does with each answer that night (PartyCalendarService): the
//  convention holds, a third term carries or is refused, or the heir is
//  confirmed and the line plays on.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class TermLimitTests: XCTestCase {

    private let board = NomenklaturaService.shared
    private let handover = SuccessionHandoverService.shared

    private func makeGame(seed: UInt64 = 42, loop: TurnLoop = .today, in context: ModelContext) -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "termlimit_test_\(seed)", factionId: "youth_league",
            modelContext: context, generateCodexWelcome: false, rngSeed: seed, turnLoop: loop
        )
    }

    /// Seat a designated heir in the Deputy General Secretary's chair.
    private func seatHeir(in game: Game) throws -> GameCharacter {
        game.actionPoints = 20
        let incumbent = try XCTUnwrap(board.holder(of: NomenklaturaService.heirPostId, in: game))
        XCTAssertTrue(board.dismiss(incumbent, game: game).success)
        let heir = try XCTUnwrap(board.candidates(for: NomenklaturaService.heirPostId, game: game).first).character
        XCTAssertTrue(board.appoint(heir, to: NomenklaturaService.heirPostId, game: game).success)
        XCTAssertEqual(handover.handoverHeir(game: game)?.id, heir.id)
        return heir
    }

    private func setMood(_ game: Game, disposition: Int, grudge: Int, elite: Int) {
        for character in game.characters {
            character.disposition = disposition
            character.gratitudeLevel = disposition
            character.grudgeLevel = grudge
        }
        game.eliteLoyalty = elite
    }

    // MARK: - When the limit falls

    func testTheLimitFallsAtTheRulersSecondCongress() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        XCTAssertFalse(TermLimitService.limitFalls(game: game, atCongress: 20), "The 22nd Congress ends the first term")
        XCTAssertTrue(TermLimitService.limitFalls(game: game, atCongress: 40), "The 23rd ends the second")
        XCTAssertFalse(TermLimitService.limitFalls(game: game, atCongress: 39), "Only a Congress night")

        game.turnNumber = 41
        handover.closeChapter(game: game, ending: "Handed over", successorName: "Anna Heir", exit: .handedOver)
        XCTAssertFalse(TermLimitService.limitFalls(game: game, atCongress: 60), "An heir from turn 41 faces their first Congress at 60")

        let abolished = makeGame(seed: 43, in: container.mainContext)
        abolished.termLimitsAbolished = true
        XCTAssertFalse(TermLimitService.limitFalls(game: abolished, atCongress: 40), "No limit, no question")

        let classic = makeGame(seed: 44, loop: .classic, in: container.mainContext)
        XCTAssertFalse(TermLimitService.limitFalls(game: classic, atCongress: 40), "The classic loop keeps its own term-limit action")
    }

    func testTheCongressDayAsksTheQuestion() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.turnNumber = 39
        XCTAssertTrue(TermLimitService.agendaIssues(game: game).isEmpty)
        let warning = PartyCalendarService.morningCards(game: game, night: 38).first { $0.headline.hasPrefix("Next quarter") }
        XCTAssertEqual(warning?.because?.hasPrefix("It ends your second term"), true, "The Morning before says what is coming")

        game.turnNumber = 40
        let issue = try XCTUnwrap(TermLimitService.agendaIssues(game: game).first)
        XCTAssertEqual(issue.source, .congress)
        XCTAssertEqual(issue.options.map(\.id), [TermLimitService.thirdTermOptionId, TermLimitService.stepDownOptionId],
                       "With no heir seated there is no handover to offer")
        XCTAssertNotNil(issue.options.first?.odds, "The third term names its odds")
        XCTAssertTrue(issue.body.contains("If you do not answer, the convention holds"))

        _ = try seatHeir(in: game)
        XCTAssertEqual(TermLimitService.agendaIssues(game: game).first?.options.map(\.id),
                       [TermLimitService.thirdTermOptionId, TermLimitService.handOverOptionId, TermLimitService.stepDownOptionId])

        TodayService.shared.startDay(game: game)
        XCTAssertEqual(TodayService.shared.agenda(game: game).first?.id, issue.id, "The Congress's question leads the day")
    }

    // MARK: - The Congress night

    func testLeftUnansweredTheConventionHolds() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.turnNumber = 40
        PartyCalendarService.holdTonightsSessions(game: game)

        XCTAssertEqual(game.currentStatus, .won)
        XCTAssertEqual(game.variables["victory_type"], VictoryType.survival.rawValue)
        XCTAssertTrue(game.endReason?.contains("stepped down at the 23rd Congress") == true, game.endReason ?? "")
        let check = GameEngine.shared.checkGameEndConditions(game: game, ladder: CampaignLoader.shared.currentCampaign().ladder)
        XCTAssertTrue(check.gameOver)
        XCTAssertEqual(check.victoryType, .survival, "The last screen knows it was a Survival victory")
        XCTAssertEqual(LegacyService.finalExit(game: game), .retired)
    }

    func testAThirdTermThatCarriesBreaksTheLimitAndItsCostsLast() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let heir = try seatHeir(in: game)
        setMood(game, disposition: 100, grudge: 0, elite: 90)
        game.turnNumber = 40
        let standing = game.internationalStanding
        let issue = try XCTUnwrap(TermLimitService.agendaIssues(game: game).first)
        let third = try XCTUnwrap(issue.options.first { $0.id == TermLimitService.thirdTermOptionId })
        _ = TermLimitService.answer(issue: issue, option: third, game: game)

        PartyCalendarService.holdTonightsSessions(game: game)

        XCTAssertEqual(game.currentStatus, .active, "The reign goes on")
        XCTAssertFalse(game.hasStagedRemoval)
        XCTAssertTrue(game.termLimitsAbolished, "The Supreme tier is open")
        XCTAssertEqual(game.termLimitsLaw?.lawCurrentState, .abolished)
        XCTAssertTrue(game.flags.contains(TermLimitService.brokenFlag))
        XCTAssertEqual(game.internationalStanding, max(0, standing + BalanceConfig.thirdTermStandingAbroad))
        XCTAssertTrue(heir.isRival, "The passed-over heir turns rival")
        XCTAssertNil(game.designatedHeirId, "No successor is agreed")
        XCTAssertTrue(JudgmentLedger.entries(in: game).contains("\(TermLimitService.brokenFlag)@40"), "History records it")
        XCTAssertFalse(TermLimitService.limitFalls(game: game, atCongress: 60), "A broken limit is not asked again")

        game.turnNumber = 41
        let card = try XCTUnwrap(TermLimitService.morningCards(game: game, night: 40).first)
        XCTAssertTrue(card.headline.hasPrefix("The 23rd Congress elected you to a third term"), card.headline)
        XCTAssertEqual(card.changes["internationalStanding"], BalanceConfig.thirdTermStandingAbroad)
    }

    func testAThirdTermRefusedRelievesYou() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        setMood(game, disposition: 0, grudge: -100, elite: 5)
        game.turnNumber = 40
        game.variables[TermLimitService.decisionKey(turn: 40)] = TermLimitService.thirdTermOptionId

        PartyCalendarService.holdTonightsSessions(game: game)

        XCTAssertTrue(game.hasStagedRemoval, "Refused, the Congress relieves you, and a named heir could still take the line")
        XCTAssertTrue(game.variables[Game.pendingRemovalKey]?.contains("refused you a third term") == true)
        XCTAssertFalse(game.termLimitsAbolished)
    }

    func testHandingOverAtTheCongressPlaysOnAsTheHeir() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let heir = try seatHeir(in: game)
        setMood(game, disposition: 100, grudge: 0, elite: 90)
        game.turnNumber = 40
        game.variables[TermLimitService.decisionKey(turn: 40)] = TermLimitService.handOverOptionId

        PartyCalendarService.holdTonightsSessions(game: game)

        XCTAssertEqual(game.currentStatus, .active)
        let record = handover.record(in: game)
        XCTAssertEqual(record.currentRulerName, heir.name, "You play on as the heir")
        XCTAssertEqual(record.chapters.last?.exit, ReignExit.handedOver.rawValue)
        XCTAssertNotNil(record.chapters.last?.honors, "The reign that closed was honored")
    }

    func testTheVoteWeighsTheConvention() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.turnNumber = 40
        let endorse = PlenumMotion(kind: .endorseReport, targetIds: [], title: "Endorse the report", detail: "")
        let routine = try XCTUnwrap(board.projectedVotes(on: endorse, game: game))
        let third = try XCTUnwrap(board.projectedVotes(on: TermLimitService.thirdTermMotion(game: game), game: game))
        XCTAssertLessThanOrEqual(third, routine, "Breaking the convention is a harder vote than the routine report")
    }
}
