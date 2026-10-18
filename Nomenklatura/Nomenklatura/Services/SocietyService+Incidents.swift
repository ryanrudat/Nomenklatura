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
//  (the capital-flight amount is charged in processEconomy's step 2c″ a turn
//  later, 8.2.6; it is kept under game.variables["society_capital_flight"]).
//
//  Determinism. Every fired cell draws the same five rolls (type, size,
//  catch, visibility, regime-knows) in the same order whatever its outcome,
//  and a blackout region still rolls, so the draw count depends only on
//  which cells fired. The Year 99 anniversary roll (the Cascade lane's
//  `rollAnniversaryProtest`) follows the cell draws, on the stream they
//  hand back; when it fires, its catch and visibility rolls follow (two
//  draws, blackout or not). Nothing here tie-breaks on an id string.
//
//  Exits (post-merge balance ruling, 2026-10-18). Withdrawal, capital
//  flight and emigration have censor reach "—": one nobody saw is unseen,
//  not censored (`isUnseenExit`), and withdrawal is never visible nor
//  known to the regime ("no instrument sees it", `isUnobservable`). They
//  keep the five draws and their per-type effects.
//
//  One writer each (§8.2.5). Owned elsewhere and not repeated here:
//  - a visible incident's organization +0.3·m/5 (cap +2): the Dynamics
//    lane's `updateOrganization`, from last turn's `state.incidents`;
//  - a preempted incident's pent +0.25·m: the Dynamics lane's
//    `quietPreemption` row (§2.4), landing when the impulse this file
//    enqueues applies at the start of the next step;
//  - the stability change: the Ledgers lane's `applyStabilityChange`, from
//    the incidents and `societyIncidentTypes`' impact column;
//  - the sparks and the suppressed local spark: the Cascade lane, from the
//    incidents' outcomes (no spark from a `zoneBlackout` region);
//  - the −0.3 IQ* term per preemption: the Instruments lane, counting
//    `.preempted` incidents.
//
//  What this lane reads from the other lanes' state: `cells` (the Cascade
//  lane's participation, through its `regionMobilization`, and the Dynamics
//  lane's grievance deviation, through its `storedCellDeviation`),
//  `pentSegment`, `portalResponsiveness` and `protestLearning` (the Levers
//  lane's, ruling R2).
//

import Foundation

/// What every draw in a turn shares: the law, exit, Portal, learning,
/// censor and §3 funnel terms, computed once from the inputs and the state.
private struct IncidentContext {
    /// 0.9 under a strengthened assembly law, 1.0 at its default, 1.1 loosened (§2.6).
    let assemblyFactor: Double
    /// §2.9's assembly-law preemptability term: +0.1 strengthened, −0.05
    /// modifiedWeak, 0 otherwise.
    let lawPreemptability: Double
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
    /// Then the Year 99 anniversary protest roll (§2.7) and, on an
    /// anniversary turn past ruling R7's quiet turns, the pent-stock
    /// releases, appended after the cell draws.
    func drawIncidents(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) -> [SocietyIncident] {
        var rng = game.rng
        let turn = game.turnNumber
        let zones = SocietyGeography.zones(in: game)
        let distribution = incidentCellDistributions(zones: zones)
        let shares = shares()
        let context = makeIncidentContext(state: state, inputs: inputs, game: game)
        let cellGrievances = incidentCellGrievances(state, zones: zones)
        var incidents: [SocietyIncident] = []

        for regionId in zones {
            let zoneFactor = inputs.zoneAssemblyFactor[regionId] ?? 1
            let blackout = inputs.zoneBlackout.contains(regionId)
            let mobilization = regionMobilization(state, regionId: regionId, game: game)
            let hideShare = suppressedIncidentHideShare(regionId: regionId, game: game)

            for segment in SegmentId.allCases {
                let fields = state[segment]
                let d = distribution[segment]?[regionId] ?? 0          // a fraction of the segment
                let share = shares[segment] ?? 0
                let cellWeight = share / 100 * d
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
                let pVisible = incidentVisibility(profile: profile, magnitude: magnitude, inputs: inputs)

                // Preemption first; under a blackout nothing that happens is
                // seen (§2.4). An exit the censor cannot reach that nobody saw
                // is stored as `.suppressed` but read as unseen
                // (`isUnseenExit`): no censorship happened to it.
                let outcome: IncidentOutcome
                if catchRoll < pCatch {
                    outcome = .preempted
                } else if !blackout && visibleRoll < pVisible {
                    outcome = .visible
                } else {
                    outcome = .suppressed
                }

                // Visible and preempted incidents are always known; a suppressed
                // one with chance coverage/100 × (1 − the governor's hide share),
                // except a type no instrument sees (withdrawal), which is never
                // known. The knows roll is drawn above either way.
                let regimeKnows = outcome == .suppressed
                    ? !profile.isUnobservable && knowsRoll < coverage / 100 * (1 - hideShare)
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

        // The Year 99 anniversary protest (§2.7, the Cascade lane's roll):
        // one game.rng draw an anniversary turn, marked so the cascade does
        // not draw it again. Returned among the turn's incidents, it enters
        // the feed, the stability change and the card candidates. It is an
        // ordinary protest incident (§2.6 exempts only pent releases from
        // censorship), so it takes §2.6's preemption and visibility rolls:
        // both drawn whenever it fires, in that order, even under a
        // blackout (the roll is still drawn, §2.4), so the stream depends
        // only on whether it fired. Caught: Preempted (quietPreemption,
        // I = m, through `resolveIncidentEffects`). Otherwise Visible unless
        // the capital is blacked out or the visibility roll fails, then
        // Suppressed. The regime knows its own date either way.
        if var protest = rollAnniversaryProtest(game: game) {
            var rng = game.rng
            let catchRoll = Double.random(in: 0..<1, using: &rng)
            let visibleRoll = Double.random(in: 0..<1, using: &rng)
            game.rng = rng

            let segment = SegmentId(rawValue: protest.segment) ?? .youth
            let profile = Self.incidentProfile(protest.type)
            let coverage = inputs.coverage[segment] ?? state[segment].coverage
            let pCatch = preemptionChance(profile: profile, type: protest.type, regionId: protest.regionId,
                                          coverage: coverage, inputs: inputs, context: context)
            let pVisible = incidentVisibility(profile: profile, magnitude: protest.magnitude, inputs: inputs)
            if catchRoll < pCatch {
                protest.outcome = .preempted
            } else if !inputs.zoneBlackout.contains(protest.regionId) && visibleRoll < pVisible {
                protest.outcome = .visible
            } else {
                protest.outcome = .suppressed
            }
            protest.regimeKnows = true
            incidents.append(protest)
        }

        // An anniversary (the Red Pass Spring's, or the second one a forced
        // clearing of the Square adds) releases every pent stock (§2.6,
        // §2.7), never in the quiet turns (ruling R7; §4.9: before turn 5 a
        // date does nothing). A region under a connectivity suspension keeps
        // its stock: censorship has not failed there, and the suspension's
        // end releases it (§2.4). A Hold's night is a connectivity blackout
        // everywhere (§2.7, "no new sparks"), so on a Hold turn every stock
        // is kept rather than released into a round that sparks nothing; the
        // Hold's end is then a suspension ending (Cascade lane's ruling).
        // Draws no RNG.
        if isAnniversaryTurn(game: game) && !isSquareHoldActive(game: game) {
            for regionId in zones where !inputs.zoneBlackout.contains(regionId) {
                if let release = releasePentStock(&state, regionId: regionId, turn: turn, game: game) {
                    incidents.append(release)
                }
            }
        }
        // P2/P3: the other release triggers — a §4 suppressed-topic leak or
        // a true rumor surfacing about the region, a §3 breach (every
        // region), friction lowered, a connectivity suspension ending — call
        // `releasePentStock` inside the society step, before this function
        // returns, so the release reaches the cascade, the stability change
        // and the cards. A trigger that fires outside the step needs a
        // pending-release queue in `SocietyState` drained here (integrator).

        return incidents
    }

    /// Apply the outcome table: suppressed incidents raise the cell's
    /// grievance, cost credibility (through §4) and feed the pent stock,
    /// except an exit the censor cannot reach, which nobody censored
    /// (`isUnseenExit`); preempted ones send `quietPreemption` (whose §2.4 row adds the pent
    /// +0.25·m). Then the per-type effects (strike output, withdrawal,
    /// flight, emigration, minority unrest). A visible incident is a spark
    /// (the Cascade lane) and raises organization next step (the Dynamics
    /// lane); the stability change is the Ledgers lane's. Draws no RNG.
    func resolveIncidentEffects(_ state: inout SocietyState, incidents: [SocietyIncident], inputs: SocietyInputs, game: Game) {
        let zones = SocietyGeography.zones(in: game)
        let distribution = incidentCellDistributions(zones: zones)

        // Stocks decay before this turn's additions: the pent stock 10% a
        // turn (§2.6), withdrawal 20% (§2.6 "Effects by type"; no other lane
        // decays it).
        for regionId in state.pent.keys.sorted() {
            state.pent[regionId] = (state.pent[regionId] ?? 0) * (1 - BalanceConfig.societyPentDecay)
        }
        for segment in SegmentId.allCases {
            var fields = state[segment]
            fields.withdrawal *= (1 - BalanceConfig.societyIncidentWithdrawalDecay)
            state[segment] = fields
        }

        var suppressedByRegion: [String: [SegmentId: Double]] = [:]
        var flightAmount = 0.0

        for incident in incidents {   // draw order
            guard let segment = SegmentId(rawValue: incident.segment) else { continue }
            let m = Double(incident.magnitude)
            let regionId = incident.regionId

            switch incident.outcome {
            case .visible:
                // The spark (r, s, m) is the incident itself: runCascadeRound
                // reads this array. The organization +0.3·m/5 is the Dynamics
                // lane's (next step's updateOrganization), not repeated here.
                break

            case .suppressed where Self.isUnseenExit(incident):
                // An exit nobody saw (withdrawal, capital flight, emigration):
                // unseen, not censored. None of the Suppressed row (no cell
                // grievance, no credibility cost, no pent stock); its
                // per-type effects below still apply.
                break

            case .suppressed:
                // The cell's grievance +0.2·m/5. A cell is d[s][r] of its
                // segment, so the segment's mean rises by the cell's share;
                // the regional deviation is the Dynamics lane's (§2.3).
                let d = distribution[segment]?[regionId] ?? 0
                var fields = state[segment]
                fields.grievance = min(100, fields.grievance
                                       + BalanceConfig.societyIncidentSuppressedGrievance * m / 5 * d)
                state[segment] = fields
                ControlHooks.shockCredibility(-BalanceConfig.societyIncidentSuppressedCredibility,
                                              reason: "incident_suppressed", game: game)
                state.pent[regionId, default: 0] += BalanceConfig.societyPentGain * m
                suppressedByRegion[regionId, default: [:]][segment, default: 0] += m
                // The local spark 0.3·m with no spread is the Cascade lane's.

            case .preempted:
                // Never happened: the organizers go quietly (§2.4's row). The
                // row's pent +0.25·I_loc (I_loc = m) lands with the impulse.
                enqueue(SocietyImpulse.on(segment, kind: .quietPreemption, regionId: regionId,
                                          intensity: m, visible: false, source: "incident_preemption"),
                        game: game)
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
                flightAmount += m / BalanceConfig.societyIncidentFlightRevenueDivisor
                var fields = state[.entrepreneurs]
                incidentRaiseReal(&fields, by: BalanceConfig.societyIncidentFlightRealGain * m)
                state[.entrepreneurs] = fields
                // P5: §6's diasporaSize += m/8 (read a turn later, 8.2.3).

            case .emigration:
                var fields = state[segment]
                incidentRaiseReal(&fields, by: BalanceConfig.societyIncidentEmigrationRealGain * m)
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

        // Capital flight: next turn's "Capital flight" line (8.2.6), kept
        // outside society_state so processEconomy reads it without the step.
        if flightAmount > 0 {
            recordCapitalFlight(flightAmount, turn: game.turnNumber, game: game)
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
        // §2.6's `religiousRevival` "at a faith house" for a minority
        // incident needs a venue on the candidate (Models/Society.swift) and
        // a rule for when one is at a faith house; until both exist every
        // minorityUnrest raises `ethnicTension` (RegionSecessionService.cardType).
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

// MARK: - The table and the pent stock

extension SocietyService {

    /// A pent-stock release's incident id starts with this. §2.6: no
    /// censorship damps such a spark, so the cascade skips spreadCut and the
    /// breakthrough factor for it.
    static let pentReleaseIdPrefix = "pent:"

    /// §2.6's row for a type, with a middling fallback for a row the config
    /// has lost.
    static func incidentProfile(_ type: IncidentType) -> BalanceConfig.SocietyIncidentProfile {
        BalanceConfig.societyIncidentTypes[type.rawValue]
            ?? BalanceConfig.SocietyIncidentProfile(baseMagnitude: 3, visibility: 0.5, censorReach: 0.5,
                                                    preemptability: 0.3, keyLayer: nil, stabilityImpact: 0.5, card: nil)
    }

    /// An exit the censor cannot reach (withdrawal, capital flight,
    /// emigration) that nobody saw. It is stored as `.suppressed` (no fourth
    /// outcome, so `SocietyIncident` decodes as before), but no censorship
    /// happened to it: `resolveIncidentEffects` skips the Suppressed row,
    /// the cascade takes no local spark from it and the stability change
    /// no suppressed cost. Its per-type effects still apply.
    static func isUnseenExit(_ incident: SocietyIncident) -> Bool {
        incident.outcome == .suppressed && incidentProfile(incident.type).isUncensorable
    }

    /// pVisible = clamp(visibility·(1 − deleteRate·censorReach) + 0.05·m, 0, 1)
    /// (§2.6). A type no instrument sees (base visibility 0: withdrawal,
    /// `isUnobservable`) is never visible, whatever its size.
    func incidentVisibility(profile: BalanceConfig.SocietyIncidentProfile, magnitude: Int,
                            inputs: SocietyInputs) -> Double {
        guard !profile.isUnobservable else { return 0 }
        return min(1, max(0, profile.visibility * (1 - inputs.deleteRate * profile.censorReach)
                             + BalanceConfig.societyIncidentMagnitudeVisibility * Double(magnitude)))
    }

    /// Release a region's pent stock (§2.6): a visible protest of magnitude
    /// pent/2 in the region's most-suppressed segment, which no censorship
    /// damps (the Cascade lane reads `pentReleaseIdPrefix`). Returns nil
    /// when there is nothing to release. Draws no RNG. The anniversary
    /// calls it from `drawIncidents`; §3's and §4's triggers (P2/P3) call it
    /// from inside the step and add the result to the turn's incidents.
    func releasePentStock(_ state: inout SocietyState, regionId: String, turn: Int, game: Game) -> SocietyIncident? {
        let pent = state.pent[regionId] ?? 0
        let magnitude = Int((pent / BalanceConfig.societyPentReleaseDivisor).rounded())
        guard magnitude >= 1 else { return nil }
        state.pent[regionId] = 0
        let segment = state.pentSegment[regionId].flatMap(SegmentId.init(rawValue:))
            ?? incidentDominantSegment(in: regionId, game: game)
        return SocietyIncident(
            id: "\(Self.pentReleaseIdPrefix)\(turn):\(regionId)",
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
    /// odds and the riot modifier, per zone and segment. dev[r][s] is §2.3's,
    /// read through the Dynamics lane's `storedCellDeviation` (written by
    /// `recomputeCells` earlier in the step; 0 before the first one).
    func incidentCellGrievances(_ state: SocietyState, zones: [String]) -> [String: [SegmentId: Double]] {
        var result: [String: [SegmentId: Double]] = [:]
        for regionId in zones {
            var row: [SegmentId: Double] = [:]
            for segment in SegmentId.allCases {
                let deviation = storedCellDeviation(state, regionId: regionId, segment: segment)
                row[segment] = min(100, max(0, state[segment].grievance + deviation))
            }
            result[regionId] = row
        }
        return result
    }

    /// The share of a region's suppressed incidents its first secretary
    /// keeps from the center (§2.8's regional report): 0.15 +
    /// 0.02·statDistortion, +0.1 for a baron, at most 0.9; 0 where the post
    /// is vacant, since nobody is there to hide them. The `regimeKnows`
    /// roll reads it; the Instruments lane's report note words the same share.
    func suppressedIncidentHideShare(regionId: String, game: Game) -> Double {
        guard let region = game.regions.first(where: { $0.regionId == regionId }),
              region.governor != nil else { return 0 }
        var hide = BalanceConfig.societyRegionalHideBase
            + BalanceConfig.societyRegionalHidePerDistortion * Double(game.statDistortion(for: regionId))
        if let board = NomenklaturaService.shared.board(in: game),
           let post = NomenklaturaCatalog.posts.first(where: { $0.regionId == regionId }),
           NomenklaturaService.shared.isBaron(postId: post.id, board: board, game: game) {
            hide += BalanceConfig.societyRegionalHideBaron
        }
        return min(0.9, max(0, hide))
    }
}

// MARK: - The capital-flight line (§2.6, 8.2.6)

/// The contract with `EconomyService` (step 2c″): under
/// `game.variables["society_capital_flight"]`, a JSON `[String: Double]`
/// (sorted keys) of the turn the incidents happened → that turn's amount,
/// Σ m/3, positive. processEconomy charges and removes every entry older
/// than the current turn; this lane only adds and never prunes, so nothing
/// uncharged is lost.
extension SocietyService {
    static var capitalFlightKey: String { EconomyService.societyCapitalFlightKey }

    /// The uncharged capital-flight amounts by turn (empty when none).
    func capitalFlightEntries(game: Game) -> [String: Double] {
        guard let raw = game.variables[Self.capitalFlightKey],
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: Double].self, from: data) else {
            return [:]
        }
        return decoded
    }

    /// The signed "Capital flight" revenue line for the incidents of `turn`
    /// (negative is money leaving; 0 when none or already charged).
    func capitalFlightLine(forTurn turn: Int, game: Game) -> Double {
        -(capitalFlightEntries(game: game)[String(turn)] ?? 0)
    }

    private func recordCapitalFlight(_ amount: Double, turn: Int, game: Game) {
        var entries = capitalFlightEntries(game: game)
        entries[String(turn), default: 0] += amount
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(entries), let raw = String(data: data, encoding: .utf8) {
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

        let answerRate = Self.portalAnswerRate(state.portalResponsiveness)

        // With no custody places nobody can be held: no slack (§2.1's clamp
        // at its limit), so nothing is caught.
        let custodySlack: Double
        if inputs.custodyPlaces > 0 {
            custodySlack = min(1, max(0, (inputs.custodyPlaces - inputs.held)
                                          / (BalanceConfig.societyCustodySlackBand * inputs.custodyPlaces)))
        } else {
            custodySlack = 0
        }
        let processingLoad: Double
        if inputs.capacity > 0 {
            processingLoad = max(0, inputs.backlog / inputs.capacity)
        } else {
            processingLoad = inputs.backlog > 0 ? 1 : 0
        }

        let lawState = incidentAssemblyLawState(game: game)
        return IncidentContext(
            assemblyFactor: incidentAssemblyFactor(lawState),
            lawPreemptability: incidentAssemblyLawEffect("preemptability", state: lawState) ?? 0,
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

    /// The assembly law's state; the default for a game with no laws.
    private func incidentAssemblyLawState(game: Game) -> LawState {
        guard let law = game.law(withId: "assembly_rights"),
              let lawState = LawState(rawValue: law.currentState) else { return .defaultState }
        return lawState
    }

    /// One of §2.9's assembly-law effects from the Levers lane's
    /// `societyAssemblyLawEffects`, through the Levers lane's one resolver
    /// (`SocietyService.lawEffect`: a state's own row; `loosened.*` for
    /// modifiedStrong and abolished). nil with no row.
    private func incidentAssemblyLawEffect(_ name: String, state: LawState) -> Double? {
        Self.lawEffect(BalanceConfig.societyAssemblyLawEffects, name, state: state)
    }

    /// 0.9 under a strengthened assembly law, 1.0 at its default, 1.1 when
    /// loosened (§2.6).
    private func incidentAssemblyFactor(_ state: LawState) -> Double {
        switch state {
        case .defaultState: return 1.0
        case .strengthened: return incidentAssemblyLawEffect("incidentFactor", state: state) ?? 0.9
        case .modifiedWeak, .modifiedStrong, .abolished:
            return incidentAssemblyLawEffect("incidentFactor", state: state) ?? 1.1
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
        weights[.onlineStorm, default: 0] *= (BalanceConfig.societyPlatformExposure[segment.rawValue] ?? 1) * context.onlineCensorFactor
        weights[.petitionWave, default: 0] *= context.petitionFactor

        // P2/P5 (§2.2's tool reactions): an account freeze doubles the
        // entrepreneurs' capital-flight weight in its zone for 4 turns (§3
        // `srv_account_freeze`), and family pressure abroad multiplies youth
        // emigration by 0.8 for 4 turns (§6 `abroad_family_pressure`). They
        // arrive as a per-zone, per-segment type multiplier in the inputs
        // (not yet in `SocietyInputs`) and apply here, before the exit
        // transfer below.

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
    /// structure, 0, 0.6), the preemptability shifted by §2.9's assembly
    /// law. A type no layer can catch (preemptability 0: withdrawal) stays
    /// uncatchable under any law.
    private func preemptionChance(profile: BalanceConfig.SocietyIncidentProfile, type: IncidentType, regionId: String,
                                  coverage: Double, inputs: SocietyInputs, context: IncidentContext) -> Double {
        let bonus = inputs.preemptBonus[regionId]?[type.rawValue] ?? 0
        let preemptability = profile.preemptability > 0
            ? max(0, profile.preemptability + context.lawPreemptability)
            : profile.preemptability
        // P1 reads the key layer's opening level; P2: SurveillanceService's.
        let keyLevel = profile.keyLayer.map { Double($0.openingLevel) } ?? 0
        var chance = coverage / 100 * (preemptability + bonus) * (0.75 + 0.125 * keyLevel)
        chance *= context.custodySlack
        chance *= 1 - min(BalanceConfig.societyPreemptLoadCap, context.processingLoad)
        chance *= context.structureFactor
        return min(BalanceConfig.societyPreemptMax, max(0, chance))
    }

    /// d[s][r] over the game's zones as fractions summing to 1 per segment:
    /// the Dynamics lane's `zoneShares` (summed in sorted zone order; a bare
    /// game's pseudo-region holds the whole segment; zones the geography
    /// does not know share it evenly).
    private func incidentCellDistributions(zones: [String]) -> [SegmentId: [String: Double]] {
        var result: [SegmentId: [String: Double]] = [:]
        for segment in SegmentId.allCases {
            result[segment] = zoneShares(of: segment, zones: zones)
        }
        return result
    }

    /// Raise a segment's real support and keep its falsification (the
    /// Dynamics lane's convention when real moves): expressed moves with it,
    /// clamped as §2.3 clamps the stock.
    private func incidentRaiseReal(_ fields: inout SegmentState, by delta: Double) {
        let falsification = fields.falsification
        fields.realSupport = min(100, max(0, fields.realSupport + delta))
        let kept = min(BalanceConfig.societyFalsificationCap, max(0, 100 - fields.realSupport), max(0, falsification))
        fields.expressedSupport = fields.realSupport + kept
    }

    /// mix[r][s] for a region, in percent; the national shares for a bare
    /// game's pseudo-region and for a region the geography table does not know.
    private func incidentRegionMix(_ regionId: String, game: Game) -> [SegmentId: Double] {
        if game.regions.isEmpty { return shares() }
        return SocietyGeography.mix[regionId] ?? shares()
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
}
