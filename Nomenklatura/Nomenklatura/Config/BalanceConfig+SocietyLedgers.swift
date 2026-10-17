//
//  BalanceConfig+SocietyLedgers.swift
//  Nomenklatura
//
//  Tunables for the society model's ledgers (design §2.5 mapping to existing
//  state, §2.6's stability change, §2.7's stage drains as the Ledgers lane
//  applies them). Kept out of BalanceConfig.swift so the P1 lanes can land
//  their blocks without conflicts. Names follow §2.10's table where the
//  quantity is the ledger's; tables another lane also keeps (incident impacts,
//  stage drains) carry a `societyLedger` prefix so the two never collide.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: Ledgers (§2.5, §2.6)

    /// The opening's routine unrest, which the turn's incidents are measured
    /// against: Δstability = clamp(societyRoutineUnrest − Σ impact·m/5 over
    /// visible incidents − societySuppressedStabilityImpact·Σ m/5 over
    /// suppressed ones, −societyIncidentStabilityCap, +societyQuietRecoveryMax)
    /// − the stage drain. About −0.07 a turn at the opening (§2.6).
    static var societyRoutineUnrest: Double = 1.0

    /// The most a quiet turn recovers.
    static var societyQuietRecoveryMax: Double = 0.5

    /// The most a turn's incidents can cost (before the stage drain).
    static var societyIncidentStabilityCap: Double = 4

    /// Stability cost per m/5 of a suppressed incident (it happened; the
    /// street knows even if the feed does not).
    static var societySuppressedStabilityImpact: Double = 0.1

    /// Stability impact per m/5 of a visible incident, by `IncidentType` raw
    /// value (§2.6's table). Withdrawal costs no stability: nobody sees it.
    static var societyLedgerIncidentImpact: [String: Double] = [
        "petitionWave": 0.2,
        "strike": 1.0,
        "protest": 1.0,
        "riot": 2.0,
        "onlineStorm": 0.5,
        "withdrawal": 0,
        "capitalFlight": 0.3,
        "emigration": 0.2,
        "minorityUnrest": 1.5,
    ]

    /// Stability drain a turn by `CascadeStage` raw value (§2.7: spreading −1,
    /// mass −2, uprising −4). Applied once, by the Ledgers lane in
    /// `applyStabilityChange`, which reads the stage the cascade lane set
    /// earlier in the same step (see LANE-NOTES.md).
    static var societyLedgerStageDrains: [String: Double] = [
        "quiet": 0,
        "stirring": 0,
        "spreading": 1,
        "mass": 2,
        "uprising": 4,
    ]

    /// Share of a shock that fades each turn, in the public ledger
    /// (`publicShock`) and the regional ledgers (`regionShock`). At 0.10 a
    /// +10 plan bonus is still +6 after 5 turns and +3 after 11 (§2.5).
    static var societyLedgerDecay: Double = 0.10

    /// The society term of a region's instability score (§2.5):
    /// (100 − L0)/3 + (regionalGrievance − G0)·(0.5 + regionalOrg/100)/societyInstabilityOrgDivisor
    /// + societyInstabilityMobilizationWeight·M_r − regionShock/societyInstabilityShockDivisor.
    static var societyInstabilityOrgDivisor: Double = 2
    static var societyInstabilityMobilizationWeight: Double = 0.5
    static var societyInstabilityShockDivisor: Double = 3

    /// Withdrawal's weight in a sector's morale basis: −withdrawal/10 (§2.5).
    static var societyMoraleWithdrawalDivisor: Double = 10

    /// Which segments a sector's morale follows (§2.5), by `EconomicSector`
    /// raw value → `SegmentId` raw value → weight: agriculture → rural; light
    /// industry → 0.7 workers + 0.3 entrepreneurs. Any sector not listed
    /// follows the workers.
    static var societySectorConstituency: [String: [String: Double]] = [
        "agriculture": ["rural": 1.0],
        "lightIndustry": ["workers": 0.7, "entrepreneurs": 0.3],
    ]

    /// §2.12's opening real support per segment, in `SegmentId` raw values:
    /// the per-segment anchor `sectorMoraleBasis` subtracts, so the opening
    /// economy stays where it is. The bootstrap recomputes the equilibria
    /// from `SocietyInputs.opening`; BootstrapCalibrationTests hold the
    /// national figure within ±0.5 of this table's 42.9, so the anchor error
    /// is under a rounding point. Replace with a stored per-segment anchor if
    /// the bootstrap lane adds one (LANE-NOTES.md).
    static var societyLedgerOpeningReal: [String: Double] = [
        "urbanMiddle": 43.8,
        "workers": 41.9,
        "rural": 44.2,
        "youth": 33.9,
        "entrepreneurs": 52.1,
        "retirees": 56.1,
        "periphery": 20.3,
    ]
}
