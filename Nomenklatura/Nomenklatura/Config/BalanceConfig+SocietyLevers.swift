//
//  BalanceConfig+SocietyLevers.swift
//  Nomenklatura
//
//  Society lever tunables (design §2.9; §2.10's "Levers" and "Portal (R2)"
//  groups), read by SocietyService+Levers. Per-segment tables are keyed by
//  `SegmentId.rawValue`.
//
//  Ruling R15: §2.9 states several lever effects as per-turn flows ("+0.5 a
//  turn"). The levers send them as timed target terms, converting each flow
//  with the stock's drift divisor (grievance 4, falsification 2.5, §2.1
//  "Flows and targets"); `societyLeverGrievanceDriftDivisor` and
//  `societyLeverFalsificationDriftDivisor` mirror the Dynamics group's
//  `societyGrievanceDriftDivisor` / `societyFalsificationDriftDivisor` and
//  should point at them once both files are merged.
//
//  The last block holds names from §2.10's "Instruments" group that the
//  levers charge (the survey's price, cooldown and leak, the assessment's
//  reliance, the Engine's upkeep line). The Instruments lane defines the same
//  names with the same types and values (667116a,
//  BalanceConfig+SocietyInstruments.swift); at the merge delete this block and
//  keep theirs. Same names and types, so either copy compiles alone.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: levers (§2.9)

    // Welfare level 0–4 (start 2)

    /// Multiplier on `calculateSocialPrograms` by level, austerity to broad floor.
    static var societyWelfareCostMultipliers: [Double] = [0.6, 0.8, 1.0, 1.4, 1.9]

    /// The welfare stress index moves this many points per level away from 2 (×k_fin).
    static var societyWelfareIndexStep: Double = 10

    /// After `societyWelfareExpectationTurns` steps at level 3 or 4 the index
    /// re-centers: `welfareExpectation` += this, once per stretch at a level.
    static var societyWelfareExpectation: Double = 5
    static var societyWelfareExpectationTurns: Int = 8

    /// Each level cut is a `grievanceShock` of this size for retirees and rural.
    static var societyWelfareCutShock: Double = 4

    /// Levels that take effect only once a Standing Committee vote carries.
    static var societyWelfareVoteLevels: [Int] = [0, 4]

    // Targeted benefit (one segment, 6 turns, at most 2)

    /// Treasury a turn per point of the segment's population share
    /// (youth 1.44, workers 3.24, periphery 0.48).
    static var societyBenefitCostPerShare: Double = 0.12
    /// Grievance relief a turn at full delivery (about −12 at equilibrium).
    static var societyBenefitRelief: Double = 3
    /// Watch-list points a turn while it runs (a `restricted` component).
    static var societyBenefitWatch: Double = 0.3
    /// Grievance a turn for every other segment at or above the floor.
    static var societyBenefitSeepage: Double = 0.2
    static var societyBenefitSeepageGrievanceFloor: Double = 55
    /// `grievanceShock` on the recipients when the benefit ends.
    static var societyBenefitCliff: Double = 3
    static var societyBenefitTurns: Int = 6
    static var societyBenefitMax: Int = 2
    /// Recipients falsify more: expressed support a turn while it runs.
    static var societyBenefitFalsification: Double = 0.5
    /// Information quality lost while a benefit runs (the answers are bought).
    static var societyBenefitIQ: Double = 1
    /// Delivery = base + the mean competence of the segment's first secretaries / 100.
    static var societyBenefitDeliveryBase: Double = 0.5
    /// The competence an empty first secretaryship counts at (an average office).
    static var societyBenefitVacantCompetence: Double = 50

    // Flow → target-term conversion (ruling R15; see the header)
    static var societyLeverGrievanceDriftDivisor: Double = 4
    static var societyLeverFalsificationDriftDivisor: Double = 2.5

    // Assembly law (`assembly_rights`, §2.9's row; §2.6's incident factor).
    // Read by the owners of θ, organization, preemption, grievance and the
    // incident draw; the levers bill the dispersal upkeep. "loosened" is any
    // state but the default and strengthened (modifiedWeak takes its own row
    // where it has one).
    static var societyAssemblyLawEffects: [String: Double] = [
        "strengthened.dispersalUpkeep": 0.5,
        "strengthened.dispersalPerIncident": 0.2,
        "strengthened.incidentFactor": 0.9,
        "strengthened.theta": 4,
        "strengthened.orgGrowth": 0.85,
        "strengthened.preemptability": 0.1,
        "strengthened.grievanceUrbanYouthWorkers": 3,
        "strengthened.iq": -2,
        "strengthened.internalAffairsCorruptionEvery": 8,
        "modifiedWeak.theta": -3,
        "modifiedWeak.grievanceWorkersRetirees": -2,
        "modifiedWeak.preemptability": -0.05,
        "modifiedWeak.iq": 2,
        "loosened.incidentFactor": 1.1,
        "loosened.theta": -8,          // modifiedStrong or abolished
        "loosened.iq": 5,
        "loosened.grievanceAll": -4,
        "loosened.eliteLoyalty": -5,
        "abolished.stability": -3,
    ]

    // Religious-practice law (`religious_tolerance`, §2.9's row)
    static var societyReligiousLawEffects: [String: Double] = [
        "strengthened.enforcementUpkeep": 1.0,
        "strengthened.peripheryLawTerm": 8,
        "default.peripheryLawTerm": 5,
        "modifiedWeak.peripheryLawTerm": 2,
        "loosened.peripheryLawTerm": 0,
        "strengthened.lawListOnce": 2,
        "strengthened.faithOrgGrowth": 0.8,
        "loosened.faithOrgGrowth": 1.1,
        "strengthened.standingOnce": -4,
        "strengthened.standingPerTurn": -0.1,
        "strengthened.diasporaMobilization": 2,
        "strengthened.peripheryAssessmentBias": 4,
        "strengthened.peripheryPortalSigma": 1.5,
        "strengthened.reliancePerTurn": 1,
    ]

    // Reassess Year 99 (once; §2.9's row)
    static var societyReassessmentEffects: [String: Double] = [
        "compensationPerTurn": 2,
        "compensationTurns": 4,
        "iq": 5,
        "surveyFearHalvedTurns": 8,
        "predecessorDisposition": -30,
        "predecessorFactionDisposition": -10,
        "deputyDisposition": -20,
        "eliteLoyalty": -10,
        "injustice": -10,
        "real": 3,
        "theta": -5,
        "thetaTurns": 6,
    ]

    /// Common Cause councils (§10.3.2) bill their stipends through the
    /// Society share; a channel holder with corruption above this pockets a
    /// share (`partyCommonCauseSkimMult`).
    static var societyCommonCauseSkimCorruption: Int = 60

    // MARK: - Society: the Portal (ruling R2)

    static var societyPortalStart: Int = 1
    /// The share of petitions answered at responsiveness 0…3.
    static var societyPortalAnswerRates: [Double] = [0.10, 0.30, 0.45, 0.60]
    /// Treasury a turn at responsiveness 0…3 (the Portal line).
    static var societyPortalUpkeep: [Double] = [0, 0.3, 0.8, 1.5]
    /// `protestLearning` a turn per level above 1.
    static var societyPortalLearning: Double = 0.5
    /// Disposition each seated first secretary loses per step up.
    static var societyPortalGovernorDisposition: Int = 1

    static var societyEqualHearingUpkeep: Double = 0.2
    /// The `region_border` holder's disposition on issue.
    static var societyEqualHearingDisposition: Int = 5
    /// `old_guard` `playerStanding` on issue.
    static var societyEqualHearingStanding: Int = 2
    /// The periphery's complaint propensity under the order.
    static var societyEqualHearingComplaintMultiplier: Double = 1.5
    /// Periphery injustice when the order is revoked after it stood.
    static var societyEqualHearingRevokeInjustice: Double = 2

    static var societyProtestLearningStart: Double = 5
    static var societyProtestLearningDecay: Double = 0.05
    static var societyProtestLearningPerConcession: Double = 3

    /// The share of a segment's wronged who complain through the Portal.
    static var societyComplaintPropensity: [String: Double] = [
        "urbanMiddle": 0.35, "workers": 0.30, "rural": 0.45, "youth": 0.20,
        "entrepreneurs": 0.40, "retirees": 0.50, "periphery": 0.15,
    ]

    // MARK: - Society: Instruments-group names the levers charge (§2.8)
    // DUPLICATE of BalanceConfig+SocietyInstruments.swift (Instruments lane,
    // 667116a): same names, types and values. Delete this block at the merge.

    /// The anonymous survey: treasury at commission, turns between surveys.
    static var societySurveyCost: Int = 8
    static var societySurveyCooldown: Int = 4
    /// The Director's reliance per assessment on request (§3.5).
    static var societyAssessmentReliance: Double = 8
    /// The Sentiment Engine's line of the Society share, a turn.
    static var societyEngineUpkeep: Double = 0.5

    /// The survey's leak, in percent: base + (100 − network)/divisor, + the
    /// bonus when the Higher Party School's rector stands below the threshold.
    static var societySurveyLeakBase: Int = 10
    static var societySurveyLeakNetworkDivisor: Int = 10
    static var societySurveyLeakStanceBonus: Int = 10
    static var societySurveyLeakStanceThreshold: Int = 45
    /// A leak costs only while true national real support is below this.
    static var societySurveyLeakRealThreshold: Double = 45
    static var societySurveyLeakEliteLoyalty: Int = -3
    static var societySurveyLeakRivalThreat: Int = 4
    static var societySurveyLeakCredibility: Double = -2
}
