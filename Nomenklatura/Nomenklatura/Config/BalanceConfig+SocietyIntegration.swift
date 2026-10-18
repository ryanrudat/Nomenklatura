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
//  shocks that replace the removed popularSupport writes, and the
//  militaryLoyalty drift the Military lane asked GameEngine.applyStatDrift
//  to carry. The society step's own tables
//  (`societyImpulseEffects`, `societyToolReactions`, …) are the Dynamics
//  lane's and are declared in its file.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society Integration (§2.4, §2.5, §8.2.5)

    // Ruling R7's quiet window, `societyAnniversaryQuietTurns`, is the Year 99
    // group's (BalanceConfig+SocietyCascade.swift).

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

    /// A starved light-industry sector (supply satisfaction < 50, not
    /// imported) used to write popularSupport −1. Empty shelves are a
    /// shortage, so they reach the public through grievance (§8.2.5 rule 1);
    /// no stress index carries light-industry output (the shelves term reads
    /// the policy-driven services share), so the shock is the one channel.
    /// A starved farm sector sends nothing: it lowers foodSupply, which the
    /// food index already carries, and an unmet grain import is its own shock.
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

    // MARK: - §2.4's existing actions and their impulses (§2.10's table)

    /// I_loc by existing action (§2.4's "existing actions and their
    /// impulses", one copy; §7.1.6 reads the troop and martial-law rows):
    /// - `crisis_repression`: strikeSuppress, disperse, crackdown →
    ///   `visibleRepression` on the incident's segment
    /// - `crisis_preemption`: a successful infiltrate → `quietPreemption`
    /// - `crisis_consultation`: strikeTalks, dialogue, investigate,
    ///   autonomyTalks → `consultation`
    /// - `crisis_concession`: strikeConcede → `concession`
    /// - `deploy_troops_<minimal|moderate|overwhelming>`: `visibleRepression`
    ///   on every segment in the region
    /// - `martial_law`: `visibleRepression` on the region's segments on
    ///   imposition and on each turn it lasts
    /// - `show_trial_martyr`: the martyr's news on urbanMiddle and youth
    static var societyExistingActionImpulses: [String: Double] = [
        "crisis_repression": 8,
        "crisis_preemption": 10,
        "crisis_consultation": 6,
        "crisis_concession": 10,
        "deploy_troops_minimal": 6,
        "deploy_troops_moderate": 8,
        "deploy_troops_overwhelming": 12,
        "martial_law": 12,
        "show_trial_martyr": 4,
    ]

    /// strikeSuppress, disperse, crackdown (`crisis_repression`).
    static var societyCrisisRepressionIntensity: Double { societyExistingActionImpulses["crisis_repression"] ?? 8 }
    /// A successful infiltrate (`crisis_preemption`).
    static var societyCrisisPreemptionIntensity: Double { societyExistingActionImpulses["crisis_preemption"] ?? 10 }
    /// strikeTalks, dialogue, investigate, autonomyTalks (`crisis_consultation`).
    static var societyCrisisConsultationIntensity: Double { societyExistingActionImpulses["crisis_consultation"] ?? 6 }
    /// strikeConcede (`crisis_concession`).
    static var societyCrisisConcessionIntensity: Double { societyExistingActionImpulses["crisis_concession"] ?? 10 }
    /// Martial law, on imposition and each turn it lasts (`martial_law`).
    static var societyMartialLawIntensity: Double { societyExistingActionImpulses["martial_law"] ?? 12 }
    /// deployTroops by `DeploymentLevel.rawValue` (`deploy_troops_<level>`).
    static var societyTroopIntensities: [String: Double] {
        var byLevel: [String: Double] = [:]
        for level in ["minimal", "moderate", "overwhelming"] {
            if let intensity = societyExistingActionImpulses["deploy_troops_\(level)"] {
                byLevel[level] = intensity
            }
        }
        return byLevel
    }
    /// The martyr's news (`show_trial_martyr`).
    static var societyMartyrNewsIntensity: Double { societyExistingActionImpulses["show_trial_martyr"] ?? 4 }

    /// How long a society card's segment is remembered for the answer that
    /// follows it (cards expire within two turns).
    static var societyCardSegmentMemoryTurns: Int = 2

    // Show trials (§2.4): `visibleRepression` on urbanMiddle with
    // I = intimidationGained / divisor, × decay for each trial concluded in
    // the last `windowTurns`; a martyr is `mobilizingNews` on urbanMiddle and
    // youth (`show_trial_martyr` above; the design's "injustice +4" has no
    // restriction-free impulse kind; see LANE-NOTES).
    static var societyShowTrialIntimidationDivisor: Double = 10
    static var societyShowTrialRepeatDecay: Double = 0.7
    static var societyShowTrialWindowTurns: Int = 8
}
