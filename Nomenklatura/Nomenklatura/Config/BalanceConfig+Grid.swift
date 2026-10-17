//
//  BalanceConfig+Grid.swift
//  Nomenklatura
//
//  Tunables for the Grid tab and its order plumbing (design §7.1.1–7.1.3,
//  §7.1.6, §7.1.7). Kept out of BalanceConfig.swift so the society lanes
//  can land their own blocks without conflicts. Every name is prefixed
//  `grid`; the society model's own prices (the survey's 8 treasury, the
//  Portal's upkeep) are the Levers lane's `society*` statics and are only
//  displayed here.
//

import Foundation

extension BalanceConfig {

    // MARK: - Grid orders (§7.1.7 "The budget")

    /// Earmarked directive points the Grid's orders spend first: regenerated
    /// at the start of each directive phase, to a cap. Bureau directives
    /// cannot use them.
    static var gridDirectivePointRegen: Int = 1
    static var gridDirectivePointCap: Int = 2

    /// The survey's cooldown as the Grid displays it (§2.8: 4 turns). The
    /// owner's `societySurveyCooldown` enforces it inside
    /// `SocietyService.apply`; this copy only drives the S7 caption.
    static var gridSurveyCooldownTurns: Int = 4

    // MARK: - Region interventions (§7.1.6)

    /// Turns between two interventions in the same region.
    static var gridRegionInterventionCooldownTurns: Int = 4
    /// Action points a region intervention costs on top of the service's own costs.
    static var gridRegionInterventionAP: Int = 1

    // MARK: - Laws (§7.1.7 "Laws are not free")

    /// Action points sponsoring a law from the Grid costs. The Grid defers
    /// the sponsor charge to the law path's owner and only displays it.
    static var gridLawSponsorAP: Int = 1

    // MARK: - Reading display (§7.1.2)

    /// Band words by half-width h: ≤ firm FIRM, ≤ fair FAIR, ≤ poor POOR, else BLIND.
    static var gridBandFirmMax: Double = 4
    static var gridBandFairMax: Double = 9
    static var gridBandPoorMax: Double = 15

    /// The TIPPING POINT chip's word from the risk estimate's midpoint
    /// (cascade risk 0–100): below elevated LOW, then ELEVATED, HIGH, SEVERE.
    static var gridTippingElevated: Double = 40
    static var gridTippingHigh: Double = 60
    static var gridTippingSevere: Double = 80
    /// §2.7's reference street share: risk = 100·(1 − X*/reference). The
    /// society lane's `societyTippingReference` is the same 20; the Grid
    /// only uses it to read a risk estimate back as a percentage.
    static var gridTippingReference: Double = 20

    /// Turns of readings a detail sheet's sparkline shows.
    static var gridSparklineTurns: Int = 12

    /// The SIGHT chip: §2.8's band factor 0.4 + 1.2·(1 − IQ/100) applied to
    /// this reference half-width gives the band word (POOR at the opening,
    /// IQ 50). `informationQuality` itself is never shown.
    static var gridSightReferenceHalfWidth: Double = 12

    // MARK: - The Reformer line on S1 (§7.6.3; the endings owner's values win)

    static var gridReformerSurveyedSupport: Int = 55
    static var gridReformerMaxGap: Int = 12
    static var gridReformerSurveyMaxAgeTurns: Int = 4
    static var gridReformerStanding: Int = 80
    static var gridReformerStability: Int = 60
}
