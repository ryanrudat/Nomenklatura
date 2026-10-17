//
//  SocietyService+Ledgers.swift
//  Nomenklatura
//
//  P1 lane: Ledgers (design §2.5 mapping to existing state, §2.6's
//  stability). Owns the only writes the society step makes to Game stats:
//  the stability change (routine unrest, incident impacts, stage drain,
//  through `statCarry`), the public ledger (`popularSupport` =
//  clamp(round(expressedNat + publicShock)), other systems' direct writes
//  folded into `publicShock` and faded 10% a turn), the regional ledgers
//  (`popularLoyalty` and `effort_r` from the anchors L0/E0/R0 and
//  `regionShock`), and the society term of `calculateInstabilityScore`.
//  Equal to today's values at bootstrap, so no region changes status at
//  the opening. No treasury (ruling R5), no RNG.
//
//  Every function is a stub until the lane lands: no Game stat moves.
//  `instabilityTerm` returns today's term so RegionSecessionService can
//  switch to it without a behaviour change.
//

import Foundation

extension SocietyService {

    /// Δstability = clamp(1.0 − Σ impact·m/5 (visible) − 0.1·Σ m/5
    /// (suppressed), −4, +0.5) − the stage drain, landed through the carry.
    func applyStabilityChange(_ state: inout SocietyState, incidents: [SocietyIncident], game: Game) {
    }

    /// Fold the change since society last wrote the public number into
    /// `publicShock`, decay it, then write popularSupport from national
    /// expressed support plus the shock, and record `lastPublicWritten`.
    func applyPublicLedger(_ state: inout SocietyState, game: Game) {
    }

    /// Per region: fold direct loyalty writes into `regionShock`, decay it,
    /// then popularLoyalty_r = clamp(round(L0 + (regionalExpressed − E0) +
    /// shock)) and effort_r = clamp(L0 + (regionalReal − R0) + shock −
    /// withdrawal). Regions in sorted regionId order.
    func applyRegionalLedgers(_ state: inout SocietyState, game: Game) {
    }

    /// The society term of a region's instability score (§2.5): today it is
    /// (100 − popularLoyalty)/3; the lane replaces it with (100 − L0)/3 +
    /// (regionalGrievance − G0)·(0.5 + regionalOrg/100)/2 + 0.5·M_r −
    /// regionShock/3, equal to today's value at bootstrap. Integer division
    /// as in `calculateInstabilityScore`.
    func instabilityTerm(regionId: String, game: Game) -> Double {
        if let region = game.regions.first(where: { $0.regionId == regionId }) {
            return Double((100 - region.popularLoyalty) / 3)
        }
        if let anchor = state(in: game).L0[regionId] {
            return Double((100 - Int(anchor.rounded())) / 3)
        }
        return 0
    }
}

extension SocietyService {
    /// effort_r (§2.5): what a region's people actually put in, which follows
    /// private support rather than professed loyalty. Equal to
    /// `popularLoyalty` until the Ledgers lane fills the regional ledger.
    func effort(regionId: String, game: Game) -> Double {
        let state = self.state(in: game)
        if let effort = state.effort[regionId] { return effort }
        if let region = game.regions.first(where: { $0.regionId == regionId }) {
            return Double(region.popularLoyalty)
        }
        return Double(game.popularSupport)
    }

    /// The basis for a sector's worker morale (§2.5): the public number's
    /// anchor plus the movement of the sector's constituency's private
    /// support, less withdrawal. Equal to `popularSupport` until filled.
    func sectorMoraleBasis(for sector: EconomicSector, game: Game) -> Int {
        game.popularSupport
    }
}
