//
//  PartyCalendar.swift
//  Nomenklatura
//
//  The Party's calendar of sessions, in the game's own dates (one turn is a
//  quarter; RevolutionaryCalendar dates them). It reads no randomness: the
//  night holds what it lists (PartyCalendarService), and the Sessions
//  screen and the Morning read it.
//
//  The five-year cycle:
//  - A Party Congress every 20 turns, in the Fourth Quarter. It elects a new
//    Central Committee. The 21st met in Year 103 (turn 0); the 22nd meets on
//    turn 20, the Fourth Quarter of Year 108.
//  - Seven plenums of each Central Committee, at least one a year:
//      1st  the night of the Congress that elected it: the Standing Committee
//      2nd  the next quarter: it names the state's officers
//      3rd–6th  each Fourth Quarter after; the plenum in the last year of a
//           Five-Year Plan proposes the next one
//      7th  the night of the next Congress, before it: it convenes it
//  - The People's Congress, every First Quarter, after any plenum that night:
//    in the quarter after a Congress it installs whom the 2nd plenum named.
//  On a Congress night: the outgoing Committee's 7th plenum, the Congress,
//  then the new Committee's 1st plenum.
//

import Foundation

enum PartyCalendar {

    enum Kind: String, Codable {
        case plenum
        case partyCongress
        case peoplesCongress
    }

    /// One session on the calendar.
    struct Session: Equatable, Identifiable {
        let kind: Kind
        let turn: Int
        /// The plenum's number within its Central Committee (1–7), the
        /// Congress's number, or the People's Congress's session number.
        let number: Int
        /// The Central Committee a plenum belongs to (the number of the
        /// Congress that elected it); the Congress's own number otherwise.
        let centralCommittee: Int
        /// What it is for, in a sentence.
        let purpose: String

        var id: String { "\(kind.rawValue):\(centralCommittee):\(number):t\(turn)" }

        /// "3rd Plenum of the 21st Central Committee", "22nd Party Congress",
        /// "People's Congress, 2nd session".
        var title: String {
            switch kind {
            case .plenum:
                return "\(RevolutionaryCalendar.ordinal(number)) Plenum of the \(RevolutionaryCalendar.ordinal(centralCommittee)) Central Committee"
            case .partyCongress:
                return "\(RevolutionaryCalendar.ordinal(number)) Party Congress"
            case .peoplesCongress:
                return "People's Congress, \(RevolutionaryCalendar.ordinal(number)) session"
            }
        }

        /// "Fourth Quarter, Year 104".
        var dateText: String { RevolutionaryCalendar.formatTurnWithQuarter(turn) }
    }

    // MARK: - The cycle

    static var turnsPerYear: Int { RevolutionaryCalendar.turnsPerYear }
    static var turnsPerCongress: Int { RevolutionaryCalendar.turnsPerCongress }
    static var yearsPerTerm: Int { turnsPerCongress / turnsPerYear }

    /// Plenums each Central Committee holds in its term.
    static let plenumsPerTerm = 7

    /// The People's Congress sits in the First Quarter.
    static let peoplesCongressQuarter = 1

    /// Years in a Five-Year Plan (`Game.advanceFiveYearPlanYear`).
    static let yearsPerPlan = 5

    // MARK: - The Party Congress

    /// A Congress meets on this turn's night (turn 0, the 21st, met before the opening).
    static func isCongressTurn(_ turn: Int) -> Bool {
        turn > 0 && turn % turnsPerCongress == 0
    }

    /// The next Congress, this turn's included.
    static func congressTurn(onOrAfter turn: Int) -> Int {
        let start = max(turn, 1)
        return ((start + turnsPerCongress - 1) / turnsPerCongress) * turnsPerCongress
    }

    /// The number of the Congress that meets on a Congress turn: 21 at turn 0, 22 at turn 20.
    static func congressNumber(meetingAt congressTurn: Int) -> Int {
        RevolutionaryCalendar.congressesBeforeOpening + congressTurn / turnsPerCongress
    }

    /// The turn of the Congress that elected the Central Committee in office
    /// during this turn's day (on a Congress night it gives way after the 7th plenum).
    static func termStart(during turn: Int) -> Int {
        max(0, (turn - 1) / turnsPerCongress) * turnsPerCongress
    }

    // MARK: - Plenums

    /// The seven plenums of the Central Committee elected at `congressTurn`.
    static func plenums(ofCommitteeElectedAt congressTurn: Int) -> [Session] {
        let committee = congressNumber(meetingAt: congressTurn)
        var turns = [congressTurn, congressTurn + 1]
        turns += (1..<yearsPerTerm).map { congressTurn + $0 * turnsPerYear }
        turns.append(congressTurn + turnsPerCongress)
        return turns.enumerated().map { index, turn in
            Session(kind: .plenum, turn: turn, number: index + 1, centralCommittee: committee,
                    purpose: plenumPurpose(number: index + 1, turn: turn, committee: committee))
        }
    }

    private static func plenumPurpose(number: Int, turn: Int, committee: Int) -> String {
        if number > 2, number < plenumsPerTerm, let plan = planProposedAt(turn: turn) {
            return "It proposes the \(RevolutionaryCalendar.ordinal(plan)) Five-Year Plan, \(RevolutionaryCalendar.formatRange(planYears(plan).lowerBound, planYears(plan).upperBound))."
        }
        switch number {
        case 1:
            return "It elects the new Standing Committee."
        case 2:
            let installs = peoplesCongressTurn(onOrAfter: turn)
            let when = installs == turn ? "the same night" : "in the \(RevolutionaryCalendar.formatTurnWithQuarter(installs))"
            return "It names the state's officers; the People's Congress installs them \(when)."
        case 3:
            return "The reform plenum: it sets the term's course for the economy and the state."
        case 4:
            return "It takes up the state's governance and the Party's discipline."
        case 5:
            return "It reviews the Plan and the regions' returns."
        case 6:
            return "It takes up Party building and the Party's history."
        default:
            return "It convenes the \(RevolutionaryCalendar.ordinal(committee + 1)) Party Congress and approves the report to it."
        }
    }

    // MARK: - The People's Congress

    static func isPeoplesCongressTurn(_ turn: Int) -> Bool {
        turn > 0 && RevolutionaryCalendar.quarterFromTurn(turn) == peoplesCongressQuarter
    }

    /// The next People's Congress, this turn's included.
    static func peoplesCongressTurn(onOrAfter turn: Int) -> Int {
        var candidate = max(turn, 1)
        while !isPeoplesCongressTurn(candidate) { candidate += 1 }
        return candidate
    }

    /// Its session number since the opening: 1 on turn 1, 2 on turn 5.
    static func peoplesCongressSessionNumber(at turn: Int) -> Int {
        max(0, turn - 1) / turnsPerYear + 1
    }

    private static func peoplesCongress(at turn: Int) -> Session {
        let year = RevolutionaryCalendar.yearFromTurn(turn)
        let approves = planBegins(inYear: year)
            ? "the \(RevolutionaryCalendar.ordinal(planNumber(inYear: year))) Five-Year Plan and the budget"
            : "the budget"
        let business = termStart(during: turn) + 1 == turn
            ? "It installs the officers the 2nd plenum named, and approves \(approves)."
            : "It hears the Central Committee's report and approves \(approves)."
        return Session(kind: .peoplesCongress, turn: turn, number: peoplesCongressSessionNumber(at: turn),
                       centralCommittee: congressNumber(meetingAt: termStart(during: turn)), purpose: business)
    }

    // MARK: - The Five-Year Plan

    /// The first year of the opening plan: Year 102.
    static var openingPlanStartYear: Int {
        RevolutionaryCalendar.gameStartYear - (BalanceConfig.openingFiveYearPlanYear - 1)
    }

    /// The plan in force in a year: the 20th in Years 102–106.
    static func planNumber(inYear year: Int) -> Int {
        let offset = year - openingPlanStartYear
        let plans = offset >= 0 ? offset / yearsPerPlan : -((-offset + yearsPerPlan - 1) / yearsPerPlan)
        return BalanceConfig.openingFiveYearPlan + plans
    }

    static func planYears(_ plan: Int) -> ClosedRange<Int> {
        let start = openingPlanStartYear + (plan - BalanceConfig.openingFiveYearPlan) * yearsPerPlan
        return start...(start + yearsPerPlan - 1)
    }

    static func planBegins(inYear year: Int) -> Bool {
        planYears(planNumber(inYear: year)).lowerBound == year
    }

    /// The plan a plenum on this turn proposes: the next one, when the plan in
    /// force ends with this year.
    static func planProposedAt(turn: Int) -> Int? {
        let year = RevolutionaryCalendar.yearFromTurn(turn)
        guard planBegins(inYear: year + 1) else { return nil }
        return planNumber(inYear: year + 1)
    }

    // MARK: - A night's sessions

    /// What meets on this turn's night, in the order it meets.
    static func sessions(at turn: Int) -> [Session] {
        guard turn > 0 else { return [] }
        var tonight: [Session] = []
        let term = termStart(during: turn)
        tonight += plenums(ofCommitteeElectedAt: term).filter { $0.turn == turn && $0.number > 1 }
        if isCongressTurn(turn) {
            let number = congressNumber(meetingAt: turn)
            tonight.append(Session(kind: .partyCongress, turn: turn, number: number, centralCommittee: number,
                                   purpose: "It elects the \(RevolutionaryCalendar.ordinal(number)) Central Committee and sets the Party's line for five years."))
            tonight += plenums(ofCommitteeElectedAt: turn).filter { $0.number == 1 }
        }
        if isPeoplesCongressTurn(turn) {
            tonight.append(peoplesCongress(at: turn))
        }
        return tonight
    }

    /// The next plenum from this turn's night on.
    static func nextPlenum(from turn: Int) -> Session? {
        var candidate = max(turn, 1)
        while candidate <= turn + turnsPerCongress {
            if let plenum = sessions(at: candidate).first(where: { $0.kind == .plenum }) { return plenum }
            candidate += 1
        }
        return nil
    }

    /// The term in office during this turn's day: its Committee's seven
    /// plenums and the Congress that ends it, in order.
    static func term(during turn: Int) -> [Session] {
        let start = termStart(during: turn)
        let end = start + turnsPerCongress
        var sessions = plenums(ofCommitteeElectedAt: start)
        let number = congressNumber(meetingAt: end)
        sessions.append(Session(kind: .partyCongress, turn: end, number: number, centralCommittee: number,
                                purpose: "It elects the \(RevolutionaryCalendar.ordinal(number)) Central Committee."))
        return sessions
    }
}
