//
//  Opinion.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: "characters remember" (CORE_LOOP_REDESIGN.md §4).
//  Owned by lane B (People). The skeleton fixes the types and the recorder's
//  hooks; lane B implements the recorder and the breakdown.
//
//  The opinion a character holds of the player IS
//  `NomenklaturaService.stanceScore`, so what People shows and how the
//  Committee and the Central Committee vote always agree. Its breakdown is
//  the structural terms (faction, client, rival, ambition, loyalty), plus the
//  remembered changes, plus an "older history" remainder, summing exactly.
//
//  Memories are recorded by snapshot diff, not by rewiring the writers. When a
//  cause frame opens (Cause.swift), each principal's feeling term F is
//  snapshotted; when it closes, any change in F is remembered with that
//  cause. Existing code that writes disposition, gratitude, fear or grudge
//  needs no change, nothing is counted twice, and `CharacterMemory` (read by
//  NPC decision code) is never written. Night steps fold into one line per
//  character, "Time and the apparatus".
//

import Foundation

/// A change in how a character sees the player, remembered with its cause.
struct OpinionMemory: Codable, Equatable, Identifiable {
    /// "\(characterId)#\(turn)#\(cause.kind)#\(cause.id)".
    var id: String
    /// The character's templateId.
    var characterId: String
    var turn: Int
    /// The change in the character's stance toward the player, in
    /// stanceScore points (unrounded).
    var stanceDelta: Double
    var cause: Cause
}

/// One line of an opinion breakdown.
enum OpinionLineKind: String, Codable {
    case structural     // faction, client, rival, ambition, loyalty, baseline
    case memory         // a remembered change, with its cause
    case remainder      // "Older history": what no memory explains
}

struct OpinionLine: Identifiable, Equatable {
    var id: String
    var label: String
    var value: Int
    var kind: OpinionLineKind
    var turn: Int?
}

/// stanceScore's bands (NomenklaturaService): ≥55 with you, ≤45 against.
enum OpinionBand: String, Equatable {
    case with
    case undecided
    case against

    init(score: Int) {
        if score >= 55 { self = .with } else if score <= 45 { self = .against } else { self = .undecided }
    }

    var label: String {
        switch self {
        case .with: return "With you"
        case .undecided: return "Undecided"
        case .against: return "Against you"
        }
    }
}

/// A character's opinion of the player with every reason for it. The lines'
/// values sum to `score` exactly.
struct OpinionBreakdown: Equatable {
    var characterId: String
    var score: Int
    var band: OpinionBand
    var lines: [OpinionLine]
}

/// The snapshot-diff recorder, bracketed by every cause frame in the new loop.
enum OpinionRecorder {
    /// A frame opened: snapshot the principals' feeling terms.
    static func beginFrame(game: Game, cause: Cause) {
        // Lane B implements.
    }

    /// A frame closed: remember each principal whose feeling term moved.
    static func endFrame(game: Game, cause: Cause) {
        // Lane B implements.
    }

    /// Write the recorded memories to `variables` (called wherever the
    /// causal ledger flushes: the outermost frame closing, a batch ending).
    static func flush(game: Game) {
        // Lane B implements.
    }

    /// The part of stanceScore that feelings move:
    /// F = (disposition − 50)/2 + gratitude/2 + fear/4 − grudge/3, where
    /// grudge is `grudgeMagnitude`.
    static func feelingTerm(of character: GameCharacter) -> Double {
        Double(character.disposition - 50) / 2
            + Double(character.gratitudeLevel) / 2
            + Double(character.fearLevel) / 4
            - Double(character.grudgeMagnitude) / 3
    }

    /// The stance points a change in the four feeling stocks is worth (for
    /// an Agenda option's predicted stakeholder effects). `grudge` is the
    /// change in grudge magnitude (positive = a deeper grudge).
    static func stanceDelta(disposition: Int = 0, gratitude: Int = 0, fear: Int = 0, grudge: Int = 0) -> Double {
        Double(disposition) / 2 + Double(gratitude) / 2 + Double(fear) / 4 - Double(grudge) / 3
    }
}
