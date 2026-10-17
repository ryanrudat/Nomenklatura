//
//  BalanceConfig+SocietyInstruments.swift
//  Nomenklatura
//
//  Society tunables for information quality and the five instruments
//  (design §2.8; names from §2.10's "Instruments" group, prefix `society`).
//  Kept beside BalanceConfig.swift so the P1 lanes can land their blocks
//  without editing one file. The Instruments lane owns every name here; the
//  Levers and Bootstrap lanes read `societyEngineUpkeep`, `societySurveyCost`,
//  `societySurveyCooldown`, `societyAssessmentReliance` and
//  `societySurveyInheritedBandFactor` from this file rather than defining
//  their own (LANE-NOTES.md).
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: information quality (§2.8)

    /// IQ* = base + surveillanceWeight·surveillanceInformation + §4's term
    /// − gapWeight·gapNat − fearWeight·fearNat − 0.5·mean distortion
    /// − 0.5·|Data Administration bias| + surveyBonus (survey in the last 4
    /// turns) − preemptionCost per preemption + portalWeight·(r − 1) + Σ timed.
    static var societyIQBase: Double = 55
    static var societyIQSurveillanceWeight: Double = 0.8
    static var societyIQGapWeight: Double = 0.4
    static var societyIQFearWeight: Double = 0.1
    static var societyIQDistortionWeight: Double = 0.5
    static var societyIQAssessmentBiasWeight: Double = 0.5
    static var societyIQSurveyBonus: Double = 8
    /// Turns after a survey during which IQ* carries the survey bonus.
    static var societyIQSurveyBonusTurns: Int = 4
    static var societyIQPreemptionCost: Double = 0.3
    static var societyIQPortalWeight: Double = 2
    /// IQ closes 1/divisor of the gap to IQ* each turn.
    static var societyIQDriftDivisor: Double = 4
    static var societyIQMin: Double = 5
    static var societyIQMax: Double = 95

    // MARK: - Society: bands

    /// Band factor = base + slope·(1 − IQ/100): 1.0 at IQ 50.
    static var societyBandFactorBase: Double = 0.4
    static var societyBandFactorSlope: Double = 1.2
    /// The shown band is ±z·σ: 1.64 is the 90% band.
    static var societyReadingBandZ: Double = 1.64

    // MARK: - Society: regional reports

    /// Noise σ = regionalReportNoise + (100 − governor competence)/divisor.
    static var societyRegionalReportNoise: Double = 4
    static var societyRegionalReportCompetenceDivisor: Double = 15
    /// Padding: + statDistortion/2 and + baronPad for an entrenched baron.
    static var societyRegionalReportDistortionShare: Double = 0.5
    static var societyRegionalReportBaronPad: Double = 2
    /// Share of suppressed incidents a first secretary hides:
    /// hideBase + hidePerDistortion·distortion (+ hideBaron for a baron).
    static var societyRegionalHideBase: Double = 0.15
    static var societyRegionalHidePerDistortion: Double = 0.02
    static var societyRegionalHideBaron: Double = 0.1
    /// Competence assumed for a region with no seated first secretary.
    static var societyVacantGovernorCompetence: Double = 50

    // MARK: - Society: the Sentiment Engine

    /// Noise σ = engineNoise/exposure × (1 + platformsNoiseStep·(reference − platforms level)).
    static var societyEngineNoise: Double = 2.5
    static var societyEnginePlatformsReference: Double = 2
    static var societyEnginePlatformsNoiseStep: Double = 0.25
    /// Treasury a turn while the Engine runs: the Levers lane's upkeep line.
    static var societyEngineUpkeep: Double = 0.5
    /// Platform exposure by `SegmentId.rawValue` (§2.2's table) as the Engine
    /// reads it. The same values as the Segments group's platform exposure;
    /// unify at merge (LANE-NOTES.md).
    static var societyEngineExposure: [String: Double] = [
        "urbanMiddle": 1.0, "workers": 0.7, "rural": 0.35, "youth": 1.0,
        "entrepreneurs": 0.9, "retirees": 0.3, "periphery": 0.5,
    ]

    // MARK: - Society: the Petition & Complaint Portal

    /// Complainants are the angriest: reading = grievance + portalBias.
    static var societyPortalBias: Double = 6
    /// A `general_department` holder with corruption above the threshold
    /// filters complaints about allies: bias + portalFilterBias.
    static var societyPortalFilterBias: Double = -4
    static var societyPortalFilterCorruption: Int = 60
    /// Noise σ = (portalNoise + portalFearNoise·fear) × (1 + mean interception/100).
    static var societyPortalNoise: Double = 3
    static var societyPortalFearNoise: Double = 0.15
    /// The periphery's σ multiplier unless the equal-hearing order stands.
    static var societyPeripheryPortalNoise: Double = 1.5
    /// The periphery's σ multiplier under a strengthened religious law (§2.9).
    static var societyReligiousLawPortalNoise: Double = 1.5
    /// Above welfare level 2, retirees and rural complain less: σ + this per level.
    static var societyWelfarePortalNoisePerLevel: Double = 1

    // MARK: - Society: the Data Administration assessment

    /// Free every this many turns; on request through the Levers lane.
    static var societyAssessmentCadence: Int = 4
    /// The Director's shading: organization and grievance + ambition/divisor,
    /// real support − ambition/divisor (`personalityAmbitious`).
    static var societyAssessmentAmbitionDivisor: Double = 20
    /// A Director against you understates the gap by this much (real read higher).
    static var societyAssessmentAgainstGapBias: Double = 5
    /// Under a strengthened religious law, "extremism" counts inflate the
    /// periphery's organization and grievance by this much (§2.9).
    static var societyReligiousLawAssessmentBias: Double = 4
    /// Reliance the Director gains from a requested assessment (§3.5), charged
    /// by the Levers lane through `ControlHooks.addReliance`.
    static var societyAssessmentReliance: Double = 8

    // MARK: - Society: the anonymous survey

    /// List-experiment designs overstate hidden dissent a little.
    static var societySurveyBias: Double = -2
    /// Noise σ = (surveyNoise + fear/fearDivisor) × designEffect
    /// + repeatNoise per other survey in the last repeatWindow turns,
    /// − schoolCompetenceCut when the `party_school` holder is competent.
    static var societySurveyNoise: Double = 2
    static var societySurveyFearDivisor: Double = 25
    static var societySurveyDesignEffect: Double = 1.3
    static var societySurveyRepeatNoise: Double = 1.5
    static var societySurveyRepeatWindow: Int = 8
    static var societySurveySchoolCompetence: Int = 60
    static var societySurveySchoolNoiseCut: Double = 0.5
    static var societySurveyMinNoise: Double = 0.5
    /// One-off cost and cooldown, charged and enforced by the Levers lane.
    static var societySurveyCost: Int = 8
    static var societySurveyCooldown: Int = 4
    /// The inherited Year 103 survey's band is widened by this for staleness.
    static var societySurveyInheritedBandFactor: Double = 1.5
    /// Leak chance (%) = leakBase + (100 − network)/leakNetworkDivisor
    /// (+ leakStanceBonus when the `party_school` holder's stance is below
    /// the against threshold). A leak while national real < leakRealThreshold
    /// costs eliteLoyalty, rivalThreat and credibility.
    static var societySurveyLeakBase: Int = 10
    static var societySurveyLeakNetworkDivisor: Int = 10
    static var societySurveyLeakStanceBonus: Int = 10
    static var societySurveyLeakStanceThreshold: Int = 45
    static var societySurveyLeakRealThreshold: Double = 45
    static var societySurveyLeakEliteLoyalty: Int = -3
    static var societySurveyLeakRivalThreat: Int = 4
    static var societySurveyLeakCredibility: Double = -2
}
