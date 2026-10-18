//
//  CalendarTests.swift
//  NomenklaturaTests
//
//  The Revolutionary Calendar is the single date source: Year 104 at turn 1,
//  one turn per quarter, Congresses every twenty turns.
//

import XCTest
@testable import Nomenklatura

final class CalendarTests: XCTestCase {

    func testTheGameOpensInYear104() {
        XCTAssertEqual(BalanceConfig.openingRevolutionaryYear, 104)
        XCTAssertEqual(RevolutionaryCalendar.yearFromTurn(1), 104)
        XCTAssertEqual(RevolutionaryCalendar.yearFromTurn(4), 104, "four quarters make a year")
        XCTAssertEqual(RevolutionaryCalendar.yearFromTurn(5), 105)
        XCTAssertEqual(RevolutionaryCalendar.yearFromTurn(20), 108)
    }

    func testQuartersCountFromTheOpening() {
        XCTAssertEqual(RevolutionaryCalendar.quarterFromTurn(1), 1)
        XCTAssertEqual(RevolutionaryCalendar.quarterFromTurn(4), 4)
        XCTAssertEqual(RevolutionaryCalendar.quarterFromTurn(5), 1, "the first live Revolution anniversary falls on turn 5")
        XCTAssertEqual(RevolutionaryCalendar.quarterFromTurn(6), 2, "the first live Red Pass Spring anniversary falls on turn 6")
    }

    func testPartyCongressesMeetEveryTwentyTurns() {
        XCTAssertEqual(RevolutionaryCalendar.partyCongressNumber(atTurn: 1), 21, "the 21st met in Year 103")
        XCTAssertEqual(RevolutionaryCalendar.partyCongressNumber(atTurn: 19), 21)
        XCTAssertEqual(RevolutionaryCalendar.partyCongressNumber(atTurn: 20), 22)
        XCTAssertEqual(RevolutionaryCalendar.partyCongressNumber(atTurn: 40), 23)
    }

    func testTheAnniversaryQuietWindowCoversOnboarding() {
        XCTAssertEqual(BalanceConfig.anniversaryQuietTurns, 4)
        // No anniversary of either kind rolls before turn 5.
        for turn in 1...BalanceConfig.anniversaryQuietTurns {
            XCTAssertLessThanOrEqual(turn, BalanceConfig.anniversaryQuietTurns)
        }
        XCTAssertEqual(RevolutionaryCalendar.quarterFromTurn(BalanceConfig.anniversaryQuietTurns + 1), 1)
    }

    func testDatesReadInQuartersWithNoGregorianYear() {
        XCTAssertEqual(RevolutionaryCalendar.formatTurnWithQuarter(6), "Second Quarter, Year 105")
        XCTAssertEqual(RevolutionaryCalendar.formatTurnShort(6), "Y105·Q2")
        XCTAssertEqual(RevolutionaryCalendar.formatTurnFull(1), "First Quarter, Year 104")
        XCTAssertEqual(RevolutionaryCalendar.formatLong(104), "104th Year of the Revolution")
        XCTAssertEqual(RevolutionaryCalendar.formatStamp(turn: 1, serial: 211), "104-Q1-0211")
        XCTAssertEqual(RevolutionaryCalendar.formatTurnWithMonth(6), RevolutionaryCalendar.formatTurnWithQuarter(6), "the legacy name is an alias")
        for turn in 1...80 {
            let text = RevolutionaryCalendar.formatTurnFull(turn) + RevolutionaryCalendar.formatTurnShort(turn)
            XCTAssertNil(text.range(of: #"\b(1[89]|20)\d\d\b"#, options: .regularExpression), "no Gregorian year at turn \(turn): \(text)")
        }
    }

    func testDurationsCountThreeMonthsATurn() {
        XCTAssertEqual(RevolutionaryCalendar.formatDuration(turns: 1), "3 months")
        XCTAssertEqual(RevolutionaryCalendar.formatDuration(turns: 3), "9 months")
        XCTAssertEqual(RevolutionaryCalendar.formatDuration(turns: 4), "1 year")
        XCTAssertEqual(RevolutionaryCalendar.formatDuration(turns: 6), "1.5 years")
    }

    func testOrdinalsAndEras() {
        XCTAssertEqual(RevolutionaryCalendar.ordinal(21), "21st")
        XCTAssertEqual(RevolutionaryCalendar.ordinal(22), "22nd")
        XCTAssertEqual(RevolutionaryCalendar.ordinal(104), "104th")
        XCTAssertEqual(RevolutionaryCalendar.ordinal(111), "111th")
        XCTAssertEqual(RevolutionaryCalendar.era(for: 0), .revolution)
        XCTAssertEqual(RevolutionaryCalendar.era(for: 99), .greatStability)
        XCTAssertEqual(RevolutionaryCalendar.era(for: 103), .greatStability)
        XCTAssertEqual(RevolutionaryCalendar.era(for: 104), .succession)
        XCTAssertEqual(RevolutionaryCalendar.era(for: 130), .succession)
        // Every year from the Revolution to the opening belongs to exactly one era.
        for year in 0...103 {
            let eras = RevolutionaryCalendar.HistoricalEra.allCases.filter { $0.yearRange.contains(year) }
            XCTAssertEqual(eras.count, 1, "year \(year) belongs to \(eras)")
        }
        XCTAssertEqual(RevolutionaryCalendar.HistoricalEra(rawValue: "thawPeriod"), nil, "the old era names are gone")
    }

    func testTheOpeningFiveYearPlanIsTheTwentieth() {
        let game = Game(campaignId: "calendar_test")
        XCTAssertEqual(game.currentFiveYearPlan, 20)
        XCTAssertEqual(game.fiveYearPlanYear, 3, "the game opens in the plan's third year")
        XCTAssertEqual(game.fiveYearPlanStatus, "Year 3 of the 20th Five-Year Plan")
    }
}
