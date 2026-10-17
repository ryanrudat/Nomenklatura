//
//  RevolutionaryCalendar.swift
//  Nomenklatura
//
//  The Revolutionary Calendar: the Party counts years from the Revolution of
//  Year 0, and the game counts one turn per quarter. This is the single date
//  source for the app; no Gregorian year appears anywhere in game text.
//

import Foundation

struct RevolutionaryCalendar {

    // MARK: - Anchors

    /// The year the game opens: Year 104 of the Revolution.
    static var gameStartYear: Int { BalanceConfig.openingRevolutionaryYear }

    /// Turns in a year. The Five-Year Plan clock already advances a plan year
    /// every `turnsPerPlanYear` turns, so the calendar follows the same cadence.
    static var turnsPerYear: Int { BalanceConfig.turnsPerPlanYear }

    /// Months in a turn (a quarter).
    static let monthsPerTurn = 3

    /// The Five-Year Plan in progress when the game opens: the 20th
    /// (Years 102–106). The game opens in its third year.
    static let openingFiveYearPlan = 20

    /// Party Congresses meet every five years from Year 3 (the nth in
    /// Year 3 + 5(n − 1)), so the 21st met in Year 103 and the 22nd meets in
    /// Year 108, turn 20.
    static let congressesBeforeOpening = 21

    /// Turns between Congresses (every five years).
    static let turnsPerCongress = 20

    // MARK: - Turn to Date Conversion

    /// Revolutionary year of a turn: `104 + (turn − 1) / 4`.
    static func yearFromTurn(_ turn: Int) -> Int {
        gameStartYear + (turn - 1) / turnsPerYear
    }

    /// Quarter (1–4) of a turn: `(turn − 1) % 4 + 1`.
    static func quarterFromTurn(_ turn: Int) -> Int {
        ((turn - 1) % turnsPerYear + turnsPerYear) % turnsPerYear + 1
    }

    /// Number of the Party Congress in force at a turn: the 22nd meets at
    /// turn 20 (Year 108), the 23rd at turn 40.
    static func partyCongressNumber(atTurn turn: Int) -> Int {
        congressesBeforeOpening + turn / turnsPerCongress
    }

    /// Year and quarter of a turn.
    static func dateComponents(from turn: Int) -> (year: Int, quarter: Int) {
        (yearFromTurn(turn), quarterFromTurn(turn))
    }

    // MARK: - Date Formatting

    /// Standard format: "Year 104"
    static func format(_ year: Int) -> String {
        "Year \(year)"
    }

    /// Long/formal format: "the 104th Year of the Revolution"
    static func formatLong(_ year: Int) -> String {
        "\(ordinal(year)) Year of the Revolution"
    }

    /// Short/compact format: "Y104"
    static func formatShort(_ year: Int) -> String {
        "Y\(year)"
    }

    /// Range format: "Years 16–20"
    static func formatRange(_ startYear: Int, _ endYear: Int) -> String {
        "Years \(startYear)–\(endYear)"
    }

    /// Disputed format: "Year 104 (disputed)"
    static func formatDisputed(_ year: Int) -> String {
        "Year \(year) (disputed)"
    }

    /// Quarter names for dates.
    static let quarterNames = ["First Quarter", "Second Quarter", "Third Quarter", "Fourth Quarter"]

    /// Quarter name (1–4): "Second Quarter".
    static func quarterName(_ quarter: Int) -> String {
        quarterNames[safe: quarter - 1] ?? "Unknown Quarter"
    }

    /// Format with quarter: "Second Quarter, Year 104"
    static func formatWithQuarter(_ year: Int, quarter: Int) -> String {
        "\(quarterName(quarter)), Year \(year)"
    }

    /// Full formal date: "Second Quarter, 104th Year of the Revolution"
    static func formatFull(quarter: Int, year: Int) -> String {
        "\(quarterName(quarter)), \(ordinal(year)) Year of the Revolution"
    }

    /// Format a turn as a Revolutionary date: "Year 104"
    static func formatTurn(_ turn: Int) -> String {
        format(yearFromTurn(turn))
    }

    /// Format a turn as a compact date: "Y104·Q2"
    static func formatTurnShort(_ turn: Int) -> String {
        "\(formatShort(yearFromTurn(turn)))·Q\(quarterFromTurn(turn))"
    }

    /// Format a turn with its quarter: "Second Quarter, Year 104"
    static func formatTurnWithQuarter(_ turn: Int) -> String {
        formatWithQuarter(yearFromTurn(turn), quarter: quarterFromTurn(turn))
    }

    /// Legacy name for `formatTurnWithQuarter`, kept for call sites in files
    /// the content pass does not own.
    static func formatTurnWithMonth(_ turn: Int) -> String {
        formatTurnWithQuarter(turn)
    }

    /// Format a turn as the formal date documents carry: "Second Quarter, Year 104"
    static func formatTurnFull(_ turn: Int) -> String {
        formatTurnWithQuarter(turn)
    }

    /// Document stamp: "104-Q1-0211"
    static func formatStamp(turn: Int, serial: Int) -> String {
        String(format: "%d-Q%d-%04d", yearFromTurn(turn), quarterFromTurn(turn), serial)
    }

    /// Human-readable duration: three months a turn.
    /// 1 → "3 months", 4 → "1 year", 6 → "1.5 years".
    static func formatDuration(turns: Int) -> String {
        let months = turns * monthsPerTurn
        if months < 12 {
            return "\(months) month\(months == 1 ? "" : "s")"
        }
        let years = Double(months) / 12.0
        if years == Double(Int(years)) {
            return "\(Int(years)) year\(Int(years) == 1 ? "" : "s")"
        }
        return String(format: "%.1f years", years)
    }

    // MARK: - Historical Eras

    /// The Republic's history spine (§1.1). Years are counted from the
    /// Revolution of Year 0.
    enum HistoricalEra: String, CaseIterable {
        case revolution         // Years 0–2
        case founding           // Years 3–14
        case greatBreak         // Years 15–22
        case purgeYears         // Years 23–30
        case frontierWar        // Years 31–40
        case highPlan           // Years 41–59
        case opening            // Years 60–69
        case survival           // Years 70–84
        case digitalTurn        // Years 85–94
        case greatStability     // Years 95–103
        case succession         // Year 104 onward: the game

        var yearRange: ClosedRange<Int> {
            switch self {
            case .revolution: return 0...2
            case .founding: return 3...14
            case .greatBreak: return 15...22
            case .purgeYears: return 23...30
            case .frontierWar: return 31...40
            case .highPlan: return 41...59
            case .opening: return 60...69
            case .survival: return 70...84
            case .digitalTurn: return 85...94
            case .greatStability: return 95...103
            case .succession: return 104...999
            }
        }

        var displayName: String {
            switch self {
            case .revolution: return "The Revolution"
            case .founding: return "The Founding"
            case .greatBreak: return "The Great Break"
            case .purgeYears: return "The Purge Years"
            case .frontierWar: return "The Frontier War"
            case .highPlan: return "The High Plan"
            case .opening: return "The Opening"
            case .survival: return "The Survival"
            case .digitalTurn: return "The Digital Turn"
            case .greatStability: return "The Great Stability"
            case .succession: return "The Succession"
            }
        }

        var description: String {
            switch self {
            case .revolution:
                return "The Torvesk and Selveth general strikes became the Rising and the March on Aurovel. The ninety-day Siege of Torvesk, the Teshar Decimation and the Fall of Aurovel ended the Regency."
            case .founding:
                return "The 1st Congress, nationalization and the first Five-Year Plan. Chairman Kest died at his desk in Year 9 and Aurovel took his name. Taddek Morrith built the security organ and the habit of the file."
            case .greatBreak:
                return "Collectivization of the Dalmar Interior. Residence registration bound families to the new collectives, and in the Hungry Years it kept them from fleeing."
            case .purgeYears:
                return "Show trials. The Trial of the Thirty-Six killed the army's command; the Intellectuals' Purge followed. The Ulmark camps filled. Morrith himself was purged in Year 29."
            case .frontierWar:
                return "War with Korvath partitioned the Varesh homeland. The Removal of Year 35 deported a third of the Varesh to Ulmark; the Year 40 settlement promised the March an autonomy it never kept."
            case .highPlan:
                return "A mature command economy, the Teshar Cascade dams, and membership of the League of Labour States under the Northern Union. The culture of padding set in."
            case .opening:
                return "The Kestrane Plenum of Year 61 adopted market reform under Party control. The Selveth Special Economic Zone opened the next year."
            case .survival:
                return "The League collapsed and the Northern Union broke up; the PSR marketized faster and founded the Fraternal Compact. The lesson: regimes fall when the top splits."
            case .digitalTurn:
                return "Platforms grew in Selveth. The Real-Name Law, digital payments, the firewall, chip fabs in the Torvesk Belt. Brennane elected at the 19th Congress."
            case .greatStability:
                return "Brennane's Three Lines, paid grid wardens, the Frontier Tranquility Program, the Red Pass Spring of Year 99 and the visits that followed it. The 21st Congress, then the stroke."
            case .succession:
                return "The plenum that chose a compromise candidate as General Secretary. The half-built Grid, the Attention List and the Year 99 files are now yours."
            }
        }

        var themes: [String] {
            switch self {
            case .revolution:
                return ["The Rising", "The Siege of Torvesk", "The Decimation", "The Fall of the Regency"]
            case .founding:
                return ["Nationalization", "The first Plan", "The Party Daily", "The habit of the file"]
            case .greatBreak:
                return ["Collectivization", "Residence registration", "The Hungry Years", "Grain quotas"]
            case .purgeYears:
                return ["Show trials", "The Trial of the Thirty-Six", "The Intellectuals' Purge", "The Ulmark camps"]
            case .frontierWar:
                return ["War with Korvath", "The Removal", "The Border Guard's myth", "The hollow autonomy"]
            case .highPlan:
                return ["The Cascade dams", "The League of Labour States", "Padding", "The Orl quarrel"]
            case .opening:
                return ["Market reform under Party control", "The Selveth SEZ", "The Reform Circle", "The first entrepreneurs"]
            case .survival:
                return ["The League's collapse", "The Fraternal Compact", "Marketizing faster", "The top must not split"]
            case .digitalTurn:
                return ["Platforms", "The Real-Name Law", "Digital payments", "The firewall", "The fabs"]
            case .greatStability:
                return ["The Three Lines", "Grid wardens", "The Frontier Tranquility Program", "The Red Pass Spring", "The Attention List"]
            case .succession:
                return ["The compromise candidate", "The half-built Grid", "The Year 99 files"]
            }
        }
    }

    /// The era of a year. Years at or beyond the opening are the succession;
    /// a year before the Revolution reads as the Revolution.
    static func era(for year: Int) -> HistoricalEra {
        if year >= gameStartYear { return .succession }
        for era in HistoricalEra.allCases where era.yearRange.contains(year) {
            return era
        }
        return year < 0 ? .revolution : .succession
    }

    // MARK: - Helper Functions

    /// Convert number to ordinal string: 21 → "21st", 104 → "104th"
    static func ordinal(_ number: Int) -> String {
        let suffix: String
        let lastTwoDigits = number % 100
        let lastDigit = number % 10

        if lastTwoDigits >= 11 && lastTwoDigits <= 13 {
            suffix = "th"
        } else {
            switch lastDigit {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }

        return "\(number)\(suffix)"
    }
}
