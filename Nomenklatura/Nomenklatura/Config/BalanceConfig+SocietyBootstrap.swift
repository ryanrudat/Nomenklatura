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
//  Only the bootstrap's own names live here (`societyOpening*`, and
//  `societyThresholdBase`, which the Cascade lane's θ reads). Every other
//  constant the closed form reads is the owning lane's static (Dynamics,
//  Cascade, Instruments, Levers files): one number per formula, so a retune
//  moves the opening and the per-turn step together. The lane's copies were
//  removed at the P1 merge.
//
//  Per-segment tables are keyed by `SegmentId.rawValue`; nested tables by
//  region id then segment raw value, or by segment then index name.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: Bootstrap's own (§2.12)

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

    /// Cascade threshold base θ₀ (§2.2's table; §2.10's Segments group). The
    /// one definition: the Cascade lane's `segmentThreshold` reads it (its
    /// private copy went at the P1 merge), and so does the bootstrap's
    /// opening tipping point, through that function.
    static var societyThresholdBase: [String: Double] = [
        "urbanMiddle": 27, "workers": 24, "rural": 26, "youth": 22,
        "entrepreneurs": 34, "retirees": 27, "periphery": 29,
    ]
}
