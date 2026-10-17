//
//  BalanceConfig+SocietyLevers.swift
//  Nomenklatura
//
//  Society lever tunables (design §2.9; §2.10's "Levers" and "Portal (R2)"
//  groups), read by SocietyService+Levers. Per-segment tables are keyed by
//  `SegmentId.rawValue`. Four names from §2.10's "Instruments" group that only
//  the levers charge (the survey's price and cooldown, the assessment's
//  reliance, the Engine's upkeep line) live here too, so the lane builds on
//  its own; if the instruments lane also defines one, keep a single copy at
//  the merge.
//
//  Ruling R15: §2.9 states several lever effects as per-turn flows ("+0.5 a
//  turn"). The levers lane sends them as timed target terms, converting each
//  flow with the stock's drift divisor (grievance 4, falsification 2.5, §2.1
//  "Flows and targets"); the two divisors below mirror the dynamics lane's
//  `societyGrievanceDriftDivisor` / `societyFalsificationDriftDivisor` and
//  should read them once both files are merged.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: levers (§2.9)

    // Welfare level 0–4 (start 2)

    /// Multiplier on `calculateSocialPrograms` by level: austerity to broad floor.
    static var societyWelfareCostMultipliers: [Double] = [0.6, 0.8, 1.0, 1.4, 1.9]

    /// The welfare stress index moves 10 points per level away from 2 (×k_fin).
    static var societyWelfareIndexStep: Double = 10

    /// After `societyWelfareExpectationTurns` at level 3 or 4 the index
    /// re-centers: `welfareExpectation` += this.
    static var societyWelfareExpectation: Double = 5
    static var societyWelfareExpectationTurns: Int = 8

    /// Each cut is a `grievanceShock` of this size for retirees and rural.
    static var societyWelfareCutShock: Double = 4

    /// Levels that need a Standing Committee vote before they take effect.
    static var societyWelfareVoteLevels: [Int] = [0, 4]

    // Targeted benefit (one segment, 6 turns, at most 2)

    /// Treasury a turn per point of the segment's population share
    /// (youth 1.44, workers 3.24, periphery 0.48).
    static var societyBenefitCostPerShare: Double = 0.12
    /// Grievance relief a turn at full delivery (−12 at equilibrium).
    static var societyBenefitRelief: Double = 3
    /// Watch-list points a turn while active (a `restricted` component).
    static var societyBenefitWatch: Double = 0.3
    /// Grievance a turn for every other segment with grievance ≥ the floor.
    static var societyBenefitSeepage: Double = 0.2
    static var societyBenefitSeepageGrievanceFloor: Double = 55
    /// `grievanceShock` on the recipients when the benefit ends.
    static var societyBenefitCliff: Double = 3
    static var societyBenefitTurns: Int = 6
    static var societyBenefitMax: Int = 2
    /// Recipients falsify more: expressed support a turn while active.
    static var societyBenefitFalsification: Double = 0.5
    /// IQ term while a benefit runs (the recipients' answers are bought).
    static var societyBenefitIQ: Double = 1
    /// Delivery = base + the mean competence of the segment's first secretaries / 100.
    static var societyBenefitDeliveryBase: Double = 0.5

    // Flow → target-term conversion (ruling R15; see the header)
    static var societyLeverGrievanceDriftDivisor: Double = 4
    static var societyLeverFalsificationDriftDivisor: Double = 2.5

    // Assembly law (`assembly_rights`, §2.9's row), read by the owners of θ,
    // organization, preemption and grievance; the levers bill the upkeep.
    static var societyAssemblyLawEffects: [String: Double] = [
        "strengthened.dispersalUpkeep": 0.5,
        "strengthened.dispersalPerIncident": 0.2,
        "strengthened.theta": 4,
        "strengthened.orgGrowth": 0.85,
        "strengthened.preemptability": 0.1,
        "strengthened.grievanceUrbanYouthWorkers": 3,
        "strengthened.iq": -2,
        "modifiedWeak.theta": -3,
        "modifiedWeak.grievanceWorkersRetirees": -2,
        "modifiedWeak.preemptability": -0.05,
        "modifiedWeak.iq": 2,
        "loosened.theta": -8,          // modifiedStrong or abolished
        "loosened.iq": 5,
        "loosened.grievanceAll": -4,
        "loosened.eliteLoyalty": -5,
        "abolished.stability": -3,
    ]

    // Religious-practice law (`religious_tolerance`)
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

    // MARK: - Society: what the levers charge for the instruments (§2.8)

    /// The anonymous survey: treasury at commission, turns between surveys.
    static var societySurveyCost: Int = 8
    static var societySurveyCooldown: Int = 4
    /// The Director's reliance per assessment on request (§3.5).
    static var societyAssessmentReliance: Double = 8
    /// The Sentiment Engine's line of the Society share, a turn.
    static var societyEngineUpkeep: Double = 0.5

    // The survey's leak (§2.8's agent and backlash costs)

    /// Leak chance = base + (100 − network)/divisor %, + the stance bonus when
    /// the Party School's rector stands against you.
    static var societySurveyLeakBase: Double = 0.10
    static var societySurveyLeakNetworkDivisor: Double = 10
    static var societySurveyLeakStanceThreshold: Int = 45
    static var societySurveyLeakStanceBonus: Double = 0.10
    /// The costs land only while true national real support is below this.
    static var societySurveyLeakRealThreshold: Double = 45
    static var societySurveyLeakEliteLoyalty: Int = -3
    static var societySurveyLeakRivalThreat: Int = 4
    static var societySurveyLeakCredibility: Double = -2
}
