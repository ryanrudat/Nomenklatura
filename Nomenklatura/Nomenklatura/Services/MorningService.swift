//
//  MorningService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): the Morning, "Since last quarter"
//  (CORE_LOOP_REDESIGN.md §2 beat 1). Each card names who or what, what
//  changed, and because of what.
//
//  The cards, for the night just past (turn − 1):
//  - the night's biggest causes from the causal ledger, grouped by label
//    ("The economy: Treasury −3, Stability +1"). The day's own answers and
//    moves are left out: the player saw them land. Consequences are left
//    out too: their events carry better text (next);
//  - consequence events, with their summary as the because line;
//  - rival moves the night brought, which are always on the table;
//  - the storyline's cards.
//  On turn 1, one welcome card in Sasha's voice sets up the patron and the
//  rival by name.
//
//  Cards sort by (importance desc, turn desc, id). Reads only; no RNG.
//

import Foundation

@MainActor
enum MorningService {
    static let maxCards = 6
    /// The ledger's biggest causes the Morning shows.
    static let maxLedgerCards = 4

    static func cards(game: Game) -> [MorningCard] {
        guard game.isTodayLoop else { return [] }
        var cards: [MorningCard] = []
        if game.turnNumber <= 1 {
            cards.append(welcomeCard(game: game))
        } else {
            let night = game.turnNumber - 1
            cards += ledgerCards(game: game, turn: night)
            cards += consequenceCards(game: game, turn: night)
            cards += rivalMoveCards(game: game, turn: night)
            cards += successionCards(game: game, turn: night)
            // The Party's honors for the reign that closed, and what they did to the heir's start.
            cards += LegacyService.morningCards(game: game, night: night)
            // A Congress that set the two-term convention aside.
            cards += TermLimitService.morningCards(game: game, night: night)
            // The Committee's verdicts on laws, and what a change has coming due.
            cards += LawDeskService.morningCards(game: game, night: night)
        }
        // The Party's calendar: what met last night, and what meets tonight.
        cards += PartyCalendarService.morningCards(game: game, night: game.turnNumber - 1)
        cards += StorylineService.shared.morningCards(game: game)
        cards += lossCards(game: game)
        return Array(sorted(cards).prefix(maxCards))
    }

    // MARK: What could end it

    /// One card for each loss the engine checks that is close
    /// (`LossWatch.reported`), on every Morning it stays close: the warning
    /// pillar 4 promises, in the numbers the engine compares.
    static func lossCards(game: Game) -> [MorningCard] {
        LossWatch.reported(game: game).map { warning in
            MorningCard(
                id: "loss:\(warning.id)",
                faceId: nil,
                faceLabel: warning.faceLabel,
                headline: warning.headline,
                because: warning.detail,
                changes: [:],
                importance: warning.danger >= 85 ? 10 : 9,
                turn: game.turnNumber
            )
        }
    }

    static func sorted(_ cards: [MorningCard]) -> [MorningCard] {
        cards.sorted { lhs, rhs in
            if lhs.importance != rhs.importance { return lhs.importance > rhs.importance }
            if lhs.turn != rhs.turn { return lhs.turn > rhs.turn }
            return lhs.id < rhs.id
        }
    }

    // MARK: Turn 1

    static func welcomeCard(game: Game) -> MorningCard {
        func named(_ character: GameCharacter?) -> String? {
            guard let character else { return nil }
            if let title = character.title, !title.isEmpty { return "\(title) \(character.name)" }
            return character.name
        }
        let patron = named(game.patron).map { "\($0) championed you on the Standing Committee and expects loyalty." }
            ?? "The elders who championed you expect loyalty."
        let rival = named(game.primaryRival).map { "\($0) believes the chair was stolen and is already counting allies." }
            ?? "Someone on the Committee believes the chair was stolen."
        return MorningCard(
            id: "welcome",
            faceId: nil,
            faceLabel: "Sasha",
            headline: "Your first morning in the chair, Comrade Chairman.",
            because: "Sasha: “\(patron) \(rival) Watch both.”",
            changes: [:],
            importance: 10,
            turn: game.turnNumber
        )
    }

    // MARK: The ledger

    /// Causes the Morning reports: what happened while the Chairman slept.
    static func isNightCause(_ kind: CauseKind) -> Bool {
        switch kind {
        case .night, .rivalMove, .storyline, .board: return true
        case .decision, .move, .event, .consequence, .other: return false
        }
    }

    static func ledgerCards(game: Game, turn: Int) -> [MorningCard] {
        // Group by label, in the order each label first appears.
        var labels: [String] = []
        var changes: [String: [String: Int]] = [:]
        var kinds: [String: CauseKind] = [:]
        var actors: [String: Set<String>] = [:]
        for (cause, delta) in game.causalLedger.changesByCause(turn: turn) where isNightCause(cause.kind) {
            if changes[cause.label] == nil {
                labels.append(cause.label)
                kinds[cause.label] = cause.kind
            }
            for (stat, value) in delta {
                changes[cause.label, default: [:]][stat, default: 0] += value
            }
            if let actor = cause.actorId { actors[cause.label, default: []].insert(actor) }
        }

        let groups = labels.compactMap { label -> (label: String, changes: [String: Int], size: Int)? in
            let net = (changes[label] ?? [:]).filter { $0.value != 0 }
            guard !net.isEmpty else { return nil }
            return (label, net, net.values.reduce(0) { $0 + abs($1) })
        }
        let biggest = groups.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.size != rhs.element.size { return lhs.element.size > rhs.element.size }
                return lhs.offset < rhs.offset
            }
            .prefix(maxLedgerCards)
            .map(\.element)

        return biggest.map { group in
            let actorSet = actors[group.label] ?? []
            return MorningCard(
                id: "ledger:\(turn):\(group.label)",
                faceId: actorSet.count == 1 ? actorSet.first : nil,
                faceLabel: group.label,
                headline: StatDescriptions.changeList(group.changes),
                because: because(label: group.label, kind: kinds[group.label] ?? .night),
                changes: group.changes,
                importance: max(2, min(8, 2 + group.size / 2)),
                turn: turn
            )
        }
    }

    /// The because line of a ledger card. The card's kicker already names the
    /// cause, so this line says when and whose doing it was.
    static func because(label: String, kind: CauseKind) -> String {
        if label.hasPrefix("You ") { return "Your decision, last quarter." }
        switch kind {
        case .night:
            // Night labels are step names ("The economy", "Rivals and plots",
            // "The Grid"): lower the first word only.
            let subject = label.hasPrefix("The ") ? "the " + label.dropFirst(4)
                : label.prefix(1).lowercased() + label.dropFirst()
            return "Because of \(subject), overnight."
        default:
            return "Because of \(label)."
        }
    }

    // MARK: Consequences

    static func consequenceCards(game: Game, turn: Int) -> [MorningCard] {
        let events = game.events
            .filter { $0.turnNumber == turn && $0.isConsequence }
            .sorted { lhs, rhs in
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                return lhs.summary < rhs.summary
            }
        return events.enumerated().map { index, event in
            MorningCard(
                id: "consequence:\(turn):\(index)",
                faceId: nil,
                faceLabel: "The Record",
                headline: event.consequenceNote ?? "An earlier decision returns",
                because: event.summary,
                changes: [:],
                importance: max(1, min(10, event.importance)),
                turn: turn
            )
        }
    }

    // MARK: Succession

    /// The line passed overnight: who holds the chair now, whose reign
    /// closed, and what the heir inherited.
    static func successionCards(game: Game, turn: Int) -> [MorningCard] {
        guard let succession = SuccessionHandoverService.shared.succession(onTurn: turn, game: game) else { return [] }
        let heir = succession.heirName
        let fallen = succession.fallen
        let reign = fallen.turnsRuled == 1 ? "1 quarter" : "\(fallen.turnsRuled) quarters"
        let causeId = Game.successionCauseId(turn: turn)
        let changes = game.causalLedger.changesByCause(turn: turn)
            .filter { $0.cause.id == causeId }
            .reduce(into: [String: Int]()) { total, entry in
                for (stat, delta) in entry.changes { total[stat, default: 0] += delta }
            }
            .filter { $0.value != 0 }
        return [MorningCard(
            id: "succession:\(turn)",
            faceId: game.characters.first { $0.name == heir }?.templateId,
            faceLabel: "The succession",
            headline: "\(heir) takes the chair",
            because: "\(fallen.name)'s reign ends after \(reign). You play on as \(heir).",
            changes: changes,
            importance: 10,
            turn: turn
        )]
    }

    // MARK: Rival moves

    static func rivalMoveCards(game: Game, turn: Int) -> [MorningCard] {
        game.activeRivalMoves
            .filter { $0.createdTurn == turn && !$0.resolution.isResolved }
            .enumerated()
            .map { index, move in
                let rival = game.characters.first { $0.id == move.rivalCharacterId }
                let left = max(0, move.deadlineTurn - game.turnNumber)
                let deadline: String
                switch left {
                case 0: deadline = "Answer it this quarter."
                case 1: deadline = "Answer it by next quarter."
                default: deadline = "Answer it within \(left + 1) quarters."
                }
                return MorningCard(
                    id: "rivalmove:\(turn):\(index)",
                    faceId: rival?.templateId,
                    faceLabel: move.rivalName,
                    headline: move.headline,
                    because: "\(move.rivalName) moved overnight. \(deadline)",
                    changes: [:],
                    importance: 8,
                    turn: turn
                )
            }
    }
}
