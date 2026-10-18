//
//  SocietyService+Bootstrap.swift
//  Nomenklatura
//
//  P1 lane: Bootstrap (design §2.12 starting state, §2.10 "One model",
//  §8.2.7 bootstrap order). Owns the opening state: grievance, real
//  support, organization and falsification solved at their equilibria for
//  the opening inputs (closed form, no game.rng), fear and injustice
//  inherited above theirs, the anchors L0/E0/R0/G0 that keep every region's
//  loyalty, effort and instability term where they are today, and the
//  inherited Year 103 survey that §7.5 shows on turn 1. Also the lazy seed
//  for a bare Game with no regions: a single pseudo-region carrying the
//  national shares.
//
//  The equilibria are §2.3's formulas with their per-turn drift removed, so
//  the segment fields seeded here are the fixed point the Dynamics lane's
//  step holds with the inputs frozen, given the inherited fear and
//  injustice (which then depreciate: fear toward §2.3's equilibria, which
//  §3.4's renewal holds above the floor, injustice toward its memory floor,
//  as §2.3 intends).
//  §4's offsets, multipliers and organization rate, §3's disruption and
//  standing flows and §5's terms are read from `SocietyInputs` and never
//  recomputed (rulings R3, R4); credibility is §4's and is not stored (R1).
//  Every input the game itself supplies (food, unemployment, inflation,
//  Gini, the services share, the treasury, growth, the first secretaries'
//  and ministers' corruption, the mass organizations, the laws) is read
//  from the live game, not assumed.
//
//  One implementation per derived figure. Only the segment equilibria are
//  solved here (`SocietyOpeningModel`, term for term the Dynamics lane's
//  update at its fixed point). Everything derived from the seeded segments
//  is computed by its owner's function on the seeded state, so turn 1 reads
//  the same numbers and nothing jumps: the cell deviations dev[r][s]
//  (Dynamics' `storeCellDeviations`), the tipping point, the risk and its
//  estimate (Cascade's `tippingPoint`, `cascadeRisk`,
//  `refreshCascadeEstimate`), the survey band factor (Instruments'
//  `readingBandFactor`) and the regional anchors (Ledgers'
//  `regionalAnchorValues`). None of them reads `state(in:)`, which would
//  re-enter this seed.
//
//  `bootstrap(game:)` is pure: it draws no RNG and writes nothing to the
//  game, so the lazy seed in `state(in:)` is safe from any reader. Its
//  public ledger is anchored on the number as it stands (§2.10: "seeded from
//  its current stats"); the society step's public ledger then moves it at
//  19f. A new game's explicit seed (§8.2.7: "popularSupport = 57") adds
//  `applyOpeningPublicNumber(_:game:inheritedShock:)`, which writes the
//  opening public number once through `applyStat` and anchors the ledger on
//  it.
//

import Foundation

extension SocietyService {

    /// The pseudo-region a game with no regions gets.
    static let pseudoRegionId = "zone_1"

    /// Year 104's opening state for this game (§2.12). Pure: draws no RNG
    /// and writes nothing to the game. The public ledger is anchored on
    /// `game.popularSupport` as it stands; a new game's explicit seed then
    /// calls `applyOpeningPublicNumber`.
    func bootstrap(game: Game) -> SocietyState {
        let inputs = buildInputs(game: game)
        return openingState(SocietyOpeningModel(game: game, inputs: inputs), inputs: inputs, game: game)
    }

    /// The opening public number (§2.5, §9.1 #8, §8.2.7): popularSupport =
    /// clamp(round(expressedNat + publicShock)), written once through
    /// `applyStat`, and the public ledger anchored on it (`lastPublicWritten`;
    /// `popularSupport0`, the anchor sector morale reads, is round(expressedNat)
    /// without the shock). For the
    /// explicit seed in `createNewGame`, never the lazy one. `inheritedShock`
    /// seeds `publicShock`: 0 is §8.2.7's literal opening (the rounded
    /// national expressed support); a faction's opening popularSupport
    /// modifier passed here would fade 10% a turn through the ledger instead
    /// of being overwritten (a user decision; p1-integration.md). A bare game
    /// re-anchors its pseudo-region on the new number.
    func applyOpeningPublicNumber(_ state: inout SocietyState, game: Game, inheritedShock: Double = 0) {
        state.publicShock = inheritedShock
        let expressed = nationalExpressed(state)
        let target = max(0, min(100, Int((expressed + inheritedShock).rounded())))
        let change = target - game.popularSupport
        if change != 0 {
            game.applyStat("popularSupport", change: change)
        }
        // Sector morale's anchor is society's own opening number, without the
        // inherited shock, so a faction's bonus or penalty fades out of the
        // economy too instead of being anchored there for good.
        state.popularSupport0 = max(0, min(100, Int(expressed.rounded())))
        state.lastPublicWritten = game.popularSupport
        if game.regions.isEmpty {
            for zone in state.L0.keys.sorted() {
                state.L0[zone] = Double(game.popularSupport)
                state.lastLoyaltyWritten[zone] = game.popularSupport
                state.effort[zone] = Double(game.popularSupport)
            }
        }
    }

    /// The closed-form opening for this game and the current inputs: the
    /// segment equilibria `bootstrap` seeds, laid out term by term for the
    /// calibration report and the tests. Pure: no RNG, no writes.
    func openingModel(game: Game) -> SocietyOpeningModel {
        SocietyOpeningModel(game: game, inputs: buildInputs(game: game))
    }

    /// The seeded state for a solved model. Segment fields from the model;
    /// every derived figure from its owner's function on the state as it is
    /// built, in this order: levers → segments → cells and dev → national →
    /// the inherited survey → the cascade measures and estimate → the anchors.
    private func openingState(_ model: SocietyOpeningModel, inputs: SocietyInputs, game: Game) -> SocietyState {
        var state = SocietyState()

        // Levers (§2.12), first, so every reader below sees the opening's:
        // Portal responsiveness and protest learning from the Levers lane's
        // opening tunables (ruling R2: 1 and 5); the rest are
        // `SocietyState()`'s defaults — welfare 2, no targeted benefits,
        // Year 99 unreassessed (memory floors active), equal hearing off, no
        // threshold shifts, no timed terms, an empty periphery file meter,
        // an empty stat carry.
        state.portalResponsiveness = BalanceConfig.societyPortalStart
        state.protestLearning = BalanceConfig.societyProtestLearningStart

        // Segment fields: grievance, real support, organization and
        // falsification at their equilibria (§2.3); fear and injustice
        // inherited (§2.12); coverage and restricted from the inputs.
        for segment in SegmentId.allCases {
            let solved = model.segments[segment] ?? SocietyOpeningModel.Segment()
            var fields = SegmentState()
            fields.realSupport = solved.realSupport
            fields.expressedSupport = solved.expressedSupport
            fields.grievance = solved.grievance
            fields.organization = solved.organization
            fields.fear = solved.fear
            fields.coverage = solved.coverage
            fields.restricted = solved.restricted
            fields.injustice = solved.injustice
            fields.withdrawal = 0
            state[segment] = fields
        }

        // Cells (§2.12: all 0; local repression and pent stocks 0), then the
        // Dynamics lane's dev[r][s] beside them under "<segment>.dev", the
        // key the incidents, the cascade and the ledgers read, so the
        // opening's capital route and anchors use the figure the step will.
        let emptyCells = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0.rawValue, 0.0) })
        for zone in model.zones {
            state.cells[zone] = emptyCells
            state.regionRepression[zone] = 0
            state.pent[zone] = 0
        }
        storeCellDeviations(&state, inputs: inputs, game: game)

        // National (§2.7, §2.8): the public's belief about the gap opens at
        // the true gap; IQ starts at 50; the street is quiet.
        state.informationQuality = BalanceConfig.societyOpeningInformationQuality
        state.gapBelief = nationalGap(state)
        state.stage = .quiet
        state.uprisingTurns = 0
        state.holdsInRow = 0

        // The inherited Year 103 survey §7.5 shows on turn 1 (§2.10): each
        // segment's bootstrap real support plus the survey bias, the
        // survey's σ (§2.8) at the opening band factor, its 90% band widened
        // for staleness, dated turn 0. Not entered in `surveyTurns`, so the
        // cooldown and IQ*'s survey bonus ignore it, and never valid this turn.
        let bandFactor = readingBandFactor(state)
        let note = SocietyOpeningModel.inheritedSurveyNote
        for segment in SegmentId.allCases {
            let fields = state[segment]
            let sigma = max(BalanceConfig.societySurveyMinNoise,
                            (BalanceConfig.societySurveyNoise + fields.fear / BalanceConfig.societySurveyFearDivisor)
                                * BalanceConfig.societySurveyDesignEffect) * bandFactor
            state.readings.append(SocietyReading(
                turn: 0,
                instrument: .survey,
                field: .realSupport,
                segment: segment.rawValue,
                regionId: nil,
                value: SocietyOpeningModel.clamp(fields.realSupport + BalanceConfig.societySurveyBias, 0, 100),
                halfWidth: BalanceConfig.societyReadingBandZ * sigma * BalanceConfig.societySurveyInheritedBandFactor,
                biasNote: note
            ))
        }

        // The tipping point (the lower of the national and the capital
        // route), the risk and the outlook (§2.7), then the regime's
        // estimate, its band and the estimated outlook: the Cascade lane's
        // `refreshCascadeMeasures` on the seeded state, the one formula the
        // step uses, so nothing jumps on turn 1. The estimate on turn 0
        // reads the inherited Year 103 survey (the latest survey however
        // stale), as turn 1's does.
        refreshCascadeMeasures(&state, inputs: inputs, game: game)

        // The public ledger, anchored on the number as it stands (the lazy
        // seed's "current stats"); `applyOpeningPublicNumber` moves it for a
        // new game. No shock to fade.
        state.popularSupport0 = game.popularSupport
        state.lastPublicWritten = game.popularSupport
        state.publicShock = 0

        // Regional anchors (§2.5), regions in sorted order: loyalty as the
        // region stands; expressed, real and grievance from the Ledgers
        // lane's own aggregate over the region's mix with the stored dev, so
        // popularLoyalty, effort and the instability term equal today's
        // values in every region. A bare game anchors its pseudo-region to
        // the public number and the national shares.
        for zone in model.zones {
            let loyalty = game.regions.first(where: { $0.regionId == zone })?.popularLoyalty ?? game.popularSupport
            let anchors = regionalAnchorValues(state, regionId: zone, game: game)
            state.L0[zone] = Double(loyalty)
            state.E0[zone] = anchors.expressed
            state.R0[zone] = anchors.real
            state.G0[zone] = anchors.grievance
            state.lastLoyaltyWritten[zone] = loyalty
            state.effort[zone] = Double(loyalty)
            state.regionShock[zone] = 0
        }

        return state
    }

    // MARK: - Calibration (§2.12, §8.5)

    /// The computed opening beside §2.12 and §8.5's tolerances, as text: the
    /// model's terms for each segment, then the seeded state's national,
    /// cascade, cell and anchor figures (the functions the step reads).
    /// Pure: no RNG, no writes.
    func openingCalibrationReport(game: Game) -> String {
        let inputs = buildInputs(game: game)
        let model = SocietyOpeningModel(game: game, inputs: inputs)
        let state = openingState(model, inputs: inputs, game: game)
        let shifts = liveThresholdShifts(state, game: game)

        func f(_ value: Double, _ places: Int = 1) -> String { String(format: "%.\(places)f", value) }
        func pad(_ text: String, _ width: Int) -> String { text.padding(toLength: width, withPad: " ", startingAt: 0) }

        var lines: [String] = []
        lines.append("segment        real (tbl)    expr (tbl)    griev (tbl)   org (tbl)      falsif  fear  floor  cov  restr  theta (tbl)   C_s   corrIdx  orgGrowth/decay")
        for segment in SegmentId.allCases {
            let s = model.segments[segment] ?? SocietyOpeningModel.Segment()
            let t = SocietyOpeningModel.designTable[segment] ?? (0, 0, 0, 0, 0)
            let theta = segmentThreshold(state, inputs: inputs, segment: segment, shifts: shifts)
            lines.append(pad(segment.rawValue, 14) + " "
                + pad("\(f(s.realSupport)) (\(f(t.real)))", 13) + " "
                + pad("\(f(s.expressedSupport)) (\(f(t.expressed)))", 13) + " "
                + pad("\(f(s.grievance)) (\(f(t.grievance, 0)))", 13) + " "
                + pad("\(f(s.organization)) (\(f(t.organization)))", 14) + " "
                + pad(f(s.falsification), 7) + " " + pad(f(s.fear, 0), 5) + " " + pad(f(s.fearFloor), 6) + " "
                + pad(f(s.coverage, 0), 4) + " " + pad(f(s.restricted, 2), 6) + " "
                + pad("\(f(theta)) (\(f(t.theta)))", 13) + " "
                + pad(f(s.governorCorruption), 5) + " " + pad(f(s.corruptionIndex), 8) + " "
                + "\(f(s.organizationGrowth, 2))/\(f(s.organizationDecayRate, 3))")
        }
        let termNames = (model.segments[.workers]?.grievanceTerms.map(\.name) ?? []).joined(separator: ", ")
        lines.append("grievance terms (material, then \(termNames); standing flow × \(f(BalanceConfig.societyGrievanceDriftDivisor, 0))):")
        for segment in SegmentId.allCases {
            let s = model.segments[segment] ?? SocietyOpeningModel.Segment()
            lines.append("  " + pad(segment.rawValue, 14) + " " + f(s.materialGrievance, 2) + " | "
                + s.grievanceTerms.map { f($0.value, 2) }.joined(separator: " ")
                + " | flow \(f(s.standingGrievanceFlow, 2)) → g* \(f(s.grievanceTarget, 2)), g \(f(s.grievance, 2)); pressure \(f(s.pressure, 3)), masking \(f(s.masking, 3))")
        }

        let real = nationalReal(state)
        let expressed = nationalExpressed(state)
        let grievance = weighted(state, { $0.grievance })
        let organization = weighted(state, { $0.organization })
        let fear = weighted(state, { $0.fear })
        let coverage = weighted(state, { $0.coverage })
        let sigma = surpriseFactor(state)
        lines.append("national real \(f(real, 2)) (42.9 ± 0.5)  expressed \(f(expressed, 2)) (57.1 ± 0.5)  gap \(f(expressed - real, 2)) (14.3)  grievance \(f(grievance, 2)) (56.7)  org \(f(organization, 2)) (28.2)  fear \(f(fear, 2)) (33.6)")
        lines.append("coverage \(f(coverage, 2)) from SocietyInputs.opening (§8.5: 38.5 ± 1), not §2.12's coverage column (27.8), which §2.12's falsification, fear floor and watched-grievance figures assume")
        lines.append("sigma \(f(sigma, 3)) (1.54)  X* \(f(state.tippingPoint, 2)) (13: national 13.25, capital 13.0)  risk \(f(state.cascadeRisk)) (35 ± 2)  outlook \(f(state.cascadeOutlook)) (49)  estimate \(f(state.cascadeRiskEstimate)) ± \(f(state.cascadeRiskBand))  outlook estimate \(f(state.cascadeOutlookEstimate))  IQ \(f(state.informationQuality)) (50 ± 1)")
        lines.append("stress: " + model.stress.keys.sorted().map { "\($0) \(f(model.stress[$0] ?? 0))" }.joined(separator: ", ")
            + "; ministers M \(model.ministerCorruption.map { f($0) } ?? "none"); campaign ×\(f(model.campaignFactor, 2)); governors "
            + model.zones.map { "\($0) \(f(model.governorCorruption[$0] ?? 0, 0))" }.joined(separator: " "))
        for zone in model.zones {
            lines.append("dev[\(zone)]: " + SegmentId.allCases.map {
                "\($0.rawValue) \(f(storedCellDeviation(state, regionId: zone, segment: $0), 2))"
            }.joined(separator: ", "))
        }
        for zone in model.zones {
            lines.append("anchors \(zone): L0 \(f(state.L0[zone] ?? 0, 0)) E0 \(f(state.E0[zone] ?? 0, 2)) R0 \(f(state.R0[zone] ?? 0, 2)) G0 \(f(state.G0[zone] ?? 0, 2))")
        }
        let inherited = state.readings.filter { $0.turn == 0 && $0.instrument == .survey }
        lines.append("inherited survey: " + inherited.map { "\($0.segment ?? "?") \(f($0.value)) ± \(f($0.halfWidth))" }.joined(separator: ", "))
        lines.append("public number \(max(0, min(100, Int(expressed.rounded())))) (57)")
        return lines.joined(separator: "\n")
    }
}

// MARK: - The closed-form opening (§2.3, §2.12)

/// §2.3's segment equilibria at a game's opening stats and the frozen
/// `SocietyInputs`: each field's per-turn update in the Dynamics lane at its
/// fixed point, term for term. Pure arithmetic over the live game: no RNG,
/// no writes, and it never reads `society_state` (it is what seeds it).
struct SocietyOpeningModel {

    /// One segment's solved opening, with the terms that produced it.
    struct Segment {
        /// C_s: the segment's d-weighted first-secretary corruption.
        var governorCorruption: Double = 40
        var corruptionIndex: Double = 30
        /// Σ_k w·stress + structural base − growth relief.
        var materialGrievance: Double = 0
        /// The target's other terms, by name, in a fixed order.
        var grievanceTerms: [(name: String, value: Double)] = []
        var grievanceTarget: Double = 50
        /// §3's standing grievance flow a turn (strain, identity, program…).
        var standingGrievanceFlow: Double = 0
        var grievance: Double = 50
        var realSupport: Double = 50
        /// local_s: the d-weighted local causes inside g*_s.
        var local: Double = 0
        var massOrgFactor: Double = 1
        var lawOrgFactor: Double = 1
        var organizationGrowth: Double = 0
        var organizationDecayRate: Double = 0.02
        var organization: Double = 25
        var pressure: Double = 0
        var falsificationTarget: Double = 0
        var masking: Double = 1
        var falsification: Double = 0
        var expressedSupport: Double = 50
        var fear: Double = 30
        var fearFloor: Double = 0
        var injustice: Double = 10
        var coverage: Double = 30
        var restricted: Double = 0
    }

    /// The inherited survey's bias note, its figure from the tunable.
    static var inheritedSurveyNote: String {
        "The inherited Year 103 survey: anonymous, overstates hidden dissent a little (\(signedWhole(BalanceConfig.societySurveyBias))); a year old, so its band is wide."
    }

    /// The game's zones in sorted order, or the pseudo-region.
    let zones: [String]
    /// A bare game: one pseudo-region carrying the national shares.
    let isPseudoRegion: Bool
    let segments: [SegmentId: Segment]
    /// food, jobs, youthJobs, prices, inequality, welfare, growth.
    let stress: [String: Double]
    /// M: mean corruption of the seated Government ministers (nil when none sits).
    let ministerCorruption: Double?
    /// The anti-corruption campaign's multiplier on the corruption index (1 when none runs).
    let campaignFactor: Double
    /// d[s][r] as fractions of the segment over this game's zones (the
    /// Dynamics lane's `zoneShares`).
    let distribution: [SegmentId: [String: Double]]
    /// The first secretaries' corruption by zone (vacant 55, no board 40).
    let governorCorruption: [String: Double]

    // MARK: Solve

    init(game: Game, inputs: SocietyInputs) {
        let zones = SocietyGeography.zones(in: game)
        self.zones = zones
        self.isPseudoRegion = game.regions.isEmpty

        // Geography (§2.2): d[s][r] over the zones the game has, the same
        // renormalization the step uses.
        var distribution: [SegmentId: [String: Double]] = [:]
        for segment in SegmentId.allCases {
            distribution[segment] = SocietyService.shared.zoneShares(of: segment, zones: zones)
        }
        self.distribution = distribution

        // The board as it stands: first secretaries, ministers, the campaign,
        // the two mass organizations, the laws.
        let boardSeated = NomenklaturaService.shared.board(in: game) != nil
        var governorCorruption: [String: Double] = [:]
        for zone in zones {
            governorCorruption[zone] = Self.governorCorruption(regionId: zone, game: game, boardSeated: boardSeated)
        }
        self.governorCorruption = governorCorruption
        let ministerCorruption = Self.ministerCorruption(game: game)
        self.ministerCorruption = ministerCorruption
        let campaignFactor = Self.campaignFactor(game: game)
        self.campaignFactor = campaignFactor
        let lawTerms = Self.lawTerms(Self.lawGrievanceTable, game: game, combine: +, neutral: 0)
        let lawOrgFactors = Self.lawTerms(BalanceConfig.societyLawOrgGrowthMultipliers, game: game, combine: *, neutral: 1)

        // The opening levers are SocietyState()'s defaults (welfare 2, no
        // expectation), read from there so a retuned default moves the index.
        let levers = SocietyState()
        let stress = Self.stressIndices(game: game, boardSeated: boardSeated, welfareLevel: levers.welfareLevel,
                                        welfareExpectation: levers.welfareExpectation)
        self.stress = stress

        // localAdd[r][s] (§2.3): decline is 0 at bootstrap by definition (the
        // bootstrap value is the reference) and §3's arrears are 0 at the
        // opening; §5's interception raises rural and retiree cells by I_r/25.
        func localAdd(_ zone: String, _ segment: SegmentId) -> Double {
            guard segment == .rural || segment == .retirees else { return 0 }
            return (inputs.interception[zone] ?? 0) / BalanceConfig.societyInterceptionDivisor
        }

        var segments: [SegmentId: Segment] = [:]
        for segment in SegmentId.allCases {
            let key = segment.rawValue
            let d = distribution[segment] ?? [:]
            var solved = Segment()

            // Corruption index (§2.3): 2·(C_s − 25) + max(0, M − 50)/2 +
            // wealthVisibility/5, ×0.75 (×0.9) while a campaign runs.
            var weightedGovernor = 0.0
            for zone in zones {
                weightedGovernor += (d[zone] ?? 0) * (governorCorruption[zone] ?? BalanceConfig.societyGovernorCorruptionNoBoard)
            }
            solved.governorCorruption = weightedGovernor
            let weights = BalanceConfig.societyCorruptionWeights
            let ministerTerm = ministerCorruption.map { max(0, $0 - BalanceConfig.societyCorruptionMinisterPivot) } ?? 0
            var corruption = (weights["governor"] ?? 2) * (weightedGovernor - BalanceConfig.societyCorruptionPivot)
                + (weights["minister"] ?? 0.5) * ministerTerm
                + (weights["wealth"] ?? 0.2) * Double(game.wealthVisibility)
            if segment != .entrepreneurs { corruption *= campaignFactor }
            solved.corruptionIndex = Self.clamp(corruption, 0, 100)

            // Material grievance.
            let w = BalanceConfig.societyGrievanceWeights[key] ?? [:]
            let jobs = segment == .youth ? (stress["youthJobs"] ?? 0) : (stress["jobs"] ?? 0)
            solved.materialGrievance = (w["food"] ?? 0) * (stress["food"] ?? 0)
                + (w["jobs"] ?? 0) * jobs
                + (w["prices"] ?? 0) * (stress["prices"] ?? 0)
                + (w["inequality"] ?? 0) * (stress["inequality"] ?? 0)
                + (w["welfare"] ?? 0) * (stress["welfare"] ?? 0)
                + (w["corruption"] ?? 0) * solved.corruptionIndex
                + (BalanceConfig.societyStructuralBase[key] ?? 0)
                - (w["growth"] ?? 0) * BalanceConfig.societyGrowthReliefScale * (stress["growth"] ?? 0)

            // Inherited fear and injustice (§2.12), injustice no lower than
            // its memory floor (the Year-99 file is unreassessed).
            solved.fear = BalanceConfig.societyOpeningFear[key] ?? 30
            solved.injustice = max(Self.memoryFloor(segment, year99Active: levers.memoryFloorActive),
                                   BalanceConfig.societyOpeningInjustice[key] ?? 0)

            // Coverage and restricted are the owners' (§3, §5); §2's own
            // components (the benefit watch list, the religious register) are
            // empty at the opening.
            solved.coverage = inputs.coverage[segment] ?? 0
            solved.restricted = Self.clamp((inputs.flaggedShare[segment] ?? 0)
                + (inputs.travelBanShare[segment] ?? 0)
                + (inputs.detainedShare[segment] ?? 0)
                + (inputs.listedShare[segment] ?? 0), 0, 100)
            solved.fearFloor = BalanceConfig.societyFearCoverageFloor * solved.coverage
                + BalanceConfig.societyFearInjusticeFloor * solved.injustice
                + (inputs.creditTerms[segment]?.fear ?? 0)

            // The mass organizations (workers: trade_unions, youth: youth_league).
            let massOrg: (term: Double, factor: Double)
            switch segment {
            case .workers: massOrg = Self.massOrganization(postId: "trade_unions", game: game)
            case .youth: massOrg = Self.massOrganization(postId: "youth_league", game: game)
            default: massOrg = (0, 1)
            }
            solved.massOrgFactor = massOrg.factor
            solved.lawOrgFactor = lawOrgFactors[segment] ?? 1

            var local = 0.0
            for zone in zones {
                local += (d[zone] ?? 0) * localAdd(zone, segment)
            }
            solved.local = local

            // g*_s (§2.3): material + political + levels. No timed terms.
            let credit = inputs.creditTerms[segment] ?? .zero
            let offsets = inputs.targetOffsets[segment] ?? .zero
            let watched = BalanceConfig.societyWatchedGrievance
                * max(0, solved.coverage - BalanceConfig.societyWatchedGrievancePivot)
                * (BalanceConfig.societySophistication[key] ?? 1)
            let raids = segment == .entrepreneurs ? BalanceConfig.societyRaidsGrievance * inputs.regulatoryRaids : 0
            solved.grievanceTerms = [
                ("injustice", BalanceConfig.societyInjusticeGrievanceWeight * solved.injustice),
                ("restricted", BalanceConfig.societyRestrictedGrievanceWeight * solved.restricted),
                ("watched", watched),
                ("law", lawTerms[segment] ?? 0),
                ("massOrg", massOrg.term),
                ("credit", credit.grievance),
                ("raids", raids),
                ("local", local),
                ("offset", offsets.grievance),
            ]
            solved.grievanceTarget = solved.materialGrievance + solved.grievanceTerms.reduce(0) { $0 + $1.value }

            // The equilibrium under §3's standing flows: a flow d a turn
            // holds the stock d × the drift divisor above its target (§2.1).
            solved.standingGrievanceFlow = inputs.standingGrievanceShocks[segment] ?? 0
            solved.grievance = Self.clamp(solved.grievanceTarget
                + BalanceConfig.societyGrievanceDriftDivisor * solved.standingGrievanceFlow, 0, 100)

            // Real support at its target (§2.3).
            solved.realSupport = Self.clamp(100 - solved.grievance + credit.real + offsets.real, 0, 100)

            // Organization: growth over decay (§2.3), both rates floored as
            // the step floors them. §5's standing term enters at the base
            // decay rate, so it moves the equilibrium by its stated size when
            // §3 disrupts nothing. No incidents yet.
            var blackout = 1.0
            for zone in inputs.zoneBlackout.sorted() {
                blackout -= d[zone] ?? 0
            }
            let orgRate = inputs.orgRate[segment] ?? 0
            let disruption = (inputs.disruption[segment] ?? 0) / BalanceConfig.societyOrgDisruptionReference
            let standingRate = max(BalanceConfig.societyOrgDecayFloor, BalanceConfig.societyOrgDecay + orgRate)
            solved.organizationDecayRate = max(BalanceConfig.societyOrgDecayFloor,
                                               BalanceConfig.societyOrgDecay + orgRate + disruption)
            solved.organizationGrowth = BalanceConfig.societyOrgGrowthBase
                * (BalanceConfig.societyChannelCapacity[key] ?? 1)
                * (solved.grievance / 100)
                * massOrg.factor
                * max(0, blackout)
                * solved.lawOrgFactor
            let standingOrg = credit.org * standingRate
            let organization = solved.organizationDecayRate > 0
                ? (solved.organizationGrowth + standingOrg) / solved.organizationDecayRate
                : 100
            solved.organization = Self.clamp(organization, 0, 100)

            // Falsification at its target (§2.3). Nobody is out on the street,
            // so reveal and mobilized are 0; §3's foreign-hack term still counts.
            solved.pressure = pow(max(0, solved.fear) / 100, BalanceConfig.societyFalsificationFearExponent)
                * (BalanceConfig.societyFalsificationCoverageBase
                    + (1 - BalanceConfig.societyFalsificationCoverageBase) * solved.coverage / 100)
                * (inputs.falsificationPressureMult[segment] ?? 1)
            solved.falsificationTarget = BalanceConfig.societyFalsificationScale * (100 - solved.realSupport) * solved.pressure
                + credit.expressed
            let revealed = min(1, max(0, inputs.revealBoost[segment] ?? 0))
            solved.masking = max(0, 1 - solved.restricted / 100) * (1 - revealed)
            solved.falsification = Self.clamp(solved.masking * solved.falsificationTarget, 0,
                                              min(BalanceConfig.societyFalsificationCap, max(0, 100 - solved.realSupport)))
            solved.expressedSupport = solved.realSupport + solved.falsification
            segments[segment] = solved
        }
        self.segments = segments
    }

    // MARK: Inputs read from the game (§2.3)

    /// §2.3's stress indices, clamped 0–100: food, jobs, youthJobs, prices,
    /// inequality, welfare, and growth (−6…8). Corruption is per segment and
    /// solved in `init`. The Dynamics lane's indices, term for term.
    static func stressIndices(game: Game, boardSeated: Bool, welfareLevel: Int, welfareExpectation: Double) -> [String: Double] {
        var indices: [String: Double] = [:]
        let unemployment = Double(game.unemploymentRate)
        indices["food"] = clamp((BalanceConfig.societyStressFoodPivot - Double(game.foodSupply)) * BalanceConfig.societyStressFoodScale, 0, 100)
        indices["jobs"] = clamp((unemployment - BalanceConfig.societyStressJobsPivot) * BalanceConfig.societyStressJobsScale, 0, 100)
        indices["youthJobs"] = clamp((unemployment * BalanceConfig.societyYouthJobsMultiplier + BalanceConfig.societyYouthJobsGlut)
            * BalanceConfig.societyStressJobsScale, 0, 100)
        let shelves = BalanceConfig.societyShelvesWeight * max(0, BalanceConfig.societyShelvesPivot - Double(game.servicesShare))
        indices["prices"] = clamp((Double(game.inflationRate) - BalanceConfig.societyStressPricesPivot) * BalanceConfig.societyStressPricesScale
            + shelves, 0, 100)
        indices["inequality"] = clamp((Double(game.giniCoefficient) - BalanceConfig.societyStressInequalityPivot)
            * BalanceConfig.societyStressInequalityScale, 0, 100)

        var welfare = BalanceConfig.societyWelfareIndexBase
            - BalanceConfig.societyWelfareIndexStep * (Double(welfareLevel) - BalanceConfig.societyWelfareReferenceLevel)
                * financeSkim(game: game, boardSeated: boardSeated)
            + welfareExpectation
        if game.treasury < BalanceConfig.treasuryCrisisThreshold {
            welfare += BalanceConfig.societyWelfareArrearsCrisis
        } else if game.treasury < BalanceConfig.societyWelfareArrearsWarningTreasury {
            welfare += BalanceConfig.societyWelfareArrearsWarning
        }
        indices["welfare"] = clamp(welfare, 0, 100)

        // Growth: gdpIndex against the history entry `societyGrowthLookback`
        // turns back (the oldest while fewer exist); 0 with no history.
        let history = game.gdpHistory
        var growth = 0.0
        if !history.isEmpty {
            let index = max(0, history.count - 1 - BalanceConfig.societyGrowthLookback)
            growth = Double(game.gdpIndex) - Double(history[index])
        }
        indices["growth"] = clamp(growth, BalanceConfig.societyGrowthIndexMin, BalanceConfig.societyGrowthIndexMax)
        return indices
    }

    /// k_fin: the Finance minister's skim on delivered relief (§2.3),
    /// clamp(1 − 0.15·(leak − 100)/100, 0.85, 1.15). Neutral (1) with no
    /// board seated, as the step reads it.
    static func financeSkim(game: Game, boardSeated: Bool) -> Double {
        guard boardSeated else { return 1 }
        let leak = Double(MinistryEconomy.financeLeakPercent(in: game))
        let raw = 1 - BalanceConfig.societyFinanceSkimWeight * (leak - 100) / 100
        return clamp(raw, BalanceConfig.societyFinanceSkimMin, BalanceConfig.societyFinanceSkimMax)
    }

    /// The first secretary's corruption for a zone: the seated governor's,
    /// else 55 for a vacant committee with a board seated, else 40.
    static func governorCorruption(regionId: String, game: Game, boardSeated: Bool) -> Double {
        if let region = game.regions.first(where: { $0.regionId == regionId }), let governor = region.governor {
            return Double(governor.corruption)
        }
        return boardSeated ? BalanceConfig.societyGovernorCorruptionVacant : BalanceConfig.societyGovernorCorruptionNoBoard
    }

    /// M: the mean `personalityCorrupt` of the seated Government post
    /// holders, in catalog order; nil when none sits (the term then vanishes).
    static func ministerCorruption(game: Game) -> Double? {
        var total = 0.0
        var count = 0.0
        for post in NomenklaturaCatalog.posts(in: .government) {
            guard let holder = NomenklaturaService.shared.holder(of: post.id, in: game) else { continue }
            total += Double(holder.personalityCorrupt)
            count += 1
        }
        return count > 0 ? total / count : nil
    }

    /// ×0.75 on every segment but entrepreneurs while an anti-corruption
    /// campaign runs; ×0.9 instead when the Party Control chairman's own
    /// corruption is above 60 (§2.3). 1 when none runs.
    static func campaignFactor(game: Game) -> Double {
        guard game.activeAntiCorruptionCampaign?.isActive ?? false else { return 1 }
        let weights = BalanceConfig.societyCorruptionWeights
        let chair = NomenklaturaService.shared.holder(of: "party_control", in: game)
        if (chair?.personalityCorrupt ?? 0) > BalanceConfig.societyCorruptChairThreshold {
            return weights["campaignCorruptChair"] ?? 0.9
        }
        return weights["campaign"] ?? 0.75
    }

    /// §2.3's hook on `trade_unions` and `youth_league`: a capable, clean
    /// holder channels grievance (−2, growth ×0.8); a corrupt one feeds it
    /// (+3, ×1.2); a vacancy (+1, ×1.1); no board, or any other holder, 0 and ×1.
    static func massOrganization(postId: String, game: Game) -> (term: Double, factor: Double) {
        let terms = BalanceConfig.societyMassOrgTerms
        let factors = BalanceConfig.societyMassOrgFactors
        switch MinistryEconomy.occupancy(of: postId, in: game) {
        case .noBoard:
            return (0, 1)
        case .vacant:
            return (terms["vacant"] ?? 1, factors["vacant"] ?? 1.1)
        case .held(let holder):
            if holder.personalityCompetent >= BalanceConfig.societyMassOrgCompetence
                && holder.personalityCorrupt <= BalanceConfig.societyMassOrgCleanCorruption {
                return (terms["capable"] ?? -2, factors["capable"] ?? 0.8)
            }
            if holder.personalityCorrupt > BalanceConfig.societyMassOrgCorruptCorruption {
                return (terms["corrupt"] ?? 3, factors["corrupt"] ?? 1.2)
            }
            return (0, 1)
        }
    }

    /// The two society laws' per-segment terms in their current states
    /// (`assembly_rights`, `religious_tolerance`; §2.9), from a law id →
    /// `LawState.rawValue` → segment table, laws in sorted order. A game
    /// without the law reads its default.
    static func lawTerms(_ table: [String: [String: [String: Double]]], game: Game,
                         combine: (Double, Double) -> Double, neutral: Double) -> [SegmentId: Double] {
        var terms: [SegmentId: Double] = [:]
        for lawId in table.keys.sorted() {
            let state = game.law(withId: lawId)?.lawCurrentState ?? .defaultState
            guard let bySegment = table[lawId]?[state.rawValue] else { continue }
            for segment in SegmentId.allCases {
                if let value = bySegment[segment.rawValue] {
                    terms[segment] = combine(terms[segment] ?? neutral, value)
                }
            }
        }
        return terms
    }

    /// The injustice memory floor: the Removal of Year 35 always, the Year-99
    /// file while it is unreassessed (the Dynamics lane's two tables: every
    /// floor while active, the permanent ones after the reassessment).
    static func memoryFloor(_ segment: SegmentId, year99Active: Bool) -> Double {
        let floors = year99Active ? BalanceConfig.societyMemoryFloors : BalanceConfig.societyMemoryFloorsPermanent
        return floors[segment.rawValue] ?? 0
    }

    /// The two society laws' grievance terms as a law id → `LawState.rawValue`
    /// → segment table, built from the Dynamics lane's tables
    /// (`societyAssemblyLawGrievance`, and `societyReligiousLawTerm` for the
    /// periphery) so the opening and the per-turn step read one number.
    static var lawGrievanceTable: [String: [String: [String: Double]]] {
        [
            "assembly_rights": BalanceConfig.societyAssemblyLawGrievance,
            "religious_tolerance": BalanceConfig.societyReligiousLawTerm.mapValues { [SegmentId.periphery.rawValue: $0] },
        ]
    }

    // MARK: Helpers

    static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        max(low, min(high, value))
    }

    /// "+3", "−2", "0" for a bias shown in words (the Instruments lane's style).
    static func signedWhole(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        if rounded > 0 { return "+\(rounded)" }
        if rounded < 0 { return "−\(-rounded)" }
        return "0"
    }

    // MARK: Calibration reference (§2.12)

    /// §2.12's table: real, expressed, grievance, organization, θ. Reference
    /// for the report only; nothing in the state is seeded from it.
    static let designTable: [SegmentId: (real: Double, expressed: Double, grievance: Double, organization: Double, theta: Double)] = [
        .urbanMiddle: (43.8, 59.9, 55, 27.3, 29.8),
        .workers: (41.9, 56.7, 58, 34.0, 24.5),
        .rural: (44.2, 55.8, 56, 24.8, 28.8),
        .youth: (33.9, 51.6, 65, 33.8, 21.0),
        .entrepreneurs: (52.1, 63.4, 46, 24.2, 37.3),
        .retirees: (56.1, 67.8, 45, 15.4, 36.4),
        .periphery: (20.3, 39.7, 78, 30.7, 31.3),
    ]
}
