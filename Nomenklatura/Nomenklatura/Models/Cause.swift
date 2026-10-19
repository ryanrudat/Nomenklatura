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
//  - Changes buffer in transient memory and flush to
//    `variables["causal_ledger"]` when the outermost cause closes, or once at
//    the end of a batch (the night). The ledger keeps 8 turns.
//  - Each frame also brackets the opinion recorder (`OpinionRecorder`): the
//    principals' feelings are snapshotted when a frame opens and diffed when
//    it closes, so a change in how someone sees the player is remembered with
//    its cause (Opinion.swift).
//  - Nothing here draws `game.rng`, and nothing records in the classic loop.
//

import Foundation

/// What kind of thing caused a change.
enum CauseKind: String, Codable, Hashable {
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
struct Cause: Codable, Hashable {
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
struct CausalEntry: Codable, Equatable {
    var turn: Int
    var stat: String
    var delta: Int
    var cause: Cause
}

/// The record of what changed and why, for the last few turns.
struct CausalLedger: Codable, Equatable {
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
        OpinionRecorder.beginFrame(game: self, cause: cause)
    }

    /// Close the innermost cause frame. When the stack empties outside a
    /// batch, the buffered changes are written to the ledger.
    @MainActor
    func popCause() {
        guard let cause = causeStack.popLast() else { return }
        guard isTodayLoop else { return }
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
        if currentCause == nil && causeBatchDepth == 0 {
            flushCausalLedger()
        }
    }

    /// The ledger with any buffered changes folded in.
    var causalLedger: CausalLedger {
        var ledger = storedCausalLedger
        for entry in causalBuffer {
            ledger.add(turn: entry.turn, stat: entry.stat, delta: entry.delta, cause: entry.cause)
        }
        return ledger
    }

    /// Write the buffered changes to `variables`, pruned to the kept turns.
    func flushCausalLedger() {
        guard !causalBuffer.isEmpty else { return }
        var ledger = storedCausalLedger
        for entry in causalBuffer {
            ledger.add(turn: entry.turn, stat: entry.stat, delta: entry.delta, cause: entry.cause)
        }
        causalBuffer.removeAll()
        ledger.prune(currentTurn: turnNumber)
        if let data = try? JSONEncoder().encode(ledger), let json = String(data: data, encoding: .utf8) {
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
}
