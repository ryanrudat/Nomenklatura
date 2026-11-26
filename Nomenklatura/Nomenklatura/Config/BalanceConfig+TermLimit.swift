//
//  BalanceConfig+TermLimit.swift
//  Nomenklatura
//
//  The two-term convention at the second Congress (TermLimitService): the
//  Central Committee's vote on a third term, and what breaking the
//  convention costs for the rest of the reign.
//

import Foundation

extension BalanceConfig {
    /// Congresses a General Secretary may face before the convention asks
    /// them to step down: the second ends the second term.
    static var termLimitCongresses: Int = 2

    // MARK: - The vote

    /// Every delegation's unease at breaking the convention, in stance
    /// points, at no power consolidation; consolidation cows it pro rata
    /// (power 80 leaves a fifth: −2).
    static var thirdTermConventionPenalty: Double = 10
    /// The term limit's own beneficiaries (the law's `beneficiaries`), who
    /// lose regular turnover.
    static var thirdTermBeneficiaryPenalty: Double = 12
    /// The heir in the Deputy General Secretary's chair, whose turn it was.
    static var thirdTermHeirPenalty: Double = 60

    // MARK: - What breaking it costs

    /// Standing abroad.
    static var thirdTermStandingAbroad: Int = -10
    /// Elite resentment, which bites at the top tiers (GameEngine's
    /// chairmanship tradeoff).
    static var thirdTermEliteResentment: Int = 20
    /// Principals remember it: the ambitious with a grudge (grudgeLevel runs
    /// negative for a grudge), the rest with fear.
    static var thirdTermGrudge: Int = 15
    static var thirdTermFear: Int = 15
    /// The ambition at which a principal takes it as a grudge, not fear.
    static var thirdTermGrudgeAmbition: Int = 60
    /// The passed-over heir turns against you.
    static var thirdTermHeirDisposition: Int = -30
    static var thirdTermHeirGrudge: Int = 30
    /// With no agreed successor, plotters circle: the chance a conspiracy
    /// forms rises, and rises again while your illness is public.
    static var conspiracyThirdTermFormationBonus: Int = 6
    static var conspiracyThirdTermIllnessBonus: Int = 6
}
