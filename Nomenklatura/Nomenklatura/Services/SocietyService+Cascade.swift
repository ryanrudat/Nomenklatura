//
//  SocietyService+Cascade.swift
//  Nomenklatura
//
//  P1 lane: Cascade (design §2.7). Owns the one cascade round a turn over
//  the 49 cells (thresholds, the surprise factor, local and spilled
//  participation, sparks), the stages, the tipping point X* and
//  `cascadeRisk` (true and estimated), `cascadeOutlook`, the Year 99
//  anniversary (threshold shifts and the protest roll), the uprising clock
//  and Founders' Square: staging the card, `applySquareResponse` for Force /
//  Concede / Hold, dismissal defaults and the `end_kind` losses. The Square's
//  Force roll draws game.rng outside the step and threads it itself.
//
//  The stage drain (0/0/1/2/4 stability a turn) is part of §2.6's Δstability
//  and is applied in one place only: the Ledgers lane's
//  `applyStabilityChange`, which reads `state.stage` (set here) through
//  `stageDrain(_:)`. This lane writes no stability for the stage.
//
//  Cells. `state.cells[regionId][segment]` is the cell's participation P in
//  % of the segment's people in that region (the documented schema). The
//  Dynamics lane stores its grievance deviation dev[r][s] beside it under
//  "<segment>.dev"; this lane reads it only through the Dynamics lane's
//  `storedCellDeviation(_:regionId:segment:)`, the one reader of that key.
//  The dissent pool D[r][s] = clamp(100 − real + dev) is computed, not stored.
//
//  The Square's responses arrive through `EventResponseRoute.society` and
//  `ControlRouteHandlers.register(.society, …)`; `ensureRouteRegistered()`
//  runs from the step and from `applySquareResponse`, and must also run from
//  the game creation and load paths (p1-integration.md), because a saved
//  queue can hold a society: event the Desk pops before the step has run.
//
//  The estimate. `cascadeRiskEstimate`, its band and `cascadeOutlookEstimate`
//  read the regime's best figure for each segment's real support, in the
//  Instruments lane's order (its `estimate(.realSupport, …)`): a survey valid
//  this turn (`isSurveyValid`), else the latest Data Administration reading,
//  else the latest survey however stale (the inherited Year 103 one
//  included), else — only in a bare game with no readings at all — the
//  truth shaded by the Director's bias with his half-width. Fear and
//  organization: the latest Data Administration reading, else the truth (no
//  other instrument measures them). Injustice and the cells' deviations are
//  the truth: injustice is the stock of the regime's own acts, and no
//  instrument reads a single cell. The surprise factor in the estimate
//  reads the people's gap belief displaced by the regime's own error in
//  national real support, so a regime that overrates private support
//  underrates its risk (§2.7), and exact readings reproduce the true risk.
//  `refreshCascadeMeasures` recomputes the truth and the estimate; it is
//  pure in the state, so the bootstrap and a post-readings refresh can call it.
//
//  RNG: `rollAnniversaryProtest` (one draw an anniversary turn, inside the
//  step: the Incidents lane's `drawIncidents` calls it right after the cell
//  draws, and draws the fired protest's catch and visibility rolls itself)
//  and the Force roll (one draw, outside the step) thread
//  `var rng = game.rng … game.rng = rng` themselves. Nothing else here
//  draws; the round itself draws nothing.
//
//  `applySquareResponse` runs outside the step (the Desk and the harness
//  answer between turns): it loads, changes and saves the state itself,
//  then sends its impulses through `enqueue` and calls the other services'
//  seams only after that save, so a seam that writes society state is never
//  overwritten by a stale copy.
//

import Foundation

/// Ids this lane reads. The §2.2/§2.3 tunables it once mirrored here
/// (θ₀, fear decay, the memory floors, the fear floor's coefficients,
/// injustice decay, the region-repression θ weight) are read from their
/// owners' BalanceConfig statics since the P1 merge.
private enum CascadeBorrowed {
    /// Posts the Square reads (NomenklaturaPosts): the Director of State
    /// Protection takes the reliance (§3.5); the Commander of the Capital
    /// Military District and the Minister of Internal Affairs move the odds.
    static let stateSecurityPostId = "state_protection"
    static let garrisonPostId = "capital_district"
    static let ministerPostId = "internal_affairs"
    static let capitalZoneId = "zone_1"
}

/// A spark into this turn's round: a visible incident anywhere, or a
/// suppressed one in its own region (§2.7). `undamped` marks a pent-stock
/// release (the Incidents lane's `pentReleaseIdPrefix` ids), which no
/// censorship damps (§2.6): its remote reach ignores c and it takes no
/// breakthrough factor (there was no filter to break through).
private struct CascadeSpark {
    let regionId: String
    let segment: SegmentId
    let magnitude: Double
    let visible: Bool
    let undamped: Bool
}

/// The zones a game runs on, with mix[r][s] and d[s][r] (§2.2). A bare game
/// with no regions runs on one pseudo-zone carrying the national shares.
private struct CascadeGeography {
    let zones: [String]
    private let isPseudo: Bool
    private let populations: [String: Double]
    /// d[s][r], percent of the segment living in each zone, over this game's zones.
    private let distribution: [SegmentId: [String: Double]]

    init(game: Game) {
        let zones = SocietyGeography.zones(in: game)
        self.zones = zones
        let isPseudo = game.regions.isEmpty
        self.isPseudo = isPseudo

        var populations: [String: Double] = [:]
        for zone in zones {
            if let known = SocietyGeography.populations[zone] {
                populations[zone] = known
            } else if let region = game.regions.first(where: { $0.regionId == zone }) {
                populations[zone] = max(1, Double(region.population))
            } else {
                populations[zone] = 1
            }
        }
        self.populations = populations

        var distribution: [SegmentId: [String: Double]] = [:]
        for segment in SegmentId.allCases {
            var raw: [String: Double] = [:]
            for zone in zones {
                let mix = isPseudo
                    ? Double(segment.openingShare)
                    : (SocietyGeography.mix[zone]?[segment] ?? Double(segment.openingShare))
                raw[zone] = (populations[zone] ?? 1) * mix
            }
            // Summed in the zones' sorted order, never in Dictionary order
            // (hash-seeded per launch), so d[s][r] is bit-identical across launches.
            let total = zones.reduce(0.0) { $0 + (raw[$1] ?? 0) }
            distribution[segment] = total > 0 ? raw.mapValues { $0 / total * 100 } : [:]
        }
        self.distribution = distribution
    }

    /// mix[r][s], percent of the zone's people.
    func mix(_ zone: String, _ segment: SegmentId) -> Double {
        if isPseudo { return Double(segment.openingShare) }
        return SocietyGeography.mix[zone]?[segment] ?? Double(segment.openingShare)
    }

    /// d[s][r], percent of the segment living in the zone.
    func share(of segment: SegmentId, in zone: String) -> Double {
        distribution[segment]?[zone] ?? 0
    }

    func population(_ zone: String) -> Double {
        populations[zone] ?? 1
    }

    var capitalZone: String? {
        zones.contains(CascadeBorrowed.capitalZoneId) ? CascadeBorrowed.capitalZoneId : zones.first
    }
}

extension SocietyService {

    // MARK: - Keys

    /// §7.6's ending kind: "square_refused" or "square_streets" (read by
    /// GameEngine.checkLossConditions, GameOverView and RegimeVerdict).
    static let endKindKey = "end_kind"
    static let endKindRefused = "square_refused"
    static let endKindStreets = "square_streets"
    /// §10.5.8's garrison rotation, written by the Military-Political bureau:
    /// the turn its Force bonus runs out, and 1 when the rotation started
    /// within 16 turns of the last one's end (half the bonus).
    static let garrisonRotatedUntilKey = "garrison_rotated_until"
    static let garrisonRotationHalvedKey = "garrison_rotation_halved"
    /// Every Square answer's response id starts with this.
    static let squareResponsePrefix = "society:square_"
    /// The turn a Hold was answered: that turn's round runs under curfew.
    static let squareHoldTurnKey = "society_square_hold_turn"
    /// The turns Founders' Square was cleared by force, comma-separated in
    /// order (a single turn reads as a one-entry list): each clearing's
    /// quarter is an anniversary, so a second clearing in another quarter
    /// adds a date rather than replacing the first (§2.7, §4.9).
    static let squareAnniversaryTurnKey = "society_square_anniversary_turn"
    /// The Force odds the waiting Square card printed (5–95; absent when no
    /// card waits). The answer rolls against these, so the shown and rolled
    /// chances agree (§10's rule) even if the board moves before the answer.
    static let squareStagedOddsKey = "society_square_force_odds"
    /// The turn the anniversary protest roll was last drawn (one draw a turn, whoever calls first).
    static let anniversaryRolledKey = "society_anniversary_rolled"
    /// After a concession the crowd's new leaders are unknown: Data
    /// Administration organization bands ×1.5 until this turn (Instruments lane reads it).
    static let assessmentOrgBandUntilKey = "society_assessment_org_band_until"
    /// The anniversary protest's incident id prefix.
    static let anniversaryIncidentPrefix = "anniversary_protest_"
    /// The key this lane once wrote beside each cell's participation for its
    /// dissent pool. Nothing reads it; the round removes it from old states,
    /// so a cell row holds only P and the Dynamics lane's ".dev".
    private static let retiredCellDissentSuffix = ".D"

    // MARK: - The round (§2.7)

    /// One round: for each cell, X from local and spilled participation plus
    /// this turn's sparks, P = D·(F(X;θ) − F(0;θ)) with the persistence
    /// floor; then `gapBelief` moves a quarter toward the true gap.
    func runCascadeRound(_ state: inout SocietyState, incidents: [SocietyIncident], inputs: SocietyInputs, game: Game) {
        let turn = game.turnNumber
        let geo = CascadeGeography(game: game)

        // Expired threshold shifts go; the live ones and this turn's
        // anniversary shift enter θ. Concession and reassessment shifts are
        // written by their owners; this lane only reads them.
        state.thresholdShifts.removeAll { $0.untilTurn < turn }
        let shifts = liveThresholdShifts(state, game: game)

        // A Hold answered this turn: one round of curfew and blackout.
        let holdActive = isSquareHoldActive(game: game)
        let spreadCut = holdActive
            ? BalanceConfig.societySquareHoldSpreadCut
            : min(1, max(0, BalanceConfig.societySpreadCutPerDelete * inputs.deleteRate))
        let c = 1 - spreadCut
        let sigma = surpriseFactor(state)

        // Sparks: visible incidents anywhere, suppressed ones in their own
        // region (not an unseen exit, which nobody censored); none from a
        // zone under a connectivity suspension (§2.4), none under the
        // curfew. The Year 99 anniversary protest arrives among the
        // incidents: the Incidents lane's `drawIncidents` draws
        // `rollAnniversaryProtest` and its outcome rolls and returns it.
        var sparks: [CascadeSpark] = []
        if !holdActive {
            for incident in incidents where !inputs.zoneBlackout.contains(incident.regionId) {
                guard let segment = SegmentId(rawValue: incident.segment) else { continue }
                switch incident.outcome {
                case .visible:
                    sparks.append(CascadeSpark(regionId: incident.regionId, segment: segment,
                                               magnitude: Double(incident.magnitude), visible: true,
                                               undamped: incident.id.hasPrefix(Self.pentReleaseIdPrefix)))
                case .suppressed where Self.isUnseenExit(incident):
                    // An exit nobody saw was never censored: no local spark.
                    continue
                case .suppressed:
                    sparks.append(CascadeSpark(regionId: incident.regionId, segment: segment,
                                               magnitude: Double(incident.magnitude), visible: false,
                                               undamped: false))
                case .preempted:
                    continue
                }
            }
        }

        // Last round's participation and each region's mobilization.
        var oldP: [String: [SegmentId: Double]] = [:]
        var oldM: [String: Double] = [:]
        for zone in geo.zones {
            var row: [SegmentId: Double] = [:]
            for segment in SegmentId.allCases {
                row[segment] = participation(state, regionId: zone, segment: segment)
            }
            oldP[zone] = row
            oldM[zone] = regionMobilization(state, regionId: zone, geo: geo)
        }

        // The other regions' mean mobilization, population-weighted, the
        // capital counted twice.
        func spill(excluding zone: String) -> Double {
            var total = 0.0
            var weight = 0.0
            for other in geo.zones where other != zone {
                let w = geo.population(other) * (other == CascadeBorrowed.capitalZoneId ? 2 : 1)
                total += w * (oldM[other] ?? 0)
                weight += w
            }
            return weight > 0 ? total / weight : 0
        }

        let kappa = BalanceConfig.societyCascadeKappa
        let persistence = BalanceConfig.societyCascadePersistence
        let spillWeight = BalanceConfig.societyCascadeSpill
        let breakthrough = 1 + BalanceConfig.societyBreakthroughFactor * spreadCut
        let remoteBase = BalanceConfig.societyCascadeRemoteSpark
        let remote = remoteBase * c
        let capitalFactor = BalanceConfig.societyCascadeCapitalSparkFactor
        let suppressedFactor = BalanceConfig.societyCascadeSuppressedSpark
        // Ruling R22: the curfew keeps part of the capital's own crowd at home,
        // off its local term and off the persistence floor.
        let curfewZone = holdActive ? geo.capitalZone : nil
        let curfewKeep = 1 - min(1, max(0, BalanceConfig.societySquareHoldCurfew))

        for zone in geo.zones {
            let spillR = spill(excluding: zone)
            let keep = zone == curfewZone ? curfewKeep : 1
            var cells = state.cells[zone] ?? [:]
            for segment in SegmentId.allCases {
                cells.removeValue(forKey: segment.rawValue + Self.retiredCellDissentSuffix)
                let theta = cellThreshold(state, inputs: inputs, regionId: zone, segment: segment, shifts: shifts)
                let pool = cellDissent(state, regionId: zone, segment: segment)

                var numerator = 0.0
                var denominator = 0.0
                for other in SegmentId.allCases {
                    let weight = linkage(segment, other) * geo.mix(zone, other)
                    numerator += weight * (oldP[zone]?[other] ?? 0)
                    denominator += weight
                }
                let local = keep * (denominator > 0 ? numerator / denominator : 0)

                var x = sigma * (local + spillWeight * c * spillR)
                for spark in sparks {
                    let link = linkage(segment, spark.segment)
                    if spark.visible {
                        // A pent-stock release is damped by no censorship:
                        // its remote reach is 0.3 without c, and it takes no
                        // breakthrough factor (§2.6).
                        let k: Double
                        if spark.regionId == zone {
                            k = 1
                        } else {
                            k = (spark.undamped ? remoteBase : remote)
                                * (spark.regionId == CascadeBorrowed.capitalZoneId ? capitalFactor : 1)
                        }
                        x += sigma * (spark.undamped ? 1 : breakthrough) * spark.magnitude * link * k
                    } else if spark.regionId == zone {
                        x += sigma * suppressedFactor * spark.magnitude * link
                    }
                }

                let gain = max(0, logistic(x, theta: theta, kappa: kappa) - logistic(0, theta: theta, kappa: kappa))
                let previous = oldP[zone]?[segment] ?? 0
                let p = min(pool, max(pool * gain, keep * persistence * previous))
                cells[segment.rawValue] = p
            }
            state.cells[zone] = cells
        }

        // People learn slowly what others privately think.
        let drift = max(1, BalanceConfig.societySurpriseBeliefDrift)
        state.gapBelief += (nationalGap(state) - state.gapBelief) / drift
    }

    // MARK: - Stages, the clock and the Square (§2.7)

    /// Set `stage` from national participation (or the capital's), count
    /// `uprisingTurns`, recompute the tipping point, the true and estimated
    /// risk and the outlook, stage or re-queue Founders' Square, and write
    /// `end_kind` = "square_streets" on the third uprising turn. The stage's
    /// stability drain is the Ledgers lane's (it reads `state.stage`).
    func updateStageAndSquare(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        Self.ensureRouteRegistered()
        let geo = CascadeGeography(game: game)

        let national = nationalParticipation(state, geo: geo)
        let capital = geo.capitalZone.map { regionMobilization(state, regionId: $0, geo: geo) } ?? 0
        var stage = self.stage(for: national)
        if capital >= BalanceConfig.societyUprisingCapitalPct { stage = .uprising }
        let previous = state.stage
        state.stage = stage

        // The clock counts consecutive uprising steps (a Concede the Committee
        // backs starts it again, ruling R22). Holds count consecutive
        // Hold answers: Force or Concede ends the run, and so does a street
        // that has gone home altogether (quiet); a dip to mass and back is the
        // same crisis, so the next card's default is Concede (§7.4.4).
        if stage == .uprising {
            state.uprisingTurns += 1
        } else {
            state.uprisingTurns = 0
            if stage == .quiet { state.holdsInRow = 0 }
        }

        // The tipping point and the risk: the truth, then the regime's estimate.
        refreshCascadeMeasures(&state, inputs: inputs, game: game)

        if stage != previous {
            let text = stage > previous
                ? "The street is \(stage.displayName.lowercased()): \(formatPercent(national)) of the country is out."
                : "The street falls back to \(stage.displayName.lowercased()): \(formatPercent(national)) of the country is out."
            recordDriver(&state, field: .cascadeRisk, segment: nil, text: text, game: game)
        }

        // The crowd went home: a Square card still waiting has nothing to answer.
        guard stage == .uprising else {
            removePendingSquareCards(game: game)
            return
        }
        // The game is already ending at the Square, or a removal the heir
        // inherits is staged. Another system's end kind (P2's guardian
        // detention, which an heir survives) does not close the Square.
        guard !isSquareEnding(game), !game.hasStagedRemoval else { return }

        if state.uprisingTurns >= BalanceConfig.societyTurnsToCollapse {
            // The clock has run out: the regime falls in the streets (§7.6.1).
            // GameEngine.checkStreetLossConditions turns the key into the
            // loss. The step still ends in the uprising stage, so the card is
            // re-queued as on every such step (§2.7) — with Hold, Hold behind
            // it its default is Concede (§2.10 case 10) — but no answer can
            // land once the key is written.
            stageSquare(&state, national: national, capital: capital, geo: geo, final: true, game: game)
            game.variables[Self.endKindKey] = Self.endKindStreets
            game.stageStateEvent(StateEventPayload(
                id: "founders_square_fall_\(game.turnNumber)",
                stampText: "THE STREETS",
                title: "The regime fell in the streets",
                body: "For a third season the crowd on Founders' Square did not go home, and the city came to it. The garrison stayed in its barracks. By morning the Party's buildings stood open.",
                accent: .red
            ), priority: 3)
            logSquare(game, importance: 10, "Founders' Square: the third uprising turn. The regime fell in the streets.")
            return
        }

        stageSquare(&state, national: national, capital: capital, geo: geo, final: false, game: game)
    }

    /// Whether this turn's round runs under a Hold's curfew and blackout (a
    /// Hold answered this turn): spreadCut 0.7 and no new sparks anywhere,
    /// and half of the capital's own crowd kept at home (ruling R22).
    /// Other lanes that treat the night as a blackout (the pent release)
    /// should read this rather than the key.
    func isSquareHoldActive(game: Game) -> Bool {
        let turn = game.turnNumber
        return turn > 0 && game.intVariable(Self.squareHoldTurnKey) == turn
    }

    /// Whether `end_kind` holds one of the Square's two endings.
    func isSquareEnding(_ game: Game) -> Bool {
        let kind = game.variables[Self.endKindKey]
        return kind == Self.endKindRefused || kind == Self.endKindStreets
    }

    /// The true tipping point, risk and outlook, then the regime's estimate
    /// (`refreshCascadeEstimate`). Pure in the state: it reads the game's
    /// regions and variables but writes nothing to the game and draws no
    /// RNG, so the bootstrap can call it on the opening state (one formula
    /// for turn 0 and every turn after) and the step can call it again
    /// after its readings are drawn.
    func refreshCascadeMeasures(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        state.tippingPoint = tippingPoint(state, inputs: inputs, game: game)
        state.cascadeRisk = cascadeRisk(state, inputs: inputs, game: game)
        state.cascadeOutlook = cascadeRisk(outlookState(state, inputs: inputs, game: game), inputs: inputs, game: game)
        refreshCascadeEstimate(&state, inputs: inputs, game: game)
    }

    /// The regime's estimate of the risk, its band (from recomputing at the
    /// ends of the real-support band) and the estimated outlook, from the
    /// best current readings (the file header gives the fallback order).
    /// `refreshCascadeMeasures` calls it; it is pure in the state and draws
    /// nothing, so it can run again after the step's readings are drawn.
    func refreshCascadeEstimate(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        let views = estimatedViews(of: state, inputs: inputs, game: game)
        let estimate = cascadeRisk(views.center, inputs: inputs, game: game)
        let low = cascadeRisk(views.high, inputs: inputs, game: game)   // higher real support → lower risk
        let high = cascadeRisk(views.low, inputs: inputs, game: game)
        state.cascadeRiskEstimate = estimate
        state.cascadeRiskBand = abs(high - low) / 2
        state.cascadeOutlookEstimate = cascadeRisk(outlookState(views.center, inputs: inputs, game: game),
                                                   inputs: inputs, game: game)
    }

    /// The stability drain a turn at a stage (§2.7): 0 / 0 / 1 / 2 / 4. Read
    /// by the Ledgers lane's `applyStabilityChange`, the one place it is
    /// applied (inside §2.6's Δstability); this lane never applies it.
    func stageDrain(_ stage: CascadeStage) -> Double {
        let drains = BalanceConfig.societyStageDrains
        let index = stage.rank - 1
        guard index >= 0, index < drains.count else { return 0 }
        return max(0, drains[index])
    }

    /// The stage for a national participation share, in % (§2.7's bands;
    /// the capital's 15% route is `updateStageAndSquare`'s).
    func stage(for participation: Double) -> CascadeStage {
        let thresholds = BalanceConfig.societyStageThresholds
        guard thresholds.count >= 4 else {
            switch participation {
            case ..<0.5: return .quiet
            case ..<2: return .stirring
            case ..<5: return .spreading
            case ..<10: return .mass
            default: return .uprising
            }
        }
        if participation < thresholds[0] { return .quiet }
        if participation < thresholds[1] { return .stirring }
        if participation < thresholds[2] { return .spreading }
        if participation < thresholds[3] { return .mass }
        return .uprising
    }

    // MARK: - Tipping point and risk (§2.7)

    /// X*: the smallest X (0.25 steps, up to 60) with G(X) ≥ X, computed with
    /// the national shares and with the capital's mix; the lower of the two.
    func tippingPoint(_ state: SocietyState, inputs: SocietyInputs, game: Game) -> Double {
        let geo = CascadeGeography(game: game)
        let shifts = liveThresholdShifts(state, game: game)
        let sigma = surpriseFactor(state)

        var weights: [SegmentId: Double] = [:]
        var pools: [SegmentId: Double] = [:]
        var thetas: [SegmentId: Double] = [:]
        for segment in SegmentId.allCases {
            weights[segment] = Double(segment.openingShare) / 100
            pools[segment] = max(0, min(100, 100 - state[segment].realSupport))
            thetas[segment] = segmentThreshold(state, inputs: inputs, segment: segment, shifts: shifts)
        }
        var best = tippingRoute(weights: weights, pools: pools, thetas: thetas, sigma: sigma)

        if let capital = geo.capitalZone {
            best = min(best, regionTippingRoute(state, inputs: inputs, regionId: capital, shifts: shifts, sigma: sigma, geo: geo))
        }
        return best
    }

    /// clamp(100·(1 − X*/20), 0, 100).
    func cascadeRisk(_ state: SocietyState, inputs: SocietyInputs, game: Game) -> Double {
        let reference = max(1, BalanceConfig.societyTippingReference)
        let xStar = tippingPoint(state, inputs: inputs, game: game)
        return max(0, min(100, 100 * (1 - xStar / reference)))
    }

    /// A region's own X* (its detail sheet, §2.7): the capital's route run
    /// with that region's mix, dissent pools and thresholds. By default from
    /// the regime's estimate (the view `cascadeRiskEstimate` reads), since
    /// the Grid shows only estimates; `estimated: false` gives the truth, for
    /// tests and the epilogue only.
    func regionTippingPoint(regionId: String, game: Game, estimated: Bool = true) -> Double {
        let truth = self.state(in: game)
        let inputs = buildInputs(game: game)
        let geo = CascadeGeography(game: game)
        guard geo.zones.contains(regionId) else { return BalanceConfig.societyCascadeTippingMax }
        let state = estimated ? estimatedViews(of: truth, inputs: inputs, game: game).center : truth
        return regionTippingRoute(state, inputs: inputs, regionId: regionId,
                                  shifts: liveThresholdShifts(state, game: game),
                                  sigma: surpriseFactor(state), geo: geo)
    }

    private func regionTippingRoute(_ state: SocietyState, inputs: SocietyInputs, regionId: String,
                                    shifts: [ThresholdShift], sigma: Double, geo: CascadeGeography) -> Double {
        var weights: [SegmentId: Double] = [:]
        var pools: [SegmentId: Double] = [:]
        var thetas: [SegmentId: Double] = [:]
        for segment in SegmentId.allCases {
            weights[segment] = geo.mix(regionId, segment) / 100
            pools[segment] = cellDissent(state, regionId: regionId, segment: segment)
            thetas[segment] = cellThreshold(state, inputs: inputs, regionId: regionId, segment: segment, shifts: shifts)
        }
        return tippingRoute(weights: weights, pools: pools, thetas: thetas, sigma: sigma)
    }

    /// G(X) = Σ_s w_s·D_s·(F(σX;θ_s) − F(0;θ_s)); the smallest X on the grid with G(X) ≥ X.
    private func tippingRoute(weights: [SegmentId: Double], pools: [SegmentId: Double],
                              thetas: [SegmentId: Double], sigma: Double) -> Double {
        let step = max(0.01, BalanceConfig.societyCascadeTippingStep)
        let maxX = max(step, BalanceConfig.societyCascadeTippingMax)
        let kappa = BalanceConfig.societyCascadeKappa
        let steps = Int((maxX / step).rounded(.down))
        for i in 1...max(1, steps) {
            let x = Double(i) * step
            var g = 0.0
            for segment in SegmentId.allCases {
                let theta = thetas[segment] ?? 50
                let gain = logistic(sigma * x, theta: theta, kappa: kappa) - logistic(0, theta: theta, kappa: kappa)
                g += (weights[segment] ?? 0) * (pools[segment] ?? 0) * max(0, gain)
            }
            if g >= x { return x }
        }
        return maxX
    }

    // MARK: - Thresholds, surprise, linkage

    /// θ_s (§2.7): θ₀ + 0.35·fear − 0.25·org − 0.15·injustice − cascadeTerm/4
    /// + the live shifts for the segment, clamped 3–90. The regional
    /// repression term is `cellThreshold`'s.
    func segmentThreshold(_ state: SocietyState, inputs: SocietyInputs, segment: SegmentId,
                          shifts: [ThresholdShift]) -> Double {
        let fields = state[segment]
        var theta = BalanceConfig.societyThresholdBase[segment.rawValue] ?? 27
        theta += BalanceConfig.societyThresholdFearWeight * fields.fear
        theta -= BalanceConfig.societyThresholdOrgWeight * fields.organization
        theta -= BalanceConfig.societyThresholdInjusticeWeight * fields.injustice
        theta -= inputs.cascadeTerm / max(1, BalanceConfig.societyCascadeTermDivisor)
        for shift in shifts where shift.segment == nil || shift.segment == segment.rawValue {
            theta += shift.amount
        }
        return clampTheta(theta)
    }

    /// θ[r][s] = θ_s + 0.2·regionRepression_r (§2.3), clamped.
    func cellThreshold(_ state: SocietyState, inputs: SocietyInputs, regionId: String, segment: SegmentId,
                       shifts: [ThresholdShift]) -> Double {
        let base = segmentThreshold(state, inputs: inputs, segment: segment, shifts: shifts)
        let repression = state.regionRepression[regionId] ?? 0
        return clampTheta(base + BalanceConfig.societyRegionRepressionThetaWeight * repression)
    }

    private func clampTheta(_ theta: Double) -> Double {
        max(BalanceConfig.societyCascadeThetaMin, min(BalanceConfig.societyCascadeThetaMax, theta))
    }

    /// The live threshold shifts: `state.thresholdShifts` still in force (the
    /// owners' concession and reassessment shifts), the assembly law's θ term
    /// for every segment (§2.9), plus this turn's anniversary shift for youth
    /// and urbanMiddle (ruling R7: none in the quiet turns; the Red Pass
    /// shift stops once Year 99 is reassessed, the Square's own anniversary
    /// never does). Read by the round, the tipping point and the estimate.
    func liveThresholdShifts(_ state: SocietyState, game: Game) -> [ThresholdShift] {
        let turn = game.turnNumber
        var shifts = state.thresholdShifts.filter { $0.isLive(on: turn) }
        // §2.9's assembly law moves every threshold while it stands
        // (strengthened +4, modifiedWeak −3, modifiedStrong or abolished −8;
        // 0 at the default), read through the Levers lane's resolver.
        let lawTheta = assemblyLawEffect("theta", game: game) ?? 0
        if lawTheta != 0 {
            shifts.append(ThresholdShift(segment: nil, amount: lawTheta, untilTurn: turn))
        }
        let redPass = state.memoryFloorActive && isRedPassAnniversary(turn: turn)
        if redPass || isSquareAnniversary(turn: turn, game: game) {
            for segment in [SegmentId.youth, .urbanMiddle] {
                shifts.append(ThresholdShift(segment: segment.rawValue,
                                             amount: -BalanceConfig.societyAnniversaryThresholdShift,
                                             untilTurn: turn))
            }
        }
        return shifts
    }

    /// σ = clamp(pool/(pool − gapBelief), 1, 2.5)^1.5, pool = 100 − realNat.
    func surpriseFactor(_ state: SocietyState) -> Double {
        let pool = 100 - nationalReal(state)
        let denominator = pool - state.gapBelief
        let ceiling = max(1, BalanceConfig.societySurpriseMax)
        let ratio: Double
        if pool <= 0 {
            ratio = 1
        } else if denominator <= 0 {
            ratio = ceiling
        } else {
            ratio = max(1, min(ceiling, pool / denominator))
        }
        return pow(ratio, BalanceConfig.societySurpriseExponent)
    }

    /// Linkage L between two segments (§2.7): 1 within a segment, the table's pairs, 0.15 otherwise.
    func linkage(_ a: SegmentId, _ b: SegmentId) -> Double {
        if a == b { return 1 }
        let table = BalanceConfig.societyLinkage
        if let value = table[a.rawValue]?[b.rawValue] { return value }
        if let value = table[b.rawValue]?[a.rawValue] { return value }
        return BalanceConfig.societyLinkageDefault
    }

    private func logistic(_ x: Double, theta: Double, kappa: Double) -> Double {
        1 / (1 + exp(-(x - theta) / max(0.01, kappa)))
    }

    // MARK: - Cells and aggregates

    /// P[r][s]: the cell's participation, % of the segment's people in the region.
    func participation(_ state: SocietyState, regionId: String, segment: SegmentId) -> Double {
        state.cells[regionId]?[segment.rawValue] ?? 0
    }

    /// The Dynamics lane's grievance deviation for the cell, 0 until it writes
    /// one. Read through that lane's `storedCellDeviation`, the one reader of
    /// the "<segment>.dev" key; kept as a name for this lane's callers.
    func cellDeviation(_ state: SocietyState, regionId: String, segment: SegmentId) -> Double {
        storedCellDeviation(state, regionId: regionId, segment: segment)
    }

    /// D[r][s] = clamp(100 − real_s + dev[r][s]), the cell's dissent pool.
    func cellDissent(_ state: SocietyState, regionId: String, segment: SegmentId) -> Double {
        let pool = 100 - state[segment].realSupport + cellDeviation(state, regionId: regionId, segment: segment)
        return max(0, min(100, pool))
    }

    /// P_s = Σ_r d[s][r]·P[r][s]: the share of the segment out, in %.
    func segmentParticipation(_ state: SocietyState, segment: SegmentId, game: Game) -> Double {
        segmentParticipation(state, segment: segment, geo: CascadeGeography(game: game))
    }

    /// P_nat = Σ_s share_s·P_s, in %.
    func nationalParticipation(_ state: SocietyState, game: Game) -> Double {
        nationalParticipation(state, geo: CascadeGeography(game: game))
    }

    /// M_r = Σ_s mix[r][s]·P[r][s]: the region's mobilization, in % of its people.
    func regionMobilization(_ state: SocietyState, regionId: String, game: Game) -> Double {
        regionMobilization(state, regionId: regionId, geo: CascadeGeography(game: game))
    }

    private func segmentParticipation(_ state: SocietyState, segment: SegmentId, geo: CascadeGeography) -> Double {
        var total = 0.0
        for zone in geo.zones {
            total += geo.share(of: segment, in: zone) / 100 * participation(state, regionId: zone, segment: segment)
        }
        return total
    }

    private func nationalParticipation(_ state: SocietyState, geo: CascadeGeography) -> Double {
        var total = 0.0
        for segment in SegmentId.allCases {
            total += Double(segment.openingShare) / 100 * segmentParticipation(state, segment: segment, geo: geo)
        }
        return total
    }

    private func regionMobilization(_ state: SocietyState, regionId: String, geo: CascadeGeography) -> Double {
        var total = 0.0
        for segment in SegmentId.allCases {
            total += geo.mix(regionId, segment) / 100 * participation(state, regionId: regionId, segment: segment)
        }
        return total
    }

    /// Multiply every cell's participation (Force ×0.1, Concede ×0.5), the
    /// `except` segments' by `winners` instead (Concede's ×0.2 for the two it
    /// conceded to, ruling R22); the Dynamics lane's ".dev" keys are left alone.
    private func scaleParticipation(_ state: inout SocietyState, by factor: Double,
                                    except: Set<SegmentId> = [], winners: Double = 0) {
        for zone in state.cells.keys.sorted() {
            for segment in SegmentId.allCases {
                if let p = state.cells[zone]?[segment.rawValue] {
                    let f = except.contains(segment) ? winners : factor
                    state.cells[zone]?[segment.rawValue] = max(0, p * f)
                }
            }
        }
    }

    // MARK: - The estimate and the outlook (§2.7)

    /// The regime's view of the segments, in the Instruments lane's order
    /// (its `estimate(.realSupport, …)`, so the Grid's real-support figure
    /// and the risk estimate read the same reading). Real support: a survey
    /// valid this turn (`isSurveyValid`: it reported this step or the last;
    /// the survey is drawn after the cascade in the step, and the inherited
    /// Year 103 survey, dated turn 0, is never valid), else the latest Data
    /// Administration reading, else the latest survey however stale (the
    /// Year 103 one included: the regime's best figure until turn 4's
    /// assessment), else — only when no instrument has ever reported, as in
    /// a bare game — the truth shaded by the Director's bias with his
    /// half-width. Fear and organization: the latest Data Administration
    /// reading, else the truth. Among readings of one turn the one drawn
    /// last counts, as in the Instruments lane. `low` and `high` move real
    /// support to the ends of its band, for the risk band.
    private func estimatedViews(of state: SocietyState, inputs: SocietyInputs,
                                game: Game) -> (center: SocietyState, low: SocietyState, high: SocietyState) {
        let turn = game.turnNumber
        var center = state
        var low = state
        var high = state

        func latest(_ instrument: SocietyInstrument, _ field: SocietyField, _ segment: SegmentId) -> SocietyReading? {
            var best: SocietyReading?
            for reading in state.readings
            where reading.instrument == instrument && reading.field == field
                && reading.segment == segment.rawValue && reading.regionId == nil {
                if let current = best, current.turn > reading.turn { continue }
                best = reading
            }
            return best
        }

        for segment in SegmentId.allCases {
            let truth = state[segment]
            let real: Double
            let halfWidth: Double
            let survey = latest(.survey, .realSupport, segment)
            if let survey, isSurveyValid(survey, turn: turn) {
                real = survey.value
                halfWidth = survey.halfWidth
            } else if let assessment = latest(.dataAdministration, .realSupport, segment) {
                real = assessment.value
                halfWidth = assessment.halfWidth
            } else if let survey {
                real = survey.value
                halfWidth = survey.halfWidth
            } else {
                real = truth.realSupport - dataAdministrationShading(inputs: inputs, game: game)
                halfWidth = inputs.assessmentHalfWidth
            }
            let fear = latest(.dataAdministration, .fear, segment)?.value ?? truth.fear
            let organization = latest(.dataAdministration, .organization, segment)?.value ?? truth.organization

            func viewed(real: Double) -> SegmentState {
                var fields = truth
                fields.realSupport = max(0, min(100, real))
                fields.fear = max(0, min(100, fear))
                fields.organization = max(0, min(100, organization))
                return fields
            }
            center[segment] = viewed(real: real)
            low[segment] = viewed(real: real - halfWidth)
            high[segment] = viewed(real: real + halfWidth)
        }

        // The surprise factor reads what people believe the gap is. The
        // regime sees the public number, so a regime that overrates private
        // support also believes the gap, and the surprise, smaller: its view
        // of the belief is the true belief displaced by its own error in
        // national real support. Without this, a higher estimate of real
        // support would raise σ and the estimate would barely move (or move
        // the wrong way); with it, a fooled regime underrates its risk (§2.7)
        // and exact readings reproduce the true risk.
        let realTruth = nationalReal(state)
        func believedGap(_ view: SocietyState) -> Double {
            max(0, state.gapBelief + realTruth - nationalReal(view))
        }
        center.gapBelief = believedGap(center)
        low.gapBelief = believedGap(low)
        high.gapBelief = believedGap(high)
        return (center, low, high)
    }

    /// The state after `societyOutlookTurns` turns in which no fear is
    /// renewed: each turn is the Dynamics lane's `unrenewedFearAndInjustice`
    /// (fear toward its floor, read from the injustice the turn starts with,
    /// then injustice 1.5% toward its memory floor), so the outlook and the
    /// step share one order and one set of tunables; nothing else moves.
    /// Timed fear terms are read live at the current turn. Internal so the
    /// bootstrap's opening outlook calls the same function.
    func outlookState(_ base: SocietyState, inputs: SocietyInputs, game: Game) -> SocietyState {
        var projected = base
        let turns = max(0, BalanceConfig.societyOutlookTurns)
        let currentTurn = game.turnNumber
        for segment in SegmentId.allCases {
            var fields = projected[segment]
            for _ in 0..<turns {
                let next = unrenewedFearAndInjustice(fields, segment: segment, state: base,
                                                     inputs: inputs, turn: currentTurn)
                fields.fear = next.fear
                fields.injustice = next.injustice
            }
            projected[segment] = fields
        }
        return projected
    }

    // MARK: - Year 99 (§2.7, ruling R7)

    /// The quarter of a turn: turns 1, 5, 9… are Q1; 2, 6, 10… are Q2.
    func quarter(of turn: Int) -> Int {
        ((turn - 1) % 4 + 4) % 4 + 1
    }

    /// The Red Pass Spring's anniversary: its quarter, after the quiet turns.
    func isRedPassAnniversary(turn: Int) -> Bool {
        turn > BalanceConfig.societyAnniversaryQuietTurns
            && quarter(of: turn) == BalanceConfig.societyAnniversaryQuarter
    }

    /// The turns Founders' Square was cleared by force, in order.
    func squareClearingTurns(game: Game) -> [Int] {
        (game.variables[Self.squareAnniversaryTurnKey] ?? "")
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .filter { $0 > 0 }
    }

    /// The anniversary each clearing of Founders' Square by force adds: the
    /// quarter it happened in, from the next year on (after the quiet turns).
    func isSquareAnniversary(turn: Int, game: Game) -> Bool {
        guard turn > BalanceConfig.societyAnniversaryQuietTurns else { return false }
        return squareClearingTurns(game: game).contains { cleared in
            turn > cleared && quarter(of: turn) == quarter(of: cleared)
        }
    }

    /// Whether this turn is an anniversary (the Red Pass Spring's or a
    /// Square clearing's): the protest roll, and the Incidents lane's
    /// pent-stock release, act on either. Reassessing Year 99 stops only the
    /// Red Pass threshold shift (`liveThresholdShifts`), not the date itself.
    func isAnniversaryTurn(game: Game) -> Bool {
        isRedPassAnniversary(turn: game.turnNumber) || isSquareAnniversary(turn: game.turnNumber, game: game)
    }

    /// The anniversary protest roll (§2.7): on an anniversary turn after the
    /// quiet turns, one game.rng draw whether or not it fires. At 50% a youth
    /// protest in the capital of magnitude round(5 + 4u), with u the draw
    /// rescaled inside the firing band, so one draw serves both. Its one
    /// caller is the Incidents lane's `drawIncidents`, right after the cell
    /// draws, which settles its outcome with §2.6's preemption and
    /// visibility rolls (it is returned here as Visible) and returns it
    /// among the turn's incidents (so it reaches the feed, the stability
    /// change, the cards and this lane's round as a spark, or as quiet
    /// preemption when caught). Marks the turn as rolled: a second call in the same
    /// turn draws nothing and returns nil.
    func rollAnniversaryProtest(game: Game) -> SocietyIncident? {
        let turn = game.turnNumber
        guard isAnniversaryTurn(game: game), game.intVariable(Self.anniversaryRolledKey) != turn else { return nil }
        game.setIntVariable(Self.anniversaryRolledKey, turn)

        var rng = game.rng
        let u = Double.random(in: 0..<1, using: &rng)
        game.rng = rng

        let chance = max(0, min(1, BalanceConfig.societyAnniversaryProtestChance))
        guard chance > 0, u < chance else { return nil }
        let v = u / chance
        let magnitude = Int((BalanceConfig.societyAnniversaryProtestBase + BalanceConfig.societyAnniversaryProtestSpread * v).rounded())
        let geo = CascadeGeography(game: game)
        guard let capital = geo.capitalZone else { return nil }
        return SocietyIncident(
            id: "\(Self.anniversaryIncidentPrefix)\(turn)",
            turn: turn,
            regionId: capital,
            segment: SegmentId.youth.rawValue,
            type: .protest,
            magnitude: max(1, min(20, magnitude)),
            outcome: .visible,
            regimeKnows: true
        )
    }

    // MARK: - Founders' Square (§2.7)

    /// Register the society route with DynamicEventResponseService, once.
    /// Idempotent; the game creation and load paths should call it too.
    static func ensureRouteRegistered() {
        guard !ControlRouteHandlers.isRegistered(.society) else { return }
        ControlRouteHandlers.register(.society) { action, subjectId, response, game in
            SocietyService.shared.handleRoute(action: action, subjectId: subjectId, response: response, game: game)
        }
    }

    /// A `society:` response. The Square's three answers go to
    /// `applySquareResponse`; any other society action applies its card
    /// effects nationally, so an answer is never dropped.
    func handleRoute(action: String, subjectId: String, response: EventResponse, game: Game) {
        switch action {
        case "square_force": applySquareResponse(.force, game: game)
        case "square_concede": applySquareResponse(.concede, game: game)
        case "square_hold": applySquareResponse(.hold, game: game)
        default: game.applyStatEffects(response.effects)
        }
    }

    /// The route's subject: the capital.
    private var squareSubjectId: String { CascadeBorrowed.capitalZoneId }

    private func squareResponseId(_ answer: SquareAnswer) -> String {
        EventResponseRoute.society(action: "square_\(answer.rawValue)", subjectId: squareSubjectId).responseId()
    }

    /// One line of "Do the forces hold?" (§7.6.1): a term of Force's odds.
    struct SquareForceTerm: Equatable {
        let label: String
        let points: Int
    }

    /// Force's odds as their terms (§2.7, §10.5): militaryLoyalty − 10; the
    /// Commander of the Capital Military District's stance (+15 with you,
    /// −25 against), or −10 while the post is vacant or suspended; ±5 for the
    /// Minister of Internal Affairs; the garrison rotation's bonus while it
    /// runs; minus the capital's mobilization/2. Stances through
    /// `NomenklaturaService.stanceScore`. With no board seated, no post term
    /// applies. Draws nothing.
    func squareForceTerms(_ state: SocietyState, game: Game) -> [SquareForceTerm] {
        var terms = [SquareForceTerm(
            label: "Military loyalty \(game.militaryLoyalty), less \(-BalanceConfig.societySquareForceBase)",
            points: game.militaryLoyalty + BalanceConfig.societySquareForceBase)]

        let service = NomenklaturaService.shared
        if let board = service.board(in: game) {
            let garrisonTitle = NomenklaturaCatalog.post(CascadeBorrowed.garrisonPostId)?.title
                ?? "Commander of the Capital Military District"
            if let commander = service.holder(of: CascadeBorrowed.garrisonPostId, in: game) {
                let stance = service.stance(forScore: service.stanceScore(of: commander, board: board, game: game))
                let points: Int
                switch stance {
                case .withYou: points = BalanceConfig.societySquareForceGarrisonFor
                case .against: points = BalanceConfig.societySquareForceGarrisonAgainst
                case .undecided: points = 0
                }
                terms.append(SquareForceTerm(label: "\(garrisonTitle), \(commander.name): \(stance.displayName.lowercased())",
                                             points: points))
            } else {
                terms.append(SquareForceTerm(label: "\(garrisonTitle): no commander in post",
                                             points: BalanceConfig.societySquareForceNoCommander))
            }

            if let minister = service.holder(of: CascadeBorrowed.ministerPostId, in: game) {
                let title = NomenklaturaCatalog.post(CascadeBorrowed.ministerPostId)?.title ?? "Minister of Internal Affairs"
                let stance = service.stance(forScore: service.stanceScore(of: minister, board: board, game: game))
                let points: Int
                switch stance {
                case .withYou: points = BalanceConfig.societySquareForceMinister
                case .against: points = -BalanceConfig.societySquareForceMinister
                case .undecided: points = 0
                }
                terms.append(SquareForceTerm(label: "\(title), \(minister.name): \(stance.displayName.lowercased())",
                                             points: points))
            }
        }

        let rotation = rotationBonus(game: game)
        if rotation != 0 {
            terms.append(SquareForceTerm(label: "The garrison was rotated", points: rotation))
        }

        let geo = CascadeGeography(game: game)
        if let capital = geo.capitalZone {
            let mobilization = regionMobilization(state, regionId: capital, geo: geo)
            let name = game.regions.first { $0.regionId == capital }?.name ?? "the capital"
            let divisor = max(0.1, BalanceConfig.societySquareForceMobilizationDivisor)
            terms.append(SquareForceTerm(label: "\(formatPercent(mobilization)) of \(name) in the streets",
                                         points: -Int((mobilization / divisor).rounded())))
        }
        return terms
    }

    /// Force's odds, in %: the terms' sum, clamped 5–95, from the board as it
    /// stands now.
    func squareForceOdds(_ state: SocietyState, game: Game) -> Int {
        let total = squareForceTerms(state, game: game).reduce(0) { $0 + $1.points }
        return max(BalanceConfig.societySquareForceMinChance, min(BalanceConfig.societySquareForceMaxChance, total))
    }

    /// The odds the waiting Square card printed, nil when no card waits.
    func stagedSquareForceOdds(game: Game) -> Int? {
        let odds = game.intVariable(Self.squareStagedOddsKey)
        return odds > 0 ? odds : nil
    }

    /// The odds a Force answer rolls against now: the waiting card's printed
    /// figure, else the live terms. Strategies (GreedyControl's "Force at ≥
    /// 60%") should read this, so they decide on what the card shows.
    func shownSquareForceOdds(game: Game) -> Int {
        stagedSquareForceOdds(game: game) ?? squareForceOdds(state(in: game), game: game)
    }

    /// §10.5.8: 10 × the rotation's turns left/8, rounded (10 at issue, 5 with
    /// four turns left), halved for a rotation that started within 16 turns
    /// of the last one's end. 0 when no rotation runs.
    private func rotationBonus(game: Game) -> Int {
        let turnsLeft = game.intVariable(Self.garrisonRotatedUntilKey) - game.turnNumber
        guard turnsLeft > 0 else { return 0 }
        let span = Double(max(1, BalanceConfig.societySquareForceRotationTurns))
        var bonus = Double(BalanceConfig.societySquareForceRotationBonus) * min(1, Double(turnsLeft) / span)
        if game.intVariable(Self.garrisonRotationHalvedKey) == 1 { bonus /= 2 }
        return Int(bonus.rounded())
    }

    /// Whether a dynamic event is a Founders' Square card.
    private func isSquareCard(_ event: DynamicEvent) -> Bool {
        event.responseOptions?.contains { $0.id.hasPrefix(Self.squareResponsePrefix) } ?? false
    }

    /// Drop any Square card still waiting, and the odds it printed: it is
    /// replaced by this step's card (fresh odds and options), or the street
    /// has gone home.
    private func removePendingSquareCards(game: Game) {
        let pending = game.pendingDynamicEvents
        let kept = pending.filter { !isSquareCard($0) }
        if kept.count != pending.count {
            game.pendingDynamicEvents = kept
        }
        if game.variables[Self.squareStagedOddsKey] != nil {
            game.variables[Self.squareStagedOddsKey] = nil
        }
    }

    /// Stage the overlay (priority 3) and queue the `.critical` card with its
    /// three answers; the default is Hold while a hold remains, else Concede.
    /// A card still waiting from an earlier step is replaced, so the odds and
    /// the options are this step's; the printed odds are stored for the roll.
    /// `final` is the step the clock runs out: the card is still queued (the
    /// step ends in the uprising stage), but the fall's overlay is staged
    /// instead of this one and no answer can land.
    private func stageSquare(_ state: inout SocietyState, national: Double, capital: Double,
                             geo: CascadeGeography, final: Bool, game: Game) {
        let turn = game.turnNumber
        let capitalName = geo.capitalZone.flatMap { id in game.regions.first { $0.regionId == id }?.name } ?? "the capital"
        let terms = squareForceTerms(state, game: game)
        let odds = squareForceOdds(state, game: game)
        let holdMax = BalanceConfig.societySquareHoldMax
        let holdAllowed = state.holdsInRow < holdMax
        let turnsLeft = max(0, BalanceConfig.societyTurnsToCollapse - state.uprisingTurns)

        if !final {
            game.stageStateEvent(StateEventPayload(
                id: "founders_square_\(turn)",
                stampText: "STATE OF EMERGENCY",
                title: "Founders' Square",
                body: "The crowd on Founders' Square has not gone home. \(formatPercent(capital)) of \(capitalName) is in the streets, \(formatPercent(national)) of the country. The garrison awaits orders.",
                accent: .red
            ), priority: 3)
        }

        var options: [EventResponse] = [
            EventResponse(
                id: squareResponseId(.force),
                text: "Order the Capital Military District to clear the square. Treasury −\(BalanceConfig.societySquareForceTreasury). The garrison obeys with about \(odds)% odds; if it will not fire, the Chairmanship is over.",
                shortText: "Clear the Square",
                effects: [:],
                riskLevel: .high,
                followUpHint: "Standing abroad, credibility and the regime's own knowledge pay for it; the date becomes an anniversary and History's Judgment records it."
            ),
            EventResponse(
                id: squareResponseId(.concede),
                text: "Pay the arrears, compensate the injured and hear the crowd's demands. Treasury −\(BalanceConfig.societySquareConcedeTreasury). The Standing Committee sits tonight; if more of it is against you than with you, \(holdAllowed ? "the night is held instead" : "the garrison is ordered in instead").",
                shortText: "Concede",
                effects: [:],
                riskLevel: .medium,
                followUpHint: "The two groups with the most people out go home and the uprising clock starts again. The elite resents weakness, the rival gains, and two turns later the groups that won learn that pressure works: their thresholds fall for a year."
            ),
        ]
        if holdAllowed {
            options.append(EventResponse(
                id: squareResponseId(.hold),
                text: "Curfew in \(capitalName) and a connectivity blackout for one night. Treasury −\(BalanceConfig.societySquareHoldTreasury); the regime goes blind for a turn, standing abroad suffers, and those cut off from work resent it. At most \(holdMax) nights in a row.",
                shortText: "Hold the Night",
                effects: [:],
                riskLevel: .medium,
                followUpHint: "For one night half of \(capitalName)'s crowd is kept at home and no new sparks land. A crowd just over the edge can break; a city that has come out will not. Held nights count toward the clock, and the garrison resents policing curfews."
            ))
        }

        let termLines = terms.map { term in
            "• \(term.label): \(term.points >= 0 ? "+" : "−")\(abs(term.points))"
        }.joined(separator: "\n")
        let holdLine = holdAllowed
            ? "Nights held in a row: \(state.holdsInRow) of \(holdMax)."
            : "The night has been held \(holdMax) times in a row; it cannot be held again."
        let clockLine: String
        if final || turnsLeft == 0 {
            clockLine = "the street has outlasted the regime"
        } else if turnsLeft == 1 {
            clockLine = "if the street is still out after the next turn, the regime falls"
        } else {
            clockLine = "\(turnsLeft) turns before the regime falls in the streets"
        }
        let detail = """
            Mobilization in \(capitalName): \(formatPercent(capital)). National participation: \(formatPercent(national)). Uprising turn \(state.uprisingTurns) of \(BalanceConfig.societyTurnsToCollapse): \(clockLine).

            Do the forces hold?
            \(termLines)
            Tonight: \(odds)% (never below \(BalanceConfig.societySquareForceMinChance)% or above \(BalanceConfig.societySquareForceMaxChance)%).

            \(holdLine)
            """

        removePendingSquareCards(game: game)
        let event = DynamicEvent(
            eventType: .urgentInterruption,
            priority: .critical,
            title: "Founders' Square",
            briefText: "Founders' Square is full and the crowd will not disperse. The garrison awaits orders and the Standing Committee awaits your word. The square must be answered before morning.",
            detailedText: detail,
            turnGenerated: turn,
            isUrgent: true,
            responseOptions: options,
            defaultResponseId: squareResponseId(holdAllowed ? .hold : .concede),
            iconName: "flame.fill",
            accentColor: "stampRed"
        )
        game.queueDynamicEvent(event)
        // The roll uses the figure the card prints (§10: shown, stored and
        // rolled chances agree). The final card takes no answer.
        if !final {
            game.setIntVariable(Self.squareStagedOddsKey, odds)
        }
        logSquare(game, importance: 9, "Founders' Square: \(formatPercent(capital)) of \(capitalName) in the streets (uprising turn \(state.uprisingTurns)).")
    }

    /// Answer Founders' Square (§2.7's table). Force rolls the garrison
    /// against the odds the card printed; Concede is decided by the Standing
    /// Committee's projected vote; Hold is allowed at most twice in a row.
    /// Returns false, changing nothing, when no Square is open (the stage is
    /// below the uprising, one of the Square's endings is written, or a
    /// removal is staged).
    ///
    /// It runs outside the step (the Desk and the harness answer between
    /// turns): it loads, changes and saves the state, and only then sends its
    /// impulses through `enqueue` and calls the other services' seams
    /// (credibility, reliance, History's Judgment, the removal), so a seam
    /// that writes society state is never overwritten by this copy.
    @discardableResult
    func applySquareResponse(_ answer: SquareAnswer, game: Game) -> Bool {
        Self.ensureRouteRegistered()
        guard !isStepActive else { return false }   // §8.2.3: the step's one save would discard this answer
        var state = self.state(in: game)
        guard state.stage == .uprising, !isSquareEnding(game), !game.hasStagedRemoval else { return false }
        let holdMax = BalanceConfig.societySquareHoldMax
        // The card is answered: the odds it printed are used once, here.
        let stagedOdds = stagedSquareForceOdds(game: game)
        if stagedOdds != nil {
            game.variables[Self.squareStagedOddsKey] = nil
        }

        // A third Hold in a row is not on offer: it becomes the dismissal
        // default, Concede (§7.4.4).
        var effective = answer
        if effective == .hold, state.holdsInRow >= holdMax {
            effective = .concede
        }
        // Concede needs the Committee behind it; without a projected
        // majority the answer becomes Hold, or Force when no hold remains.
        if effective == .concede, !committeeBacksConcession(game: game) {
            effective = state.holdsInRow < holdMax ? .hold : .force
            logSquare(game, importance: 8, "The Standing Committee will not back concessions at Founders' Square; the night is \(effective == .hold ? "held" : "answered by force").")
        }

        let turn = game.turnNumber
        var impulses: [SocietyImpulse] = []
        var afterSave: [@MainActor () -> Void] = []

        switch effective {
        case .hold:
            state.holdsInRow += 1
            game.applyStat("treasury", change: -BalanceConfig.societySquareHoldTreasury)
            game.applyStat("internationalStanding", change: -BalanceConfig.societySquareHoldStanding)
            impulses.append(SocietyImpulse(
                kind: .informationShock, segmentWeights: [:], regionId: nil,
                intensity: -BalanceConfig.societySquareHoldIQ, visible: false, source: "square_hold"))
            impulses.append(SocietyImpulse(
                kind: .grievanceShock,
                segmentWeights: [SegmentId.workers.rawValue: 1, SegmentId.youth.rawValue: 1, SegmentId.entrepreneurs.rawValue: 1],
                regionId: nil, intensity: BalanceConfig.societySquareHoldGrievance, visible: false, source: "square_hold"))
            adjustDisposition(ofHolder: CascadeBorrowed.garrisonPostId, by: -BalanceConfig.societySquareHoldGarrisonDisposition, game: game)
            game.setIntVariable(Self.squareHoldTurnKey, turn)
            recordDriver(&state, field: .cascadeRisk, segment: nil,
                         text: "Curfew and blackout on Founders' Square (hold \(state.holdsInRow) of \(holdMax)).", game: game)
            logSquare(game, importance: 8, "Founders' Square: curfew and blackout for the night (hold \(state.holdsInRow) of \(holdMax)).")

        case .concede:
            state.holdsInRow = 0
            game.applyStat("treasury", change: -BalanceConfig.societySquareConcedeTreasury)
            // §2.7's eliteLoyalty −8 is the answer's whole elite cost (the
            // four-costs line). The concession impulse lands its own −I/6 of
            // it next step (§2.4's row, the Dynamics lane), so the answer
            // applies the rest now, through the carry: −8 in all, not −10.5.
            let intensity = BalanceConfig.societySquareConcedeIntensity
            let impulseElite = (BalanceConfig.societyImpulseEffects["concession"]?["eliteLoyalty"] ?? 0) * intensity
            let directElite = max(0, Double(BalanceConfig.societySquareConcedeElite) + impulseElite)
            game.applyCarried(-directElite, to: "eliteLoyalty", carry: &state.statCarry)
            game.applyStat("rivalThreat", change: BalanceConfig.societySquareConcedeRival)
            // The two segments with the most people out: share_s·P_s, not
            // the share of each segment that is out (which would over-rank
            // the small periphery and entrepreneurs). Ties: allCases order.
            let ranked = SegmentId.allCases
                .map { ($0, Double($0.openingShare) / 100 * segmentParticipation(state, segment: $0, game: game)) }
                .enumerated()
                .sorted { lhs, rhs in
                    if lhs.element.1 != rhs.element.1 { return lhs.element.1 > rhs.element.1 }
                    return lhs.offset < rhs.offset
                }
                .map { $0.element.0 }
            let recipients = Array(ranked.prefix(2))
            var weights: [String: Double] = [:]
            for segment in recipients { weights[segment.rawValue] = 1 }
            impulses.append(SocietyImpulse(
                kind: .concession, segmentWeights: weights, regionId: nil,
                intensity: intensity, visible: true, source: "square_concede"))
            // Ruling R22: those who won go home, the rest of the crowd halves,
            // and the clock starts again: a crowd that returns is a new crisis.
            // Their lesson (the impulse's θ shift) waits two turns.
            scaleParticipation(&state, by: BalanceConfig.societySquareConcedeParticipation,
                               except: Set(recipients), winners: BalanceConfig.societySquareConcedeWinnersParticipation)
            state.uprisingTurns = 0
            game.setIntVariable(Self.assessmentOrgBandUntilKey, turn + BalanceConfig.societySquareConcedeOrgBandTurns)
            let names = recipients.map(\.displayName).joined(separator: " and ")
            recordDriver(&state, field: .cascadeRisk, segment: nil,
                         text: "Concessions at Founders' Square to \(names); they go home, and half the rest of the crowd with them.", game: game)
            logSquare(game, importance: 9, "Founders' Square: the regime concedes to \(names). The elite resents it; the street has learned.")

        case .force:
            state.holdsInRow = 0
            game.applyStat("treasury", change: -BalanceConfig.societySquareForceTreasury)
            let odds = stagedOdds ?? squareForceOdds(state, game: game)
            var rng = game.rng
            let roll = Int.random(in: 1...100, using: &rng)
            game.rng = rng
            if roll <= odds {
                resolveForceSuccess(&state, impulses: &impulses, afterSave: &afterSave, game: game)
            } else {
                resolveForceRefusal(&state, afterSave: &afterSave, game: game)
            }
        }

        save(state, in: game)
        for impulse in impulses {
            enqueue(impulse, game: game)
        }
        for call in afterSave {
            call()
        }
        return true
    }

    /// The garrison clears the square (§2.7 Force, success). State changes
    /// land in `state`; impulses and the other services' seams are returned
    /// for after the save.
    private func resolveForceSuccess(_ state: inout SocietyState, impulses: inout [SocietyImpulse],
                                     afterSave: inout [@MainActor () -> Void], game: Game) {
        let turn = game.turnNumber
        let geo = CascadeGeography(game: game)
        var mobilization: [String: Double] = [:]
        for zone in geo.zones {
            mobilization[zone] = regionMobilization(state, regionId: zone, geo: geo)
        }

        scaleParticipation(&state, by: BalanceConfig.societySquareForceParticipation)

        // visibleRepression in the capital and in every mobilized region.
        for zone in geo.zones {
            let intensity: Double
            if zone == geo.capitalZone {
                intensity = BalanceConfig.societySquareForceCapitalIntensity
            } else if (mobilization[zone] ?? 0) >= BalanceConfig.societySquareForceRegionMobilization {
                intensity = BalanceConfig.societySquareForceRegionIntensity
            } else {
                continue
            }
            var weights: [String: Double] = [:]
            for segment in SegmentId.allCases where geo.mix(zone, segment) > 0 {
                weights[segment.rawValue] = 1
            }
            impulses.append(SocietyImpulse(
                kind: .visibleRepression, segmentWeights: weights, regionId: zone,
                intensity: intensity, visible: true, source: "square_force"))
        }

        game.applyStat("internationalStanding", change: -BalanceConfig.societySquareForceStanding)
        game.applyStat("stability", change: BalanceConfig.societySquareForceStability)
        game.applyStat("eliteLoyalty", change: -BalanceConfig.societySquareForceElite)
        impulses.append(SocietyImpulse(
            kind: .informationShock, segmentWeights: [:], regionId: nil,
            intensity: -BalanceConfig.societySquareForceIQ, visible: false, source: "square_force"))
        recordSquareClearing(turn: turn, game: game)

        afterSave.append {
            ControlHooks.shockCredibility(-BalanceConfig.societySquareForceCredibility, reason: "square_force", game: game)
            ControlHooks.addReliance(postId: CascadeBorrowed.stateSecurityPostId,
                                     amount: BalanceConfig.societySquareForceReliance, game: game)
            // The men who cleared the square learn their price (§10.5.9's reliance_G).
            ControlHooks.addReliance(postId: CascadeBorrowed.garrisonPostId,
                                     amount: BalanceConfig.societySquareForceGarrisonReliance, game: game)
            JudgmentLedger.record(kind: "the_square", game: game)
        }

        game.stageStateEvent(StateEventPayload(
            id: "founders_square_cleared_\(turn)",
            stampText: "THE SQUARE IS CLEARED",
            title: "Founders' Square",
            body: "Before dawn the Capital Military District moved on the square. By morning it was empty and hosed down. The date will be remembered.",
            accent: .red
        ), priority: 3)
        recordDriver(&state, field: .cascadeRisk, segment: nil,
                     text: "Founders' Square cleared by force; the crowd is a tenth of what it was.", game: game)
        logSquare(game, importance: 10, "Founders' Square cleared by force. The garrison obeyed; the date is now an anniversary.")
    }

    /// Add a clearing's turn to the anniversary list (its quarter becomes a
    /// date; a second clearing in the same turn is not added twice).
    private func recordSquareClearing(turn: Int, game: Game) {
        var turns = squareClearingTurns(game: game)
        guard !turns.contains(turn) else { return }
        turns.append(turn)
        game.variables[Self.squareAnniversaryTurnKey] = turns.map(String.init).joined(separator: ",")
    }

    /// The garrison will not fire (§2.7 Force, failure). The removal (or the
    /// end kind) is decided now; staging the removal waits for the save.
    private func resolveForceRefusal(_ state: inout SocietyState, afterSave: inout [@MainActor () -> Void], game: Game) {
        removePendingSquareCards(game: game)
        let heirPath = game.resolveHeirForContinuation() != nil
        if game.eliteLoyalty >= BalanceConfig.societySquareRefusalEliteFloor && heirPath {
            afterSave.append {
                game.stageRemoval(reason: "The capital garrison would not clear Founders' Square. The Standing Committee sat through the night and, to save the Party, retired its Chairman.")
            }
            logSquare(game, importance: 10, "Founders' Square: the garrison refused the order. The Standing Committee removes the Chairman to save the Party.")
        } else {
            // GameEngine.checkStreetLossConditions turns the key into the loss.
            game.variables[Self.endKindKey] = Self.endKindRefused
            logSquare(game, importance: 10, "Founders' Square: the garrison refused the order. Nothing stands between the square and the Party's buildings.")
        }
        game.stageStateEvent(StateEventPayload(
            id: "founders_square_refused_\(game.turnNumber)",
            stampText: "THE GARRISON REFUSES",
            title: "Founders' Square",
            body: "The order went to the Capital Military District at midnight. The companies stayed in their trucks. At dawn the soldiers were sharing bread with the crowd.",
            accent: .red
        ), priority: 3)
        recordDriver(&state, field: .cascadeRisk, segment: nil,
                     text: "The garrison refused to clear Founders' Square.", game: game)
    }

    /// Whether the Standing Committee backs concessions, from
    /// `StandingCommitteeMeetingService.projectVote` (no game.rng), the
    /// Chairman sponsoring and voting for. Ruling R22: the night meeting
    /// refuses only when its likely votes against are at least its likely
    /// votes for; members still uncertain defer to the Chairman before
    /// morning. (Read as "only a sure majority backs it", no opening
    /// Committee ever did: two for, none against, five uncertain.) With no
    /// committee seated there is nobody to refuse.
    private func committeeBacksConcession(game: Game) -> Bool {
        guard game.standingCommittee != nil else { return true }
        let item = CommitteeAgendaItem(
            id: "society_square_concede_\(game.turnNumber)",
            title: "Concessions at Founders' Square",
            description: "Arrears paid, the injured compensated and the crowd's demands heard, so that the square empties without force.",
            category: .crisis,
            priority: .critical,
            sponsorId: "player",
            turnSubmitted: game.turnNumber
        )
        let projection = StandingCommitteeMeetingService.shared.projectVote(item: item, playerVote: .for, game: game)
        return projection.likelyFor > projection.likelyAgainst
    }

    private func adjustDisposition(ofHolder postId: String, by delta: Int, game: Game) {
        guard delta != 0, let holder = NomenklaturaService.shared.holder(of: postId, in: game) else { return }
        holder.disposition = max(-100, min(100, holder.disposition + delta))
    }

    private func logSquare(_ game: Game, importance: Int, _ summary: String) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .narrative, summary: summary)
        event.importance = importance
        event.game = game
        game.events.append(event)
    }

    private func formatPercent(_ value: Double) -> String {
        if value >= 10 { return "\(Int(value.rounded()))%" }
        return String(format: "%.1f%%", value)
    }
}
