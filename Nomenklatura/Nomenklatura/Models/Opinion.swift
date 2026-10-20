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
///
/// - `beginFrame` pushes a snapshot of every principal's feeling term onto
///   `game.opinionFrameStack`, and records a principal's "where they
///   started" the first time it sees them.
/// - `endFrame` pops it and diffs it against the feelings now. A change of
///   at least `threshold` stance points becomes an `OpinionMemory` under the
///   frame's cause in `game.opinionBuffer`. The same change is added to the
///   parent frame's snapshot, so an enclosing frame never records it twice;
///   a change too small to record stays visible to the parent frame.
/// - Night frames fold: every night step's changes go into one memory per
///   character per turn, "Time and the apparatus".
/// - `flush` merges the buffer into `variables["opinion_memories"]`, keeping
///   the newest `memoriesKeptPerCharacter` per character.
///
/// Nothing here draws `game.rng`, and nothing records in the classic loop.
enum OpinionRecorder {
    /// `variables` key: the stored memories, `[templateId: [OpinionMemory]]`
    /// as JSON, oldest first.
    static let memoriesKey = "opinion_memories"
    /// `variables` key: each character's feeling term the first time the
    /// recorder saw them, `[templateId: Double]` as JSON.
    static let baselineKey = "opinion_baseline"
    /// Memories kept per character (the newest).
    static let memoriesKeptPerCharacter = 40
    /// The smallest change in stance points worth remembering.
    static let threshold = 0.25
    /// The folded night memory's label and cause id.
    static let nightLabel = "Time and the apparatus"
    static let nightCauseId = "night"

    private static let epsilon = 1e-9

    /// The cause every night step's memories fold into for one turn.
    static func nightCause(turn: Int) -> Cause {
        Cause(kind: .night, id: nightCauseId, label: nightLabel, actorId: nil, turn: turn)
    }

    /// A memory's id: "\(characterId)#\(turn)#\(cause.kind)#\(cause.id)".
    static func memoryId(characterId: String, cause: Cause) -> String {
        "\(characterId)#\(cause.turn)#\(cause.kind.rawValue)#\(cause.id)"
    }

    // MARK: Frames

    /// A frame opened: snapshot the principals' feeling terms.
    static func beginFrame(game: Game, cause: Cause) {
        guard game.isTodayLoop else { return }
        var snapshot: [String: Double] = [:]
        var baselines = storedBaselines(game)
        var sawNew = false
        // The principals, plus the character the cause concerns (an Agenda
        // presenter outside the ten), so every predicted stakeholder change
        // is also remembered.
        var subjects = watched(game)
        if let actorId = cause.actorId, !subjects.contains(where: { $0.templateId == actorId }),
           let actor = game.characters.first(where: { $0.templateId == actorId && $0.isAlive }) {
            subjects.append(actor)
        }
        for character in subjects where snapshot[character.templateId] == nil {
            let feeling = feelingTerm(of: character)
            snapshot[character.templateId] = feeling
            if baselines[character.templateId] == nil {
                baselines[character.templateId] = feeling
                sawNew = true
            }
        }
        if sawNew { writeBaselines(baselines, game: game) }
        game.opinionFrameStack.append(snapshot)
    }

    /// A frame closed: remember each principal whose feeling term moved.
    static func endFrame(game: Game, cause: Cause) {
        guard game.isTodayLoop, let snapshot = game.opinionFrameStack.popLast(), !snapshot.isEmpty else { return }
        let isNight = cause.kind == .night
        let recordedCause = isNight ? nightCause(turn: cause.turn) : cause
        var moved: [(templateId: String, delta: Double)] = []
        for character in characters(in: snapshot, game: game) {
            guard let before = snapshot[character.templateId] else { continue }
            let delta = feelingTerm(of: character) - before
            // Night steps fold whatever they change; the fold is held to the
            // threshold when it is read or flushed.
            let worthRecording = isNight ? abs(delta) > epsilon : abs(delta) >= threshold - epsilon
            guard worthRecording else { continue }
            remember(characterId: character.templateId, delta: delta, cause: recordedCause, game: game)
            moved.append((character.templateId, delta))
        }
        // The parent frame must not count again what this frame recorded.
        guard !moved.isEmpty, var parent = game.opinionFrameStack.popLast() else { return }
        for change in moved {
            if let before = parent[change.templateId] { parent[change.templateId] = before + change.delta }
        }
        game.opinionFrameStack.append(parent)
    }

    /// Write the recorded memories to `variables` (called wherever the
    /// causal ledger flushes: the outermost frame closing, a batch ending).
    static func flush(game: Game) {
        guard game.isTodayLoop, !game.opinionBuffer.isEmpty else { return }
        var store = storedMemories(game)
        for characterId in bufferedCharacterIds(game) {
            let merged = merge(stored: store[characterId] ?? [],
                               buffered: game.opinionBuffer.filter { $0.characterId == characterId })
            store[characterId] = merged.isEmpty ? nil : merged
        }
        game.opinionBuffer.removeAll()
        writeMemories(store, game: game)
    }

    // MARK: Reading

    /// One character's memories, stored and buffered, oldest first: merged by
    /// id, held to the threshold, the newest `memoriesKeptPerCharacter`.
    /// The same list `flush` will write.
    static func memories(of characterId: String, game: Game) -> [OpinionMemory] {
        let stored = storedMemories(game)[characterId] ?? []
        let buffered = game.opinionBuffer.filter { $0.characterId == characterId }
        if buffered.isEmpty { return stored }
        return merge(stored: stored, buffered: buffered)
    }

    /// Every character's memories (as `memories(of:)`), by templateId.
    static func allMemories(game: Game) -> [String: [OpinionMemory]] {
        var result = storedMemories(game)
        for characterId in bufferedCharacterIds(game) {
            let merged = memories(of: characterId, game: game)
            result[characterId] = merged.isEmpty ? nil : merged
        }
        return result
    }

    /// A character's feeling term the first time the recorder saw them, if
    /// it has.
    static func baseline(of characterId: String, game: Game) -> Double? {
        storedBaselines(game)[characterId]
    }

    /// Forget the decoded caches, so the next read decodes `variables`
    /// again. Tests use it to stand in for a reload.
    static func invalidateCaches() {
        memoryCache = nil
        baselineCache = nil
        watchCache = nil
    }

    // MARK: Internals

    /// Add a change to the buffer, folding it into a buffered memory with
    /// the same id.
    private static func remember(characterId: String, delta: Double, cause: Cause, game: Game) {
        let id = memoryId(characterId: characterId, cause: cause)
        if let index = game.opinionBuffer.firstIndex(where: { $0.id == id }) {
            game.opinionBuffer[index].stanceDelta += delta
        } else {
            game.opinionBuffer.append(OpinionMemory(id: id, characterId: characterId, turn: cause.turn,
                                                    stanceDelta: delta, cause: cause))
        }
    }

    /// The characters with buffered memories, sorted (the order only keys
    /// writes into a dictionary).
    private static func bufferedCharacterIds(_ game: Game) -> [String] {
        Set(game.opinionBuffer.map(\.characterId)).sorted()
    }

    /// Fold buffered memories into stored ones by id, drop what nets out
    /// below the threshold, order oldest first (by turn, then recording
    /// order) and keep the newest `memoriesKeptPerCharacter`.
    private static func merge(stored: [OpinionMemory], buffered: [OpinionMemory]) -> [OpinionMemory] {
        var list = stored
        for memory in buffered {
            if let index = list.firstIndex(where: { $0.id == memory.id }) {
                list[index].stanceDelta += memory.stanceDelta
            } else {
                list.append(memory)
            }
        }
        let ordered = list.enumerated()
            .filter { abs($0.element.stanceDelta) >= threshold - epsilon }
            .sorted { lhs, rhs in
                lhs.element.turn != rhs.element.turn ? lhs.element.turn < rhs.element.turn : lhs.offset < rhs.offset
            }
            .map(\.element)
        return Array(ordered.suffix(memoriesKeptPerCharacter))
    }

    /// The snapshot's characters in the cast's order: the watched principals
    /// first, then anyone the snapshot holds who has since left the list (a
    /// frame that spans a change of turn).
    private static func characters(in snapshot: [String: Double], game: Game) -> [GameCharacter] {
        var result: [GameCharacter] = []
        var seen = Set<String>()
        for character in watched(game) where snapshot[character.templateId] != nil && !seen.contains(character.templateId) {
            seen.insert(character.templateId)
            result.append(character)
        }
        guard seen.count < snapshot.count else { return result }
        for character in game.characters where snapshot[character.templateId] != nil && !seen.contains(character.templateId) {
            seen.insert(character.templateId)
            result.append(character)
        }
        return result
    }

    /// The principals the recorder watches, computed once a turn (keyed by
    /// the game, its id, the turn and the size of the cast).
    private static func watched(_ game: Game) -> [GameCharacter] {
        let castSize = game.characters.count
        if let cache = watchCache, cache.game === game, cache.gameId == game.id,
           cache.turn == game.turnNumber, cache.castSize == castSize {
            return cache.principals
        }
        let principals = game.todayPrincipals()
        watchCache = WatchCache(game: game, gameId: game.id, turn: game.turnNumber,
                                castSize: castSize, principals: principals)
        return principals
    }

    private static func storedMemories(_ game: Game) -> [String: [OpinionMemory]] {
        let raw = game.variables[memoriesKey]
        if let cache = memoryCache, cache.game === game, cache.raw == raw { return cache.value }
        var value: [String: [OpinionMemory]] = [:]
        if let raw, let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: [OpinionMemory]].self, from: data) {
            value = decoded
        }
        memoryCache = DecodedCache(game: game, raw: raw, value: value)
        return value
    }

    private static func writeMemories(_ store: [String: [OpinionMemory]], game: Game) {
        let raw = encode(store)
        game.variables[memoriesKey] = raw
        memoryCache = DecodedCache(game: game, raw: raw, value: store)
    }

    private static func storedBaselines(_ game: Game) -> [String: Double] {
        let raw = game.variables[baselineKey]
        if let cache = baselineCache, cache.game === game, cache.raw == raw { return cache.value }
        var value: [String: Double] = [:]
        if let raw, let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: Double].self, from: data) {
            value = decoded
        }
        baselineCache = DecodedCache(game: game, raw: raw, value: value)
        return value
    }

    private static func writeBaselines(_ baselines: [String: Double], game: Game) {
        let raw = encode(baselines)
        game.variables[baselineKey] = raw
        baselineCache = DecodedCache(game: game, raw: raw, value: baselines)
    }

    /// Stable bytes for stable saves.
    private static func encode<T: Encodable>(_ value: T) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(value) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// A decoded `variables` value, valid while the game and its raw JSON
    /// are the same.
    private struct DecodedCache<Value> {
        weak var game: Game?
        var raw: String?
        var value: Value
    }

    private struct WatchCache {
        weak var game: Game?
        var gameId: UUID
        var turn: Int
        var castSize: Int
        var principals: [GameCharacter]
    }

    private static var memoryCache: DecodedCache<[String: [OpinionMemory]]>?
    private static var baselineCache: DecodedCache<[String: Double]>?
    private static var watchCache: WatchCache?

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
