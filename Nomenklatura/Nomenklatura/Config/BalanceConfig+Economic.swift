//
//  BalanceConfig+Economic.swift
//  Nomenklatura
//
//  Economic Planning bureau tunables for Year 104 (design §10.4, §8.4's
//  "Economic Planning (Year 104)" block). The odds fold has no tunable: it
//  lives in the bases in EconomicAction.allActions. Later phases add their
//  rows here (E1's econGrievanceScale, the stockpile, the stimulus, the
//  Meter Check, the rescue, the corridor).
//

import Foundation

extension BalanceConfig {

    // MARK: - Economic Planning Bureau (EconomicActionService, MinistryEconomy)

    /// Cap on the summed padding order terms (the Meter Check, the Ministry
    /// Audit's backlash, the Statistics Order, the Dashboard Session) on any
    /// one ministry. A Quiet audit alone fills it.
    static var econPaddingOrderTermCap: Int = 8

    /// Turns of use the bureau's action history keeps for its repeat windows
    /// (the Growth Push streak, the stockpile's price step, the stimulus's
    /// bubble term, the Meter Check's per-sector cooldown).
    static var econHistoryWindowTurns: Int = 24
}
