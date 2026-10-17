//
//  SocietyService+Incidents.swift
//  Nomenklatura
//
//  P1 lane: Incidents (design §2.6). Owns the per-cell incident draws (one
//  game.rng draw per cell, regions in sorted regionId order and segments in
//  SegmentId.allCases order), the type and magnitude draws, preemption and
//  visibility, the outcome table (visible / suppressed / preempted), the
//  pent stock, the per-type effects (output, withdrawal, capital flight,
//  emigration, autonomy) and the crisis-card candidates that
//  processRegionalDynamics merges before its one-card cap.
//
//  `drawIncidents` returns the turn's incidents; the core records them in
//  `state.incidents` and prunes the window (processTurn → recordHistory), so
//  this file never appends there. Fractional stat writes go through
//  `state.statCarry` and `Game.applyCarried`; the step writes no treasury
//  (the capital-flight line is charged in processEconomy from last turn's
//  incidents, §2.10; it is kept under game.variables["society_capital_flight"]).
//
//  Determinism. Every fired cell draws the same five rolls (type, size,
//  catch, visibility, regime-knows) in the same order whatever its outcome,
//  and a blackout region still rolls, so the draw count depends only on
//  which cells fired. Nothing here tie-breaks on an id string.
//
//  What this lane reads from the other lanes' state: `cells` (the Cascade
//  lane's participation, for a region's mobilization M_r, and the
//  Dynamics lane's grievance deviation under "<segment>.dev" when it is
//  stored there, for g[r][s]), `pentSegment`,
//  `portalResponsiveness` and `protestLearning` (the Levers lane's, ruling
//  R2). What it leaves to them: the stability change (Ledgers, from the
//  incidents and `BalanceConfig.societyIncidentTypes`), the sparks and the
//  suppressed local spark (Cascade, from the incidents' outcomes), the
//  −0.3 IQ* term per preemption (Instruments, counting `.preempted`).
//

import Foundation

// MARK: - Mirrors of other groups' tunables (collapse at merge; LANE-NOTES.md)

/// §2.2's platform exposure column (the Segments group's
/// `societyPlatformExposure`), mirrored so this lane builds alone.
private let incidentPlatformExposure: [SegmentId: Double] = [
    .urbanMiddle: 1.0, .workers: 0.7, .rural: 0.35, .youth: 1.0,
    .entrepreneurs: 0.9, .retirees: 0.3, .periphery: 0.5,
]

/// §2.9's Portal answer rate a by responsiveness r 0–3 (the Portal group's
/// `societyPortalAnswerRates`).
private let incidentPortalAnswerRates: [Double] = [0.10, 0.30, 0.45, 0.60]

/// The Red Pass Spring's quarter (ruling R7; the Square group's
/// `societyAnniversaryQuarter`). One turn is one quarter, so Q2 is turns
/// 2, 6, 10, …
private let incidentAnniversaryQuarter = 2
private let quartersPerYear = 4

/// What every draw in a turn shares: the law, exit, Portal, learning,
/// censor and §3 funnel terms, computed once from the inputs and the state.
private struct IncidentContext {
    /// 0.9 under a strengthened assembly law, 1.0 at its default, 1.1 loosened.
    let assemblyFactor: Double
    /// 1 − (mobility + finance levels)/8: how open the exits are.
    let exitOpen: Double
    /// 1 + diasporaPull/200 on the exit weights.
    let diasporaFactor: Double
    /// (4a + 1)/2 on the petition weight, a the Portal's answer rate.
    let petitionFactor: Double
    /// 1 + protestLearning/100 on the strike and protest weights.
    let learningFactor: Double
    /// 1 − deleteRate/1.5 on the online weight.
    let onlineCensorFactor: Double
    /// clamp((places − held)/(0.25·places), 0, 1) from §3's raw exports (R4).
    let custodySlack: Double
    /// backlog/P from §3's raw exports (R4).
    let processingLoad: Double
    /// 0.95 under the split security structure, 1 unified (§3.5).
    let structureFactor: Double
}

// MARK: - The step's three parts

extension SocietyService {

    /// Roll each cell (chance p from grievance, organization, fear and the
    /// assembly factors), then type, magnitude, preemption and visibility,
    /// in §2.6's order. Threads `var rng = game.rng … game.rng = rng`.
    /// On an anniversary turn past ruling R7's quiet turns the pent stocks
    /// are released as visible sparks and appended after the cell draws.
    func drawIncidents(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) -> [SocietyIncident] {
        var rng = game.rng
        let turn = game.turnNumber
        let zones = SocietyGeography.zones(in: game)
        let distribution = incidentCellDistributions(zones: zones, game: game)
        let shares = shares()
        let context = makeIncidentContext(state: state, inputs: inputs, game: game)
        let cellGrievances = incidentCellGrievances(state, zones: zones)
        var incidents: [SocietyIncident] = []

        for regionId in zones {
            let zoneFactor = inputs.zoneAssemblyFactor[regionId] ?? 1
            let blackout = inputs.zoneBlackout.contains(regionId)
            let mobilization = incidentRegionMobilization(state, regionId: regionId, game: game)
            let hideShare = incidentHideShare(regionId: regionId, game: game)

            for segment in SegmentId.allCases {
                let fields = state[segment]
                let d = distribution[segment]?[regionId] ?? 0
                let share = shares[segment] ?? 0
                let cellWeight = share / 100 * d / 100
                let grievance = cellGrievances[regionId]?[segment] ?? fields.grievance
                let pressure = max(0, grievance - BalanceConfig.societyIncidentGrievanceFloor) / 65

                var chance = BalanceConfig.societyIncidentBaseRate * (49 * cellWeight).squareRoot() * pressure
                chance *= (0.4 + fields.organization / 100) * (1 - 0.6 * fields.fear / 100)
                chance *= context.assemblyFactor * zoneFactor
                chance = min(BalanceConfig.societyIncidentMaxChance, chance)

                // One draw per cell, every cell, every turn.
                let roll = Double.random(in: 0..<1, using: &rng)
                guard chance > 0, roll < chance else { continue }

                // A fired cell always draws these five, in this order, so the
                // stream never depends on the outcome or a blackout.
                let typeRoll = Double.random(in: 0..<1, using: &rng)
                let sizeRoll = Double.random(in: 0..<1, using: &rng)
                let catchRoll = Double.random(in: 0..<1, using: &rng)
                let visibleRoll = Double.random(in: 0..<1, using: &rng)
                let knowsRoll = Double.random(in: 0..<1, using: &rng)

                let type = incidentType(for: segment, fields: fields, grievance: grievance, context: context, roll: typeRoll)
                let profile = Self.incidentProfile(type)
                let magnitude = incidentMagnitude(profile: profile, organization: fields.organization,
                                                  mobilization: mobilization, u: sizeRoll)
                // Coverage is §3's, read from the inputs (P1 ruling).
                let coverage = inputs.coverage[segment] ?? fields.coverage
                let pCatch = preemptionChance(profile: profile, type: type, regionId: regionId,
                                              coverage: coverage, inputs: inputs, context: context)
                let pVisible = min(1, max(0, profile.visibility * (1 - inputs.deleteRate * profile.censorReach)
                                              + BalanceConfig.societyIncidentMagnitudeVisibility * Double(magnitude)))

                // Preemption first; under a blackout nothing that happens is seen (§2.4).
                let outcome: IncidentOutcome
                if catchRoll < pCatch {
                    outcome = .preempted
                } else if !blackout && visibleRoll < pVisible {
                    outcome = .visible
                } else {
                    outcome = .suppressed
                }

                // Visible and preempted incidents are always known; a suppressed
                // one with chance coverage/100 × (1 − the governor's hide share).
                let regimeKnows = outcome == .suppressed
                    ? knowsRoll < coverage / 100 * (1 - hideShare)
                    : true

                incidents.append(SocietyIncident(
                    id: "inc:\(turn):\(regionId):\(segment.rawValue)",
                    turn: turn,
                    regionId: regionId,
                    segment: segment.rawValue,
                    type: type,
                    magnitude: magnitude,
                    outcome: outcome,
                    regimeKnows: regimeKnows
                ))
            }
        }

        // The cell draws are done: hand the stream back before anything
        // else that may draw this step.
        game.rng = rng

        // MERGE (Cascade lane, LANE-NOTES.md): the Year 99 anniversary
        // protest roll (§2.7) belongs here, after the cell draws, so the
        // incident enters the feed and the card candidates:
        //   if let protest = rollAnniversaryProtest(game: game) { incidents.append(protest) }
        // It threads game.rng itself and draws once an anniversary turn.

        // The anniversary releases every pent stock (§2.6, §2.7), never in
        // the quiet turns (ruling R7): the first release can fall on turn 6.
        // Draws no RNG.
        if Self.isPentReleaseAnniversary(turn) {
            for regionId in zones {
                if let release = releasePentStock(&state, regionId: regionId, turn: turn, game: game) {
                    incidents.append(release)
                }
            }
        }
        // P2/P3: the other release triggers — a §4 suppressed-topic leak or
        // a true rumor surfacing about the region, a §3 breach (every
        // region), friction lowered, a connectivity suspension ending — call
        // `releasePentStock` from their owners' steps.

        return incidents
    }

    /// Apply the outcome table: visible incidents raise the segment's
    /// organization and spark the cascade; suppressed ones raise the cell's
    /// grievance, cost credibility (through §4) and feed the pent stock;
    /// preempted ones send `quietPreemption` and feed the pent stock. Then
    /// the per-type effects (strike output, withdrawal, flight, emigration,
    /// minority unrest). The stability change's incident terms are the
    /// Ledgers lane's (`applyStabilityChange`). Draws no RNG.
    func resolveIncidentEffects(_ state: inout SocietyState, incidents: [SocietyIncident], inputs: SocietyInputs, game: Game) {
        let zones = SocietyGeography.zones(in: game)
        let distribution = incidentCellDistributions(zones: zones, game: game)

        // Stocks decay before this turn's additions: the pent stock 10% a
        // turn (§2.6), withdrawal 20% (§2.6 "Effects by type").
        for regionId in state.pent.keys.sorted() {
            state.pent[regionId] = (state.pent[regionId] ?? 0) * (1 - BalanceConfig.societyPentDecay)
        }
        for segment in SegmentId.allCases {
            var fields = state[segment]
            fields.withdrawal *= (1 - BalanceConfig.societyIncidentWithdrawalDecay)
            state[segment] = fields
        }

        var orgGain: [SegmentId: Double] = [:]
        var suppressedByRegion: [String: [SegmentId: Double]] = [:]
        var flightRevenue = 0.0

        for incident in incidents {   // draw order
            guard let segment = SegmentId(rawValue: incident.segment) else { continue }
            let m = Double(incident.magnitude)
            let regionId = incident.regionId

            switch incident.outcome {
            case .visible:
                // The spark (r, s, m) is the incident itself: runCascadeRound
                // reads this array.
                orgGain[segment, default: 0] += BalanceConfig.societyIncidentVisibleOrgGain * m / 5

            case .suppressed:
                // The cell's grievance +0.2·m/5. A cell is d[s][r] of its
                // segment, so the segment's mean rises by the cell's share;
                // the regional deviation is the Dynamics lane's (§2.3).
                let d = distribution[segment]?[regionId] ?? 0
                var fields = state[segment]
                fields.grievance = min(100, fields.grievance
                                       + BalanceConfig.societyIncidentSuppressedGrievance * m / 5 * d / 100)
                state[segment] = fields
                ControlHooks.shockCredibility(-BalanceConfig.societyIncidentSuppressedCredibility,
                                              reason: "incident_suppressed", game: game)
                state.pent[regionId, default: 0] += BalanceConfig.societyPentGain * m
                suppressedByRegion[regionId, default: [:]][segment, default: 0] += m
                // The local spark 0.3·m with no spread is the Cascade lane's.

            case .preempted:
                // Never happened: the organizers go quietly (§2.4's row).
                enqueue(SocietyImpulse.on(segment, kind: .quietPreemption, regionId: regionId,
                                          intensity: m, visible: false, source: "incident_preemption"),
                        game: game)
                state.pent[regionId, default: 0] += BalanceConfig.societyPreemptPentGain * m
                // P2: SurveillanceService.absorbPreemption(0.2·m thousand
                // organizers, segment, regionId): they enter §3's queue and
                // custody and next turn's disruption and detainedShare (R4).
                // The −0.3 IQ* term per preemption is the Instruments lane's.
                continue
            }

            // Effects by type, for incidents that happened (visible or suppressed).
            switch incident.type {
            case .strike:
                game.applyCarried(-BalanceConfig.societyIncidentStrikeOutput * m,
                                  to: "industrialOutput", carry: &state.statCarry)

            case .withdrawal:
                var fields = state[segment]
                fields.withdrawal = min(100, fields.withdrawal + BalanceConfig.societyIncidentWithdrawalGain * m)
                state[segment] = fields

            case .capitalFlight:
                flightRevenue -= m / BalanceConfig.societyIncidentFlightRevenueDivisor
                var fields = state[.entrepreneurs]
                fields.realSupport = min(100, fields.realSupport + BalanceConfig.societyIncidentFlightRealGain * m)
                state[.entrepreneurs] = fields
                // P5: §6's diasporaSize += m/8 (read a turn later, 8.2.3).

            case .emigration:
                var fields = state[segment]
                fields.realSupport = min(100, fields.realSupport + BalanceConfig.societyIncidentEmigrationRealGain * m)
                state[segment] = fields
                game.applyCarried(-BalanceConfig.societyIncidentEmigrationOutput * m,
                                  to: "industrialOutput", carry: &state.statCarry)
                // P5: §6's diasporaSize += m/4.

            case .minorityUnrest:
                if incident.outcome == .visible,
                   regionId == BalanceConfig.societyIncidentMinorityRegionId,
                   let region = game.regions.first(where: { $0.regionId == regionId }) {
                    region.autonomyDesire = min(100, region.autonomyDesire + BalanceConfig.societyIncidentMinorityAutonomy)
                }

            case .petitionWave, .protest, .riot, .onlineStorm:
                break
            }
        }

        // Visible incidents raise their segment's organization, at most +2 a
        // turn (§2.3's organization line).
        for segment in SegmentId.allCases {
            guard let gain = orgGain[segment], gain > 0 else { continue }
            var fields = state[segment]
            fields.organization = min(100, fields.organization + min(BalanceConfig.societyIncidentVisibleOrgCap, gain))
            state[segment] = fields
        }

        // The most-suppressed segment of each region (where a release
        // sparks): the segment with the most suppressed magnitude this turn,
        // ties to table order; a region with none keeps its last.
        for regionId in suppressedByRegion.keys.sorted() {
            guard let bySegment = suppressedByRegion[regionId] else { continue }
            var best: SegmentId?
            var bestMagnitude = 0.0
            for segment in SegmentId.allCases {
                let total = bySegment[segment] ?? 0
                if total > bestMagnitude {
                    best = segment
                    bestMagnitude = total
                }
            }
            if let best {
                state.pentSegment[regionId] = best.rawValue
            }
        }

        // Capital flight: next turn's revenue line (8.2.6), kept outside
        // society_state so processEconomy reads it without the society step.
        if flightRevenue != 0 {
            recordCapitalFlight(flightRevenue, turn: game.turnNumber, game: game)
        }
    }

    /// For each region, the largest visible strike, protest, riot or
    /// minority incident of magnitude ≥ `societyCardMagnitude` (ties: the
    /// earlier draw) becomes a `SocietyCardCandidate`. None during the
    /// onboarding turns; §7.5's scripted opening incident is §7's. Replaces
    /// the list: the regional step takes it through `pendingCardCandidates`.
    func collectCardCandidates(_ state: inout SocietyState, incidents: [SocietyIncident], game: Game) {
        state.cardCandidates = []
        guard game.turnNumber > BalanceConfig.societyOnboardingIncidentCardTurns else { return }

        var best: [String: SocietyIncident] = [:]
        for incident in incidents
        where incident.outcome == .visible && incident.magnitude >= BalanceConfig.societyCardMagnitude {
            guard Self.incidentProfile(incident.type).card != nil else { continue }
            if let current = best[incident.regionId], current.magnitude >= incident.magnitude { continue }
            best[incident.regionId] = incident
        }
        state.cardCandidates = best.keys.sorted().compactMap { regionId in
            best[regionId].map {
                SocietyCardCandidate(regionId: $0.regionId, segment: $0.segment, type: $0.type, magnitude: $0.magnitude)
            }
        }
    }
}

extension SocietyService {
    /// This turn's crisis-card candidates (§2.6), for RegionSecessionService
    /// to merge into its own list before the one-card cap.
    func pendingCardCandidates(game: Game) -> [SocietyCardCandidate] {
        state(in: game).cardCandidates
    }

    /// Called once the regional step has taken the candidates.
    func clearCardCandidates(game: Game) {
        var state = self.state(in: game)
        guard !state.cardCandidates.isEmpty else { return }
        state.cardCandidates = []
        save(state, in: game)
    }
}

// MARK: - The table, the calendar and the pent stock

extension SocietyService {

    /// §2.6's row for a type, with a middling fallback for a row the config
    /// has lost.
    static func incidentProfile(_ type: IncidentType) -> BalanceConfig.SocietyIncidentProfile {
        BalanceConfig.societyIncidentTypes[type.rawValue]
            ?? BalanceConfig.SocietyIncidentProfile(baseMagnitude: 3, visibility: 0.5, censorReach: 0.5,
                                                    preemptability: 0.3, keyLayer: nil, stabilityImpact: 0.5, card: nil)
    }

    /// Whether the Red Pass Spring's anniversary releases the pent stocks
    /// this turn: its quarter (turns 2, 6, 10, …) after ruling R7's quiet
    /// turns, so the first release falls on turn 6.
    static func isPentReleaseAnniversary(_ turn: Int) -> Bool {
        turn > BalanceConfig.societyAnniversaryQuietTurns
            && turn % quartersPerYear == incidentAnniversaryQuarter % quartersPerYear
    }

    /// Release a region's pent stock (§2.6): a visible protest of magnitude
    /// pent/2 in the region's most-suppressed segment, which no censorship
    /// damps (the Cascade lane reads the `pent:` id prefix). Returns nil
    /// when there is nothing to release. Draws no RNG. The anniversary
    /// calls it from `drawIncidents`; §3's and §4's triggers (P2/P3) call it
    /// from their own steps.
    func releasePentStock(_ state: inout SocietyState, regionId: String, turn: Int, game: Game) -> SocietyIncident? {
        let pent = state.pent[regionId] ?? 0
        let magnitude = Int((pent / BalanceConfig.societyPentReleaseDivisor).rounded())
        guard magnitude >= 1 else { return nil }
        state.pent[regionId] = 0
        let segment = state.pentSegment[regionId].flatMap(SegmentId.init(rawValue:))
            ?? incidentDominantSegment(in: regionId, game: game)
        return SocietyIncident(
            id: "pent:\(turn):\(regionId)",
            turn: turn,
            regionId: regionId,
            segment: segment.rawValue,
            type: .protest,
            magnitude: min(20, magnitude),
            outcome: .visible,
            regimeKnows: true
        )
    }

    /// g[r][s] = clamp(grievance_s + dev[r][s], 0, 100) for the incident
    /// odds and the riot modifier, per zone and segment. dev[r][s] is §2.3's
    /// (the Dynamics lane): it is read from `state.cells[r]["<segment>.dev"]`
    /// when stored there (the key the Cascade lane reads too) and is 0
    /// otherwise, so the cell falls back to its segment's grievance, which
    /// the national rate was calibrated against. The one swap point if the
    /// merge settles on the Dynamics lane's `derivedCells` instead.
    func incidentCellGrievances(_ state: SocietyState, zones: [String]) -> [String: [SegmentId: Double]] {
        var result: [String: [SegmentId: Double]] = [:]
        for regionId in zones {
            let cell = state.cells[regionId] ?? [:]
            var row: [SegmentId: Double] = [:]
            for segment in SegmentId.allCases {
                let deviation = cell[segment.rawValue + Self.incidentCellDeviationSuffix] ?? 0
                row[segment] = min(100, max(0, state[segment].grievance + deviation))
            }
            result[regionId] = row
        }
        return result
    }

    /// Where a cell's grievance deviation lives beside its participation in
    /// `state.cells[r]` (the Cascade lane's `cellDeviationSuffix`).
    static let incidentCellDeviationSuffix = ".dev"
}

// MARK: - The capital-flight line (§2.6, 8.2.6)

/// The "Capital flight" revenue lines by turn, signed (negative is money
/// leaving), under `game.variables["society_capital_flight"]`. Kept off
/// `society_state` so `EconomyService.processEconomy` can read last turn's
/// line as a pure function of the saved game.
struct SocietyCapitalFlightLedger: Codable, Equatable {
    /// Keyed by the turn the incidents happened, as a string.
    var lines: [String: Double] = [:]
}

extension SocietyService {
    static let capitalFlightKey = "society_capital_flight"

    func capitalFlightLedger(game: Game) -> SocietyCapitalFlightLedger {
        guard let raw = game.variables[Self.capitalFlightKey],
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(SocietyCapitalFlightLedger.self, from: data) else {
            return SocietyCapitalFlightLedger()
        }
        return decoded
    }

    /// The signed revenue line for the incidents of `turn` (0 when none).
    /// processEconomy charges the previous turn's (§2.10, 8.2.6).
    func capitalFlightLine(forTurn turn: Int, game: Game) -> Double {
        capitalFlightLedger(game: game).lines[String(turn)] ?? 0
    }

    private func recordCapitalFlight(_ amount: Double, turn: Int, game: Game) {
        var ledger = capitalFlightLedger(game: game)
        ledger.lines[String(turn), default: 0] += amount
        let oldestKept = turn - BalanceConfig.societyCapitalFlightKeptTurns
        ledger.lines = ledger.lines.filter { entry in
            guard let entryTurn = Int(entry.key) else { return false }
            return entryTurn >= oldestKept
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(ledger), let raw = String(data: data, encoding: .utf8) {
            game.variables[Self.capitalFlightKey] = raw
        }
    }
}

// MARK: - Private helpers

extension SocietyService {

    private func makeIncidentContext(state: SocietyState, inputs: SocietyInputs, game: Game) -> IncidentContext {
        // exitOpen = 1 − (mobility + finance levels)/8. P1 reads the opening
        // levels; P2: SurveillanceService's live levels.
        let mobility = Double(LayerId.mobility.openingLevel)
        let finance = Double(LayerId.finance.openingLevel)
        let exitOpen = min(1, max(0, 1 - (mobility + finance) / 8))

        let responsiveness = min(incidentPortalAnswerRates.count - 1, max(0, state.portalResponsiveness))
        let answerRate = incidentPortalAnswerRates[responsiveness]

        let custodySlack: Double
        if inputs.custodyPlaces > 0 {
            custodySlack = min(1, max(0, (inputs.custodyPlaces - inputs.held)
                                          / (BalanceConfig.societyCustodySlackBand * inputs.custodyPlaces)))
        } else {
            custodySlack = 1
        }
        let processingLoad: Double
        if inputs.capacity > 0 {
            processingLoad = max(0, inputs.backlog / inputs.capacity)
        } else {
            processingLoad = inputs.backlog > 0 ? 1 : 0
        }

        return IncidentContext(
            assemblyFactor: incidentAssemblyFactor(game: game),
            exitOpen: exitOpen,
            diasporaFactor: 1 + inputs.diasporaPull / 200,
            petitionFactor: (4 * answerRate + 1) / 2,
            learningFactor: 1 + state.protestLearning / 100,
            onlineCensorFactor: max(0, 1 - inputs.deleteRate / 1.5),
            custodySlack: custodySlack,
            processingLoad: processingLoad,
            structureFactor: inputs.securityStructureSplit ? BalanceConfig.societySplitCatchFactor : 1
        )
    }

    /// 0.9 under a strengthened assembly law, 1.0 at its default (and for a
    /// game with no laws), 1.1 when loosened (§2.6).
    private func incidentAssemblyFactor(game: Game) -> Double {
        guard let law = game.law(withId: "assembly_rights"),
              let lawState = LawState(rawValue: law.currentState) else { return 1 }
        switch lawState {
        case .strengthened: return 0.9
        case .defaultState: return 1.0
        case .modifiedWeak, .modifiedStrong, .abolished: return 1.1
        }
    }

    /// Type from the segment's weights and §2.6's modifiers, picked by one
    /// unit roll in `IncidentType.allCases` order.
    private func incidentType(for segment: SegmentId, fields: SegmentState, grievance: Double,
                              context: IncidentContext, roll: Double) -> IncidentType {
        let base = BalanceConfig.societyIncidentTypeWeights[segment.rawValue] ?? [:]
        var weights: [IncidentType: Double] = [:]
        for type in IncidentType.allCases {
            weights[type] = max(0, base[type.rawValue] ?? 0)
        }
        let org = fields.organization

        weights[.withdrawal, default: 0] *= 1 + fields.fear / 50                       // fear turns protest into inner exit
        weights[.riot, default: 0] *= (1 + max(0, grievance - 70) / 10) * (1 - org / 100)   // unorganized anger
        weights[.strike, default: 0] *= org / 30 * context.learningFactor
        weights[.protest, default: 0] *= context.learningFactor
        weights[.onlineStorm, default: 0] *= (incidentPlatformExposure[segment] ?? 1) * context.onlineCensorFactor
        weights[.petitionWave, default: 0] *= context.petitionFactor

        // Exit: closing it moves the weight to protest; the diaspora's pull
        // draws more out without taking from voice.
        let exitBase = weights[.capitalFlight, default: 0] + weights[.emigration, default: 0]
        weights[.capitalFlight, default: 0] *= context.exitOpen * context.diasporaFactor
        weights[.emigration, default: 0] *= context.exitOpen * context.diasporaFactor
        weights[.protest, default: 0] += exitBase * (1 - context.exitOpen)

        let total = IncidentType.allCases.reduce(0.0) { $0 + (weights[$1] ?? 0) }
        guard total > 0 else { return .protest }
        var cursor = roll * total
        for type in IncidentType.allCases {
            let weight = weights[type] ?? 0
            if cursor < weight { return type }
            cursor -= weight
        }
        return .protest
    }

    /// m = round(clamp(baseMag·(0.6 + 0.8u)·(0.7 + org/100)·(1 + M_r/10), 1, 20)).
    private func incidentMagnitude(profile: BalanceConfig.SocietyIncidentProfile, organization: Double,
                                   mobilization: Double, u: Double) -> Int {
        let raw = profile.baseMagnitude * (0.6 + 0.8 * u) * (0.7 + organization / 100) * (1 + mobilization / 10)
        return Int(min(20, max(1, raw)).rounded())
    }

    /// pCatch = clamp(coverage/100 · (preemptability + bonus) · (0.75 +
    /// 0.125·keyLayerLevel) · custodySlack · (1 − min(0.7, load)) ·
    /// structure, 0, 0.6).
    private func preemptionChance(profile: BalanceConfig.SocietyIncidentProfile, type: IncidentType, regionId: String,
                                  coverage: Double, inputs: SocietyInputs, context: IncidentContext) -> Double {
        let bonus = inputs.preemptBonus[regionId]?[type.rawValue] ?? 0
        // P1 reads the key layer's opening level; P2: SurveillanceService's.
        let keyLevel = profile.keyLayer.map { Double($0.openingLevel) } ?? 0
        var chance = coverage / 100 * (profile.preemptability + bonus) * (0.75 + 0.125 * keyLevel)
        chance *= context.custodySlack
        chance *= 1 - min(BalanceConfig.societyPreemptLoadCap, context.processingLoad)
        chance *= context.structureFactor
        return min(BalanceConfig.societyPreemptMax, max(0, chance))
    }

    /// d[s][r] over the game's zones, in percent summing to 100 per segment.
    /// A bare game's pseudo-region holds the whole segment; a game whose
    /// regions the geography table does not know spreads it evenly.
    private func incidentCellDistributions(zones: [String], game: Game) -> [SegmentId: [String: Double]] {
        var result: [SegmentId: [String: Double]] = [:]
        for segment in SegmentId.allCases {
            if game.regions.isEmpty, let pseudo = zones.first {
                result[segment] = [pseudo: 100]
                continue
            }
            let table = SocietyGeography.distribution(segment)
            var present: [String: Double] = [:]
            for zone in zones {
                present[zone] = table[zone] ?? 0
            }
            let total = present.values.reduce(0, +)
            if total > 0 {
                result[segment] = present.mapValues { $0 / total * 100 }
            } else {
                let even = 100 / Double(max(1, zones.count))
                result[segment] = Dictionary(uniqueKeysWithValues: zones.map { ($0, even) })
            }
        }
        return result
    }

    /// mix[r][s] for a region, in percent; the national shares for a bare
    /// game's pseudo-region and for a region the geography table does not know.
    private func incidentRegionMix(_ regionId: String, game: Game) -> [SegmentId: Double] {
        if game.regions.isEmpty { return shares() }
        return SocietyGeography.mix[regionId] ?? shares()
    }

    /// M_r = Σ_s mix[r][s]·P[r][s], in % of the region's people (§2.3).
    /// MERGE: the Cascade lane's `regionMobilization(_:regionId:game:)` is
    /// the same figure; collapse onto it (LANE-NOTES.md).
    private func incidentRegionMobilization(_ state: SocietyState, regionId: String, game: Game) -> Double {
        let mix = incidentRegionMix(regionId, game: game)
        var total = 0.0
        for segment in SegmentId.allCases {
            total += (mix[segment] ?? 0) / 100 * (state.cells[regionId]?[segment.rawValue] ?? 0)
        }
        return total
    }

    /// The segment most of a region's people belong to (ties: table order).
    private func incidentDominantSegment(in regionId: String, game: Game) -> SegmentId {
        let mix = incidentRegionMix(regionId, game: game)
        var best = SegmentId.allCases.first ?? .urbanMiddle
        var bestShare = -1.0
        for segment in SegmentId.allCases {
            let share = mix[segment] ?? 0
            if share > bestShare {
                best = segment
                bestShare = share
            }
        }
        return best
    }

    /// The first secretary's hide share for suppressed incidents (§2.8's
    /// regional report): 0.15 + 0.02·statDistortion, +0.1 for a baron; 0
    /// where the post is vacant, since nobody is there to hide them.
    /// MERGE: §2.8's figure is the Instruments lane's
    /// `governorHideShare(regionId:game:)`; collapse onto it and keep or drop
    /// the vacancy rule there (LANE-NOTES.md).
    private func incidentHideShare(regionId: String, game: Game) -> Double {
        guard let region = game.regions.first(where: { $0.regionId == regionId }),
              region.governor != nil else { return 0 }
        var hide = 0.15 + 0.02 * Double(game.statDistortion(for: regionId))
        if let board = NomenklaturaService.shared.board(in: game),
           let post = NomenklaturaCatalog.posts.first(where: { $0.regionId == regionId }),
           NomenklaturaService.shared.isBaron(postId: post.id, board: board, game: game) {
            hide += 0.1
        }
        return min(0.9, max(0, hide))
    }
}
