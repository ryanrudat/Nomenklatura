//
//  Move.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: moves, two Hours a turn spent on people
//  (CORE_LOOP_REDESIGN.md §2 beat 3, §1.1). Fixed by the skeleton; lane C
//  (MoveService) implements them, lanes B, D and E read them.
//
//  A move is something the Chairman does to a person: meet, reward, pull
//  their Grid file, put them under camera watch, warn, expose, or (for the
//  rival) offer a deal. Each names the organ that carries it out and that
//  organ's head, whose loyalty to the player sets the odds. Each costs one
//  Hour (`actionPoints` in the new loop) and runs inside its own cause.
//

import Foundation

enum MoveKind: String, Codable, CaseIterable {
    case meet
    case reward
    case pullFile
    case watch
    case warn
    case expose
    case offerDeal

    /// The verb on the button.
    var title: String {
        switch self {
        case .meet: return "Meet"
        case .reward: return "Reward"
        case .pullFile: return "Pull their file"
        case .watch: return "Put under watch"
        case .warn: return "Warn"
        case .expose: return "Expose"
        case .offerDeal: return "Offer a deal"
        }
    }
}

/// One move the player could make now, priced and with its odds. Building
/// the list draws no RNG.
struct MoveOption: Identifiable, Equatable {
    var kind: MoveKind
    /// The target's templateId.
    var targetId: String
    var title: String
    /// What it does and what it risks, in a sentence.
    var detail: String
    /// Hours it costs (1 for every move in the slice).
    var hours: Int
    /// Treasury it costs, if any.
    var treasury: Int
    /// Odds of success in %, when it can fail.
    var odds: Int?
    /// The organ that carries it out ("State Security", "The Data Administration").
    var organ: String?
    /// That organ's head (templateId), whose loyalty sets the odds.
    var organHeadId: String?
    var isAvailable: Bool
    /// Why not, when unavailable ("No Hours left", "Needs evidence").
    var unavailableReason: String?

    var id: String { "\(kind.rawValue):\(targetId)" }
}

/// What a move did.
struct MoveResult: Equatable {
    var kind: MoveKind
    var targetId: String
    var succeeded: Bool
    var headline: String
    var detail: String
}

// MARK: - What the player knows (shared by moves, People and the storyline)

extension Game {
    private static func watchKey(_ templateId: String) -> String { "today_watch_\(templateId)" }
    private static func fileKey(_ templateId: String) -> String { "today_file_\(templateId)" }

    /// Whether a character is under the player's watch this turn (their
    /// moves and schemes show as known, not rumored).
    func isWatched(_ templateId: String) -> Bool {
        intVariable(Self.watchKey(templateId)) >= turnNumber
    }

    /// Put a character under watch through `untilTurn` (inclusive).
    func setWatched(_ templateId: String, untilTurn: Int) {
        setIntVariable(Self.watchKey(templateId), max(untilTurn, intVariable(Self.watchKey(templateId))))
    }

    /// The turn the player last pulled this character's file, or nil.
    func filePulledTurn(_ templateId: String) -> Int? {
        let turn = intVariable(Self.fileKey(templateId))
        return turn > 0 ? turn : nil
    }

    /// Record that the player pulled this character's file (their want and
    /// their scheme's stage are known from now on).
    func markFilePulled(_ templateId: String) {
        setIntVariable(Self.fileKey(templateId), turnNumber)
    }

    /// Whether the player can see this character's moves and scheme: under
    /// watch now, or their file pulled.
    func knowsIntentions(of templateId: String) -> Bool {
        isWatched(templateId) || filePulledTurn(templateId) != nil
    }
}
