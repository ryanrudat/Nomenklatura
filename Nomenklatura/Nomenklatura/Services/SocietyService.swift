//
//  SocietyService.swift
//  Nomenklatura
//
//  The people the Party rules (design §2): seven segments with private and
//  public opinion, grievance, the capacity to act together, fear and the
//  share under restriction; the incidents pressure produces, the cascades
//  visible incidents start, and how much of it the regime knows. Slot 19f
//  of the turn pipeline (§8.2.1): after §3–§6's steps, before the political
//  AI and the regional dynamics, which read what it writes.
//
//  Two doors in (§2.1). Other systems act on society only through
//  `enqueue(_:game:)` (an impulse, applied at the start of the next step)
//  and `setTimedTerm(_:game:)` (a target term with an end date, ruling R15).
//  Credibility is §4's and is read, never stored (ruling R1).
//
//  Schema-free: JSON in game.variables["society_state"], loaded and saved
//  the way NomenklaturaService handles the board. Randomness comes from
//  game.rng only, drawn inside the step in §2.10's order, never in the UI.
//
//  This file is the core: storage, the two doors, the step's order, the
//  explicit opening seed and the national aggregates. The step's parts live
//  in seven extension files, one per lane:
//    SocietyService+Dynamics.swift     §2.3, §2.4  fields, impulses, cells
//    SocietyService+Incidents.swift    §2.6        draws, effects, cards
//    SocietyService+Cascade.swift      §2.7        rounds, stages, the Square
//    SocietyService+Ledgers.swift      §2.5, §2.6  stability, the public number, regions
//    SocietyService+Instruments.swift  §2.8        information quality, readings
//    SocietyService+Levers.swift       §2.9        moves, upkeep, agenda items
//    SocietyService+Bootstrap.swift    §2.12       the opening state
//

import Foundation

@MainActor
final class SocietyService {
    static let shared = SocietyService()
    private init() {
        LeverOwnerRegistry.register(prefix: "society") { item, passed, game in SocietyService.shared.resolveAgendaItem(item, passed: passed, game: game) }
        Self.ensureRouteRegistered()
    }

    /// Ruling (P1 integration): the society lever resolver (`lever:society.*`
    /// agenda items, registered in `init`) and the `society:` card route (the
    /// Founders' Square's answers) are registered at game creation and on
    /// load — `GameBootstrapService.createNewGame`, `TurnCoordinator.startTurn`
    /// and `completeMeeting`, beside `BureauActionRegistry.ensureRegistered()`
    /// — and by the route's dispatch site, never lazily from a view.
    /// Idempotent and cheap after the first call.
    static func ensureRegistered() {
        _ = SocietyService.shared
        ensureRouteRegistered()
    }

    static let stateKey = "society_state"

    // Decode cache — the state is read from view bodies and per estimate.
    private var cachedRaw: String?
    private var cachedState: SocietyState?

    /// §8.2.3's active-copy rule. While `processTurn` runs this holds the
    /// step's in-memory copy: `enqueue` and `setTimedTerm` write into it
    /// instead of loading and saving, and the step folds its queues into the
    /// working state before the one save, so nothing a writer sends mid-step
    /// is lost. Between steps it is nil and writers load, modify and save.
    private var activeState: SocietyState?

    /// True while `processTurn` runs (§8.2.3's active copy is open).
    var isStepActive: Bool { activeState != nil }

    // MARK: - Persistence

    /// The state, seeding one for a game that has none (a bare test game,
    /// §2.10 "One model"). Seeding mutates the game but draws no RNG.
    func state(in game: Game) -> SocietyState {
        if let raw = game.variables[Self.stateKey] {
            if raw == cachedRaw, let cachedState { return cachedState }
            if let data = raw.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(SocietyState.self, from: data) {
                cachedRaw = raw
                cachedState = decoded
                return decoded
            }
        }
        // The lazy seed (a bare test game, or a state that no longer
        // decodes): the closed-form opening anchored on the public number as
        // it stands, which the ledger moves at 19f. It writes no game stat.
        let seeded = bootstrap(game: game)
        recordLedgerOpeningAnchor(seeded, game: game)
        save(seeded, in: game)
        return seeded
    }

    /// The saved state, or nil when there is none or it does not decode.
    /// Never seeds or saves: for view bodies.
    func peekState(in game: Game) -> SocietyState? {
        guard let raw = game.variables[Self.stateKey] else { return nil }
        if raw == cachedRaw, let cachedState { return cachedState }
        guard let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(SocietyState.self, from: data) else { return nil }
        cachedRaw = raw
        cachedState = decoded
        return decoded
    }

    /// §8.2.7's explicit opening seed for a new game, in place of the lazy
    /// `state(in:)`: the closed-form opening (`bootstrap(game:)`, which
    /// writes no game stat), the ledger's and the decline term's anchors,
    /// the one save, and only then the public number:
    /// popularSupport = clamp(round(expressedNat + publicShock)).
    ///
    /// `inheritedShock` seeds `publicShock` (ruling, P1 integration): a
    /// player faction's opening popularSupport bonus or penalty, written by
    /// `applyFactionModifiers` before the seed, is carried as a direct write
    /// that fades 10% a turn through §2.5's ledger like every other, so the
    /// opening number is round(expressedNat + delta). 0 gives §8.2.7's
    /// literal opening (57).
    func seedOpening(game: Game, inheritedShock: Double = 0) {
        var state = bootstrap(game: game)
        recordLedgerOpeningAnchor(state, game: game)
        recordEconomyAnchors(game: game)
        save(state, in: game)
        applyOpeningPublicNumber(&state, game: game, inheritedShock: inheritedShock)
        save(state, in: game)
    }

    func save(_ state: SocietyState, in game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys   // stable bytes → stable saves
        guard let data = try? encoder.encode(state),
              let raw = String(data: data, encoding: .utf8) else { return }
        game.variables[Self.stateKey] = raw
        cachedRaw = raw
        cachedState = state
    }

    // MARK: - The two doors in (§2.1, §2.4)

    /// Queue an impulse; it applies at the start of the next step.
    func enqueue(_ impulse: SocietyImpulse, game: Game) {
        if activeState != nil {
            activeState?.pendingImpulses.append(impulse)
            return
        }
        var state = state(in: game)
        state.pendingImpulses.append(impulse)
        save(state, in: game)
    }

    /// Set a timed target term. A second term with the same source replaces
    /// the first, so a repeat refreshes rather than stacks (ruling R15).
    func setTimedTerm(_ term: SocietyTimedTerm, game: Game) {
        if activeState != nil {
            activeState?.timedTerms[term.source] = term
            return
        }
        var state = state(in: game)
        state.timedTerms[term.source] = term
        save(state, in: game)
    }

    // MARK: - The step (§2.10)

    /// Slot 19f. The order is §2.10's: inputs, expired timed terms and
    /// pending impulses → grievance → real support → fear, injustice,
    /// restricted → organization → falsification → incident draws → cascade
    /// round → stages and the Square → stability and the public ledger →
    /// regional loyalty, effort and instability anchors → IQ and reading
    /// draws → card candidates → save. Functions that draw thread
    /// `var rng = game.rng … game.rng = rng` themselves, in this order.
    func processTurn(game: Game) {
        let inputs = buildInputs(game: game)
        var state = self.state(in: game)

        // The active copy opens with empty queues: the step drains the queue
        // it loaded itself, and whatever a writer sends while the step runs
        // is folded back in below, to apply at the next step (§8.2.3).
        var active = state
        active.pendingImpulses = []
        active.timedTerms = [:]
        activeState = active
        defer { activeState = nil }

        // 1. Inputs, the levers' own per-turn effects (benefit terms, the
        // watch list, the cliff, welfare re-centering, the two laws), expired
        // timed terms, pending impulses (§2.3, §2.4, §2.9). The levers' tick
        // works on this copy and appends to its queue before it is landed.
        tickLevers(&state, game: game)
        applyPendingImpulsesAndTerms(&state, inputs: inputs, game: game)

        // 2. Segment fields and cells (§2.3).
        updateGrievance(&state, inputs: inputs, game: game)
        updateRealSupport(&state, inputs: inputs, game: game)
        updateFearInjusticeRestricted(&state, inputs: inputs, game: game)
        updateOrganization(&state, inputs: inputs, game: game)
        updateFalsification(&state, inputs: inputs, game: game)
        recomputeCells(&state, inputs: inputs, game: game)

        // 3. Incidents (§2.6).
        let incidents = drawIncidents(&state, inputs: inputs, game: game)
        resolveIncidentEffects(&state, incidents: incidents, inputs: inputs, game: game)

        // 4. The cascade, the stage and Founders' Square (§2.7).
        runCascadeRound(&state, incidents: incidents, inputs: inputs, game: game)
        updateStageAndSquare(&state, inputs: inputs, game: game)

        // 5. Stability, the public number and the regions (§2.5, §2.6).
        applyStabilityChange(&state, incidents: incidents, game: game)
        applyPublicLedger(&state, game: game)
        applyRegionalLedgers(&state, game: game)

        // 6. What the regime learns (§2.8). `drawReadings` ends with the
        // Cascade lane's `refreshCascadeEstimate`, so a survey drawn this
        // step counts in the stored risk estimate.
        updateInformationQuality(&state, incidents: incidents, inputs: inputs, game: game)
        drawReadings(&state, incidents: incidents, inputs: inputs, game: game)

        // 7. Cards for processRegionalDynamics (§2.6).
        collectCardCandidates(&state, incidents: incidents, game: game)

        recordHistory(&state, incidents: incidents, game: game)
        foldInArrivals(&state)
        save(state, in: game)
    }

    /// What the step reads from §3–§6 (§8.1.4). P1 ships the opening, every
    /// row frozen at its Year 104 value; each later phase replaces its rows
    /// with the owner's live outputs.
    func buildInputs(game: Game) -> SocietyInputs {
        SocietyInputs.opening
    }

    /// The turn's bookkeeping: the incidents feed, the kept windows and the
    /// two histories the Archive shows (§7.6.4). Lanes do not append to
    /// `incidents`; they return the turn's incidents from `drawIncidents`.
    private func recordHistory(_ state: inout SocietyState, incidents: [SocietyIncident], game: Game) {
        let turn = game.turnNumber
        let oldestKept = turn - SocietyState.keptTurns

        state.incidents.append(contentsOf: incidents)
        state.incidents.removeAll { $0.turn < oldestKept }
        if state.incidents.count > SocietyState.incidentCap {
            state.incidents.removeFirst(state.incidents.count - SocietyState.incidentCap)
        }
        state.readings.removeAll { $0.turn < oldestKept }
        state.drivers.removeAll { $0.turn < oldestKept }

        state.realHistory.append(Int(nationalReal(state).rounded()))
        state.publicHistory.append(game.popularSupport)
        if state.realHistory.count > SocietyState.historyCap {
            state.realHistory.removeFirst(state.realHistory.count - SocietyState.historyCap)
        }
        if state.publicHistory.count > SocietyState.historyCap {
            state.publicHistory.removeFirst(state.publicHistory.count - SocietyState.historyCap)
        }
    }

    /// Fold what arrived through the two doors while the step ran into the
    /// working state: queued impulses apply next step, terms replace by
    /// source in sorted order.
    private func foldInArrivals(_ state: inout SocietyState) {
        guard let arrived = activeState else { return }
        state.pendingImpulses.append(contentsOf: arrived.pendingImpulses)
        for source in arrived.timedTerms.keys.sorted() {
            state.timedTerms[source] = arrived.timedTerms[source]
        }
    }

    // MARK: - National aggregates (spine 0.3)

    /// Population shares, 0–100, summing to 100.
    func shares() -> [SegmentId: Double] {
        Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, Double($0.openingShare)) })
    }

    /// Share-weighted private support. Not a Game stat.
    func nationalReal(_ state: SocietyState) -> Double {
        weighted(state) { $0.realSupport }
    }

    /// Share-weighted public support: what the public number follows.
    func nationalExpressed(_ state: SocietyState) -> Double {
        weighted(state) { $0.expressedSupport }
    }

    /// The falsification gap, expressed − real.
    func nationalGap(_ state: SocietyState) -> Double {
        nationalExpressed(state) - nationalReal(state)
    }

    /// A share-weighted mean of any segment field, in `SegmentId.allCases` order.
    func weighted(_ state: SocietyState, _ field: (SegmentState) -> Double) -> Double {
        var total = 0.0
        var weight = 0.0
        for segment in SegmentId.allCases {
            guard let fields = state.segments[segment.rawValue] else { continue }
            let share = Double(segment.openingShare)
            total += share * field(fields)
            weight += share
        }
        return weight > 0 ? total / weight : 0
    }
}
