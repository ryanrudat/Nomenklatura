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
//  `SegmentId.allCases` order; a region the table does not know (a bare
//  game's pseudo-region) uses the national shares. The cells' grievance
//  deviations enter through `ledgerDeviation`, the one seam the Dynamics
//  lane's dev[r][s] plugs into (LANE-NOTES.md).
//
//  Every stat write goes through `Game.applyStat` / `applyCarried`; region
//  loyalty through `Region.popularLoyalty`, as its other writers do.
//

import Foundation

extension SocietyService {

    // MARK: - Stability (§2.6, §2.7)

    /// Δstability = clamp(1.0 − Σ impact·m/5 (visible) − 0.1·Σ m/5
    /// (suppressed), −4, +0.5) − the stage drain, landed through the carry.
    /// Preempted incidents never happened and cost nothing here. The stage
    /// is the one `updateStageAndSquare` set earlier this step; the drain is
    /// applied here and nowhere else.
    func applyStabilityChange(_ state: inout SocietyState, incidents: [SocietyIncident], game: Game) {
        var visibleImpact = 0.0
        var suppressedMagnitude = 0.0
        for incident in incidents {
            let perFive = Double(incident.magnitude) / 5
            switch incident.outcome {
            case .visible:
                visibleImpact += (BalanceConfig.societyLedgerIncidentImpact[incident.type.rawValue] ?? 0) * perFive
            case .suppressed:
                suppressedMagnitude += perFive
            case .preempted:
                continue
            }
        }

        let unrest = BalanceConfig.societyRoutineUnrest
            - visibleImpact
            - BalanceConfig.societySuppressedStabilityImpact * suppressedMagnitude
        let incidentChange = min(BalanceConfig.societyQuietRecoveryMax,
                                 max(-BalanceConfig.societyIncidentStabilityCap, unrest))
        let drain = BalanceConfig.societyLedgerStageDrains[state.stage.rawValue] ?? 0

        let change = incidentChange - drain
        guard change != 0 else { return }
        game.applyCarried(change, to: "stability", carry: &state.statCarry)
    }

    // MARK: - The public ledger (§2.5)

    /// Fold the change since society last wrote the public number into
    /// `publicShock` (every other system's direct writes since then), decay
    /// it, then write popularSupport = clamp(round(expressedNat + shock)) as
    /// the one writer of the final number, and record `lastPublicWritten`.
    func applyPublicLedger(_ state: inout SocietyState, game: Game) {
        state.publicShock += Double(game.popularSupport - state.lastPublicWritten)
        state.publicShock = Self.faded(state.publicShock)

        let target = Self.clampedStat(nationalExpressed(state) + state.publicShock)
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
        let regionsById = Dictionary(game.regions.map { ($0.regionId, $0) },
                                     uniquingKeysWith: { first, _ in first })

        for regionId in SocietyGeography.zones(in: game) {
            let region = regionsById[regionId]
            let currentLoyalty = region?.popularLoyalty
            ensureAnchors(&state, regionId: regionId, loyalty: currentLoyalty, game: game)

            // The anchors are set by `ensureAnchors` when missing; the
            // fallbacks below only keep the compiler honest.
            let loyalty0 = state.L0[regionId] ?? Double(currentLoyalty ?? game.popularSupport)
            let expressed0 = state.E0[regionId] ?? 0
            let real0 = state.R0[regionId] ?? 0

            // Direct writes since society last wrote this region's loyalty
            // (crisis answers, martial law, troops, a new first secretary…).
            var shock = state.regionShock[regionId] ?? 0
            if let loyalty = currentLoyalty {
                let last = state.lastLoyaltyWritten[regionId] ?? loyalty
                shock += Double(loyalty - last)
            }
            shock = Self.faded(shock)
            state.regionShock[regionId] = shock

            let expressed = ledgerRegionalExpressed(state, regionId: regionId, game: game)
            let real = ledgerRegionalReal(state, regionId: regionId, game: game)
            let withdrawal = ledgerRegionalAggregate(state, regionId: regionId, game: game) { fields, _ in fields.withdrawal }

            let newLoyalty = Self.clampedStat(loyalty0 + (expressed - expressed0) + shock)
            if let region, region.popularLoyalty != newLoyalty {
                region.popularLoyalty = newLoyalty
            }
            state.lastLoyaltyWritten[regionId] = newLoyalty

            state.effort[regionId] = Self.clamped(loyalty0 + (real - real0) + shock - withdrawal)
        }
    }

    /// The society term of a region's instability score (§2.5):
    /// (100 − L0)/3 + (regionalGrievance − G0)·(0.5 + regionalOrg/100)/2 +
    /// 0.5·M_r − regionShock/3. The anchor part keeps the integer division
    /// of `calculateInstabilityScore`, so the term equals today's
    /// (100 − popularLoyalty)/3 at bootstrap, when the other three are 0.
    func instabilityTerm(regionId: String, game: Game) -> Double {
        let state = self.state(in: game)
        guard let loyalty0 = state.L0[regionId] else {
            // No anchor for this region: today's term, from the region as it stands.
            if let region = game.regions.first(where: { $0.regionId == regionId }) {
                return Double((100 - region.popularLoyalty) / 3)
            }
            return 0
        }

        let base = Double((100 - Int(loyalty0.rounded())) / 3)
        let grievance = ledgerRegionalGrievance(state, regionId: regionId, game: game)
        let grievanceDelta = grievance - (state.G0[regionId] ?? grievance)
        let organization = ledgerRegionalAggregate(state, regionId: regionId, game: game) { fields, _ in fields.organization }
        let mobilization = ledgerRegionalMobilization(state, regionId: regionId, game: game)
        let shock = state.regionShock[regionId] ?? 0

        return base
            + grievanceDelta * (0.5 + organization / 100) / BalanceConfig.societyInstabilityOrgDivisor
            + BalanceConfig.societyInstabilityMobilizationWeight * mobilization
            - shock / BalanceConfig.societyInstabilityShockDivisor
    }

    // MARK: - Anchors

    /// The mix-weighted regional values the anchors E0, R0 and G0 hold
    /// (§2.5): what the bootstrap stores per region so that loyalty, effort
    /// and the instability term equal today's values at the opening, and
    /// what the ledgers compare against afterwards. One function for both,
    /// so the two can never disagree.
    func regionalAnchorValues(_ state: SocietyState, regionId: String, game: Game)
        -> (expressed: Double, real: Double, grievance: Double) {
        (ledgerRegionalExpressed(state, regionId: regionId, game: game),
         ledgerRegionalReal(state, regionId: regionId, game: game),
         ledgerRegionalGrievance(state, regionId: regionId, game: game))
    }

    /// Anchor a region the state has no anchors for to its current values.
    private func ensureAnchors(_ state: inout SocietyState, regionId: String, loyalty: Int?, game: Game) {
        let loyaltyNow = loyalty ?? game.popularSupport
        if state.L0[regionId] == nil { state.L0[regionId] = Double(loyaltyNow) }
        if state.E0[regionId] == nil || state.R0[regionId] == nil || state.G0[regionId] == nil {
            let values = regionalAnchorValues(state, regionId: regionId, game: game)
            if state.E0[regionId] == nil { state.E0[regionId] = values.expressed }
            if state.R0[regionId] == nil { state.R0[regionId] = values.real }
            if state.G0[regionId] == nil { state.G0[regionId] = values.grievance }
        }
        if state.lastLoyaltyWritten[regionId] == nil, let loyalty { state.lastLoyaltyWritten[regionId] = loyalty }
        if state.regionShock[regionId] == nil { state.regionShock[regionId] = 0 }
    }

    // MARK: - Regional aggregates (§2.3's last paragraph)

    /// regionalExpressed_r = Σ_s mix·(expressed_s − 0.5·dev[r][s]).
    fileprivate func ledgerRegionalExpressed(_ state: SocietyState, regionId: String, game: Game) -> Double {
        ledgerRegionalAggregate(state, regionId: regionId, game: game) { fields, dev in fields.expressedSupport - 0.5 * dev }
    }

    /// regionalReal_r = Σ_s mix·(real_s − dev[r][s]).
    fileprivate func ledgerRegionalReal(_ state: SocietyState, regionId: String, game: Game) -> Double {
        ledgerRegionalAggregate(state, regionId: regionId, game: game) { fields, dev in fields.realSupport - dev }
    }

    /// regionalGrievance_r = Σ_s mix·g[r][s] = Σ_s mix·(grievance_s + dev[r][s]).
    fileprivate func ledgerRegionalGrievance(_ state: SocietyState, regionId: String, game: Game) -> Double {
        ledgerRegionalAggregate(state, regionId: regionId, game: game) { fields, dev in fields.grievance + dev }
    }

    /// M_r = Σ_s mix·P[r][s], the region's mobilization in % of its people,
    /// from the cells the cascade round wrote.
    fileprivate func ledgerRegionalMobilization(_ state: SocietyState, regionId: String, game: Game) -> Double {
        let cells = state.cells[regionId] ?? [:]
        var total = 0.0
        for (segment, weight) in Self.ledgerMix(for: regionId) {
            total += weight * (cells[segment.rawValue] ?? 0)
        }
        return total
    }

    /// Σ_s mix[r][s]·value(segment s, dev[r][s]) over `SegmentId.allCases`.
    fileprivate func ledgerRegionalAggregate(_ state: SocietyState, regionId: String, game: Game,
                                             _ value: (SegmentState, Double) -> Double) -> Double {
        var total = 0.0
        for (segment, weight) in Self.ledgerMix(for: regionId) {
            let dev = ledgerDeviation(state, regionId: regionId, segment: segment, game: game)
            total += weight * value(state[segment], dev)
        }
        return total
    }

    /// The cell's grievance deviation dev[r][s] (§2.3), zero on average over
    /// a segment by construction, so Σ_r d·g[r][s] = g_s. The Dynamics lane
    /// rebuilds the deviations in `recomputeCells`; until it exposes them
    /// the regional aggregates read the segment values alone. This is the
    /// one line to change when they land (LANE-NOTES.md). Whatever it reads,
    /// the bootstrap's anchors go through the same function, so the opening
    /// equalities hold either way.
    fileprivate func ledgerDeviation(_ state: SocietyState, regionId: String, segment: SegmentId, game: Game) -> Double {
        0
    }

    /// A region's segment mix as weights summing to 1, in `SegmentId.allCases`
    /// order; the national shares for a region the geography table does not
    /// know.
    fileprivate static func ledgerMix(for regionId: String) -> [(SegmentId, Double)] {
        let raw: [SegmentId: Double]
        if let mix = SocietyGeography.mix[regionId] {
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
    fileprivate static func faded(_ shock: Double) -> Double {
        let next = shock * (1 - BalanceConfig.societyLedgerDecay)
        return abs(next) < 0.0005 ? 0 : next
    }

    fileprivate static func clamped(_ value: Double) -> Double {
        max(0, min(100, value))
    }

    fileprivate static func clampedStat(_ value: Double) -> Int {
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
    /// support since the opening, less withdrawal/10. Agriculture follows the
    /// rural segment, light industry 0.7 workers + 0.3 entrepreneurs, every
    /// other sector the workers. Falsified loyalty never shows up as effort,
    /// and the anchor keeps the opening economy where it is.
    func sectorMoraleBasis(for sector: EconomicSector, game: Game) -> Int {
        let state = self.state(in: game)
        let weights = BalanceConfig.societySectorConstituency[sector.rawValue]
            ?? [SegmentId.workers.rawValue: 1.0]

        var movement = 0.0
        var withdrawal = 0.0
        var totalWeight = 0.0
        for key in weights.keys.sorted() {
            guard let segment = SegmentId(rawValue: key), let weight = weights[key], weight > 0 else { continue }
            let fields = state[segment]
            movement += weight * (fields.realSupport - Self.openingReal(for: segment, in: state))
            withdrawal += weight * fields.withdrawal
            totalWeight += weight
        }
        guard totalWeight > 0 else { return state.popularSupport0 }

        let basis = Double(state.popularSupport0)
            + movement / totalWeight
            - (withdrawal / totalWeight) / BalanceConfig.societyMoraleWithdrawalDivisor
        return Self.clampedStat(basis)
    }

    /// The segment's real support at the opening, the anchor sector morale
    /// subtracts. Read from §2.12's table in the ledger tunables; a segment
    /// the table lacks anchors to its current value (no movement).
    private static func openingReal(for segment: SegmentId, in state: SocietyState) -> Double {
        BalanceConfig.societyLedgerOpeningReal[segment.rawValue] ?? state[segment].realSupport
    }
}
