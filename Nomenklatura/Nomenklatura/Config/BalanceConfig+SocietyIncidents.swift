//
//  BalanceConfig+SocietyIncidents.swift
//  Nomenklatura
//
//  Society tunables for the incident step (design §2.6, §2.10's "Incidents"
//  group, prefix `society`). Kept in an extension so the P1 society lanes
//  never edit BalanceConfig.swift at the same time. Defaults are the
//  design's numbers; the harness owns the final values.
//
//  Also here, by the P1 rulings: `societyOnboardingIncidentCardTurns` (§2.6:
//  no society card in turns 1–4). R7's `societyAnniversaryQuietTurns` (no
//  anniversary release, protest roll or tightening before turn 5) is the
//  Year 99 group's, in BalanceConfig+SocietyCascade.swift.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: the incident table (§2.6)

    /// One row of §2.6's incident table.
    struct SocietyIncidentProfile {
        /// Base magnitude before the organization, mobilization and u terms.
        var baseMagnitude: Double
        /// Chance of being seen before the censor's reach and the size term.
        var visibility: Double
        /// How much of the type the censor can delete (× deleteRate).
        var censorReach: Double
        /// Chance of being caught before it happens, before coverage and the
        /// key layer's level.
        var preemptability: Double
        /// The umbrella layer whose level scales preemption; nil for none.
        var keyLayer: LayerId?
        /// Stability points lost per m/5 when visible.
        var stabilityImpact: Double
        /// The crisis card a large visible incident raises; nil for none.
        var card: String?

        /// An exit the censor cannot reach (censor reach "—" in §2.6's
        /// table: withdrawal, capital flight, emigration). One nobody saw
        /// is unseen, not censored: it keeps its per-type effects but takes
        /// none of the Suppressed row (no cell grievance, no credibility
        /// cost, no pent stock, no local spark, no stability cost).
        var isUncensorable: Bool { censorReach == 0 }

        /// A type no instrument sees (base visibility 0 in §2.6's table:
        /// withdrawal; "it lowers effort and sector morale, and no
        /// instrument sees it"). Never visible, and the regime never learns
        /// of one: no report line, no street-feed entry, no audit find.
        var isUnobservable: Bool { visibility == 0 }
    }

    /// Keyed by `IncidentType.rawValue`.
    static var societyIncidentTypes: [String: SocietyIncidentProfile] = [
        IncidentType.petitionWave.rawValue:   SocietyIncidentProfile(baseMagnitude: 2, visibility: 0.2,  censorReach: 0.6, preemptability: 0.5,  keyLayer: .grid,      stabilityImpact: 0.2, card: nil),
        IncidentType.strike.rawValue:         SocietyIncidentProfile(baseMagnitude: 4, visibility: 0.6,  censorReach: 0.5, preemptability: 0.4,  keyLayer: .grid,      stabilityImpact: 1.0, card: "laborStrike"),
        IncidentType.protest.rawValue:        SocietyIncidentProfile(baseMagnitude: 4, visibility: 0.8,  censorReach: 0.5, preemptability: 0.6,  keyLayer: .sensors,   stabilityImpact: 1.0, card: "demonstration"),
        IncidentType.riot.rawValue:           SocietyIncidentProfile(baseMagnitude: 5, visibility: 0.95, censorReach: 0.3, preemptability: 0.15, keyLayer: .sensors,   stabilityImpact: 2.0, card: "demonstration"),
        IncidentType.onlineStorm.rawValue:    SocietyIncidentProfile(baseMagnitude: 4, visibility: 0.7,  censorReach: 0.9, preemptability: 0.7,  keyLayer: .platforms, stabilityImpact: 0.5, card: nil),
        IncidentType.withdrawal.rawValue:     SocietyIncidentProfile(baseMagnitude: 3, visibility: 0,    censorReach: 0,   preemptability: 0,    keyLayer: nil,        stabilityImpact: 0,   card: nil),
        IncidentType.capitalFlight.rawValue:  SocietyIncidentProfile(baseMagnitude: 3, visibility: 0.1,  censorReach: 0,   preemptability: 0.3,  keyLayer: .finance,   stabilityImpact: 0.3, card: nil),
        IncidentType.emigration.rawValue:     SocietyIncidentProfile(baseMagnitude: 2, visibility: 0.1,  censorReach: 0,   preemptability: 0.5,  keyLayer: .mobility,  stabilityImpact: 0.2, card: nil),
        IncidentType.minorityUnrest.rawValue: SocietyIncidentProfile(baseMagnitude: 5, visibility: 0.5,  censorReach: 0.7, preemptability: 0.6,  keyLayer: .grid,      stabilityImpact: 1.5, card: "ethnicTension"),
    ]

    /// Type weights by segment (§2.6's table): `SegmentId.rawValue` →
    /// `IncidentType.rawValue` → weight, before the modifiers.
    static var societyIncidentTypeWeights: [String: [String: Double]] = [
        SegmentId.urbanMiddle.rawValue:   ["petitionWave": 30, "strike": 0,  "protest": 20, "riot": 2,  "onlineStorm": 30, "withdrawal": 10, "capitalFlight": 0,  "emigration": 8,  "minorityUnrest": 0],
        SegmentId.workers.rawValue:       ["petitionWave": 20, "strike": 40, "protest": 15, "riot": 8,  "onlineStorm": 5,  "withdrawal": 12, "capitalFlight": 0,  "emigration": 0,  "minorityUnrest": 0],
        SegmentId.rural.rawValue:         ["petitionWave": 45, "strike": 0,  "protest": 20, "riot": 15, "onlineStorm": 2,  "withdrawal": 10, "capitalFlight": 0,  "emigration": 0,  "minorityUnrest": 0],
        SegmentId.youth.rawValue:         ["petitionWave": 5,  "strike": 0,  "protest": 25, "riot": 5,  "onlineStorm": 40, "withdrawal": 20, "capitalFlight": 0,  "emigration": 5,  "minorityUnrest": 0],
        SegmentId.entrepreneurs.rawValue: ["petitionWave": 25, "strike": 10, "protest": 5,  "riot": 0,  "onlineStorm": 15, "withdrawal": 5,  "capitalFlight": 40, "emigration": 10, "minorityUnrest": 0],
        SegmentId.retirees.rawValue:      ["petitionWave": 55, "strike": 0,  "protest": 30, "riot": 2,  "onlineStorm": 3,  "withdrawal": 0,  "capitalFlight": 0,  "emigration": 0,  "minorityUnrest": 0],
        SegmentId.periphery.rawValue:     ["petitionWave": 15, "strike": 0,  "protest": 10, "riot": 10, "onlineStorm": 5,  "withdrawal": 15, "capitalFlight": 0,  "emigration": 5,  "minorityUnrest": 40],
    ]

    // MARK: - Society: incident odds (§2.6 "Generation")

    /// p = min(MaxChance, BaseRate·sqrt(49·cellWeight)·max(0, g − GrievanceFloor)/65·…).
    static var societyIncidentBaseRate: Double = 0.30
    static var societyIncidentGrievanceFloor: Double = 35
    static var societyIncidentMaxChance: Double = 0.6

    /// The size term in pVisible: +0.05 per point of magnitude.
    static var societyIncidentMagnitudeVisibility: Double = 0.05

    // MARK: - Society: preemption (§2.6 "Preemption", ruling R4)

    /// pCatch is clamped here: the machine stays porous.
    static var societyPreemptMax: Double = 0.6
    /// The processing-load term is 1 − min(LoadCap, backlog/P).
    static var societyPreemptLoadCap: Double = 0.7
    /// custodySlack = clamp((places − held)/(Band·places), 0, 1).
    static var societyCustodySlackBand: Double = 0.25
    /// pCatch × this under the split security structure (§3.5), × 1 unified.
    static var societySplitCatchFactor: Double = 0.95

    // MARK: - Society: outcomes (§2.6's outcome table)

    // A visible incident's organization +0.3·m/5 (at most +2 a turn) is the
    // Dynamics lane's `societyOrgIncidentGain` / `Cap` (§2.3's organization
    // line), and a preempted incident's pent +0.25·m is the `pent` column
    // of its `quietPreemption` row in `societyImpulseEffects` (§2.4): one
    // writer each (§8.2.5), so neither is declared here.

    /// A suppressed incident: the cell's grievance +this·m/5.
    static var societyIncidentSuppressedGrievance: Double = 0.2
    /// A suppressed incident: credibility −this through §4's `shockCredibility`.
    static var societyIncidentSuppressedCredibility: Double = 0.3

    /// The pent stock: +PentGain·m per suppressed incident, decaying
    /// PentDecay a turn.
    static var societyPentGain: Double = 0.5
    static var societyPentDecay: Double = 0.1
    /// A release sparks a visible protest of magnitude pent/this.
    static var societyPentReleaseDivisor: Double = 2

    // MARK: - Society: effects by type (§2.6 "Effects by type")

    /// Strike: `industrialOutput` −this·m through the carry.
    static var societyIncidentStrikeOutput: Double = 0.2
    /// Withdrawal: `withdrawal_s` +Gain·m, decaying Decay a turn.
    static var societyIncidentWithdrawalGain: Double = 0.5
    static var societyIncidentWithdrawalDecay: Double = 0.2
    /// Capital flight: a revenue line of −m/this next turn (8.2.6), recorded
    /// as the positive amount m/this under game.variables["society_capital_flight"].
    static var societyIncidentFlightRevenueDivisor: Double = 3
    /// Capital flight: entrepreneurs' real +this·m (the most dissatisfied leave).
    static var societyIncidentFlightRealGain: Double = 0.1
    /// Emigration: the segment's real +RealGain·m; `industrialOutput` −Output·m.
    static var societyIncidentEmigrationRealGain: Double = 0.05
    static var societyIncidentEmigrationOutput: Double = 0.1
    /// Minority unrest: zone_7's `autonomyDesire` +this when visible there.
    static var societyIncidentMinorityAutonomy: Int = 2
    static var societyIncidentMinorityRegionId: String = "zone_7"

    // MARK: - Society: the stability change (§2.6; §2.10 lists these here)
    //
    // Applied by the Ledgers lane's `applyStabilityChange`: Δstability =
    // clamp(RoutineUnrest − Σ impact·m/5 (visible) − SuppressedWeight·Σ m/5
    // (suppressed), −IncidentStabilityCap, +QuietRecoveryMax) − stage drain.
    // Declared once, here. The visible impacts are the `stabilityImpact`
    // column of `societyIncidentTypes` above.

    /// The opening's routine unrest, the baseline the turn's incidents are measured against.
    static var societyRoutineUnrest: Double = 1.0
    /// The most a quiet turn can add to stability.
    static var societyQuietRecoveryMax: Double = 0.5
    /// The most a turn's incidents can take from stability (before the drain).
    static var societyIncidentStabilityCap: Double = 4
    /// A suppressed incident costs this share of a visible one (per m/5).
    static var societySuppressedStabilityWeight: Double = 0.1

    // MARK: - Society: cards and the calendar (§2.6, §2.7, ruling R7)

    /// A visible strike, protest, riot or minority incident of at least this
    /// magnitude is a crisis-card candidate.
    static var societyCardMagnitude: Int = 5
    /// No society card is raised in turns 1…this (§7.5's scripted opening
    /// incident is §7's).
    static var societyOnboardingIncidentCardTurns: Int = 4
    // No anniversary release, protest roll, threshold shift or tightening in
    // turns 1…`societyAnniversaryQuietTurns` (ruling R7; Cascade's file).
}
