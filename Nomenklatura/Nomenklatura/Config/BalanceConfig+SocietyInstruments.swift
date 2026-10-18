//
//  BalanceConfig+SocietyInstruments.swift
//  Nomenklatura
//
//  Society tunables for information quality and the five instruments
//  (design §2.8; names from §2.10's "Instruments" group, prefix `society`).
//  Kept beside BalanceConfig.swift so the P1 lanes can land their blocks
//  without editing one file.
//
//  Four names of §2.10's Instruments group live in the Levers lane's file,
//  because only the levers charge them: `societySurveyCost` (8),
//  `societySurveyCooldown` (4), `societyAssessmentReliance` (8) and
//  `societyEngineUpkeep` (0.5), with the survey-leak figures. They are not
//  repeated here. The assembly law's IQ terms and the religious law's
//  instrument figures are read from the Levers tables
//  (`societyAssemblyLawEffects`, `societyReligiousLawEffects`).
//
//  "In the last N turns" means this turn and the N − 1 before it
//  (turn − t < N) for every window below.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: information quality (§2.8)

    /// IQ* = base + surveillanceWeight·surveillanceInformation + §4's term
    /// − gapWeight·gapNat − fearWeight·fearNat − distortionWeight·mean
    /// distortion − assessmentBiasWeight·|Data Administration bias|
    /// + surveyBonus (a survey in the last surveyBonusTurns turns)
    /// − preemptionCost per preemption this turn + portalWeight·(r − 1)
    /// + the assembly law's standing IQ (Levers' `societyAssemblyLawEffects`
    /// "strengthened.iq" / "modifiedWeak.iq" / "loosened.iq") + Σ timed IQ.
    /// The Data Administration bias is the assessment's own threat-side
    /// shading, ambition/divisor + §3's reliance term, share-weighted with the
    /// periphery's extremism counts; the readings carry the same figure.
    ///
    /// `societyIQBase` calibrated (P1 integration, §8.5 "IQ 50 ± 1"): §2.8's
    /// 55 gives IQ* = 48.1 at the live opening, because the seated Data
    /// Administration Director's ambition (70) makes the bias 3.5 + 2 = 5.5
    /// against §2.8's arithmetic of 3; the stock would open at 50 and drift
    /// to 48. 56.9 makes the opening IQ* 50.0, so the seeded stock is the
    /// equilibrium under frozen inputs, like every other opening field.
    static var societyIQBase: Double = 56.9
    static var societyIQSurveillanceWeight: Double = 0.8
    static var societyIQGapWeight: Double = 0.4
    static var societyIQFearWeight: Double = 0.1
    static var societyIQDistortionWeight: Double = 0.5
    static var societyIQAssessmentBiasWeight: Double = 0.5
    static var societyIQSurveyBonus: Double = 8
    /// The bonus holds in the commissioning turn and the three after it.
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
    /// Padding: + statDistortion·share and + baronPad for an entrenched baron.
    static var societyRegionalReportDistortionShare: Double = 0.5
    static var societyRegionalReportBaronPad: Double = 2
    /// Share of suppressed incidents a first secretary hides:
    /// hideBase + hidePerDistortion·distortion (+ hideBaron for a baron).
    static var societyRegionalHideBase: Double = 0.15
    static var societyRegionalHidePerDistortion: Double = 0.02
    static var societyRegionalHideBaron: Double = 0.1
    /// Competence assumed for the acting officials of a region with no
    /// seated first secretary.
    static var societyVacantGovernorCompetence: Double = 50

    // MARK: - Society: the Sentiment Engine

    /// Noise σ = engineNoise/exposure × (1 + noiseStep·(reference − platforms level)).
    static var societyEngineNoise: Double = 2.5
    static var societyEnginePlatformsReference: Double = 2
    static var societyEnginePlatformsNoiseStep: Double = 0.25

    // MARK: - Society: the Petition & Complaint Portal

    /// Complainants are the angriest: reading = grievance + portalBias.
    static var societyPortalBias: Double = 6
    /// A `general_department` holder with corruption above the threshold
    /// filters complaints about allies: bias + portalFilterBias.
    static var societyPortalFilterBias: Double = -4
    static var societyPortalFilterCorruption: Int = 60
    /// Noise σ = (portalNoise + portalFearNoise·fear) × (1 + interception/100).
    static var societyPortalNoise: Double = 3
    static var societyPortalFearNoise: Double = 0.15
    /// The periphery's σ multiplier unless the equal-hearing order stands.
    static var societyPeripheryPortalNoise: Double = 1.5
    // The periphery's σ multiplier under a strengthened religious law (§2.9)
    // is the Levers lane's `societyReligiousLawEffects["strengthened.peripheryPortalSigma"]`.
    /// Above welfare level 2, retirees and rural complain less: σ + this per level.
    static var societyWelfarePortalNoisePerLevel: Double = 1

    // MARK: - Society: the Data Administration assessment

    /// Free every this many turns; on request through the Levers lane.
    static var societyAssessmentCadence: Int = 4
    /// The Director's shading: organization and grievance + ambition/divisor
    /// (`personalityAmbitious`) + §3's reliance term (`SocietyInputs.assessmentBias`,
    /// reliance/10), real support − the same; only §3's term while the post
    /// is vacant.
    static var societyAssessmentAmbitionDivisor: Double = 20
    /// A Director against you understates the gap by this much (real read higher).
    static var societyAssessmentAgainstGapBias: Double = 5
    // Under a strengthened religious law, "extremism" counts inflate the
    // periphery's organization and grievance by the Levers lane's
    // `societyReligiousLawEffects["strengthened.peripheryAssessmentBias"]` (§2.9).
    /// After a Concede at the Square the crowd's new leaders are unknown:
    /// organization bands × this while the Cascade lane's window runs (§2.7).
    static var societyAssessmentConcedeOrgBandFactor: Double = 1.5

    // MARK: - Society: the anonymous survey

    /// List-experiment designs overstate hidden dissent a little.
    static var societySurveyBias: Double = -2
    /// Noise σ = (surveyNoise + fear/fearDivisor) × designEffect
    /// + repeatNoise per other survey in the last repeatWindow turns (this
    /// one and the repeatWindow − 1 before it), − schoolNoiseCut when the
    /// `party_school` holder is competent.
    static var societySurveyNoise: Double = 2
    static var societySurveyFearDivisor: Double = 25
    static var societySurveyDesignEffect: Double = 1.3
    static var societySurveyRepeatNoise: Double = 1.5
    static var societySurveyRepeatWindow: Int = 8
    static var societySurveySchoolCompetence: Int = 60
    static var societySurveySchoolNoiseCut: Double = 0.5
    static var societySurveyMinNoise: Double = 0.5
    /// After Year 99 is reassessed people talk: the survey's fear term × this
    /// while the Levers lane's `surveyFearTermHalved(game:)` holds
    /// (`societyReassessmentEffects["surveyFearHalvedTurns"]` turns, §2.9).
    static var societySurveyReassessedFearFactor: Double = 0.5
    /// The inherited Year 103 survey's band is widened by this for staleness.
    static var societySurveyInheritedBandFactor: Double = 1.5
}
