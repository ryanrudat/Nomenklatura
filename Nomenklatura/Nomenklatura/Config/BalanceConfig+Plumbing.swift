//
//  BalanceConfig+Plumbing.swift
//  Nomenklatura
//
//  Tunables for the shared bureau plumbing (design §10.1, rulings R17 and
//  R21): the one directive price, the Committee route and bureau neglect.
//  Kept out of BalanceConfig.swift so the bureau lanes can land their own
//  blocks without conflicts.
//

import Foundation

extension BalanceConfig {

    // MARK: - Bureau Plumbing (§10.1)

    /// Directive points a signed bureau directive spends (R17: one price on every surface).
    static var directivePointCost: Int = 1

    /// Leverage the Chair of State Security gains when the Security bureau is left
    /// undirected for `bureauNeglectThreshold` turns (§3.5 through
    /// `ControlHooks.addLeverageMod`; replaces the hidden suspicion counter).
    static var bureauNeglectSecurityLeverageMod: Double = 5

    /// Importance of the GameEvent written for every bureau operation that
    /// advances or resolves at end of turn (§10.5.1 fix 6: results reach the player).
    static var bureauOperationEventImportance: Int = 6

    // The Inspection Team's treasury is `secInspectionTreasury` (Security
    // block): the action charges it at signing, and the card reads it.
}
