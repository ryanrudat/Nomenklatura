//
//  SocietyService+Ledgers.swift
//  Nomenklatura
//
//  P1 lane: Ledgers (design §2.5 mapping to existing state, §2.6's
//  stability, §2.7's stage drain). The society step's writes to the
//  public number, to the regions and to stability: the stability change
//  (routine unrest, incident impacts and the stage drain, the one place
//  the drain is applied, through `statCarry`), the public ledger
//  (`popularSupport` = clamp(round(expressedNat + publicShock)), other
//  systems' direct writes folded into `publicShock` and faded 10% a turn;
//  society's only write of the number), the regional ledgers
//  (`popularLoyalty` and `effort_r` from the anchors L0/E0/R0 and
//  `regionShock`), and the society term of `calculateInstabilityScore`.
//  The other lanes' stat writes (Incidents' `industrialOutput`, Dynamics'
//  `eliteLoyalty` and `internationalStanding`, the Square's answers) are
//  theirs. Equal to today's values at bootstrap, so no region changes
//  status at the opening. No treasury (ruling R5), no RNG.
//
//  Regional aggregates run over `SocietyGeography.mix` (§2.2) in
//  `SegmentId.allCases` order, with each cell's grievance deviation
//  dev[r][s] read from `state.cells[r]["<segment>.dev"]` through the
//  Dynamics lane's `storedCellDeviation(_:regionId:segment:)`, the one
//  helper every reader uses. `recomputeCells` stores it earlier in the
//  step, so the ledger, the cascade, the incidents and any later reader
//  see the same figure, and the bootstrap stores the opening one before it
//  anchors E0/R0/G0 through `regionalAnchorValues`. A bare game's
//  pseudo-region carries the national shares, as the bootstrap gives it.
//
//  Every stat write goes through `Game.applyStat` / `applyCarried`; region
//  loyalty through `Region.popularLoyalty`, as its other writers do.
//

import Foundation

/// One region's mix-weighted society aggregates (§2.3's last paragraph).
struct LedgerRegionalAggregates {
    /// regionalExpressed_r = Σ_s mix·(expressed_s − 0.5·dev[r][s])
    var expressed = 0.0
    /// regionalReal_r = Σ_s mix·(real_s − dev[r][s])
    var real = 0.0
    /// regionalGrievance_r = Σ_s mix·g[r][s] = Σ_s mix·(grievance_s + dev[r][s])
    var grievance = 0.0
    /// regionalOrg_r = Σ_s mix·org_s
    var organization = 0.0
    /// withdrawal_r = Σ_s mix·withdrawal_s
    var withdrawal = 0.0
    /// M_r = Σ_s mix·P[r][s], in % of the region's people.
    var mobilization = 0.0
}

extension SocietyService {

    // MARK: - Stability (§2.6, §2.7)

    /// Δstability = clamp(routineUnrest − Σ impact·m/5 (visible)
    /// − suppressedWeight·Σ m/5 (suppressed), −cap, +quietRecoveryMax)
    /// − the stage drain, landed through the carry as one write. Preempted
    /// incidents never happened and cost nothing. The stage is the one
    /// `updateStageAndSquare` set earlier this step, and this is the only
    /// place the drain is applied (the Cascade lane computes it with
    /// `stageDrain(_:)` and leaves it here).
    ///
    /// Only censored incidents carry the suppressed cost (the post-merge
    /// balance ruling, 2026-10-18, p1-integration.md): an exit the censor
    /// cannot reach that nobody saw (withdrawal, capital flight, emigration;
    /// `isUnseenExit`) was never suppressed and costs nothing here.
    func applyStabilityChange(_ state: inout SocietyState, incidents: [SocietyIncident], game: Game) {
        var visibleImpact = 0.0
        var suppressedSize = 0.0
        for incident in incidents {
            let perFive = Double(incident.magnitude) / 5
            switch incident.outcome {
            case .visible:
                visibleImpact += (BalanceConfig.societyIncidentTypes[incident.type.rawValue]?.stabilityImpact ?? 0) * perFive
            case .suppressed where Self.isUnseenExit(incident):
                continue
            case .suppressed:
                suppressedSize += perFive
            case .preempted:
                continue
            }
        }

        let unrest = BalanceConfig.societyRoutineUnrest
            - visibleImpact
            - BalanceConfig.societySuppressedStabilityWeight * suppressedSize
        let incidentChange = min(BalanceConfig.societyQuietRecoveryMax,
                                 max(-BalanceConfig.societyIncidentStabilityCap, unrest))
        let drain = stageDrain(state.stage)

        let change = incidentChange - drain
        guard change != 0 else { return }
        game.applyCarried(change, to: "stability", carry: &state.statCarry)
    }

    // MARK: - The public ledger (§2.5)

    /// Fold the change since society last wrote the public number into
    /// `publicShock` (every other system's direct writes since then; nothing
    /// else in the step writes it, so this equals folding at the step's
    /// start), decay it, then write popularSupport = clamp(round(expressedNat
    /// + shock)) as the one writer of the final number, and record
    /// `lastPublicWritten`.
    func applyPublicLedger(_ state: inout SocietyState, game: Game) {
        state.publicShock += Double(game.popularSupport - state.lastPublicWritten)
        state.publicShock = Self.ledgerFaded(state.publicShock)

        let target = Self.ledgerClampedStat(nationalExpressed(state) + state.publicShock)
        let change = target - game.popularSupport
        if change != 0 {
            game.applyStat("popularSupport", change: change)
        }
        state.lastPublicWritten = game.popularSupport
    }

    // MARK: - The regional ledgers (§2.5)

    /// Per region, in sorted regionId order: fold direct loyalty writes into
    /// `regionShock`, decay it, then
    ///   popularLoyalty_r = clamp(round(L0 + (regionalExpressed − E0) + shock))
    ///   effort_r         = clamp(L0 + (regionalReal − R0) + shock − withdrawal_r).
    /// A region without anchors (one the bootstrap never saw) is anchored to
    /// its current values first, so it never jumps. A seceded region is
    /// outside state control and is left as it stands, as
    /// `RegionSecessionService` leaves it. A bare game's pseudo-region has
    /// no `Region` to write; its effort is still kept.
    func applyRegionalLedgers(_ state: inout SocietyState, game: Game) {
        recordOpeningRealIfNeeded(game: game)
        discardBareAnchorsIfNeeded(&state, game: game)

        for regionId in SocietyGeography.zones(in: game) {
            let region = game.regions.first { $0.regionId == regionId }
            if let region, region.status == .seceded {
                // Frozen: anything that writes it while it is gone is not a
                // shock to fold if it ever comes back under state control.
                state.lastLoyaltyWritten[regionId] = region.popularLoyalty
                continue
            }

            ensureLedgerAnchors(&state, regionId: regionId, region: region, game: game)
            let loyalty0 = state.L0[regionId] ?? Double(region?.popularLoyalty ?? game.popularSupport)
            let expressed0 = state.E0[regionId] ?? 0
            let real0 = state.R0[regionId] ?? 0

            // Direct writes since society last wrote this region's loyalty
            // (crisis answers, martial law, troops, a new first secretary…).
            var shock = state.regionShock[regionId] ?? 0
            if let region {
                let last = state.lastLoyaltyWritten[regionId] ?? region.popularLoyalty
                shock += Double(region.popularLoyalty - last)
            }
            shock = Self.ledgerFaded(shock)
            state.regionShock[regionId] = shock

            let aggregates = ledgerAggregates(state, regionId: regionId, game: game)
            let loyalty = Self.ledgerClampedStat(loyalty0 + (aggregates.expressed - expressed0) + shock)
            if let region, region.popularLoyalty != loyalty {
                region.popularLoyalty = loyalty
            }
            state.lastLoyaltyWritten[regionId] = loyalty
            state.effort[regionId] = Self.ledgerClamped(loyalty0 + (aggregates.real - real0) + shock - aggregates.withdrawal)
        }
    }

    /// The society term of a region's instability score (§2.5):
    /// (100 − L0)/3 + (regionalGrievance − G0)·(0.5 + regionalOrg/100)/2 +
    /// 0.5·M_r − regionShock/3. The anchor part keeps the integer division
    /// of `calculateInstabilityScore`, so the term equals today's
    /// (100 − popularLoyalty)/3 at bootstrap, when the other three are 0.
    /// The caller rounds it (`Int(term.rounded())`). A pure read.
    func instabilityTerm(regionId: String, game: Game) -> Double {
        let state = self.state(in: game)
        guard !ledgerAnchorsAreBare(state, game: game), let loyalty0 = state.L0[regionId] else {
            // No anchor for this region: today's term, from the region as it stands.
            if let region = game.regions.first(where: { $0.regionId == regionId }) {
                return Double((100 - region.popularLoyalty) / 3)
            }
            return 0
        }

        let aggregates = ledgerAggregates(state, regionId: regionId, game: game)
        let base = Double((100 - Int(loyalty0.rounded())) / 3)
        let grievanceDelta = aggregates.grievance - (state.G0[regionId] ?? aggregates.grievance)
        let shock = state.regionShock[regionId] ?? 0

        return base
            + grievanceDelta * (0.5 + aggregates.organization / 100) / BalanceConfig.societyInstabilityOrgDivisor
            + BalanceConfig.societyInstabilityMobilizationWeight * aggregates.mobilization
            - shock / BalanceConfig.societyInstabilityShockDivisor
    }

    // MARK: - Regional aggregates and anchors

    /// A region's current mix-weighted society aggregates (§2.3's last
    /// paragraph) in `state`: regionalExpressed, regionalReal,
    /// regionalGrievance, regionalOrg, withdrawal_r and M_r, with the stored
    /// cell deviations. What the regional ledgers compare against their
    /// anchors, and the truth the regional report reads. Pure: no RNG, no
    /// save, and it never calls `state(in:)`, so the bootstrap can call it
    /// on the state it is building.
    func regionalAggregateValues(_ state: SocietyState, regionId: String, game: Game) -> LedgerRegionalAggregates {
        ledgerAggregates(state, regionId: regionId, game: game)
    }

    /// E0, R0 and G0 for a region (§2.5): the regional aggregates computed
    /// exactly as the ledgers compare against them. The bootstrap stores
    /// these per region, after the segment fields and the opening cell
    /// deviations (`storeCellDeviations`) are in `state`, so loyalty, effort
    /// and the instability term equal today's values at the opening. Away
    /// from the seed these are the current aggregates, not the anchors.
    func regionalAnchorValues(_ state: SocietyState, regionId: String, game: Game)
        -> (expressed: Double, real: Double, grievance: Double) {
        let aggregates = ledgerAggregates(state, regionId: regionId, game: game)
        return (aggregates.expressed, aggregates.real, aggregates.grievance)
    }

    /// Anchor a region the state has no anchors for to its current values.
    private func ensureLedgerAnchors(_ state: inout SocietyState, regionId: String, region: Region?, game: Game) {
        let loyaltyNow = region?.popularLoyalty ?? game.popularSupport
        if state.L0[regionId] == nil { state.L0[regionId] = Double(loyaltyNow) }
        if state.E0[regionId] == nil || state.R0[regionId] == nil || state.G0[regionId] == nil {
            let now = ledgerAggregates(state, regionId: regionId, game: game)
            if state.E0[regionId] == nil { state.E0[regionId] = now.expressed }
            if state.R0[regionId] == nil { state.R0[regionId] = now.real }
            if state.G0[regionId] == nil { state.G0[regionId] = now.grievance }
        }
        if state.lastLoyaltyWritten[regionId] == nil { state.lastLoyaltyWritten[regionId] = loyaltyNow }
        if state.regionShock[regionId] == nil { state.regionShock[regionId] = 0 }
    }

    /// True when the state was seeded while the game had no regions (its
    /// anchors know only the pseudo-region) and the game now has real ones.
    /// The pseudo-region shares the capital's id, so its anchors (the public
    /// number and the national shares) would otherwise be read as the
    /// capital's and snap its loyalty on the next step.
    private func ledgerAnchorsAreBare(_ state: SocietyState, game: Game) -> Bool {
        let pseudo = Self.pseudoRegionId
        return state.L0.count == 1 && state.L0[pseudo] != nil
            && game.regions.contains { $0.regionId != pseudo }
    }

    /// Drop a bare seed's pseudo-region anchors once the game has regions,
    /// so `ensureLedgerAnchors` anchors every region, the capital included,
    /// to its current values (no jump).
    private func discardBareAnchorsIfNeeded(_ state: inout SocietyState, game: Game) {
        guard ledgerAnchorsAreBare(state, game: game) else { return }
        let pseudo = Self.pseudoRegionId
        state.L0[pseudo] = nil
        state.E0[pseudo] = nil
        state.R0[pseudo] = nil
        state.G0[pseudo] = nil
        state.lastLoyaltyWritten[pseudo] = nil
        state.regionShock[pseudo] = nil
        state.effort[pseudo] = nil
    }

    /// One pass over the region's mix in `SegmentId.allCases` order.
    /// Participation P[r][s] is the cascade's, at `cells[r][segment]`;
    /// dev[r][s] the Dynamics lane's, at `cells[r]["<segment>.dev"]`
    /// (0 before one is stored).
    private func ledgerAggregates(_ state: SocietyState, regionId: String, game: Game) -> LedgerRegionalAggregates {
        let cells = state.cells[regionId] ?? [:]
        var result = LedgerRegionalAggregates()
        for (segment, weight) in Self.ledgerMix(for: regionId, game: game) {
            let fields = state[segment]
            let dev = storedCellDeviation(state, regionId: regionId, segment: segment)
            result.expressed += weight * (fields.expressedSupport - 0.5 * dev)
            result.real += weight * (fields.realSupport - dev)
            result.grievance += weight * (fields.grievance + dev)
            result.organization += weight * fields.organization
            result.withdrawal += weight * fields.withdrawal
            result.mobilization += weight * (cells[segment.rawValue] ?? 0)
        }
        return result
    }

    /// A region's segment mix as weights summing to 1, in `SegmentId.allCases`
    /// order. A bare game's pseudo-region, or a region the geography table
    /// does not know, carries the national shares.
    private static func ledgerMix(for regionId: String, game: Game) -> [(SegmentId, Double)] {
        let raw: [SegmentId: Double]
        if !game.regions.isEmpty, let mix = SocietyGeography.mix[regionId] {
            raw = mix
        } else {
            raw = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, Double($0.openingShare)) })
        }
        let total = SegmentId.allCases.reduce(0.0) { $0 + (raw[$1] ?? 0) }
        guard total > 0 else { return [] }
        return SegmentId.allCases.map { ($0, (raw[$0] ?? 0) / total) }
    }

    // MARK: - Helpers

    /// A shock after one turn's fading; snapped to 0 once it is smaller than
    /// anything the ledgers can show, so saves stay tidy.
    fileprivate static func ledgerFaded(_ shock: Double) -> Double {
        let next = shock * (1 - BalanceConfig.societyLedgerDecay)
        return abs(next) < 0.0005 ? 0 : next
    }

    fileprivate static func ledgerClamped(_ value: Double) -> Double {
        max(0, min(100, value))
    }

    fileprivate static func ledgerClampedStat(_ value: Double) -> Int {
        max(0, min(100, Int(value.rounded())))
    }
}

extension SocietyService {
    /// effort_r (§2.5): what a region's people actually put in, which follows
    /// private support rather than professed loyalty. The regional ledger
    /// writes it each step; before the first step it is the loyalty the
    /// bootstrap anchored, and a region the state has never seen reads its
    /// own loyalty. A pure read: no RNG, no save beyond `state(in:)`'s lazy
    /// seed.
    func effort(regionId: String, game: Game) -> Double {
        let state = self.state(in: game)
        if !ledgerAnchorsAreBare(state, game: game) {
            if let effort = state.effort[regionId] { return effort }
            if let loyalty0 = state.L0[regionId] { return loyalty0 }
        }
        if let region = game.regions.first(where: { $0.regionId == regionId }) {
            return Double(region.popularLoyalty)
        }
        return Double(game.popularSupport)
    }

    /// The basis for a sector's worker morale (§2.5): the public number's
    /// anchor plus the movement of the sector's constituency's private
    /// support since the opening, less the constituency's withdrawal/10.
    /// Agriculture follows the rural segment, light industry 0.7 workers +
    /// 0.3 entrepreneurs, every other sector the workers. Falsified loyalty
    /// never shows up as effort, and the anchor keeps the opening economy
    /// where it is. A pure read: no RNG, no save.
    func sectorMoraleBasis(for sector: EconomicSector, game: Game) -> Int {
        let state = self.state(in: game)
        let weights = BalanceConfig.societySectorConstituency[sector.rawValue]
            ?? [SegmentId.workers.rawValue: 1.0]
        let opening = ledgerOpeningReal(game: game)

        var movement = 0.0
        var withdrawal = 0.0
        var totalWeight = 0.0
        for segment in SegmentId.allCases {
            guard let weight = weights[segment.rawValue], weight > 0 else { continue }
            let fields = state[segment]
            // Before an anchor is recorded nothing has moved.
            let real0 = opening?[segment.rawValue] ?? fields.realSupport
            movement += weight * (fields.realSupport - real0)
            withdrawal += weight * fields.withdrawal
            totalWeight += weight
        }
        guard totalWeight > 0 else { return state.popularSupport0 }

        let basis = Double(state.popularSupport0)
            + movement / totalWeight
            - (withdrawal / totalWeight) / BalanceConfig.societyMoraleWithdrawalDivisor
        return Self.ledgerClampedStat(basis)
    }

    // MARK: - The opening per-segment anchor (§2.5's "its bootstrap value")

    /// `game.variables` key holding each segment's real support at the seed
    /// (JSON, `SegmentId` raw value → value, sorted keys): the anchor sector
    /// morale subtracts. `SocietyState` keeps per-region anchors only and
    /// `realHistory` is national, so the ledger keeps this one itself until
    /// a `SocietyState` field takes it over (p1-integration.md, "Requests
    /// from ledgers").
    static let ledgerOpeningRealKey = "society_ledger_real0"

    private static var ledgerOpeningRealCache: (raw: String, value: [String: Double])?

    /// Record each segment's real support in `state` as sector morale's
    /// opening anchor, replacing any earlier one. For the seed: the explicit
    /// opening seed and `state(in:)`'s lazy seed call it with the state they
    /// just bootstrapped, so a re-seeded state never keeps a stale anchor.
    /// Draws no RNG.
    func recordLedgerOpeningAnchor(_ state: SocietyState, game: Game) {
        var anchor: [String: Double] = [:]
        for segment in SegmentId.allCases {
            anchor[segment.rawValue] = state[segment].realSupport
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(anchor),
              let raw = String(data: data, encoding: .utf8) else { return }
        game.variables[Self.ledgerOpeningRealKey] = raw
    }

    /// The fallback when no seed recorded the anchor: on the ledger's first
    /// step, record it from the state as saved before this step (the step
    /// works on its own copy and saves once at the end, so on the first
    /// step the saved state is the bootstrap's).
    private func recordOpeningRealIfNeeded(game: Game) {
        guard game.variables[Self.ledgerOpeningRealKey] == nil else { return }
        recordLedgerOpeningAnchor(self.state(in: game), game: game)
    }

    /// The recorded opening real support per segment, or nil before one is
    /// recorded.
    private func ledgerOpeningReal(game: Game) -> [String: Double]? {
        guard let raw = game.variables[Self.ledgerOpeningRealKey] else { return nil }
        if let cache = Self.ledgerOpeningRealCache, cache.raw == raw { return cache.value }
        guard let data = raw.data(using: .utf8),
              let value = try? JSONDecoder().decode([String: Double].self, from: data) else { return nil }
        Self.ledgerOpeningRealCache = (raw, value)
        return value
    }
}
