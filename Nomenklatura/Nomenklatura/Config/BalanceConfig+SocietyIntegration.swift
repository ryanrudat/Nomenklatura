//
//  BalanceConfig+SocietyIntegration.swift
//  Nomenklatura
//
//  Tunables for the society model's integration into the rest of the engine
//  (docs/plans/NEAR_FUTURE_CONTROL_STATE_DESIGN.md §2.4 "existing actions and
//  their impulses", §2.5 mapping, §8.2.5 no double counting, §8.3 hooks, and
//  §10.5.1 fix 9). Only the values the integration lane's own edits read live
//  here: the impulse intensities the existing crisis answers, troop
//  deployments, martial law and show trials send into society, the grievance
//  shocks that replace the removed popularSupport writes, the anniversary
//  quiet window (ruling R7), and the militaryLoyalty drift the Military lane
//  asked GameEngine.applyStatDrift to carry. The society step's own tables
//  (`societyImpulseEffects`, `societyToolReactions`, …) are the Dynamics
//  lane's and are declared in its file.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society Integration (§2.4, §2.5, §8.2.5)

    /// Ruling R7: no anniversary protest roll, threshold shift or tightening
    /// before turn 5 (turns ≤ this value are quiet). §7.4.1's
    /// `onboardingIncidentCardTurns` names the same window; the Cascade lane
    /// reads whichever has landed.
    static var societyAnniversaryQuietTurns: Int = 4

    // §10.5.1 fix 9: "the barracks forget the drive". Above the ceiling,
    // militaryLoyalty falls one point a turn (GameEngine.applyStatDrift).
    static var milLoyaltyDriftCeiling: Int = 70
    static var milLoyaltyDriftPerTurn: Int = 1

    /// An unmet grain shortfall (the treasury could not import) reaches the
    /// public as a `grievanceShock` instead of popularSupport −2 (§2.5):
    /// rural 2, workers 1.5, retirees 2. Stored as intensity × weight.
    static var societyGrainShortfallIntensity: Double = 2
    static var societyGrainShortfallWeights: [String: Double] = [
        SegmentId.rural.rawValue: 1.0,
        SegmentId.workers.rawValue: 0.75,
        SegmentId.retirees.rawValue: 1.0,
    ]

    /// A starved agriculture sector (supply satisfaction < 50, not imported)
    /// used to write popularSupport −2; a starved light-industry sector −1.
    /// Both are shortages, so they reach the public through grievance
    /// (§8.2.5 rule 1): the same shape as the grain shock, and consumer
    /// goods for the towns.
    static var societyStarvedAgricultureIntensity: Double = 2
    static var societyStarvedLightIndustryIntensity: Double = 1
    static var societyStarvedLightIndustryWeights: [String: Double] = [
        SegmentId.urbanMiddle.rawValue: 1.0,
        SegmentId.workers.rawValue: 1.0,
    ]

    /// The credit crash's popularSupport −6 becomes `grievanceShock`
    /// urbanMiddle +4, entrepreneurs +6, retirees +3 (savings lost; §2.5).
    static var societyCreditCrashIntensity: Double = 6
    static var societyCreditCrashWeights: [String: Double] = [
        SegmentId.urbanMiddle.rawValue: 4.0 / 6.0,
        SegmentId.entrepreneurs.rawValue: 1.0,
        SegmentId.retirees.rawValue: 0.5,
    ]

    // Crisis-card answers (§2.4's table for `RegionalCrisisResponse`).

    /// strikeSuppress, disperse, crackdown: `visibleRepression` I_loc on the
    /// incident's segment, or the region's segments when the card was not
    /// society's.
    static var societyCrisisRepressionIntensity: Double = 8
    /// infiltrate: `quietPreemption` on the region's segments.
    static var societyCrisisPreemptionIntensity: Double = 10
    /// strikeTalks, dialogue, investigate, autonomyTalks: `consultation`.
    static var societyCrisisConsultationIntensity: Double = 6
    /// strikeConcede: `concession`.
    static var societyCrisisConcessionIntensity: Double = 10
    /// Martial law: `visibleRepression` on the region's segments on
    /// imposition and on each turn it lasts.
    static var societyMartialLawIntensity: Double = 12
    /// deployTroops minimal / moderate / overwhelming, keyed by
    /// `DeploymentLevel.rawValue`.
    static var societyTroopIntensities: [String: Double] = [
        "minimal": 6, "moderate": 8, "overwhelming": 12,
    ]
    /// How long a society card's segment is remembered for the answer that
    /// follows it (cards expire within two turns).
    static var societyCardSegmentMemoryTurns: Int = 2

    // Show trials (§2.4): `visibleRepression` on urbanMiddle with
    // I = intimidationGained / divisor, × decay for each trial concluded in
    // the last `windowTurns`; a martyr is `mobilizingNews` I 4 on urbanMiddle
    // and youth (the design's "injustice +4" has no restriction-free impulse
    // kind; see LANE-NOTES).
    static var societyShowTrialIntimidationDivisor: Double = 10
    static var societyShowTrialRepeatDecay: Double = 0.7
    static var societyShowTrialWindowTurns: Int = 8
    static var societyMartyrNewsIntensity: Double = 4
}
