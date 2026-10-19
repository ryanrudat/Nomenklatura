//
//  RivalStoryline.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the rival's challenge (plan "the playable
//  slice" §6). Owned by lane E. The skeleton fixed the state's name and the
//  storage key; lane E shaped the acts, beats and endings.
//
//  The rival is whoever the game designates (user decision 2026-10-19), so the
//  beats are keyed by the rival's office (RivalStorylineContent.swift). Pacing
//  fits an eight-turn playtest, counted in storyline days from the turn the
//  challenge began (day 1 is turn 1 in a new game):
//
//  | Day / night | Beat                                                       |
//  |-------------|------------------------------------------------------------|
//  | days 1–2    | Act 1, the probe: an Agenda issue about the rival's move   |
//  |             | on the player's closest ally                               |
//  | night 1     | the public challenge: a scripted RivalMove (the speech)    |
//  | nights 2–4  | courting: one Standing Committee member a night            |
//  | night 5     | the plenum is called (bloc ≥ 2), or the bloc did not hold  |
//  | day 6       | the plenum on the Agenda (lobby, preempt, concede, postpone)|
//  | night 6     | the eve: the delegates are in the capital                  |
//  | night 7     | the vote (the existing gambit)                             |
//  | morning 8   | the ending: exposed, bound, sustained or removed           |
//
//  Exposed and bound can land on any night; the storyline ends there.
//  Everything is stored by templateId (stable across saves and runs), never
//  by UUID, so the same seed gives the same state.
//

import Foundation

/// The rival's challenge, stored as JSON in `variables[RivalStorylineState.key]`.
struct RivalStorylineState: Codable, Equatable {
    static let key = "storyline_rival_challenge"

    /// The rival's templateId when the storyline began.
    var rivalId: String
    /// The turn it began (storyline day 1).
    var startedTurn: Int
    /// The rival's office group, fixed at the start so the text stays consistent.
    var office: RivalOffice
    var act: RivalStorylineAct = .probe

    // Act 1

    /// The ally the rival moved on (templateId), nil when there was none.
    var allyId: String?
    var probeAnswer: RivalProbeAnswer?
    var probeAnsweredTurn: Int?
    /// Whether "ask the patron" buried the probe (nil until asked).
    var patronBuriedProbe: Bool?
    /// The turn the player went into debt to the patron, if they did.
    var patronDebtTurn: Int?
    /// The scripted public challenge's RivalMove id (a deterministic UUID string).
    var challengeMoveId: String?

    // Act 2

    /// Committee members (templateIds) who have taken the rival's side, in
    /// the order they joined.
    var blocIds: [String] = []
    /// Every courting attempt, in order.
    var courtships: [RivalCourtship] = []

    // Act 3

    var plenumCalledTurn: Int?
    /// The turn the vote was set for when it was called (a postponement
    /// moves the board's date, not this one).
    var plenumConvenesTurn: Int?
    /// The answer the player gave on the Agenda (the gambit flag), once given.
    var plenumAnswer: String?
    var plenumAnsweredTurn: Int?

    // The end

    var ending: RivalStorylineEnding?
    var endedTurn: Int?

    /// The beats so far (the Morning shows the last night's), newest last.
    var beats: [RivalBeat] = []

    /// Beats kept in the state; older ones have been shown already.
    static let beatsKept = 16

    /// Storyline day for a turn: day 1 is the turn the challenge began.
    func day(atTurn turn: Int) -> Int { turn - startedTurn + 1 }

    /// The turn of a storyline day.
    func turn(ofDay day: Int) -> Int { startedTurn + day - 1 }

    var isEnded: Bool { act == .ended }
}

/// The acts of the rival's challenge.
enum RivalStorylineAct: String, Codable {
    /// Days 1–2: the rival probes the player's closest ally; the speech.
    case probe
    /// Nights 2–4 (and the count on night 5): the rival courts the Committee.
    case courting
    /// From night 5: an extraordinary plenum is called and pending.
    case plenumCalled
    /// The challenge is over (see `ending`).
    case ended
}

/// The rival's office, grouped (RivalStorylineContent's office table).
enum RivalOffice: String, Codable, CaseIterable {
    /// Discipline Commission, State Security, Public Security, the frontier.
    case discipline
    /// The Secretariat's cadres machine: Second Secretary, Organization Department.
    case organization
    /// Propaganda, the Party Daily, the networks, the Data Administration.
    case propaganda
    /// The Plan Office, the economic ministries, the regional committees.
    case plan
    /// The Army Political Department, the garrison, the Joint Staff.
    case military
    /// Anything else: the heir's chair, foreign affairs, honorary posts.
    case other
}

/// How the player answered the probe.
enum RivalProbeAnswer: String, Codable {
    case defend
    case letRun
    case askPatron
}

/// One night's courting.
struct RivalCourtship: Codable, Equatable {
    var targetId: String
    var turn: Int
    /// Success chance in % (the clamp of 50 + (55 − stance) + ambition/10).
    var chance: Int
    var roll: Int
    var joined: Bool
    /// Whether the player saw it (watch or file on the rival or the target).
    var known: Bool
}

/// How the rival's challenge ended.
enum RivalStorylineEnding: String, Codable, CaseIterable {
    /// The rival fell: exposed by the player (or arrested, or otherwise out).
    case exposed
    /// The rival took the player's deal (cooptRival: a bound ally).
    case bound
    /// The plenum failed, lapsed or was called off, or the bloc broke.
    case sustained
    /// The plenum removed the player (the existing loss or heir path).
    case removed

    var title: String {
        switch self {
        case .exposed: return "Exposed"
        case .bound: return "Bound by a deal"
        case .sustained: return "Sustained"
        case .removed: return "Removed"
        }
    }
}

/// What a beat was.
enum RivalBeatKind: String, Codable {
    case speech
    case probeRan
    case courted
    case refused
    case defected
    case plenumCalled
    /// The night before the vote: the delegates are in the capital.
    case plenumEve
    case blocBroke
    case ending
}

/// One beat of the storyline, recorded with what the player could see.
struct RivalBeat: Codable, Equatable, Identifiable {
    /// Stable: "<kind>:<templateId or tag>:t<turn>".
    var id: String
    /// The turn (night) it happened.
    var turn: Int
    var kind: RivalBeatKind
    /// What happened, when known.
    var headline: String
    /// The line under it, when known.
    var detail: String
    /// Whether the player saw it; otherwise only `rumor` shows.
    var known: Bool
    /// What a rumor says when the beat was not seen.
    var rumor: String?
    /// The character the card shows (templateId).
    var faceId: String?
    /// 1–10, for the Morning's order.
    var importance: Int
}
