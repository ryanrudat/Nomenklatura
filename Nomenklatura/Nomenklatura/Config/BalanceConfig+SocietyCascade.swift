//
//  BalanceConfig+SocietyCascade.swift
//  Nomenklatura
//
//  Society tunables for the Cascade lane (design §2.7, names from §2.10's
//  table: the "Cascade" and "Year 99 and the Square" groups, prefix
//  `society`). Kept in an extension so the seven society lanes never edit
//  BalanceConfig.swift at the same time. The segment elasticities this lane
//  reads (θ₀, fear decay, the memory floors, the fear floor's coefficients,
//  injustice decay, the region-repression θ weight) belong to the Dynamics
//  lane's groups and are read from that lane's BalanceConfig statics.
//

import Foundation

extension BalanceConfig {

    // MARK: - Society: Cascade (§2.7)

    /// Linkage L between segments: 1 within a segment, these pairs as listed,
    /// `societyLinkageDefault` for every other pair (the periphery included).
    /// Looked up both ways, so each pair is written once.
    static var societyLinkage: [String: [String: Double]] = [
        "youth": ["urbanMiddle": 0.7, "workers": 0.4],
        "entrepreneurs": ["urbanMiddle": 0.5],
        "workers": ["rural": 0.3, "retirees": 0.3],
        "rural": ["retirees": 0.3],
    ]
    static var societyLinkageDefault: Double = 0.15

    /// κ in F(X;θ) = 1/(1 + e^(−(X − θ)/κ)).
    static var societyCascadeKappa: Double = 6
    /// A cell keeps at least this share of last round's participation.
    static var societyCascadePersistence: Double = 0.4
    /// Weight of the other regions' mobilization in a cell's X (× c).
    static var societyCascadeSpill: Double = 0.5
    /// spreadCut = this × §4's deleteRate (0.36 at the opening).
    static var societySpreadCutPerDelete: Double = 0.6
    /// A visible spark through heavy filtering says more: × (1 + this × spreadCut).
    static var societyBreakthroughFactor: Double = 0.5
    /// A spark in another region reaches a cell at this × c (doubled from the capital).
    static var societyCascadeRemoteSpark: Double = 0.3
    static var societyCascadeCapitalSparkFactor: Double = 2
    /// A suppressed incident sparks its own region at this × m.
    static var societyCascadeSuppressedSpark: Double = 0.3
    /// Surprise σ = clamp(pool/(pool − gapBelief), 1, max)^exponent; the belief
    /// closes 1/drift of its gap to the true gap each turn (§2.10's
    /// `societySurpriseMax / Exponent / BeliefDrift`).
    static var societySurpriseMax: Double = 2.5
    static var societySurpriseExponent: Double = 1.5
    static var societySurpriseBeliefDrift: Double = 4
    /// θ = θ₀ + fear·w − org·w − injustice·w − cascadeTerm/divisor + shifts, clamped.
    static var societyThresholdFearWeight: Double = 0.35
    static var societyThresholdOrgWeight: Double = 0.25
    static var societyThresholdInjusticeWeight: Double = 0.15
    static var societyCascadeTermDivisor: Double = 4
    static var societyCascadeThetaMin: Double = 3
    static var societyCascadeThetaMax: Double = 90
    /// X*: the smallest X in these steps, up to this, with G(X) ≥ X.
    static var societyCascadeTippingStep: Double = 0.25
    static var societyCascadeTippingMax: Double = 60
    /// cascadeRisk = clamp(100·(1 − X*/reference)).
    static var societyTippingReference: Double = 20
    /// The outlook repeats the calculation after this many turns of unrenewed fear.
    static var societyOutlookTurns: Int = 8
    /// National participation, in %, at which stirring, spreading, mass and
    /// uprising begin; the stability drain a turn of each of those four
    /// (applied once, inside the Ledgers lane's Δstability, through
    /// `SocietyService.stageDrain(_:)`).
    static var societyStageThresholds: [Double] = [0.5, 2, 5, 10]
    static var societyStageDrains: [Double] = [0, 1, 2, 4]
    /// The capital's mobilization, in %, that is an uprising on its own.
    static var societyUprisingCapitalPct: Double = 15
    /// Consecutive uprising turns before the regime falls in the streets.
    static var societyTurnsToCollapse: Int = 3

    // MARK: - Society: Year 99 and the Square (§2.7)

    /// The Red Pass Spring's quarter (ruling R7): turns 2, 6, 10, …
    static var societyAnniversaryQuarter: Int = 2
    /// No anniversary threshold shift or protest roll in turns ≤ this (R7;
    /// §7.4.1's onboardingIncidentCardTurns).
    static var societyAnniversaryQuietTurns: Int = 4
    /// Youth and urbanMiddle thresholds fall by this on an anniversary turn.
    static var societyAnniversaryThresholdShift: Double = 3
    /// One game.rng draw an anniversary turn: a youth protest in the capital
    /// of magnitude round(base + spread·u).
    static var societyAnniversaryProtestChance: Double = 0.5
    static var societyAnniversaryProtestBase: Double = 5
    static var societyAnniversaryProtestSpread: Double = 4

    // Force: chance = clamp(militaryLoyalty + base ± garrison (or no commander)
    // ± minister + rotation − M_zone1/divisor).
    static var societySquareForceBase: Int = -10
    static var societySquareForceGarrisonFor: Int = 15
    static var societySquareForceGarrisonAgainst: Int = -25
    static var societySquareForceMinister: Int = 5
    /// §10.5.4: while the capital_district post is vacant or suspended, this
    /// replaces the commander's stance term.
    static var societySquareForceNoCommander: Int = -10
    /// §10.5.8: a garrison rotation adds this × turnsLeft/turns while it runs
    /// (10 at issue, 5 with four turns left; half for a rotation within 16
    /// turns of the last one's end).
    static var societySquareForceRotationBonus: Int = 10
    static var societySquareForceRotationTurns: Int = 8
    static var societySquareForceMobilizationDivisor: Double = 2
    static var societySquareForceMinChance: Int = 5
    static var societySquareForceMaxChance: Int = 95
    static var societySquareForceTreasury: Int = 6
    /// visibleRepression I_loc in the capital, and in every region whose
    /// mobilization is at least `societySquareForceRegionMobilization` %.
    static var societySquareForceCapitalIntensity: Double = 40
    static var societySquareForceRegionIntensity: Double = 15
    static var societySquareForceRegionMobilization: Double = 2
    static var societySquareForceParticipation: Double = 0.1
    static var societySquareForceStanding: Int = 20
    static var societySquareForceCredibility: Double = 10
    static var societySquareForceIQ: Double = 15
    static var societySquareForceStability: Int = 10
    static var societySquareForceElite: Int = 5
    static var societySquareForceReliance: Double = 15
    /// §10.5.9: the garrison's own reliance (reliance_G) on a Force success;
    /// the design's `milGarrisonSquareReliance` (§10.5.11's mil group, which
    /// no lane declares yet). Declared here under the Square's family so the
    /// Military-Political file can alias it, not redeclare it, when P2 lands.
    static var societySquareForceGarrisonReliance: Double = 15
    /// A refusal with eliteLoyalty at or above this (and an heir path) is a
    /// removal the heir inherits; below it the regime ends.
    static var societySquareRefusalEliteFloor: Int = 40

    // Concede
    static var societySquareConcedeIntensity: Double = 15
    static var societySquareConcedeParticipation: Double = 0.5
    /// Ruling R22: the two segments the regime conceded to won their
    /// demands and go home: their participation falls to this share
    /// everywhere (every other cell to `societySquareConcedeParticipation`),
    /// and the uprising clock starts again.
    static var societySquareConcedeWinnersParticipation: Double = 0.2
    /// The answer's whole eliteLoyalty cost (§2.7's four costs: −8). The
    /// concession impulse's own −I/6 (§2.4) is part of it: the answer applies
    /// 8 − 15/6 = 5.5 at once through the carry and the impulse the rest.
    static var societySquareConcedeElite: Int = 8
    static var societySquareConcedeRival: Int = 10
    static var societySquareConcedeTreasury: Int = 4
    /// Data Administration organization bands ×1.5 for this many turns.
    static var societySquareConcedeOrgBandTurns: Int = 4

    // Hold
    static var societySquareHoldMax: Int = 2
    static var societySquareHoldTreasury: Int = 3
    static var societySquareHoldIQ: Double = 10
    static var societySquareHoldStanding: Int = 5
    /// grievanceShock for workers, youth and entrepreneurs (a blackout costs them work).
    static var societySquareHoldGrievance: Double = 2
    static var societySquareHoldGarrisonDisposition: Int = 5
    /// The curfew's spreadCut for the next round, which also has no new sparks.
    static var societySquareHoldSpreadCut: Double = 0.7
    /// Ruling R22: the share of the capital's own crowd the curfew keeps at
    /// home that night. The capital's cells take this off their local term
    /// and off the persistence floor in the held round. Fitted at the
    /// opening: one night breaks a crowd at 17–19% of the capital, two
    /// nights one at 28–39%, and two nights leave a city at 54–59% in the
    /// streets (0.6 failed the second mark, 0.7 the third).
    static var societySquareHoldCurfew: Double = 0.65
}
