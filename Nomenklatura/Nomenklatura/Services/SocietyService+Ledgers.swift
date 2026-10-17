//
//  SocietyService+Ledgers.swift
//  Nomenklatura
//
//  P1 lane: Ledgers (design §2.5 mapping to existing state, §2.6's
//  stability, §2.7's stage drain). Owns the only writes the society step
//  makes to Game stats: the stability change (routine unrest, incident
//  impacts, the stage drain, through `statCarry`), the public ledger
//  (`popularSupport` = clamp(round(expressedNat + publicShock)), other
//  systems' direct writes folded into `publicShock` and faded 10% a turn),
//  the regional ledgers (`popularLoyalty` and `effort_r` from the anchors
//  L0/E0/R0 and `regionShock`), and the society term of
//  `calculateInstabilityScore`. Equal to today's values at bootstrap, so no
//  region changes status at the opening. No treasury (ruling R5), no RNG.
//
//  Regional aggregates run over `SocietyGeography.mix` (§2.2) in
//  `SegmentId.allCases` order, with the cells' grievance deviations from
//  `ledgerCellDeviations`, the one seam the Dynamics lane's dev[r][s] plugs
//  into. A bare game's pseudo-region carries the national shares, as the
//  bootstrap gives it.
//
//  Every stat write goes through `Game.applyStat` / `applyCarried`; region
//  loyalty through `Region.popularLoyalty`, as its other writers do.
//

import Foundation

// MARK: - Figures owned by other lanes' tunables

/// Figures the ledgers read whose tunables belong to other §2.10 groups: the
/// stability formula's constants are the "Incidents" group's
/// (`societyRoutineUnrest`, `societyQuietRecoveryMax`,
/// `societyIncidentStabilityCap`, `societySuppressedStabilityWeight` and the
/// `stabilityImpact` column of `societyIncidentTypes`), the stage drains the
/// "Cascade" group's (`societyStageDrains`). They are private here so this
/// lane never declares a name another lane's tunables file declares; the
/// values are the design's. MERGE: point each at its owner's BalanceConfig
/// static and delete this enum (LANE-NOTES.md).
private enum LedgerBorrowed {
    /// §2.6: the opening's routine unrest the turn's incidents are measured against.
    static let routineUnrest = 1.0
    /// The most a quiet turn recovers.
    static let quietRecoveryMax = 0.5
    /// The most a turn's incidents can cost, before the stage drain.
    static let incidentStabilityCap = 4.0
    /// Stability lost per m/5 of a suppressed incident.
    static let suppressedStabilityWeight = 0.1
    /// Stability lost per m/5 of a visible incident (§2.6's table).
    static let incidentImpact: [IncidentType: Double] = [
        .petitionWave: 0.2,
        .strike: 1.0,
        .protest: 1.0,
        .riot: 2.0,
        .onlineStorm: 0.5,
        .withdrawal: 0,
        .capitalFlight: 0.3,
        .emigration: 0.2,
        .minorityUnrest: 1.5,
    ]
    /// Stability drained a turn at each stage (§2.7).
    static let stageDrain: [CascadeStage: Double] = [
        .quiet: 0,
        .stirring: 0,
        .spreading: 1,
        .mass: 2,
        .uprising: 4,
    ]
}

/// One region's mix-weighted society aggregates (§2.3's last paragraph).
private struct LedgerRegionalAggregates {
    /// Σ_s mix·(expressed_s − 0.5·dev[r][s])
    var expressed = 0.0
    /// Σ_s mix·(real_s − dev[r][s])
    var real = 0.0
    /// Σ_s mix·g[r][s] = Σ_s mix·(grievance_s + dev[r][s])
    var grievance = 0.0
    /// Σ_s mix·org_s
    var organization = 0.0
    /// Σ_s mix·withdrawal_s
    var withdrawal = 0.0
    /// M_r = Σ_s mix·P[r][s], in % of the region's people.
    var mobilization = 0.0
}

extension SocietyService {

    // MARK: - Stability (§2.6, §2.7)

    /// Δstability = clamp(1.0 − Σ impact·m/5 (visible) − 0.1·Σ m/5
    /// (suppressed), −4, +0.5) − the stage drain, landed through the carry.
    /// Preempted incidents never happened and cost nothing here. The stage
    /// is the one `updateStageAndSquare` set earlier this step; the drain is
    /// applied here and nowhere else (LANE-NOTES.md).
    func applyStabilityChange(_ state: inout SocietyState, incidents: [SocietyIncident], game: Game) {
        var visibleImpact = 0.0
        var suppressedSize = 0.0
        for incident in incidents {
            let perFive = Double(incident.magnitude) / 5
            switch incident.outcome {
            case .visible:
                visibleImpact += (LedgerBorrowed.incidentImpact[incident.type] ?? 0) * perFive
            case .suppressed:
                suppressedSize += perFive
            case .preempted:
                continue
            }
        }

        let unrest = LedgerBorrowed.routineUnrest
            - visibleImpact
            - LedgerBorrowed.suppressedStabilityWeight * suppressedSize
        let incidentChange = min(LedgerBorrowed.quietRecoveryMax,
                                 max(-LedgerBorrowed.incidentStabilityCap, unrest))
        let drain = LedgerBorrowed.stageDrain[state.stage] ?? 0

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
    /// its current values first, so it never jumps. A bare game's
    /// pseudo-region has no `Region` to write; its effort is still kept.
    func applyRegionalLedgers(_ state: inout SocietyState, game: Game) {
        recordOpeningRealIfNeeded(game: game)

        let deviations = ledgerCellDeviations(state, game: game)
        for regionId in SocietyGeography.zones(in: game) {
            let region = game.regions.first { $0.regionId == regionId }
            ensureLedgerAnchors(&state, regionId: regionId, region: region, deviations: deviations, game: game)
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

            let aggregates = ledgerAggregates(state, regionId: regionId, deviations: deviations, game: game)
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
    /// The caller rounds it (`Int(term.rounded())`).
    func instabilityTerm(regionId: String, game: Game) -> Double {
        let state = self.state(in: game)
        guard let loyalty0 = state.L0[regionId] else {
            // No anchor for this region: today's term, from the region as it stands.
            if let region = game.regions.first(where: { $0.regionId == regionId }) {
                return Double((100 - region.popularLoyalty) / 3)
            }
            return 0
        }

        let aggregates = ledgerAggregates(state, regionId: regionId,
                                          deviations: ledgerCellDeviations(state, game: game), game: game)
        let base = Double((100 - Int(loyalty0.rounded())) / 3)
        let grievanceDelta = aggregates.grievance - (state.G0[regionId] ?? aggregates.grievance)
        let shock = state.regionShock[regionId] ?? 0

        return base
            + grievanceDelta * (0.5 + aggregates.organization / 100) / BalanceConfig.societyInstabilityOrgDivisor
            + BalanceConfig.societyInstabilityMobilizationWeight * aggregates.mobilization
            - shock / BalanceConfig.societyInstabilityShockDivisor
    }

    // MARK: - Anchors

    /// The mix-weighted regional values the anchors E0, R0 and G0 hold
    /// (§2.5), computed exactly as the ledgers compare against them: what a
    /// bootstrap stores per region so loyalty, effort and the instability
    /// term equal today's values at the opening.
    func regionalAnchorValues(_ state: SocietyState, regionId: String, game: Game)
        -> (expressed: Double, real: Double, grievance: Double) {
        let aggregates = ledgerAggregates(state, regionId: regionId,
                                          deviations: ledgerCellDeviations(state, game: game), game: game)
        return (aggregates.expressed, aggregates.real, aggregates.grievance)
    }

    /// Anchor a region the state has no anchors for to its current values.
    private func ensureLedgerAnchors(_ state: inout SocietyState, regionId: String, region: Region?,
                                     deviations: [String: [String: Double]], game: Game) {
        let loyaltyNow = region?.popularLoyalty ?? game.popularSupport
        if state.L0[regionId] == nil { state.L0[regionId] = Double(loyaltyNow) }
        if state.E0[regionId] == nil || state.R0[regionId] == nil || state.G0[regionId] == nil {
            let now = ledgerAggregates(state, regionId: regionId, deviations: deviations, game: game)
            if state.E0[regionId] == nil { state.E0[regionId] = now.expressed }
            if state.R0[regionId] == nil { state.R0[regionId] = now.real }
            if state.G0[regionId] == nil { state.G0[regionId] = now.grievance }
        }
        if state.lastLoyaltyWritten[regionId] == nil { state.lastLoyaltyWritten[regionId] = loyaltyNow }
        if state.regionShock[regionId] == nil { state.regionShock[regionId] = 0 }
    }

    // MARK: - Regional aggregates (§2.3's last paragraph)

    /// One pass over the region's mix in `SegmentId.allCases` order.
    /// Participation P[r][s] is the cascade's, at `cells[r][segment]`.
    fileprivate func ledgerAggregates(_ state: SocietyState, regionId: String,
                                      deviations: [String: [String: Double]], game: Game) -> LedgerRegionalAggregates {
        let cellDeviations = deviations[regionId] ?? [:]
        let participation = state.cells[regionId] ?? [:]
        var result = LedgerRegionalAggregates()
        for (segment, weight) in Self.ledgerMix(for: regionId, game: game) {
            let fields = state[segment]
            let dev = cellDeviations[segment.rawValue] ?? 0
            result.expressed += weight * (fields.expressedSupport - 0.5 * dev)
            result.real += weight * (fields.realSupport - dev)
            result.grievance += weight * (fields.grievance + dev)
            result.organization += weight * fields.organization
            result.withdrawal += weight * fields.withdrawal
            result.mobilization += weight * (participation[segment.rawValue] ?? 0)
        }
        return result
    }

    /// dev[r][s] (§2.3) for every cell, regionId → segment raw value: zero on
    /// average over each segment by construction, so the national figures
    /// are untouched. The Dynamics lane derives them without storing them
    /// (`derivedCells(_:inputs:game:)`); until the lanes merge this returns
    /// none and the regional aggregates read the segment values alone. Every
    /// aggregate and every self-anchor goes through here, so wiring it is
    /// one line (LANE-NOTES.md):
    ///   derivedCells(state, inputs: buildInputs(game: game), game: game)
    ///       .mapValues { $0.mapValues(\.deviation) }
    fileprivate func ledgerCellDeviations(_ state: SocietyState, game: Game) -> [String: [String: Double]] {
        [:]
    }

    /// A region's segment mix as weights summing to 1, in `SegmentId.allCases`
    /// order. A bare game's pseudo-region, or a region the geography table
    /// does not know, carries the national shares.
    fileprivate static func ledgerMix(for regionId: String, game: Game) -> [(SegmentId, Double)] {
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
    /// own loyalty.
    func effort(regionId: String, game: Game) -> Double {
        let state = self.state(in: game)
        if let effort = state.effort[regionId] { return effort }
        if let loyalty0 = state.L0[regionId] { return loyalty0 }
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
            // Before the first step no anchor is recorded and nothing has moved.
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

    /// `game.variables` key holding each segment's real support as the
    /// bootstrap left it (JSON, `SegmentId` raw value → value): the anchor
    /// sector morale subtracts. `SocietyState` keeps per-region anchors
    /// only, and `realHistory` is national, so the ledger records this
    /// itself on its first step (LANE-NOTES.md: move it into the state at
    /// integration).
    static let ledgerOpeningRealKey = "society_ledger_real0"

    private static var ledgerOpeningRealCache: (raw: String, value: [String: Double])?

    /// On the ledger's first step, record each segment's real support from
    /// the state as saved before this step: the step works on its own copy
    /// and saves once at the end, so on the first step the saved state is
    /// the bootstrap's. Draws no RNG.
    private func recordOpeningRealIfNeeded(game: Game) {
        guard game.variables[Self.ledgerOpeningRealKey] == nil else { return }
        let saved = self.state(in: game)
        var anchor: [String: Double] = [:]
        for segment in SegmentId.allCases {
            anchor[segment.rawValue] = saved[segment].realSupport
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(anchor),
              let raw = String(data: data, encoding: .utf8) else { return }
        game.variables[Self.ledgerOpeningRealKey] = raw
    }

    /// The recorded opening real support per segment, or nil before the
    /// ledger's first step.
    private func ledgerOpeningReal(game: Game) -> [String: Double]? {
        guard let raw = game.variables[Self.ledgerOpeningRealKey] else { return nil }
        if let cache = Self.ledgerOpeningRealCache, cache.raw == raw { return cache.value }
        guard let data = raw.data(using: .utf8),
              let value = try? JSONDecoder().decode([String: Double].self, from: data) else { return nil }
        Self.ledgerOpeningRealCache = (raw, value)
        return value
    }
}
