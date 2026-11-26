//
//  LegacyService.swift
//  Nomenklatura
//
//  The Party's honors for a reign that has closed. History's Judgment
//  (SuccessionHandoverService) is what the historians write; the honors are
//  what the Party grants, and the two need not agree: the Party honors
//  order, a long reign, its own loyalty and an orderly exit, whatever the
//  street remembers.
//
//  A reign is scored when its chapter closes, from how it ended, how long
//  it lasted and the state it left. The score sets a tier:
//  - Struck from the record: the portraits come down and the name leaves the
//    textbooks.
//  - Remembered: an official portrait hangs in the Great Hall.
//  - Honored: the portrait, and a monument that bears the name.
//  - Revered: both, and "<Surname> Thought" written into the Party
//    Constitution, which every cadre studies.
//  The tier shapes the heir's start. A revered line lends the heir the
//  Party's loyalty, but the old network still answers to the predecessor;
//  a struck one leaves the heir weaker with the elite, and the network has
//  no one to answer to but them.
//  Nothing here reads randomness: the monument and the teachings follow
//  from the name and the record.
//

import Foundation

/// How a reign ended.
enum ReignExit: String, Codable {
    /// Retired, and the Central Committee confirmed the heir.
    case handedOver
    /// Retired with no heir to take the line.
    case retired
    /// Died in office.
    case diedInOffice
    /// Removed: a plenum, a coup, the patron, dismissal.
    case fell
    /// Won by Legacy, Absolute Power or Reform.
    case won
    /// The regime itself fell, on the Square or by collapse.
    case regimeFell
}

enum HonorTier: Int, Codable, Comparable {
    case struck = 0
    case remembered = 1
    case honored = 2
    case revered = 3

    static func < (lhs: HonorTier, rhs: HonorTier) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .struck: return "Struck from the record"
        case .remembered: return "Remembered"
        case .honored: return "Honored"
        case .revered: return "Revered"
        }
    }
}

/// What the Party granted a reign, kept on its chapter.
struct ReignHonors: Codable, Equatable {
    var tier: HonorTier
    var score: Int
    /// An official portrait in the Great Hall.
    var portrait: Bool
    /// "the Valesk Hydroelectric Station".
    var monument: String?
    /// "Valesk Thought".
    var thought: String?
    /// What cadres learn from the Thought.
    var teachings: [String]
    /// What the honors did to the heir's start, by stat.
    var heirEffects: [String: Int]

    /// One line for the dynasty and the Hall: "Revered · portrait in the
    /// Great Hall · the Valesk Steelworks · Valesk Thought".
    var summary: String {
        var parts = [tier.title]
        if portrait { parts.append("portrait in the Great Hall") }
        if let monument { parts.append(monument) }
        if let thought { parts.append(thought) }
        return parts.joined(separator: " · ")
    }
}

@MainActor
enum LegacyService {

    // MARK: - The exit

    /// How the current ruler's reign is ending, for a game that is over.
    static func finalExit(game: Game) -> ReignExit {
        if game.variables[SocietyService.endKindKey] != nil { return .regimeFell }
        if game.currentStatus == .won {
            if let raw = game.variables["victory_type"], VictoryType(rawValue: raw) == .survival { return .retired }
            return .won
        }
        if game.flags.contains("player_death_imminent") { return .diedInOffice }
        return .fell
    }

    // MARK: - The score

    /// The Party's score for a reign, about −40 to 100.
    static func score(of chapter: DynastyChapter, exit: ReignExit) -> Int {
        var score: Double
        switch exit {
        case .handedOver: score = Double(BalanceConfig.legacyExitHandedOver)
        case .retired: score = Double(BalanceConfig.legacyExitRetired)
        case .diedInOffice: score = Double(BalanceConfig.legacyExitDiedInOffice)
        case .won: score = Double(BalanceConfig.legacyExitWon)
        case .fell: score = Double(BalanceConfig.legacyExitFell)
        case .regimeFell: score = Double(BalanceConfig.legacyExitRegimeFell)
        }
        // A long reign: full credit at the survival horizon (40 turns).
        let horizon = Double(max(1, BalanceConfig.survivalRetirementTurns))
        score += Double(BalanceConfig.legacyTenureMax) * min(1, Double(chapter.turnsRuled) / horizon)
        // The Party's own loyalty, and order.
        let elite = Double(chapter.finalStats["eliteLoyalty"] ?? 50)
        let stability = Double(chapter.finalStats["stability"] ?? 50)
        score += (elite - 50) * BalanceConfig.legacyEliteWeight
        score += (stability - 50) * BalanceConfig.legacyStabilityWeight
        // A Central Committee still with you.
        if let withYou = chapter.ccWithYou, withYou >= NomenklaturaCatalog.majority {
            score += Double(BalanceConfig.legacyCommitteeMajorityBonus)
        }
        return Int(score.rounded())
    }

    static func tier(for score: Int, exit: ReignExit) -> HonorTier {
        // The successor who removed you writes the record; the regime that
        // fell grants nothing.
        if exit == .fell || exit == .regimeFell { return .struck }
        switch score {
        case BalanceConfig.legacyRevered...: return .revered
        case BalanceConfig.legacyHonored...: return .honored
        case BalanceConfig.legacyRemembered...: return .remembered
        default: return .struck
        }
    }

    // MARK: - The honors

    static func honors(for chapter: DynastyChapter, exit: ReignExit) -> ReignHonors {
        let score = score(of: chapter, exit: exit)
        let tier = tier(for: score, exit: exit)
        let surname = surname(of: chapter.name)
        return ReignHonors(
            tier: tier,
            score: score,
            portrait: tier >= .remembered,
            monument: tier >= .honored ? monument(for: chapter.name) : nil,
            thought: tier >= .revered ? "\(surname) Thought" : nil,
            teachings: tier >= .revered ? teachings(for: chapter, exit: exit) : [],
            heirEffects: heirEffects(for: tier)
        )
    }

    static func surname(of name: String) -> String {
        name.split(separator: " ").last.map(String.init) ?? name
    }

    /// Monuments that can bear a name, in the capital and the regions.
    static let monuments = [
        "the {S} Hydroelectric Station",
        "{S} Square in Kestrane",
        "the {S} Polytechnic Institute",
        "the {S} Steelworks",
        "{S} Avenue in Kestrane",
        "the {S} Canal",
        "the {S} Higher Party School",
        "the {S} Tractor Works"
    ]

    /// The monument for a name, the same one every time.
    static func monument(for name: String) -> String {
        let seed = name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return monuments[seed % monuments.count].replacingOccurrences(of: "{S}", with: surname(of: name))
    }

    /// The Thought's teachings: one for the way the reign ended, and one for
    /// each of its two strongest pillars.
    static func teachings(for chapter: DynastyChapter, exit: ReignExit) -> [String] {
        let pillars: [(stat: String, teaching: String)] = [
            ("stability", "Order is the first freedom."),
            ("eliteLoyalty", "The Party's unity is the people's shield."),
            ("popularSupport", "The masses judge the Party, and the Party answers to the masses."),
            ("treasury", "A full granary is the best argument for socialism."),
            ("internationalStanding", "A socialist republic stands taller among nations."),
            ("militaryLoyalty", "The Garrison serves the Party, never one man.")
        ]
        func value(_ stat: String) -> Int { chapter.finalStats[stat] ?? 0 }
        let ranked = pillars.sorted { lhs, rhs in
            let left = value(lhs.stat), right = value(rhs.stat)
            if left != right { return left > right }
            return lhs.stat < rhs.stat
        }
        let strongest: [String] = ranked.prefix(2).map { $0.teaching }
        let exitTeaching: String
        switch exit {
        case .handedOver: exitTeaching = "Power is held in trust and passed on in order."
        case .diedInOffice: exitTeaching = "A Chairman serves until the last day."
        case .retired: exitTeaching = "A Chairman knows the hour to step aside."
        case .won, .fell, .regimeFell: exitTeaching = "The line is longer than any one life."
        }
        return [exitTeaching] + strongest
    }

    static func heirEffects(for tier: HonorTier) -> [String: Int] {
        switch tier {
        case .revered:
            return ["eliteLoyalty": BalanceConfig.legacyReveredHeirElite, "network": BalanceConfig.legacyReveredHeirNetwork]
        case .honored:
            return ["eliteLoyalty": BalanceConfig.legacyHonoredHeirElite, "network": BalanceConfig.legacyHonoredHeirNetwork]
        case .remembered:
            return [:]
        case .struck:
            return ["eliteLoyalty": BalanceConfig.legacyStruckHeirElite, "network": BalanceConfig.legacyStruckHeirNetwork]
        }
    }

    // MARK: - The heir's start

    static func causeId(turn: Int) -> String { "honors:t\(turn)" }

    /// Apply the closed chapter's honors to the heir now in the chair, under
    /// its own cause so the Morning can show it.
    static func applyToHeir(game: Game) {
        guard let chapter = SuccessionHandoverService.shared.record(in: game).chapters.last,
              chapter.endTurn == game.turnNumber,
              let honors = chapter.honors, !honors.heirEffects.isEmpty else { return }
        game.withCause(Cause(kind: .event, id: causeId(turn: game.turnNumber),
                             label: "The honors for \(chapter.name)", actorId: nil, turn: game.turnNumber)) {
            for (stat, change) in honors.heirEffects.sorted(by: { $0.key < $1.key }) {
                game.applyStat(stat, change: change)
            }
        }
    }

    /// What the honors would be if the current ruler left now by `exit`: the
    /// handover screen's preview.
    static func preview(game: Game, exit: ReignExit) -> ReignHonors {
        let chapter = SuccessionHandoverService.shared.epilogueChapters(game: game, finalEnding: "", exit: exit).last
            ?? DynastyChapter(name: "", startTurn: game.turnNumber, endTurn: game.turnNumber, ending: "", finalStats: [:])
        return chapter.honors ?? honors(for: chapter, exit: exit)
    }

    // MARK: - Words

    /// What the Central Committee resolved: "Valesk's portrait hangs in the
    /// Great Hall; the Valesk Steelworks bears the name; Valesk Thought is
    /// written into the Party Constitution."
    static func resolution(name: String, honors: ReignHonors) -> String {
        guard honors.tier > .struck else {
            return "\(name)'s portraits come down, and the name leaves the textbooks."
        }
        var parts = ["\(name)'s portrait hangs in the Great Hall"]
        if let monument = honors.monument { parts.append("\(monument) bears the name") }
        if let thought = honors.thought { parts.append("\(thought) is written into the Party Constitution, and every cadre studies it") }
        return parts.joined(separator: "; ") + "."
    }

    /// The heir's side of it: what the line lends or costs.
    static func heirLine(name: String, honors: ReignHonors) -> String? {
        switch honors.tier {
        case .revered, .honored:
            return "The Party closes ranks behind \(surname(of: name))'s line; the old network still answers to \(surname(of: name))."
        case .remembered:
            return nil
        case .struck:
            return "The name is a liability with the elite; the old network has no one to answer to but you."
        }
    }

    // MARK: - The Morning

    /// The night the line passed: what the Central Committee resolved for the
    /// reign that closed, and what it did to the heir's start.
    static func morningCards(game: Game, night: Int) -> [MorningCard] {
        guard let succession = SuccessionHandoverService.shared.succession(onTurn: night, game: game),
              let honors = succession.fallen.honors else { return [] }
        let changes = game.causalLedger.changesByCause(turn: night)
            .filter { $0.cause.id == causeId(turn: night) }
            .reduce(into: [String: Int]()) { total, entry in
                for (stat, delta) in entry.changes { total[stat, default: 0] += delta }
            }
            .filter { $0.value != 0 }
        return [MorningCard(
            id: "honors:\(night)",
            faceId: nil,
            faceLabel: "The Central Committee",
            headline: resolution(name: succession.fallen.name, honors: honors),
            because: heirLine(name: succession.fallen.name, honors: honors) ?? "\(honors.tier.title).",
            changes: changes,
            importance: 9,
            turn: night
        )]
    }
}
