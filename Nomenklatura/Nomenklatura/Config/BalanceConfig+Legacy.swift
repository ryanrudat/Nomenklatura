//
//  BalanceConfig+Legacy.swift
//  Nomenklatura
//
//  The Party's honors for a closed reign (LegacyService): the score, the
//  tiers it sets, and what each tier does to the heir's start.
//
//  Worked examples:
//  - handed over after 40 turns, Elite Loyalty and stability 60, the
//    Central Committee with you: 35 + 25 + 5 + 2.5 + 8 = 76, Revered;
//  - retired after 40 turns at 50 and 50: 25 + 25 = 50, Honored;
//  - died in office after 30 turns, Elite Loyalty 55: 30 + 19 + 2.5 = 51,
//    Honored;
//  - removed, or the regime fell: Struck from the record, whatever the score.
//

import Foundation

extension BalanceConfig {
    // MARK: - The score

    /// What the way a reign ended is worth.
    static var legacyExitHandedOver: Int = 35
    static var legacyExitRetired: Int = 25
    static var legacyExitDiedInOffice: Int = 30
    static var legacyExitWon: Int = 30
    static var legacyExitFell: Int = -40
    static var legacyExitRegimeFell: Int = -40

    /// Full credit for a reign as long as the survival horizon
    /// (`survivalRetirementTurns`), pro rata below it.
    static var legacyTenureMax: Int = 25

    /// Per point of final Elite Loyalty and stability above or below 50.
    static var legacyEliteWeight: Double = 0.5
    static var legacyStabilityWeight: Double = 0.25

    /// A Central Committee majority still with the ruler at the end.
    static var legacyCommitteeMajorityBonus: Int = 8

    // MARK: - The tiers

    static var legacyRemembered: Int = 15
    static var legacyHonored: Int = 40
    static var legacyRevered: Int = 65

    // MARK: - The heir's start

    /// A revered line: the Party closes ranks behind the heir, but the old
    /// network still answers to the predecessor.
    static var legacyReveredHeirElite: Int = 8
    static var legacyReveredHeirNetwork: Int = -5
    static var legacyHonoredHeirElite: Int = 4
    static var legacyHonoredHeirNetwork: Int = -2
    /// A struck line: the name is a liability with the elite, and the old
    /// network has no one to answer to but the heir.
    static var legacyStruckHeirElite: Int = -5
    static var legacyStruckHeirNetwork: Int = 5
}
