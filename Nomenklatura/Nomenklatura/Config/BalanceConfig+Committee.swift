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

    /// Half-width of the random variance `determineMemberVote` adds to a
    /// member's score before turn 5 (wider: early-game uncertainty) and from
    /// turn 5 on. `projectVote` uses the same width for its UNCERTAIN band
    /// and draws nothing; zero both and the projection equals the vote
    /// (design §7.8 GridTests #7).
    static var scVoteVarianceEarlyHalfWidth: Int = 8
    static var scVoteVarianceHalfWidth: Int = 6
}
