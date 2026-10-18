//
//  BalanceConfig+SocietyBootstrap.swift
//  Nomenklatura
//
//  Society tunables the bootstrap's closed-form opening reads (design §2.3,
//  §2.7, §2.8, §2.12; names from §2.10's tunables table, prefix `society`).
//  The equilibrium arithmetic in SocietyService+Bootstrap.swift reads these,
//  so the opening re-solves itself when a value is retuned or when a later
//  phase replaces a frozen `SocietyInputs.opening` row.
//
//  Two blocks:
//  1. The bootstrap's own names (`societyOpening*`, `societyThresholdBase`).
//     Keep these at the merge.
//  2. Copies of statics other P1 lanes define for the same formulas (the
//     Dynamics, Cascade and Instruments lanes). Each copy has the owner's
//     exact name, type and default as of this lane's commit, so the merge
//     deletes this whole block and the bootstrap then reads the owners'
//     values: one number per formula, and a retune moves the opening and
//     the per-turn step together. LANE-NOTES.md lists them by owner.
//
//  Per-segment tables are keyed by `SegmentId.rawValue`; nested tables by
//  region id then segment raw value, or by segment then index name.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: Bootstrap's own (§2.12) — keep at the merge

    /// Inherited fear at the opening (§2.12), above its equilibrium (§2.3:
    /// "the player inherits a depreciating asset").
    static var societyOpeningFear: [String: Double] = [
        "urbanMiddle": 36, "workers": 32, "rural": 30, "youth": 32,
        "entrepreneurs": 31, "retirees": 40, "periphery": 50,
    ]

    /// Inherited injustice (§2.12): the Red Pass Spring of Year 99 and the
    /// Removal of Year 35. Seeded no lower than the memory floors.
    static var societyOpeningInjustice: [String: Double] = [
        "urbanMiddle": 20, "workers": 15, "rural": 10, "youth": 25,
        "entrepreneurs": 10, "retirees": 5, "periphery": 50,
    ]

    /// `informationQuality` at the opening (§2.8: "starts at 50").
    static var societyOpeningInformationQuality: Double = 50

    /// Cascade threshold base θ₀ (§2.2's table; §2.10's Segments group). No
    /// other P1 lane defines it as a static: the Cascade lane reads a private
    /// copy (`CascadeBorrowed.thresholdBase`), which the merge should point here.
    static var societyThresholdBase: [String: Double] = [
        "urbanMiddle": 27, "workers": 24, "rural": 26, "youth": 22,
        "entrepreneurs": 34, "retirees": 27, "periphery": 29,
    ]

    // MARK: - Copies of the Dynamics lane's statics (BalanceConfig+SocietyDynamics.swift) — delete at the merge

    static var societyFearDecay: [String: Double] = [
        "urbanMiddle": 0.06, "workers": 0.06, "rural": 0.05, "youth": 0.09,
        "entrepreneurs": 0.06, "retirees": 0.03, "periphery": 0.04,
    ]
    static var societyChannelCapacity: [String: Double] = [
        "urbanMiddle": 1.0, "workers": 1.0, "rural": 0.6, "youth": 1.1,
        "entrepreneurs": 0.9, "retirees": 0.5, "periphery": 0.8,
    ]
    static var societySophistication: [String: Double] = [
        "urbanMiddle": 1.0, "workers": 0.4, "rural": 0.2, "youth": 1.0,
        "entrepreneurs": 0.8, "retirees": 0.1, "periphery": 1.0,
    ]
    static var societyGrievanceWeights: [String: [String: Double]] = [
        "urbanMiddle":   ["food": 0.05, "jobs": 0.15, "prices": 0.20, "inequality": 0.10, "welfare": 0.05, "corruption": 0.25, "growth": 1.0],
        "workers":       ["food": 0.20, "jobs": 0.25, "prices": 0.20, "inequality": 0.20, "welfare": 0.10, "corruption": 0.15, "growth": 0.6],
        "rural":         ["food": 0.30, "jobs": 0.10, "prices": 0.15, "inequality": 0.25, "welfare": 0.20, "corruption": 0.25, "growth": 0.3],
        "youth":         ["food": 0.05, "jobs": 0.30, "prices": 0.15, "inequality": 0.15, "welfare": 0.05, "corruption": 0.20, "growth": 0.8],
        "entrepreneurs": ["food": 0.00, "jobs": 0.05, "prices": 0.20, "inequality": 0.00, "welfare": 0.00, "corruption": 0.30, "growth": 1.5],
        "retirees":      ["food": 0.25, "jobs": 0.05, "prices": 0.30, "inequality": 0.10, "welfare": 0.45, "corruption": 0.15, "growth": 0.2],
        "periphery":     ["food": 0.20, "jobs": 0.20, "prices": 0.10, "inequality": 0.15, "welfare": 0.10, "corruption": 0.15, "growth": 0.2],
    ]
    static var societyStructuralBase: [String: Double] = [
        "urbanMiddle": 27, "workers": 25, "rural": 14, "youth": 12,
        "entrepreneurs": 23, "retirees": 4, "periphery": 17,
    ]
    static var societyGrievanceDriftDivisor: Double = 4
    static var societyGrowthReliefScale: Double = 1
    static var societyGrowthLookback: Int = 4
    static var societyGrowthIndexMin: Double = -6
    static var societyGrowthIndexMax: Double = 8
    static var societyStressFoodPivot: Double = 60
    static var societyStressFoodScale: Double = 2.5
    static var societyStressJobsPivot: Double = 2
    static var societyStressJobsScale: Double = 5
    static var societyYouthJobsMultiplier: Double = 2.5
    static var societyYouthJobsGlut: Double = 6
    static var societyStressPricesPivot: Double = 3
    static var societyStressPricesScale: Double = 5
    static var societyShelvesPivot: Double = 25
    static var societyShelvesWeight: Double = 2
    static var societyStressInequalityPivot: Double = 20
    static var societyStressInequalityScale: Double = 2.5
    static var societyWelfareIndexBase: Double = 30
    /// Also defined by the Levers lane (BalanceConfig+SocietyLevers.swift).
    static var societyWelfareIndexStep: Double = 10
    static var societyWelfareReferenceLevel: Double = 2
    static var societyWelfareCrisisPenalty: Double = 25
    static var societyWelfareStrainThreshold: Int = 35
    static var societyWelfareStrainPenalty: Double = 10
    static var societyFinanceSkimWeight: Double = 0.15
    static var societyFinanceSkimMin: Double = 0.85
    static var societyFinanceSkimMax: Double = 1.15
    static var societyCorruptionWeights: [String: Double] = [
        "governor": 2, "minister": 0.5, "wealth": 0.2, "campaign": 0.75, "campaignCorruptControl": 0.9,
    ]
    static var societyCorruptionPivot: Double = 25
    static var societyGovernorCorruptionVacant: Double = 55
    static var societyGovernorCorruptionNoBoard: Double = 40
    static var societyCorruptControlThreshold: Int = 60
    static var societyInjusticeGrievanceWeight: Double = 0.5
    static var societyRestrictedGrievanceWeight: Double = 0.4
    static var societyWatchedGrievance: Double = 0.08
    static var societyWatchedGrievancePivot: Double = 30
    static var societyRaidsGrievance: Double = 0.1
    static var societyLawGrievanceTerms: [String: [String: [String: Double]]] = [
        "assembly_rights": [
            "strengthened": ["urbanMiddle": 3, "youth": 3, "workers": 3],
            "modifiedWeak": ["workers": -2, "retirees": -2],
            "modifiedStrong": ["urbanMiddle": -4, "workers": -4, "rural": -4, "youth": -4, "entrepreneurs": -4, "retirees": -4, "periphery": -4],
            "abolished": ["urbanMiddle": -4, "workers": -4, "rural": -4, "youth": -4, "entrepreneurs": -4, "retirees": -4, "periphery": -4],
        ],
        "religious_tolerance": [
            "strengthened": ["periphery": 8],
            "defaultState": ["periphery": 5],
            "modifiedWeak": ["periphery": 2],
        ],
    ]
    static var societyLawOrgGrowthMultipliers: [String: [String: [String: Double]]] = [
        "assembly_rights": [
            "strengthened": ["urbanMiddle": 0.85, "workers": 0.85, "rural": 0.85, "youth": 0.85, "entrepreneurs": 0.85, "retirees": 0.85, "periphery": 0.85],
        ],
        "religious_tolerance": [
            "strengthened": ["periphery": 0.8, "retirees": 0.8],
            "modifiedStrong": ["periphery": 1.1, "retirees": 1.1],
            "abolished": ["periphery": 1.1, "retirees": 1.1],
        ],
    ]
    static var societyMassOrgGoodTerm: Double = -2
    static var societyMassOrgGoodFactor: Double = 0.8
    static var societyMassOrgCorruptTerm: Double = 3
    static var societyMassOrgCorruptFactor: Double = 1.2
    static var societyMassOrgVacantTerm: Double = 1
    static var societyMassOrgVacantFactor: Double = 1.1
    static var societyMassOrgCompetence: Int = 60
    static var societyMassOrgCleanCorruption: Int = 50
    static var societyMassOrgCorruptCorruption: Int = 60
    static var societyRoleOffsets: [String: [String: Double]] = [
        "zone_1": ["urbanMiddle": 3, "youth": 3],
        "zone_3": ["rural": 3, "retirees": 3],
        "zone_4": ["workers": 5],
        "zone_5": ["workers": 4, "entrepreneurs": -5],
        "zone_7": ["periphery": 6],
    ]
    static var societyInterceptionDivisor: Double = 25
    static var societyRegionRepressionThetaWeight: Double = 0.2
    static var societyFearCoverageFloor: Double = 0.25
    static var societyFearInjusticeFloor: Double = 0.1
    static var societyFearRiseDivisor: Double = 4
    static var societyInjusticeDecay: Double = 0.015
    static var societyMemoryFloors: [String: [String: Double]] = [
        "year99": ["youth": 12, "urbanMiddle": 10, "workers": 8],
        "removal": ["periphery": 20],
    ]
    static var societyOrgGrowthBase: Double = 8.5
    static var societyOrgDecay: Double = 0.02
    static var societyOrgDisruptionReference: Double = 25
    static var societyFalsificationScale: Double = 0.55
    static var societyFalsificationFearExponent: Double = 0.7
    static var societyFalsificationCoverageBase: Double = 0.3
    static var societyFalsificationCap: Double = 35

    // MARK: - Copies of the Cascade lane's statics (BalanceConfig+SocietyCascade.swift) — delete at the merge

    static var societyThresholdFearWeight: Double = 0.35
    static var societyThresholdOrgWeight: Double = 0.25
    static var societyThresholdInjusticeWeight: Double = 0.15
    static var societyCascadeTermDivisor: Double = 4
    static var societyCascadeThetaMin: Double = 3
    static var societyCascadeThetaMax: Double = 90
    static var societyCascadeKappa: Double = 6
    static var societySurpriseMax: Double = 2.5
    static var societySurpriseExponent: Double = 1.5
    static var societyCascadeTippingStep: Double = 0.25
    static var societyCascadeTippingMax: Double = 60
    static var societyTippingReference: Double = 20
    static var societyOutlookTurns: Int = 8

    // MARK: - Copies of the Instruments lane's statics (BalanceConfig+SocietyInstruments.swift) — delete at the merge

    static var societyBandFactorBase: Double = 0.4
    static var societyBandFactorSlope: Double = 1.2
    static var societyReadingBandZ: Double = 1.64
    static var societySurveyBias: Double = -2
    static var societySurveyNoise: Double = 2
    static var societySurveyFearDivisor: Double = 25
    static var societySurveyDesignEffect: Double = 1.3
    static var societySurveyInheritedBandFactor: Double = 1.5
}
