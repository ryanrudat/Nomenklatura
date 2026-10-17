//
//  BalanceConfig+Committee.swift
//  Nomenklatura
//
//  Standing Committee tunables for the near-future control state (design
//  §8.8 and 10.3 item 3). Kept beside BalanceConfig.swift rather than in it
//  so the bureau lanes can land their blocks without editing one file.
//

import Foundation

extension BalanceConfig {

    // MARK: - Standing Committee (Year 104)

    /// A carried plenum report buys a mandate, not stats: the Party lane sets
    /// `plenum_mandate_until` = turn + partyPlenumMandateTurns. While it is
    /// live, every member's vote score on an item the player sponsors gains
    /// this much, in `determineMemberVote` and in `projectVote`.
    static var partyPlenumMandateBonus: Int = 5
}
