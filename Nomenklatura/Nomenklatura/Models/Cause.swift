//
//  Cause.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: "you see the chain" (CORE_LOOP_REDESIGN.md §5).
//  Every stat change in the new loop is recorded under the cause it happened
//  inside: the decision, the move, the storyline beat, the night's step.
//
//  How it works:
//  - Code that acts on the game wraps the work in `game.withCause(cause) { … }`.
//    The causes form a stack; the innermost wins.
//  - `Game.applyStat` (the one choke point for scalar stats, about 430 call
//    sites, none changed) calls `recordStatChange` with the clamped change
//    under the canonical key.
//  - A stat written directly, past `applyStat` (the society step sets the
//    public number, the economy its output), is caught by snapshot diff: what
//    moved inside a frame beyond what `applyStat` recorded there is recorded
//    under that frame's cause when it closes (`DirectWriteRecorder`).
//  - Changes buffer in transient memory and flush to
//    `variables["causal_ledger"]` when the outermost cause closes, or once at
//    the end of a batch (the night). The ledger keeps 8 turns.
//  - Each frame also brackets the opinion recorder (`OpinionRecorder`): the
//    principals' feelings are snapshotted when a frame opens and diffed when
//    it closes, so a change in how someone sees the player is remembered with
//    its cause (Opinion.swift).
//  - Nothing here draws `game.rng`, and nothing records in the classic loop.
//  - Reading (the Morning, the fronts): `CausalLedger.topCauses(turn:limit:)`,
//    `changes(stat:turns:)`, `totals(turn:)`, and `Game.attributedShare(turn:)`.
//  - The causes the existing engines open (a consequence, a rival's move or
//    counter, a board move, an event answer, a Committee item, a crisis
//    response) are built by the `Cause` factories at the end of this file;
//    the night's step labels are in StepCauseLabels.swift.
//

import Foundation

/// What kind of thing caused a change.
nonisolated enum CauseKind: String, Codable, Hashable, Sendable {
    case decision       // an Agenda answer (scenario, document, storyline issue)
    case move           // one of the player's moves (an Hour)
    case storyline      // a storyline beat
    case rivalMove      // a rival's move or the player's counter to it
    case board          // an appointment, dismissal or other board move
    case consequence    // a delayed consequence landing
    case event          // a dynamic event's answer
    case night          // a night pipeline step ("The economy", "Society")
    case other          // nothing on the stack
}

/// Why something changed.
nonisolated struct Cause: Codable, Hashable, Sendable {
    var kind: CauseKind
    /// A stable key: the decision event's id, a move id, a beat id, a step name.
    var id: String
    /// Player-facing: "You defended Stennar", "The economy", "Kirane's speech".
    var label: String
    /// The character it concerns, by templateId (stable across saves), if any.
    var actorId: String?
    /// The turn it happened on.
    var turn: Int

    /// The bucket for changes made with nothing on the stack.
    static func unattributed(turn: Int) -> Cause {
        Cause(kind: .other, id: "unattributed", label: "Other", actorId: nil, turn: turn)
    }
}

/// One stat's change under one cause in one turn.
nonisolated struct CausalEntry: Codable, Equatable, Sendable {
    var turn: Int
    var stat: String
    var delta: Int
    var cause: Cause
}

/// The record of what changed and why, for the last few turns.
nonisolated struct CausalLedger: Codable, Equatable, Sendable {
    var entries: [CausalEntry] = []

    static let turnsKept = 8

    /// Add a change, merging it into an existing entry for the same turn,
    /// stat and cause.
    mutating func add(turn: Int, stat: String, delta: Int, cause: Cause) {
        guard delta != 0 else { return }
        if let index = entries.firstIndex(where: { $0.turn == turn && $0.stat == stat && $0.cause == cause }) {
            entries[index].delta += delta
            if entries[index].delta == 0 { entries.remove(at: index) }
        } else {
            entries.append(CausalEntry(turn: turn, stat: stat, delta: delta, cause: cause))
        }
    }

    /// Add many changes at once, with the same merging as `add`, in one pass
    /// (the night buffers a few hundred changes; `add` searches the whole
    /// ledger for each). The result equals adding them one at a time, except
    /// that an entry netted to zero and then moved again keeps its first
    /// position rather than moving to the end.
    mutating func add(contentsOf changes: [CausalEntry]) {
        guard !changes.isEmpty else { return }
        struct Key: Hashable { let turn: Int; let stat: String; let cause: Cause }
        let turns = Set(changes.map(\.turn))
        var index: [Key: Int] = [:]
        for (position, entry) in entries.enumerated() where turns.contains(entry.turn) {
            index[Key(turn: entry.turn, stat: entry.stat, cause: entry.cause)] = position
        }
        for change in changes where change.delta != 0 {
            let key = Key(turn: change.turn, stat: change.stat, cause: change.cause)
            if let position = index[key] {
                entries[position].delta += change.delta
            } else {
                index[key] = entries.count
                entries.append(change)
            }
        }
        entries.removeAll { $0.delta == 0 }
    }

    /// Drop entries older than `turnsKept` turns before `currentTurn`.
    mutating func prune(currentTurn: Int) {
        let oldest = currentTurn - Self.turnsKept + 1
        entries.removeAll { $0.turn < oldest }
    }

    /// Entries for one turn, in recording order.
    func entries(turn: Int) -> [CausalEntry] {
        entries.filter { $0.turn == turn }
    }

    /// Entries for one stat over the kept turns, in recording order.
    func entries(stat: String) -> [CausalEntry] {
        entries.filter { $0.stat == stat }
    }

    /// One turn's changes grouped by cause, in the order each cause first
    /// appears: what each cause changed.
    func changesByCause(turn: Int) -> [(cause: Cause, changes: [String: Int])] {
        var order: [Cause] = []
        var grouped: [Cause: [String: Int]] = [:]
        for entry in entries where entry.turn == turn {
            if grouped[entry.cause] == nil { order.append(entry.cause) }
            grouped[entry.cause, default: [:]][entry.stat, default: 0] += entry.delta
        }
        return order.map { ($0, grouped[$0] ?? [:]) }
    }
}

extension Game {
    static let causalLedgerKey = "causal_ledger"

    /// The cause the next stat change belongs to: the innermost open frame.
    var currentCause: Cause? { causeStack.last }

    /// Run `body` with `cause` as the innermost cause.
    @MainActor
    @discardableResult
    func withCause<T>(_ cause: Cause, _ body: () throws -> T) rethrows -> T {
        pushCause(cause)
        defer { popCause() }
        return try body()
    }

    /// Open a cause frame. Pair every push with a `popCause()`.
    @MainActor
    func pushCause(_ cause: Cause) {
        causeStack.append(cause)
        guard isTodayLoop else { return }
        DirectWriteRecorder.beginFrame(game: self)
        OpinionRecorder.beginFrame(game: self, cause: cause)
    }

    /// Close the innermost cause frame. When the stack empties outside a
    /// batch, the buffered changes are written to the ledger.
    @MainActor
    func popCause() {
        guard let cause = causeStack.popLast() else { return }
        guard isTodayLoop else { return }
        DirectWriteRecorder.endFrame(game: self, cause: cause)
        OpinionRecorder.endFrame(game: self, cause: cause)
        if causeStack.isEmpty && causeBatchDepth == 0 {
            flushCausalLedger()
            OpinionRecorder.flush(game: self)
        }
    }

    /// Hold flushes until `endCauseBatch()` (the night pipeline: one write,
    /// not one per step).
    func beginCauseBatch() {
        causeBatchDepth += 1
    }

    /// End a batch; the outermost end flushes.
    @MainActor
    func endCauseBatch() {
        causeBatchDepth = max(0, causeBatchDepth - 1)
        if causeBatchDepth == 0 && causeStack.isEmpty {
            flushCausalLedger()
            if isTodayLoop { OpinionRecorder.flush(game: self) }
        }
    }

    /// Called by `applyStat` with the clamped change under the canonical key.
    func recordStatChange(stat: String, delta: Int) {
        guard delta != 0, isTodayLoop else { return }
        let cause = currentCause ?? .unattributed(turn: turnNumber)
        causalBuffer.append(CausalEntry(turn: turnNumber, stat: stat, delta: delta, cause: cause))
        if causeStack.isEmpty && causeBatchDepth == 0 {
            flushCausalLedger()
        }
    }

    /// The ledger with any buffered changes folded in.
    var causalLedger: CausalLedger {
        var ledger = storedCausalLedger
        ledger.add(contentsOf: causalBuffer)
        return ledger
    }

    /// Write the buffered changes to `variables`, pruned to the kept turns.
    /// Never mid-frame: while a cause is open the write waits for the
    /// outermost close (the direct-write recorder counts on the buffer).
    func flushCausalLedger() {
        guard !causalBuffer.isEmpty, causeStack.isEmpty else { return }
        var ledger = storedCausalLedger
        ledger.add(contentsOf: causalBuffer)
        causalBuffer.removeAll()
        ledger.prune(currentTurn: turnNumber)
        // Sorted keys: the same ledger is always saved as the same bytes.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(ledger), let json = String(data: data, encoding: .utf8) {
            variables[Self.causalLedgerKey] = json
        }
        causalLedgerCache = ledger
    }

    /// The ledger as last written (decoded once and cached).
    private var storedCausalLedger: CausalLedger {
        if let cached = causalLedgerCache { return cached }
        guard let json = variables[Self.causalLedgerKey], let data = json.data(using: .utf8),
              let ledger = try? JSONDecoder().decode(CausalLedger.self, from: data) else {
            return CausalLedger()
        }
        causalLedgerCache = ledger
        return ledger
    }

    /// Forget every recorded change: for a game's opening, whose setup (the
    /// faction's bonuses, the settled economy) is not news to a first Morning.
    func discardCausalLedger() {
        causalBuffer.removeAll()
        causalLedgerCache = nil
        variables[Self.causalLedgerKey] = nil
    }
}

// MARK: - Writes that bypass applyStat

extension Game {
    /// Every stat `applyStat` moves, in a fixed (sorted) order.
    static let ledgerStatKeys: [String] = [
        "coalitionStrength", "corruptionEvidence", "eliteLoyalty", "foodSupply", "gdpIndex",
        "industrialOutput", "internationalStanding", "militaryLoyalty", "militaryReadiness", "network",
        "patronFavor", "personalWealth", "popularSupport", "reputationCompetent", "reputationCunning",
        "reputationLoyal", "reputationRuthless", "resistanceAccumulation", "rivalThreat", "stability",
        "standing", "treasury", "wealthVisibility", "worldTension",
    ]

    /// Their values now, in `ledgerStatKeys` order.
    func ledgerStatValues() -> [Int] {
        [coalitionStrength, corruptionEvidence, eliteLoyalty, foodSupply, gdpIndex,
         industrialOutput, internationalStanding, militaryLoyalty, militaryReadiness, network,
         patronFavor, personalWealth, popularSupport, reputationCompetent, reputationCunning,
         reputationLoyal, reputationRuthless, resistanceAccumulation, rivalThreat, stability,
         standing, treasury, wealthVisibility, worldTension]
    }
}

/// Some engines write a stat directly (`game.popularSupport = …`), past
/// `applyStat`: the society step sets the public number, the economy its
/// output. So that the ledger still explains the movement, each frame
/// snapshots the stats when it opens; when it closes, whatever moved beyond
/// what `applyStat` recorded inside the frame (nested frames included) is
/// recorded under the frame's own cause. Nothing is counted twice, and a
/// write outside every frame is not seen at all.
///
/// The snapshots live here, keyed by the game, because Game's transient
/// fields are fixed by the skeleton; a stack is rebuilt whenever its first
/// frame opens, so nothing stale survives a game.
@MainActor
enum DirectWriteRecorder {
    private struct Frame {
        let values: [Int]
        let bufferStart: Int
    }

    private static var frames: [ObjectIdentifier: [Frame]] = [:]

    /// A frame opened (it is already on `causeStack`).
    static func beginFrame(game: Game) {
        let key = ObjectIdentifier(game)
        if game.causeStack.count == 1 { frames[key] = [] }
        frames[key, default: []].append(Frame(values: game.ledgerStatValues(), bufferStart: game.causalBuffer.count))
    }

    /// A frame closed (already popped): record what moved past `applyStat`.
    static func endFrame(game: Game, cause: Cause) {
        let key = ObjectIdentifier(game)
        guard var stack = frames[key], let frame = stack.popLast() else { return }
        frames[key] = stack.isEmpty ? nil : stack
        guard frame.bufferStart <= game.causalBuffer.count else { return }
        var recorded: [String: Int] = [:]
        for entry in game.causalBuffer[frame.bufferStart...] {
            recorded[entry.stat, default: 0] += entry.delta
        }
        let now = game.ledgerStatValues()
        for (index, stat) in Game.ledgerStatKeys.enumerated() {
            let unrecorded = (now[index] - frame.values[index]) - (recorded[stat] ?? 0)
            if unrecorded != 0 {
                game.causalBuffer.append(CausalEntry(turn: game.turnNumber, stat: stat, delta: unrecorded, cause: cause))
            }
        }
    }
}

// MARK: - Reading the ledger (the Morning and the fronts)

/// One cause's changes in one turn, and their total size.
nonisolated struct CauseTotal: Equatable, Sendable {
    var cause: Cause
    /// Canonical stat key → net change under the cause (no zeros).
    var changes: [String: Int]
    /// The sum of |change| over the stats.
    var magnitude: Int
}

extension CausalLedger {
    /// The cause a change is read under. With `mergingNight`, the night steps
    /// that share a label ("The economy" is three steps) read as one cause,
    /// id "night:<label>"; every other cause reads as itself.
    static func readingCause(_ cause: Cause, mergingNight: Bool) -> Cause {
        guard mergingNight, cause.kind == .night else { return cause }
        return Cause(kind: .night, id: "night:\(cause.label)", label: cause.label, actorId: nil, turn: cause.turn)
    }

    /// One turn's changes per cause, in the order each cause first appears.
    func totals(turn: Int, mergingNight: Bool = false) -> [CauseTotal] {
        var order: [Cause] = []
        var grouped: [Cause: [String: Int]] = [:]
        for entry in entries where entry.turn == turn {
            let cause = Self.readingCause(entry.cause, mergingNight: mergingNight)
            if grouped[cause] == nil { order.append(cause) }
            grouped[cause, default: [:]][entry.stat, default: 0] += entry.delta
        }
        return order.compactMap { cause in
            let changes = (grouped[cause] ?? [:]).filter { $0.value != 0 }
            guard !changes.isEmpty else { return nil }
            return CauseTotal(cause: cause, changes: changes,
                              magnitude: changes.values.reduce(0) { $0 + abs($1) })
        }
    }

    /// The causes that moved the most in one turn, by total |change|, largest
    /// first; ties keep the order the causes first appeared in.
    func topCauses(turn: Int, limit: Int, mergingNight: Bool = false) -> [CauseTotal] {
        let ranked = totals(turn: turn, mergingNight: mergingNight).enumerated().sorted { lhs, rhs in
            if lhs.element.magnitude != rhs.element.magnitude {
                return lhs.element.magnitude > rhs.element.magnitude
            }
            return lhs.offset < rhs.offset
        }
        return ranked.prefix(max(0, limit)).map(\.element)
    }

    /// One stat's changes over a span of turns, one entry per turn and cause
    /// (a front's "why it moved"): newest turn first, then the larger
    /// |change|, then recording order. The stat may be an alias ("security");
    /// it is read under its canonical key.
    func changes(stat: String, turns: ClosedRange<Int>, mergingNight: Bool = false) -> [CausalEntry] {
        let key = Game.canonicalStatKey(stat)
        var order: [CausalEntry] = []
        var position: [Cause: [Int: Int]] = [:]
        for entry in entries where entry.stat == key && turns.contains(entry.turn) {
            let cause = Self.readingCause(entry.cause, mergingNight: mergingNight)
            if let index = position[cause]?[entry.turn] {
                order[index].delta += entry.delta
            } else {
                position[cause, default: [:]][entry.turn] = order.count
                order.append(CausalEntry(turn: entry.turn, stat: key, delta: entry.delta, cause: cause))
            }
        }
        return order.enumerated()
            .filter { $0.element.delta != 0 }
            .sorted { lhs, rhs in
                if lhs.element.turn != rhs.element.turn { return lhs.element.turn > rhs.element.turn }
                let left = abs(lhs.element.delta), right = abs(rhs.element.delta)
                if left != right { return left > right }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// The sum of |change| recorded in one turn.
    func totalMagnitude(turn: Int) -> Int {
        entries.reduce(0) { $0 + ($1.turn == turn ? abs($1.delta) : 0) }
    }

    /// The share of one turn's |change| recorded under a readable cause
    /// (anything but `.other`). A turn with no change is fully explained.
    func attributedShare(turn: Int) -> Double {
        var total = 0, attributed = 0
        for entry in entries where entry.turn == turn {
            total += abs(entry.delta)
            if entry.cause.kind != .other { attributed += abs(entry.delta) }
        }
        return total == 0 ? 1 : Double(attributed) / Double(total)
    }
}

extension Game {
    /// The key `applyStat` records a change under: aliases ("security") and
    /// the legacy "reputation" resolve to the stat they move.
    static func canonicalStatKey(_ key: String) -> String {
        if key == "reputation" { return "internationalStanding" }
        return statKeyAliases[key] ?? key
    }

    /// The share of one turn's |change| recorded under a readable cause
    /// (buffered changes included). The slice's bar is 95%.
    func attributedShare(turn: Int) -> Double {
        causalLedger.attributedShare(turn: turn)
    }
}

// MARK: - Causes for the existing engines

/// The causes the existing engines open around what they do for or to the
/// player: a consequence landing, a rival's move and its counter, a board
/// move, an answered event, a Committee item, a crisis response. Labels are
/// short and plain; people are named by name, never by pronoun.
///
/// Ids are built from stable keys (templateIds, law and response ids, kinds
/// and turns), never from a UUID: UUIDs are drawn fresh in every run, and a
/// UUID in an id would make two runs of one seed record different ledgers.
extension Cause {
    /// The templateId of the character with this id, if they are in the game.
    @MainActor
    static func actorId(of characterId: UUID?, in game: Game) -> String? {
        guard let characterId else { return nil }
        return game.characters.first { $0.id == characterId }?.templateId
    }

    /// The templateId of the character whose UUID string this is.
    @MainActor
    static func actorId(ofUUIDString uuidString: String?, in game: Game) -> String? {
        actorId(of: uuidString.flatMap(UUID.init(uuidString:)), in: game)
    }

    /// An engine's id with every UUID in it replaced by the character's
    /// templateId (or "~" when it is no character's), so it can key a cause.
    @MainActor
    static func stableKey(_ raw: String, game: Game) -> String {
        guard raw.contains("-"),
              let regex = try? NSRegularExpression(
                  pattern: "[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}") else {
            return raw
        }
        var key = raw
        // From the end, so the earlier ranges stay valid as the key changes.
        for match in regex.matches(in: raw, range: NSRange(raw.startIndex..., in: raw)).reversed() {
            guard let range = Range(match.range, in: key) else { continue }
            key.replaceSubrange(range, with: actorId(ofUUIDString: String(key[range]), in: game) ?? "~")
        }
        return key
    }

    /// The first few words of a sentence, without its closing punctuation:
    /// a label, not a paragraph.
    static func shortened(_ text: String, words: Int = 6) -> String {
        let parts = text.split(whereSeparator: { $0.isWhitespace })
        var short = parts.prefix(words).joined(separator: " ")
        while let last = short.last, ".,;:!?".contains(last) { short.removeLast() }
        return parts.count > words ? short + "…" : short
    }

    /// Sentence case for an engine's capitalised name ("STABILITY COLLAPSE").
    static func sentenceCase(_ text: String) -> String {
        let lower = text.lowercased()
        return lower.prefix(1).uppercased() + lower.dropFirst()
    }

    /// A delayed consequence landing, labelled the way its journal line
    /// leads: "The change to <law>", "2 quarters after your decision on
    /// <document>".
    @MainActor
    static func consequence(_ consequence: ScheduledConsequence, law: Law?, game: Game) -> Cause {
        let label: String
        if let law {
            label = "The change to \(law.name)"
        } else if let documentId = consequence.relatedDocumentId,
                  let source = game.events.last(where: {
                      $0.currentEventType == .decision && $0.details["documentId"] == documentId
                  }) {
            let quarters = max(1, game.turnNumber - source.turnNumber)
            let when = (quarters == 1 ? "A quarter" : "\(quarters) quarters") + " after your decision"
            if let title = source.decisionContext, !title.isEmpty, title.count <= 40 {
                label = "\(when) on \(title)"
            } else {
                label = when
            }
        } else {
            label = "An earlier decision"
        }
        let source = law?.lawId ?? "decision"
        return Cause(kind: .consequence,
                     id: "consequence:\(source):\(consequence.type.rawValue):\(consequence.triggerTurn)",
                     label: label,
                     actorId: actorId(ofUUIDString: consequence.relatedCharacterId, in: game),
                     turn: game.turnNumber)
    }

    /// A stable key for a rival's move: the rival, the kind, the turn it began.
    @MainActor
    private static func rivalMoveKey(_ move: RivalMove, game: Game) -> String {
        let rival = actorId(of: move.rivalCharacterId, in: game) ?? move.rivalName
        return "\(rival):\(move.kind.rawValue):\(move.createdTurn)"
    }

    /// A rival's move doing its damage (expired, or let pass): "Kirane's
    /// whisper campaign".
    @MainActor
    static func rivalMove(_ move: RivalMove, game: Game) -> Cause {
        Cause(kind: .rivalMove, id: "rival_move:\(rivalMoveKey(move, game: game))",
              label: "\(move.rivalName)'s \(move.kind.shortLabel)",
              actorId: actorId(of: move.rivalCharacterId, in: game), turn: game.turnNumber)
    }

    /// The player's counter to a rival's move: "You countered Kirane", or,
    /// once the roll has failed, "Your counter to Kirane failed". The
    /// counter's price, paid before the roll, takes the plain form.
    @MainActor
    static func rivalCounter(_ move: RivalMove, succeeded: Bool? = nil, game: Game) -> Cause {
        let label = succeeded == false
            ? "Your counter to \(move.rivalName) failed"
            : "You countered \(move.rivalName)"
        return Cause(kind: .rivalMove, id: "rival_counter:\(rivalMoveKey(move, game: game))", label: label,
                     actorId: actorId(of: move.rivalCharacterId, in: game), turn: game.turnNumber)
    }

    /// The player's board moves.
    enum BoardMove: String {
        case appoint, rotate, sideline, dismiss
    }

    /// "You appointed Stennar to Minister of Finance", "You moved Stennar to
    /// <post>", "You sidelined Stennar", "You dismissed Stennar".
    @MainActor
    static func boardMove(_ move: BoardMove, _ character: GameCharacter, postTitle: String?, game: Game) -> Cause {
        let label: String
        switch move {
        case .appoint:
            label = postTitle.map { "You appointed \(character.name) to \($0)" } ?? "You appointed \(character.name)"
        case .rotate:
            label = postTitle.map { "You moved \(character.name) to \($0)" } ?? "You moved \(character.name)"
        case .sideline:
            label = "You sidelined \(character.name)"
        case .dismiss:
            label = "You dismissed \(character.name)"
        }
        return Cause(kind: .board, id: "board:\(move.rawValue):\(character.templateId)", label: label,
                     actorId: character.templateId, turn: game.turnNumber)
    }

    /// An answered dynamic event: "You answered: <event title>".
    @MainActor
    static func eventAnswer(_ event: DynamicEvent, response: EventResponse, game: Game) -> Cause {
        Cause(kind: .event, id: "event:\(stableKey(response.id, game: game))", label: "You answered: \(event.title)",
              actorId: actorId(of: event.initiatingCharacterId, in: game), turn: game.turnNumber)
    }

    /// An event let pass, its default answer applied: "Left unanswered:
    /// <event title>".
    @MainActor
    static func eventDefault(_ event: DynamicEvent, response: EventResponse, game: Game) -> Cause {
        Cause(kind: .event, id: "event:\(stableKey(response.id, game: game))", label: "Left unanswered: \(event.title)",
              actorId: actorId(of: event.initiatingCharacterId, in: game), turn: game.turnNumber)
    }

    /// An answer whose event the caller did not name: "You answered: <the
    /// answer's first words>".
    @MainActor
    static func eventAnswer(_ response: EventResponse, game: Game) -> Cause {
        let words = response.shortText.flatMap { $0.isEmpty ? nil : $0 } ?? response.text
        let label = words.isEmpty ? "You answered an event" : "You answered: \(shortened(words))"
        return Cause(kind: .event, id: "event:\(stableKey(response.id, game: game))", label: label, actorId: nil, turn: game.turnNumber)
    }

    /// The Standing Committee's meeting, around everything it settles.
    @MainActor
    static func committeeMeeting(game: Game) -> Cause {
        Cause(kind: .decision, id: "committee:\(game.turnNumber)", label: "The Standing Committee",
              actorId: nil, turn: game.turnNumber)
    }

    /// One item the Standing Committee settled: "The Standing Committee:
    /// <item title>". Its sponsor is the actor.
    @MainActor
    static func committeeItem(_ item: CommitteeAgendaItem, game: Game) -> Cause {
        let sponsor = item.sponsorId.flatMap { id in
            game.characters.contains { $0.templateId == id } ? id : nil
        }
        // Generated items carry a fresh UUID id; the lever or the title is stable.
        let key = item.relatedLeverId.map { stableKey($0, game: game) } ?? "\(item.title):\(item.turnSubmitted)"
        return Cause(kind: .decision, id: "committee_item:\(key)",
                     label: "The Standing Committee: \(item.title)", actorId: sponsor, turn: game.turnNumber)
    }

    /// A Crisis Response Panel answer: "You answered the crisis: Stability
    /// collapse".
    @MainActor
    static func crisisResponse(_ option: CrisisResponseOption, game: Game) -> Cause {
        Cause(kind: .decision, id: "crisis:\(option.id)",
              label: "You answered the crisis: \(sentenceCase(option.crisisType.displayName))",
              actorId: nil, turn: game.turnNumber)
    }
}
