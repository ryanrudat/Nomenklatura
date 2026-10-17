//
//  BalanceConfig+Security.swift
//  Nomenklatura
//
//  Security Services (Year 104) tunables: design §10.2 (prefix `sec`).
//  Kept in an extension so the bureau lanes never edit BalanceConfig.swift
//  at the same time. The legacy Tier D (Security) block in BalanceConfig
//  (evidence store, corruption exposure, informant burn penalties,
//  fabrication exposure) is still read; nothing here duplicates it.
//

import Foundation

extension BalanceConfig {

    // MARK: - Odds (§10.1 rule 5, §10.2.1)

    /// Success penalty when the operator post's holder stands against you
    /// (stance below `secOperatorMinStance`).
    static var secHostileOperatorPenalty: Int = 10

    /// Stance below which an operator is "against you": the hostile penalty
    /// applies, and a fallback operator at or below it refuses to act on his
    /// own chief (the operator-is-target rule).
    static var secOperatorMinStance: Int = 45

    // MARK: - Special Measures (§9.3 #10, §10.2.5 Q3)

    /// The hold lasts at most this many turns (a year at one quarter a turn).
    /// The phases, the death roll and the auto-resolve all key off it.
    static var secSpecialMeasuresMaxTurns: Int = 4

    /// One-off treasury at the order (the facility).
    static var secSpecialMeasuresTreasury: Double = 1

    /// Evidence gathered each turn of the hold.
    static var secSpecialMeasuresEvidenceRange: ClosedRange<Int> = 10...25

    /// Turn in the hold from which an unconfessed, high-evidence detainee can die.
    static var secDetentionDeathTurn: Int = 3

    /// Evidence from which the death roll applies.
    static var secDetentionDeathEvidence: Int = 80

    /// Percent chance a turn of a death in custody once both gates are met.
    static var secDetentionDeathChance: Int = 5

    // MARK: - Press the Case (§10.2.3)

    static var secPressEvidence: Int = 15
    /// Extra evidence when the platforms layer reaches the phone dump (level ≥ 2).
    static var secPressDeviceEvidence: Int = 5
    static var secPressDeviceLayerLevel: Int = 2
    static var secPressConfession: Int = 10
    static var secPressFullEvidence: Int = 25
    static var secPressFullConfession: Int = 20
    static var secPressFullInternational: Int = -3
    /// Resistance added at trial after a resisted confession under Full Pressure
    /// (read by ShowTrialService.calculateResistance once it lands; see LANE-NOTES).
    static var secPressFullResistance: Int = 20
    /// A detention can be pressed once every this many turns.
    static var secPressInterval: Int = 2
    static var secPressTreasury: Double = 0.5
    static var secPressReliance: Double = 1

    // MARK: - Refer for Public Trial (§10.2.2)

    /// Without a live hold, a prosecution needs at least this evidence to be referred.
    static var secTrialReferralEvidenceMin: Int = 40
    static var secTrialTreasury: Double = 1
    static var secTrialReliance: Double = 3
    /// Society: a public trial is visible repression on the urban middle class.
    static var secTrialImpulseIntensity: Double = 1

    // MARK: - Place a Source (§10.2.3)

    static var secSourceMaxPosition: Int = 6
    /// At most this many live sources.
    static var secSourceMax: Int = 3
    static var secSourceTreasury: Double = 1
    /// Per-turn upkeep per live source (billed by EconomyService once R5's line lands).
    static var secSourceUpkeep: Double = 0.3
    /// Success penalty divisor against a guardian's leverage (P2).
    static var secSourceGuardianDivisor: Int = 10
    /// Conspiracy leak chance added while a sourced target plots (ConspiracyService, P2).
    static var secSourceConspiracyLeak: Int = 15
    /// A SOURCE REPORT reaches the Desk every this many turns.
    static var secSourceReportInterval: Int = 4
    /// Percent of reports that are invented.
    static var secSourceFalseReportChance: Int = 20
    /// Compromise chance added while the General Office director stands against you.
    static var secSourceHostileHandler: Int = 4
    /// Board fear when a source is burned.
    static var secSourceBurnFear: Int = 3
    static var secSourceBurnDisposition: Int = -10
    static var secSourceBurnGrudge: Int = -10

    // MARK: - Open a Trail (§10.2.2)

    static var secTrailReliance: Double = 1
    static var secTrailTreasury: Double = 0.5

    // MARK: - Open a Discipline Case, Inspection Team, Discipline Campaign (§5.9, §5.10)

    static var secCaseReliance: Double = 3
    static var secInspectionReliance: Double = 3
    static var secInspectionTreasury: Double = 6
    static var secCampaignReliance: Double = 4
    /// Society: the campaign's visible repression on the urban middle class (§2.4).
    static var secCampaignImpulseIntensity: Double = 2

    // MARK: - Seed the File (§10.2.2)

    static var secSeedPlayerFile: Double = 5
    static var secSeedTreasury: Double = 1
    static var secSeedReliance: Double = 1
    /// Corruption at or below which a seeded target gets a planted marker (P4a).
    static var secSeedInnocentCorruption: Int = 30

    // MARK: - Arrange an Accident (§10.2.2)

    static var secAccidentReliance: Double = 6
    static var secAccidentPlayerFile: Double = 5
    static var secAccidentTreasury: Double = 1
    /// The victim's network goes dark: an information-quality term for this long.
    static var secAccidentIQTerm: Double = -1
    static var secAccidentIQTurns: Int = 4
    /// Surfacing window and per-layer chance (P2 rolls them).
    static var secAccidentSurfaceTurns: Int = 8
    static var secAccidentSurfacePerLevel: Double = 1.5

    // MARK: - Fabricate a Plot (§10.2.2)

    static var secPlotPlayerFile: Double = 10
    static var secPlotTreasury: Double = 2
    static var secPlotReliance: Double = 1
    /// Credibility lost when a fabrication is exposed (doubled for A Foreign Hand, P5).
    static var secPlotExposeCredibility: Double = 5

    // MARK: - Hold the Passport (§10.2.3)

    static var secHoldMaxPosition: Int = 6
    static var secHoldTreasury: Double = 0.5
    /// Per-turn upkeep while the hold stands (billed by EconomyService once R5's line lands).
    static var secHoldUpkeep: Double = 0.1
    /// Multiplier on the held official's flight roll (§6.3, P5).
    static var secHoldFlightFactor: Double = 0.5
    /// Success added to §6.6's family pressure on the official's kin (P5).
    static var secHoldFamilyPressureBonus: Int = 10
    /// A Border Guard commander above this corruption sells permits: the hold leaks.
    static var secHoldLeakCorruption: Int = 60
    /// A repeat on the same official within this window doubles the grievance.
    static var secHoldRepeatWindow: Int = 6
    static var secHoldDisposition: Int = -12
    static var secHoldGrudge: Int = -8
    static var secHoldGrievanceIntensity: Double = 1
    static var secHoldRepeatResentment: Int = 5
    /// The Exit Gate must exist: mobility layer at or above this level.
    static var secHoldMobilityMin: Int = 2
    static var secHoldCooldown: Int = 4

    // MARK: - The Self-Account (§10.2.3)

    static var secRectifyTreasury: Double = 3
    static var secRectifyTurns: Int = 4
    static var secRectifyCooldown: Int = 16
    static var secRectifyBaseChance: Int = 70
    /// Success penalty divisor against the Chair's leverage (P2).
    static var secRectifyResistanceDivisor: Int = 5
    static var secRectifyRelianceCut: Double = 15
    static var secRectifyLeverageMod: Double = 10
    static var secRectifyCorruptionCut: Int = 5
    /// Processing capacity while it runs (P2 reads rectifyUntilTurn).
    static var secRectifyProcessingFactor: Double = 0.8
    /// The organs' answer: wrongful detentions × this for `secRectifyOverArrestTurns` (P2).
    static var secRectifyOverArrest: Double = 1.1
    static var secRectifyOverArrestTurns: Int = 8
    /// Reliance on the Discipline Secretary: you cut one guardian by feeding the third.
    static var secRectifyCdcReliance: Double = 6
    static var secRectifyFear: Int = 15
    static var secRectifyStability: Int = -3
    static var secRectifyChairDisposition: Int = -10
    static var secRectifyMinisterDisposition: Int = -5
    /// A second within this window halves the reliance cut and doubles the over-arrest.
    static var secRectifyRepeatWindow: Int = 16
    static var secRectifyFailureReliance: Double = 5
    static var secRectifyFailureDisposition: Int = -15
    static var secRectifyFailureStanding: Int = -10

    // MARK: - Guardians (§3.5)

    /// Success penalty divisor against a guardian's leverage when he is the target (P2).
    static var secGuardianSwitchDivisor: Int = 5
}
