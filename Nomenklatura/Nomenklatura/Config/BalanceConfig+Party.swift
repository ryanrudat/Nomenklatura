//
//  BalanceConfig+Party.swift
//  Nomenklatura
//
//  Party Apparatus tunables for Year 104 (design §10.3). The pre-existing
//  purgeFaction* and plenum* names stay in BalanceConfig.swift; everything the
//  re-skinned bureau adds lives here, prefix `party`.
//

import Foundation

extension BalanceConfig {

    // MARK: - Party Apparatus (Year 104) (PartyActionService)

    // Convene a Central Committee Plenum (§10.3.2)

    /// One-off treasury for the delegates' journey, charged at signing.
    static var partyPlenumTreasury: Int = 1

    /// A carried report sets `plenum_mandate_until` this many turns ahead.
    static var partyPlenumMandateTurns: Int = 4

    /// While the mandate is live, every Standing Committee member adds this to
    /// their vote on items you sponsor (read by StandingCommitteeMeetingService).
    static var partyPlenumMandateBonus: Int = 5

    // Dissolve a Faction (`purge_faction`, §10.3.2)

    /// One-off treasury for the Organization Department's teams.
    static var partyDissolveTreasury: Int = 3

    /// `applyRepressionFear` intensity on success: the same size as the
    /// Discipline Campaign's, so every faction-scale purge frightens the board alike.
    static var partyDissolveFear: Int = 25

    /// `visibleRepression` intensity on the urban middle class (the cadres'
    /// families), sent once per campaign.
    static var partyDissolveFamilyRepression: Double = 2

    /// Credibility shock when the scapegoat has no finding: a visibly political case.
    static var partyDissolvePoliticalCredibility: Double = -3

    /// Reliance on the Discipline Commission's Secretary per dissolution.
    static var partyDissolveReliance: Double = 4

    /// Elite loyalty on a failed dissolution (was +10: a failed purge must not reward you).
    static var partyDissolveFailureElite: Int = -5

    /// Chance penalty when the Organization Department's head belongs to the
    /// target faction or is against you.
    static var partyDissolveHostileOrgPenalty: Int = 15

    /// Turns the faction's members stay warned (the Crosscheck runs ×0.5 on them).
    static var partyDissolveWarnedTurns: Int = 12

    // Common Cause Work (§10.3.2)

    static var partyCommonCauseTreasury: Int = 1
    /// Stipends a turn per active council ("Common Cause stipends", billed by EconomyService, R5).
    static var partyCommonCauseStipend: Double = 0.3
    /// A channel holder with corruption > 60 pockets a share of the stipends.
    static var partyCommonCauseSkimMult: Double = 1.5
    static var partyCommonCauseTurns: Int = 8
    static var partyCommonCauseMaxActive: Int = 2
    /// Organization term inside the segment's target while the councils sit (× efficacy).
    static var partyCommonCauseOrg: Double = -4
    /// Expressed-support term while the councils sit: the councils perform.
    static var partyCommonCauseExpressed: Double = 1.5
    /// `consultation` impulse intensity (× efficacy).
    static var partyCommonCauseConsultation: Double = 3
    /// Efficacy when the channel's post is vacant.
    static var partyCommonCauseVacantEfficacy: Double = 0.6
    /// Efficacy factor when the channel holder is against you.
    static var partyCommonCauseHostileFactor: Double = 0.7
    static var partyCommonCauseCredibility: Double = -0.5
    /// The channel holder's faction gains this power: their clients run the councils.
    static var partyCommonCauseBrokerPower: Int = 2
    /// `coordinationSignal` intensity when a council lapses.
    static var partyCommonCauseLapseSignal: Double = 1.5
    /// A repeat on the same segment inside this window halves the impulse and
    /// doubles the lapse signal and the credibility cost.
    static var partyCommonCauseRepeatWindow: Int = 12
    /// Segment → the post whose holder runs the channel. No periphery channel.
    static var partyCommonCauseChannels: [String: String] = [
        SegmentId.urbanMiddle.rawValue: "second_secretary",
        SegmentId.workers.rawValue: "trade_unions",
        SegmentId.rural.rawValue: "agriculture",
        SegmentId.youth.rawValue: "youth_league",
        SegmentId.entrepreneurs.rawValue: "second_secretary",
        SegmentId.retirees.rawValue: "second_secretary",
    ]

    // Order a Snap Check (§10.3.2)

    static var partySnapTreasury: Int = 1
    /// Detection bonus over the Crosscheck's own: "the team on site" (P4a's runDigest).
    static var partySnapDetectionBonus: Int = 5
    /// Reliance on the Discipline Commission's Secretary per check.
    static var partySnapReliance: Double = 3
    /// `applyRepressionFear` intensity: fear +1 on every holder, resentment +1.
    static var partySnapFear: Int = 4
    /// The checked faction's standing toward you, durable.
    static var partySnapFactionStanding: Int = 3

    // Vet the Appraisals (§10.3.2)

    static var partyVetTreasury: Int = 1
    /// The Organization Department head's disposition hit, and the hit when he is against you.
    static var partyVetHeadDisposition: Int = -10
    static var partyVetHeadDispositionHostile: Int = -15
    static var partyVetHeadGrudge: Int = -5
    /// The head's faction's standing toward you, durable.
    static var partyVetFactionStanding: Int = 2
}
