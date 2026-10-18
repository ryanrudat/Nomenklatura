//
//  BalanceConfig+SocietyLedgers.swift
//  Nomenklatura
//
//  Tunables for the society model's ledgers (design §2.5, mapping to
//  existing state): the shock fade of the public and regional ledgers, the
//  society term of a region's instability score, and sector morale's
//  constituencies. Names follow §2.10's "Regions" group where it lists them.
//  Kept out of BalanceConfig.swift so the P1 lanes land without conflicts.
//
//  Read from their owners, not declared here: §2.6's stability constants
//  (`societyRoutineUnrest`, `societyQuietRecoveryMax`,
//  `societyIncidentStabilityCap`, `societySuppressedStabilityWeight`) and
//  the visible-incident impacts (the `stabilityImpact` column of
//  `societyIncidentTypes`), all in §2.10's "Incidents" group and declared
//  once in BalanceConfig+SocietyIncidents.swift; the stage drains (the
//  Cascade lane's `societyStageDrains`, through `SocietyService.stageDrain(_:)`).
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: Ledgers (§2.5)

    /// Share of a shock that fades each turn, in the public ledger
    /// (`publicShock`) and the regional ledgers (`regionShock`). At 0.10 a
    /// +10 plan bonus is still +6 after 5 turns and +3 after 11 (§2.5); a
    /// writer that adds w every turn settles at a shock of 9·w.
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
}
