//
//  DynamicEvent.swift
//  Nomenklatura
//
//  Dynamic events that make NPCs feel alive and consequences visible
//

import Foundation

// MARK: - Dynamic Event Model

struct DynamicEvent: Codable, Identifiable {
    var id: UUID = UUID()
    var eventType: DynamicEventType
    var priority: EventPriority

    // Content
    var title: String
    var briefText: String
    var detailedText: String?
    var flavorText: String?

    // Source character (if character-initiated)
    var initiatingCharacterId: UUID?
    var initiatingCharacterName: String?
    var relatedCharacterIds: [UUID]?

    // Timing
    var turnGenerated: Int
    var expiresOnTurn: Int?
    var isUrgent: Bool

    // Response options (nil = simple acknowledge)
    var responseOptions: [EventResponse]?

    // For consequence callbacks - links to original decision
    var linkedDecisionId: String?
    var linkedTurnNumber: Int?
    var callbackFlag: String?  // Flag to mark this callback as resolved

    // Control state (design §7.4.4, §8.1.2): the response a dismissal or a
    // nil strategy applies, and the Desk files attached to a climax.
    var defaultResponseId: String? = nil
    var attachmentIds: [String]? = nil

    // Visual styling hints
    var iconName: String?
    var accentColor: String?
}

// MARK: - Event Types

enum DynamicEventType: String, Codable {
    case characterMessage      // NPC reaches out informally
    case characterSummons      // NPC demands a meeting
    case consequenceCallback   // Past decision resurfaces
    case urgentInterruption    // Crisis breaks routine
    case ambientTension        // Foreshadowing, no action needed
    case rivalAction           // Rival makes a move against you
    case patronDirective       // Patron gives orders or warnings
    case networkIntel          // Contacts share information
    case allyRequest           // Ally asks for help
    case worldNews             // External events affecting player
    case institutionalChange   // SC decisions, leadership changes

    var displayName: String {
        switch self {
        case .characterMessage: return "Message"
        case .characterSummons: return "Summons"
        case .consequenceCallback: return "Consequences"
        case .urgentInterruption: return "Urgent"
        case .ambientTension: return "Whispers"
        case .rivalAction: return "Rival Move"
        case .patronDirective: return "From Your Ally"
        case .networkIntel: return "Intelligence"
        case .allyRequest: return "Request"
        case .worldNews: return "News"
        case .institutionalChange: return "Official Notice"
        }
    }

    var defaultIcon: String {
        switch self {
        case .characterMessage: return "envelope.fill"
        case .characterSummons: return "bell.fill"
        case .consequenceCallback: return "arrow.uturn.backward.circle.fill"
        case .urgentInterruption: return "exclamationmark.triangle.fill"
        case .ambientTension: return "eye.fill"
        case .rivalAction: return "bolt.fill"
        case .patronDirective: return "hand.raised.fill"
        case .networkIntel: return "antenna.radiowaves.left.and.right"
        case .allyRequest: return "person.fill.questionmark"
        case .worldNews: return "newspaper.fill"
        case .institutionalChange: return "building.columns.fill"
        }
    }

    var requiresResponse: Bool {
        switch self {
        case .ambientTension, .worldNews, .institutionalChange:
            return false
        default:
            return true
        }
    }

    /// Minimum position index for this event type
    /// Ensures events are appropriate for player's rank
    var minimumPositionIndex: Int {
        switch self {
        case .ambientTension, .worldNews:
            return 0  // Anyone can hear whispers and news
        case .characterMessage:
            return 1  // Basic NPC contact from Junior level
        case .networkIntel:
            return 2  // Need some network to receive intel
        case .allyRequest:
            return 2  // Need to be established enough to have real allies
        case .rivalAction:
            return 2  // Rivals only target those with something to lose
        case .patronDirective:
            return 1  // Patrons guide even junior members
        case .characterSummons:
            return 2  // Formal summons for those with some standing
        case .consequenceCallback:
            return 0  // Consequences can hit anyone
        case .urgentInterruption:
            return 3  // Major crises only reach those with authority
        case .institutionalChange:
            return 5  // SC-level changes for senior officials
        }
    }

    /// Maximum position index (nil = no max)
    /// Prevents trivial events for senior officials
    var maximumPositionIndex: Int? {
        switch self {
        case .ambientTension:
            return 5  // Senior officials get direct reports, not whispers
        default:
            return nil
        }
    }

    /// Check if this event type is appropriate for given position
    /// Note: Player starts as General Secretary (position 8), so position gates
    /// are effectively bypassed. The minimum/maximum fields are preserved for NPC use.
    func isAppropriate(forPositionIndex index: Int) -> Bool {
        // General Secretary (position 8) sees all event types
        if index >= 8 { return true }

        if index < minimumPositionIndex {
            return false
        }
        if let max = maximumPositionIndex, index > max {
            return false
        }
        return true
    }
}

// MARK: - Event Priority

enum EventPriority: Int, Codable, Comparable, Sendable {
    case background = 0       // Can be missed, lowest priority
    case normal = 1           // Shows when there's room
    case elevated = 2         // Shows soon
    case urgent = 3           // Shows this turn
    case critical = 4         // Interrupts current flow immediately

    nonisolated static func < (lhs: EventPriority, rhs: EventPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var cooldownTurns: Int {
        switch self {
        case .background: return 3
        case .normal: return 2
        case .elevated: return 2
        case .urgent: return 1
        case .critical: return 0
        }
    }
}

// MARK: - Event Response

struct EventResponse: Codable, Identifiable {
    var id: String
    var text: String
    var shortText: String?  // For button label
    var effects: [String: Int]
    var riskLevel: RiskLevel?
    var followUpHint: String?
    var setsFlag: String?
    var removesFlag: String?

    enum RiskLevel: String, Codable {
        case low
        case medium
        case high

        var color: String {
            switch self {
            case .low: return "statHigh"
            case .medium: return "statMedium"
            case .high: return "statLow"
            }
        }
    }
}

// MARK: - Character Action Types (for agency system)

enum CharacterActionType: String, Codable {
    // Patron actions
    case patronWarning
    case patronOpportunity
    case patronDirective
    case patronSummons

    // Rival actions
    case rivalProbe
    case rivalAttack
    case rivalThreat
    case rivalScheme

    // Ally actions
    case allyIntel
    case allyRequest
    case allyWarning

    // Network actions
    case contactIntel
    case contactRequest
}
