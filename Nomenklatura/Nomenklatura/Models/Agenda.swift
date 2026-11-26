//
//  Agenda.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the Today screen's shared types
//  (CORE_LOOP_REDESIGN.md §2–§3). Fixed by the skeleton; lanes read them and
//  do not change them (a lane that needs a field says so in its notes).
//
//  - AgendaIssue / AgendaOption / StakeholderEffect: a decision a person
//    brings you, and for each answer who gains, who loses, what it costs and
//    what is uncertain. No option is pure upside.
//  - MorningCard: one line of "Since last quarter", with its because.
//  - FrontReading: one of the five pressures you watch, with its reasons.
//

import Foundation

// MARK: - Agenda

/// Where an Agenda issue came from.
enum AgendaSource: String, Codable {
    case storyline      // a storyline beat (authored)
    case scenario       // the turn's scenario (AI from turn 5, fallback before), adapted
    case document       // one desk document, adapted
    case congress       // a Party Congress's question (TermLimitService)

    /// Staged as a set piece on the Agenda, like the rival's challenge.
    var isStaged: Bool { self == .storyline || self == .congress }
}

/// How one answer moves one person's opinion of the player.
struct StakeholderEffect: Codable, Equatable, Identifiable {
    /// The character's templateId.
    var characterId: String
    /// Predicted change in their stance toward the player, in stanceScore
    /// points (rounded). It must equal what the answer actually records.
    var stanceDelta: Int
    /// Why, in a few words ("you shielded his deputy").
    var note: String?

    var id: String { characterId }
}

/// One answer to an Agenda issue.
struct AgendaOption: Codable, Equatable, Identifiable {
    var id: String
    /// The answer, in the player's voice ("Defend Stennar before the Commission").
    var label: String
    /// A line of detail, if any.
    var detail: String?
    /// Who gains and who loses, and by how much.
    var stakeholders: [StakeholderEffect]
    /// The stat effects the answer applies (shown as named costs and gains).
    var statEffects: [String: Int]
    /// Costs in words that are not stat effects ("uses both Hours").
    var costLines: [String]
    /// Odds of success in %, when the answer can fail.
    var odds: Int?

    init(id: String, label: String, detail: String? = nil, stakeholders: [StakeholderEffect] = [],
         statEffects: [String: Int] = [:], costLines: [String] = [], odds: Int? = nil) {
        self.id = id
        self.label = label
        self.detail = detail
        self.stakeholders = stakeholders
        self.statEffects = statEffects
        self.costLines = costLines
        self.odds = odds
    }
}

/// A decision a person brings to the Chairman's desk this turn.
struct AgendaIssue: Codable, Equatable, Identifiable {
    var id: String
    var source: AgendaSource
    /// The scenario's templateId, the document's id, or the beat id.
    var sourceId: String
    /// The presenter's templateId, when the presenter is a character.
    var presenterId: String?
    var presenterName: String
    var presenterTitle: String?
    var title: String
    var body: String
    var options: [AgendaOption]
    /// "Follow-up to …": the title of the decision this continues, if any.
    var followUpTo: String?
    /// What leaving it open at the end of the day costs, stat → change
    /// (pillar 4: no loss without warning). Nil when nothing is charged.
    var ifUnanswered: [String: Int]? = nil
}

/// What answering an issue did, for the answered card that replaces the
/// outcome screen.
struct AgendaAnswer: Equatable {
    var issueId: String
    var optionId: String
    var outcomeText: String
    /// The answer's stat changes as the ledger recorded them.
    var statChanges: [String: Int]
    /// The opinion changes the answer recorded (templateId → stance points).
    var stanceChanges: [String: Int]
}

/// Supplies Agenda issues and resolves answers to them (the storyline).
protocol AgendaIssueProvider {
    func agendaIssues(game: Game) -> [AgendaIssue]
    /// Apply the answer inside its cause; return the outcome text.
    func answer(issue: AgendaIssue, option: AgendaOption, game: Game) -> String
}

// MARK: - Morning

/// One card of "Since last quarter".
struct MorningCard: Identifiable, Equatable {
    var id: String
    /// The face: a character's templateId, or nil for a group or a front.
    var faceId: String?
    /// The face's label when there is no character ("The Street", "The Purse").
    var faceLabel: String
    /// What happened, in plain words.
    var headline: String
    /// "Because …", or "2 quarters after your decision: …".
    var because: String?
    /// The changes, by stat key.
    var changes: [String: Int]
    /// 1–10; cards sort by (importance desc, turn desc, id).
    var importance: Int
    var turn: Int
}

// MARK: - Fronts

/// The five pressures the player watches (CORE_LOOP_REDESIGN.md §3).
enum FrontKind: String, CaseIterable, Codable {
    case committee
    case rival
    case street
    case purse
    case patron

    var title: String {
        switch self {
        case .committee: return "The Committee"
        case .rival: return "The Rival"
        case .street: return "The Street"
        case .purse: return "The Purse"
        case .patron: return "The Patron"
        }
    }
}

/// One reason line of a front's breakdown.
struct FrontLine: Identifiable, Equatable {
    var id: String
    var label: String
    var value: Int?
    var turn: Int?
}

/// A pressure's reading: its face, its status in plain words, a clock when
/// something is coming, and why it moved.
struct FrontReading: Identifiable, Equatable {
    var kind: FrontKind
    /// The face: a character's templateId (the rival, the patron) or nil.
    var faceId: String?
    /// One line of status ("4 of 7 with you", "Building a bloc: 2 of the 4 she needs").
    var status: String
    /// "Plenum in 2 quarters", "Uprising turn 1 of 3", or nil.
    var clock: String?
    /// 0 (calm) … 100 (about to end the game), for the strip's color.
    var danger: Int
    /// Why it stands where it does.
    var lines: [FrontLine]
    /// The readout's short value ("3/5", "23", "HIGH"), or nil to show the status.
    var figure: String? = nil

    var id: String { kind.rawValue }
}
