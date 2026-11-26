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

    // The survey's price and cooldown the Grid shows are the owner's
    // `societySurveyCost` / `societySurveyCooldown`
    // (BalanceConfig+SocietyLevers.swift).

    // MARK: - Region interventions (§7.1.6)

    /// Turns between two interventions in the same region.
    static var gridRegionInterventionCooldownTurns: Int = 4
    /// Action points a region intervention costs on top of the service's own costs.
    static var gridRegionInterventionAP: Int = 1

    // MARK: - Laws (§7.1.7 "Laws are not free")

    /// Action points sponsoring a law from the Grid costs. Charged by
    /// GridOrderService.sponsorYear99Reassessment when the reassessment is
    /// filed; for the two laws, which open LawProposalSheet, the charge is
    /// the law path's owner's and the Grid only names it.
    static var gridLawSponsorAP: Int = 1

    /// The new loop's elite backlash, two nights after the Committee passes
    /// an institutional change the Chairman filed: elite loyalty per step
    /// of severity (abolishing a law is 3 steps, so −6). About two senior
    /// appointments signed without the Committee (−3 each), so abolishing
    /// the Appointment Confirmation Process pays for itself only for a
    /// Chairman who means to appoint.
    static var chairmanLawBacklashElitePerSeverity: Int = -2

    /// Power consolidation needed to file the abolition of the Appointment
    /// Confirmation Process (`LawChangeRequirement`), in place of the
    /// institutional 95. It sits at the paramount tier's floor: there the
    /// bypass still costs Elite Loyalty −3 and the Chairman's 3 votes
    /// cannot carry the sitting alone, so the vote is a real contest. At 85
    /// and above the bypass is free, and the law no longer matters.
    static var appointmentLawAbolitionPower: Int = 45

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
    // §2.7's reference street share (risk = 100·(1 − X*/reference)) is the
    // Cascade lane's `societyTippingReference`; the Grid reads it to turn a
    // risk estimate back into a percentage.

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
