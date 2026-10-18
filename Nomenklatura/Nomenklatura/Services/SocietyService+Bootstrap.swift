//
//  SocietyService+Bootstrap.swift
//  Nomenklatura
//
//  P1 lane: Bootstrap (design §2.12 starting state, §2.10 "One model",
//  §8.2.7 bootstrap order). Owns the opening state: grievance, real
//  support, organization and falsification solved at their equilibria for
//  the opening inputs (closed form, no game.rng), fear and injustice
//  inherited above theirs, the anchors L0/E0/R0/G0 that keep every region's
//  loyalty, effort and instability term where they are today, the public
//  number (the rounded national expressed support, §9.1 #8), and the
//  inherited Year 103 survey that §7.5 shows on turn 1. Also the lazy seed
//  for a bare Game with no regions: a single pseudo-region carrying the
//  national shares.
//
//  The equilibria are §2.3's formulas with their per-turn drift removed, so
//  the state seeded here is the fixed point the Dynamics lane's step holds
//  with the inputs frozen, given the inherited fear and injustice (which
//  then depreciate toward their floors, as §2.3 intends). At the design's
//  default values these formulas do not reach §2.12's table; the
//  calibration report and a verified retune are in LANE-NOTES.md. §4's
//  offsets, multipliers and organization rate, §3's disruption and
//  standing flows and §5's terms are read from
//  `SocietyInputs` and never recomputed (rulings R3, R4); credibility is §4's
//  and is not stored (R1). Every input the game itself supplies (food,
//  unemployment, inflation, Gini, the services share, the treasury, growth,
//  the first secretaries' and ministers' corruption, the mass
//  organizations, the laws) is read from the live game, not assumed.
//
//  MERGE NOTE. `SocietyOpeningModel` duplicates, for the opening only, the
//  stress indices, the grievance target, the organization and falsification
//  equilibria and the cell deviations of the Dynamics lane, the threshold,
//  surprise, tipping-point, outlook and estimate arithmetic of the Cascade
//  lane, the survey band of the Instruments lane and the regional aggregate
//  of the Ledgers lane. The tunables it reads carry the owners' names, so
//  deleting the copies in BalanceConfig+SocietyBootstrap.swift makes both
//  read one number. LANE-NOTES.md lists each formula the merge must
//  reconcile, the calibration report against §2.12, and the one-line swap
//  of the anchors onto the Ledgers lane's `regionalAnchorValues`.
//

import Foundation

extension SocietyService {

    /// The pseudo-region a game with no regions gets.
    static let pseudoRegionId = "zone_1"

    /// Year 104's opening state for this game. Draws no RNG. Writes one Game
    /// stat: `popularSupport` becomes the rounded national expressed support
    /// (§2.5's public ledger, §9.1 #8), through `applyStat`.
    func bootstrap(game: Game) -> SocietyState {
        let model = openingModel(game: game)
        var state = SocietyState()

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

        // National (§2.7, §2.8): the public's belief about the gap opens at
        // the true gap; the tipping point is the lower of the national and
        // the capital route; IQ starts at 50; the street is quiet.
        state.informationQuality = BalanceConfig.societyOpeningInformationQuality
        state.gapBelief = model.nationalGap
        state.cascadeRisk = model.cascadeRisk
        state.cascadeRiskEstimate = model.cascadeRiskEstimate
        state.cascadeRiskBand = model.cascadeRiskBand
        state.cascadeOutlook = model.cascadeOutlook
        state.cascadeOutlookEstimate = model.cascadeOutlookEstimate
        state.tippingPoint = model.tippingPoint
        state.stage = .quiet
        state.uprisingTurns = 0
        state.holdsInRow = 0

        // The public number (§2.5, §9.1 #8): society is its one writer from
        // now on; the anchor sector morale reads; no shock to fade.
        let publicNumber = max(0, min(100, Int(model.nationalExpressed.rounded())))
        let publicChange = publicNumber - game.popularSupport
        if publicChange != 0 {
            game.applyStat("popularSupport", change: publicChange)
        }
        state.popularSupport0 = game.popularSupport
        state.lastPublicWritten = game.popularSupport
        state.publicShock = 0

        // Regional anchors (§2.5), regions in sorted order: loyalty as the
        // region stands; expressed, real and grievance over the region's mix
        // with its cells' deviations, so popularLoyalty, effort and the
        // instability term equal today's values in every region. A bare game
        // anchors its pseudo-region to the public number and the national
        // shares. All cells, local repression and pent stocks start at 0.
        let emptyCells = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0.rawValue, 0.0) })
        for zone in model.zones {
            let loyalty = game.regions.first(where: { $0.regionId == zone })?.popularLoyalty ?? game.popularSupport
            let anchors = openingAnchorValues(state, model: model, regionId: zone)
            state.L0[zone] = Double(loyalty)
            state.E0[zone] = anchors.expressed
            state.R0[zone] = anchors.real
            state.G0[zone] = anchors.grievance
            state.lastLoyaltyWritten[zone] = loyalty
            state.effort[zone] = Double(loyalty)
            state.regionShock[zone] = 0
            state.regionRepression[zone] = 0
            state.pent[zone] = 0
            state.cells[zone] = emptyCells
        }

        // Levers (§2.12): `SocietyState()`'s defaults are the opening —
        // welfare 2, no targeted benefits, Year 99 unreassessed (memory
        // floors active), Portal responsiveness 1, equal hearing off,
        // protest learning 5, no threshold shifts, no timed terms, an empty
        // periphery file meter, an empty stat carry.

        // The inherited Year 103 survey §7.5 shows on turn 1 (§2.10): each
        // segment's bootstrap real support plus the survey bias, its 90%
        // band widened for staleness, dated turn 0. Not entered in
        // `surveyTurns`, so the cooldown and IQ*'s survey bonus ignore it,
        // and never valid this turn.
        for segment in SegmentId.allCases {
            guard let reading = model.inheritedSurvey[segment] else { continue }
            state.readings.append(SocietyReading(
                turn: 0,
                instrument: .survey,
                field: .realSupport,
                segment: segment.rawValue,
                regionId: nil,
                value: reading.value,
                halfWidth: reading.halfWidth,
                biasNote: SocietyOpeningModel.inheritedSurveyNote
            ))
        }

        return state
    }

    /// The closed-form opening for this game and the current inputs: what
    /// `bootstrap` seeds, laid out term by term for the calibration report
    /// and the tests. Pure: no RNG, no writes.
    func openingModel(game: Game) -> SocietyOpeningModel {
        SocietyOpeningModel(game: game, inputs: buildInputs(game: game))
    }

    /// E0/R0/G0 for a region from the seeded segment fields and the model's
    /// cell deviations (§2.3's last paragraph). MERGE: replace the body with
    /// the Ledgers lane's `regionalAnchorValues(state, regionId:game:)` so
    /// the anchors and the ledger read one function (LANE-NOTES.md).
    private func openingAnchorValues(_ state: SocietyState, model: SocietyOpeningModel,
                                     regionId: String) -> (expressed: Double, real: Double, grievance: Double) {
        let aggregate = model.regionalAggregates(regionId)
        return (aggregate.expressed, aggregate.real, aggregate.grievance)
    }
}

// MARK: - The closed-form opening (§2.3, §2.7, §2.8, §2.12)

/// §2.3's equilibria and §2.7's opening cascade geometry at a game's
/// opening stats and the frozen `SocietyInputs`. Pure arithmetic over the
/// live game: no RNG, no writes, and it never reads `society_state` (it is
/// what seeds it). `calibrationReport()` lays the result beside §2.12.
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
        var threshold: Double = 30
    }

    struct Reading {
        var value: Double
        var halfWidth: Double
    }

    struct RegionalAggregate {
        var expressed: Double
        var real: Double
        var grievance: Double
    }

    static let inheritedSurveyNote = "The inherited Year 103 survey: anonymous, overstates hidden dissent a little (−2); a year old, so its band is wide."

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
    /// d[s][r] as fractions of the segment over this game's zones.
    let distribution: [SegmentId: [String: Double]]
    /// mix[r][s], percent of the zone's people.
    let mix: [String: [SegmentId: Double]]
    /// The first secretaries' corruption by zone (vacant 55, no board 40).
    let governorCorruption: [String: Double]
    /// dev[r][s]: a cell's grievance deviation; Σ_r d·dev = 0 for each segment.
    let deviation: [String: [SegmentId: Double]]
    /// The zone whose mix is the second tipping route (the capital).
    let capitalZone: String?

    let nationalReal: Double
    let nationalExpressed: Double
    let nationalGap: Double
    let nationalGrievance: Double
    let nationalOrganization: Double
    let nationalFear: Double
    let nationalCoverage: Double
    let sigma: Double
    let tippingPointNational: Double
    let tippingPointCapital: Double?
    let tippingPoint: Double
    let cascadeRisk: Double
    let outlookTippingPoint: Double
    let cascadeOutlook: Double
    let cascadeRiskEstimate: Double
    let cascadeRiskBand: Double
    let cascadeOutlookEstimate: Double
    let inheritedSurvey: [SegmentId: Reading]

    // MARK: Solve

    init(game: Game, inputs: SocietyInputs) {
        let zones = SocietyGeography.zones(in: game)
        let isPseudo = game.regions.isEmpty
        self.zones = zones
        self.isPseudoRegion = isPseudo
        self.capitalZone = zones.contains(SocietyService.pseudoRegionId) ? SocietyService.pseudoRegionId : zones.first

        // Geography (§2.2): d[s][r] over the zones the game has, and each
        // zone's mix; the pseudo-region and any zone the geography does not
        // know carry the national shares.
        let nationalMix = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, Double($0.openingShare)) })
        var distribution: [SegmentId: [String: Double]] = [:]
        for segment in SegmentId.allCases {
            distribution[segment] = Self.distribution(segment, zones: zones)
        }
        var mix: [String: [SegmentId: Double]] = [:]
        for zone in zones {
            mix[zone] = isPseudo ? nationalMix : (SocietyGeography.mix[zone] ?? nationalMix)
        }
        self.distribution = distribution
        self.mix = mix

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
        let stress = Self.stressIndices(game: game, welfareLevel: levers.welfareLevel,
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
            var corruption = (weights["governor"] ?? 2) * (weightedGovernor - BalanceConfig.societyCorruptionPivot)
                + (weights["minister"] ?? 0.5) * max(0, (ministerCorruption ?? 50) - 50)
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

            // Organization: growth over decay (§2.3). §5's standing term
            // enters at the base decay rate, so it moves the equilibrium by
            // its stated size when §3 disrupts nothing. No incidents yet.
            var blackout = 1.0
            for zone in inputs.zoneBlackout.sorted() where zones.contains(zone) {
                blackout -= d[zone] ?? 0
            }
            let orgRate = inputs.orgRate[segment] ?? 0
            let disruption = (inputs.disruption[segment] ?? 0) / BalanceConfig.societyOrgDisruptionReference
            solved.organizationDecayRate = BalanceConfig.societyOrgDecay + orgRate + disruption
            solved.organizationGrowth = BalanceConfig.societyOrgGrowthBase
                * (BalanceConfig.societyChannelCapacity[key] ?? 1)
                * (solved.grievance / 100)
                * massOrg.factor
                * max(0, blackout)
                * solved.lawOrgFactor
            let standingOrg = credit.org * (BalanceConfig.societyOrgDecay + orgRate)
            solved.organization = Self.clamp((solved.organizationGrowth + standingOrg)
                / max(0.005, solved.organizationDecayRate), 0, 100)

            // Falsification at its target (§2.3). Nobody is out on the street,
            // so reveal and mobilized are 0; §3's foreign-hack term still counts.
            solved.pressure = pow(max(0, solved.fear) / 100, BalanceConfig.societyFalsificationFearExponent)
                * (BalanceConfig.societyFalsificationCoverageBase
                    + (1 - BalanceConfig.societyFalsificationCoverageBase) * solved.coverage / 100)
                * (inputs.falsificationPressureMult[segment] ?? 1)
            solved.falsificationTarget = BalanceConfig.societyFalsificationScale * (100 - solved.realSupport) * solved.pressure
                + credit.expressed
            solved.masking = max(0, 1 - solved.restricted / 100) * (1 - min(1, inputs.revealBoost[segment] ?? 0))
            solved.falsification = Self.clamp(solved.masking * solved.falsificationTarget, 0,
                                              min(BalanceConfig.societyFalsificationCap, 100 - solved.realSupport))
            solved.expressedSupport = solved.realSupport + solved.falsification

            // The cascade threshold (§2.7); no shifts at the opening.
            solved.threshold = Self.threshold(segment, fear: solved.fear, organization: solved.organization,
                                              injustice: solved.injustice, cascadeTerm: inputs.cascadeTerm)
            segments[segment] = solved
        }
        self.segments = segments

        // Cells (§2.3): dev[r][s] = role − Σ d·role + 2·w_corr·(gov_r − C_s) +
        // localAdd − local_s, zero on average by construction. The pseudo-
        // region's is 0 for the same reason.
        var deviation: [String: [SegmentId: Double]] = [:]
        let governorWeight = BalanceConfig.societyCorruptionWeights["governor"] ?? 2
        for zone in zones {
            var row: [SegmentId: Double] = [:]
            for segment in SegmentId.allCases {
                let key = segment.rawValue
                let solved = segments[segment] ?? Segment()
                let d = distribution[segment] ?? [:]
                var meanRole = 0.0
                for other in zones {
                    meanRole += (d[other] ?? 0) * (BalanceConfig.societyRoleOffsets[other]?[key] ?? 0)
                }
                let role = (BalanceConfig.societyRoleOffsets[zone]?[key] ?? 0) - meanRole
                let corruptionWeight = BalanceConfig.societyGrievanceWeights[key]?["corruption"] ?? 0
                let corruption = governorWeight * corruptionWeight
                    * ((governorCorruption[zone] ?? BalanceConfig.societyGovernorCorruptionNoBoard) - solved.governorCorruption)
                row[segment] = role + corruption + localAdd(zone, segment) - solved.local
            }
            deviation[zone] = row
        }
        self.deviation = deviation

        // National aggregates (share-weighted).
        func national(_ field: (Segment) -> Double) -> Double {
            var total = 0.0
            for segment in SegmentId.allCases {
                total += Double(segment.openingShare) / 100 * field(segments[segment] ?? Segment())
            }
            return total
        }
        let nationalReal = national { $0.realSupport }
        let nationalExpressed = national { $0.expressedSupport }
        self.nationalReal = nationalReal
        self.nationalExpressed = nationalExpressed
        self.nationalGap = nationalExpressed - nationalReal
        self.nationalGrievance = national { $0.grievance }
        self.nationalOrganization = national { $0.organization }
        self.nationalFear = national { $0.fear }
        self.nationalCoverage = national { $0.coverage }
        let sigma = Self.surprise(nationalReal: nationalReal, gapBelief: nationalExpressed - nationalReal)
        self.sigma = sigma

        // The tipping point (§2.7): the lower of the national route and the
        // capital's, each with its own weights, dissent pools and thresholds.
        let capitalZone = self.capitalZone
        let real = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, (segments[$0] ?? Segment()).realSupport) })
        let theta = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, (segments[$0] ?? Segment()).threshold) })
        let routes = Self.tippingPoints(real: real, thresholds: theta, sigma: sigma,
                                        capitalZone: capitalZone, mix: mix, deviation: deviation)
        self.tippingPointNational = routes.national
        self.tippingPointCapital = routes.capital
        self.tippingPoint = routes.lowest
        self.cascadeRisk = Self.risk(tippingPoint: routes.lowest)

        // The outlook (§2.7): the same search after `societyOutlookTurns`
        // turns in which no fear is renewed — fear decays toward its floor
        // while injustice decays toward its memory floor; nothing else moves
        // (the Cascade lane's `outlookState`).
        var thetaOutlook: [SegmentId: Double] = [:]
        for segment in SegmentId.allCases {
            let solved = segments[segment] ?? Segment()
            let projected = Self.projectWithoutFear(segment, fear: solved.fear, injustice: solved.injustice,
                                                    coverage: solved.coverage, standingFear: inputs.creditTerms[segment]?.fear ?? 0,
                                                    year99Active: levers.memoryFloorActive)
            thetaOutlook[segment] = Self.threshold(segment, fear: projected.fear, organization: solved.organization,
                                                   injustice: projected.injustice, cascadeTerm: inputs.cascadeTerm)
        }
        let outlookRoutes = Self.tippingPoints(real: real, thresholds: thetaOutlook, sigma: sigma,
                                               capitalZone: capitalZone, mix: mix, deviation: deviation)
        self.outlookTippingPoint = outlookRoutes.lowest
        self.cascadeOutlook = Self.risk(tippingPoint: outlookRoutes.lowest)

        // The regime's estimate (§2.7). No survey is valid on turn 0 (the
        // inherited one never is) and the Data Administration has not yet
        // reported, so real support is the truth shaded by the Director's
        // bias with his half-width as the band, and fear and organization
        // the truth (the Cascade lane's fallback). The band is half the
        // spread of recomputing at the band's ends.
        func estimate(_ thresholds: [SegmentId: Double], shift: Double) -> Double {
            var viewed: [SegmentId: Double] = [:]
            for segment in SegmentId.allCases {
                let value = (real[segment] ?? 50) - inputs.assessmentBias + shift * inputs.assessmentHalfWidth
                viewed[segment] = Self.clamp(value, 0, 100)
            }
            let routes = Self.tippingPoints(real: viewed, thresholds: thresholds, sigma: sigma,
                                            capitalZone: capitalZone, mix: mix, deviation: deviation)
            return Self.risk(tippingPoint: routes.lowest)
        }
        self.cascadeRiskEstimate = estimate(theta, shift: 0)
        self.cascadeRiskBand = max(0, (estimate(theta, shift: -1) - estimate(theta, shift: 1)) / 2)
        self.cascadeOutlookEstimate = estimate(thetaOutlook, shift: 0)

        // The inherited Year 103 survey (§2.8, §2.10): real + bias; σ =
        // (2 + fear/25) × 1.3 at the opening's band factor (1.0 at IQ 50),
        // the 90% band ±1.64σ, widened ×1.5 for staleness.
        let bandFactor = BalanceConfig.societyBandFactorBase
            + BalanceConfig.societyBandFactorSlope * (1 - BalanceConfig.societyOpeningInformationQuality / 100)
        var survey: [SegmentId: Reading] = [:]
        for segment in SegmentId.allCases {
            let solved = segments[segment] ?? Segment()
            let sigmaSurvey = (BalanceConfig.societySurveyNoise + solved.fear / BalanceConfig.societySurveyFearDivisor)
                * BalanceConfig.societySurveyDesignEffect * bandFactor
            survey[segment] = Reading(
                value: Self.clamp(solved.realSupport + BalanceConfig.societySurveyBias, 0, 100),
                halfWidth: BalanceConfig.societyReadingBandZ * sigmaSurvey * BalanceConfig.societySurveyInheritedBandFactor
            )
        }
        self.inheritedSurvey = survey
    }

    // MARK: Regional aggregates (§2.3's last paragraph)

    /// regionalExpressed_r = Σ_s mix·(expressed_s − 0.5·dev), regionalReal_r =
    /// Σ_s mix·(real_s − dev), regionalGrievance_r = Σ_s mix·(grievance_s + dev).
    func regionalAggregates(_ zone: String) -> RegionalAggregate {
        let zoneMix = mix[zone] ?? [:]
        let dev = deviation[zone] ?? [:]
        var expressed = 0.0
        var real = 0.0
        var grievance = 0.0
        var weight = 0.0
        for segment in SegmentId.allCases {
            let share = zoneMix[segment] ?? 0
            let solved = segments[segment] ?? Segment()
            let deviationHere = dev[segment] ?? 0
            expressed += share * (solved.expressedSupport - 0.5 * deviationHere)
            real += share * (solved.realSupport - deviationHere)
            grievance += share * (solved.grievance + deviationHere)
            weight += share
        }
        guard weight > 0 else {
            return RegionalAggregate(expressed: nationalExpressed, real: nationalReal, grievance: nationalGrievance)
        }
        return RegionalAggregate(expressed: expressed / weight, real: real / weight, grievance: grievance / weight)
    }

    // MARK: Inputs read from the game (§2.3)

    /// §2.3's stress indices, clamped 0–100: food, jobs, youthJobs, prices,
    /// inequality, welfare, and growth (−6…8). Corruption is per segment and
    /// solved in `init`.
    static func stressIndices(game: Game, welfareLevel: Int, welfareExpectation: Double) -> [String: Double] {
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
            - BalanceConfig.societyWelfareIndexStep * (Double(welfareLevel) - BalanceConfig.societyWelfareReferenceLevel) * financeSkim(game: game)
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
            growth = Double(game.gdpIndex - history[index])
        }
        indices["growth"] = clamp(growth, BalanceConfig.societyGrowthIndexMin, BalanceConfig.societyGrowthIndexMax)
        return indices
    }

    /// k_fin: the Finance minister's skim on delivered relief (§2.3),
    /// clamp(1 − 0.15·(leak − 100)/100, 0.85, 1.15). Neutral (leak 100) with
    /// no board seated, where MinistryEconomy makes every effect neutral.
    static func financeSkim(game: Game) -> Double {
        let leak: Double
        if case .noBoard = MinistryEconomy.occupancy(of: MinistryEconomy.financePostId, in: game) {
            leak = 100
        } else {
            leak = Double(MinistryEconomy.financeLeakPercent(in: game))
        }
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

    /// d[s][r] as fractions over the zones a game has: the design's
    /// geography renormalized over the zones present, so a bare game's
    /// pseudo-region carries the whole segment. Zones the geography does not
    /// know at all share the segment evenly.
    static func distribution(_ segment: SegmentId, zones: [String]) -> [String: Double] {
        let known = SocietyGeography.distribution(segment)
        var raw: [String: Double] = [:]
        var total = 0.0
        for zone in zones {
            let share = known[zone] ?? 0
            raw[zone] = share
            total += share
        }
        guard total > 0 else {
            let even = zones.isEmpty ? 0 : 1.0 / Double(zones.count)
            return Dictionary(uniqueKeysWithValues: zones.map { ($0, even) })
        }
        return raw.mapValues { $0 / total }
    }

    // MARK: Cascade geometry (§2.7)

    /// θ_s = clamp(θ₀ + 0.35·fear − 0.25·org − 0.15·injustice − cascadeTerm/4, 3, 90).
    static func threshold(_ segment: SegmentId, fear: Double, organization: Double, injustice: Double,
                          cascadeTerm: Double) -> Double {
        let theta = (BalanceConfig.societyThresholdBase[segment.rawValue] ?? 27)
            + BalanceConfig.societyThresholdFearWeight * fear
            - BalanceConfig.societyThresholdOrgWeight * organization
            - BalanceConfig.societyThresholdInjusticeWeight * injustice
            - cascadeTerm / max(1, BalanceConfig.societyCascadeTermDivisor)
        return clamp(theta, BalanceConfig.societyCascadeThetaMin, BalanceConfig.societyCascadeThetaMax)
    }

    /// Fear and injustice after `societyOutlookTurns` turns with no fear
    /// renewed: injustice decays toward its memory floor, fear toward its
    /// floor (0.25·coverage + 0.1·injustice + §5's term), rising a quarter
    /// of the gap a turn when below it.
    static func projectWithoutFear(_ segment: SegmentId, fear: Double, injustice: Double, coverage: Double,
                                   standingFear: Double, year99Active: Bool) -> (fear: Double, injustice: Double) {
        let memory = memoryFloor(segment, year99Active: year99Active)
        let decay = BalanceConfig.societyFearDecay[segment.rawValue] ?? 0.06
        var fear = fear
        var injustice = injustice
        for _ in 0..<max(0, BalanceConfig.societyOutlookTurns) {
            injustice = max(memory, injustice * (1 - BalanceConfig.societyInjusticeDecay))
            let floor = BalanceConfig.societyFearCoverageFloor * coverage
                + BalanceConfig.societyFearInjusticeFloor * injustice + standingFear
            if fear > floor {
                fear -= decay * (fear - floor)
            } else {
                fear += (floor - fear) / max(1, BalanceConfig.societyFearRiseDivisor)
            }
        }
        return (clamp(fear, 0, 100), clamp(injustice, 0, 100))
    }

    /// σ, the surprise factor: clamp(pool/(pool − gapBelief), 1, 2.5)^1.5
    /// with pool = 100 − realNat. Where everyone professes loyalty, seeing
    /// dissent tells people more.
    static func surprise(nationalReal: Double, gapBelief: Double) -> Double {
        let pool = 100 - nationalReal
        let denominator = pool - gapBelief
        let ceiling = max(1, BalanceConfig.societySurpriseMax)
        let ratio: Double
        if pool <= 0 {
            ratio = 1
        } else if denominator <= 0 {
            ratio = ceiling
        } else {
            ratio = clamp(pool / denominator, 1, ceiling)
        }
        return pow(ratio, BalanceConfig.societySurpriseExponent)
    }

    /// F(X; θ) = 1 / (1 + e^(−(X − θ)/κ)).
    static func logistic(_ x: Double, threshold: Double) -> Double {
        1 / (1 + exp(-(x - threshold) / max(0.01, BalanceConfig.societyCascadeKappa)))
    }

    /// X*: the smallest X (0.25 steps, up to 60) with G(X) ≥ X, where
    /// G(X) = Σ_s w_s·D_s·(F(σX; θ_s) − F(0; θ_s)); 60 when none is.
    static func tippingPoint(weights: [SegmentId: Double], pools: [SegmentId: Double],
                             thresholds: [SegmentId: Double], sigma: Double) -> Double {
        let step = max(0.01, BalanceConfig.societyCascadeTippingStep)
        let maxX = max(step, BalanceConfig.societyCascadeTippingMax)
        let steps = Int((maxX / step).rounded(.down))
        for i in 1...max(1, steps) {
            let x = Double(i) * step
            var g = 0.0
            for segment in SegmentId.allCases {
                let theta = thresholds[segment] ?? 50
                let gain = logistic(sigma * x, threshold: theta) - logistic(0, threshold: theta)
                g += (weights[segment] ?? 0) * (pools[segment] ?? 0) * max(0, gain)
            }
            if g >= x { return x }
        }
        return maxX
    }

    /// Both routes (§2.7): the national shares with the national dissent
    /// pools, and the capital's mix with its cells' pools D[r][s] =
    /// clamp(100 − real_s + dev[r][s]); the lower is the tipping point,
    /// since either reaches the uprising stage. The cells' θ add
    /// 0.2·regionRepression, which is 0 at the opening.
    static func tippingPoints(real: [SegmentId: Double], thresholds: [SegmentId: Double], sigma: Double,
                              capitalZone: String?, mix: [String: [SegmentId: Double]],
                              deviation: [String: [SegmentId: Double]]) -> (national: Double, capital: Double?, lowest: Double) {
        var nationalWeights: [SegmentId: Double] = [:]
        var nationalPools: [SegmentId: Double] = [:]
        for segment in SegmentId.allCases {
            nationalWeights[segment] = Double(segment.openingShare) / 100
            nationalPools[segment] = clamp(100 - (real[segment] ?? 50), 0, 100)
        }
        let national = tippingPoint(weights: nationalWeights, pools: nationalPools, thresholds: thresholds, sigma: sigma)

        guard let capitalZone, let capitalMix = mix[capitalZone] else {
            return (national, nil, national)
        }
        var capitalWeights: [SegmentId: Double] = [:]
        var capitalPools: [SegmentId: Double] = [:]
        let dev = deviation[capitalZone] ?? [:]
        for segment in SegmentId.allCases {
            capitalWeights[segment] = (capitalMix[segment] ?? 0) / 100
            capitalPools[segment] = clamp(100 - (real[segment] ?? 50) + (dev[segment] ?? 0), 0, 100)
        }
        let capital = tippingPoint(weights: capitalWeights, pools: capitalPools, thresholds: thresholds, sigma: sigma)
        return (national, capital, min(national, capital))
    }

    /// cascadeRisk = clamp(100·(1 − X*/20), 0, 100).
    static func risk(tippingPoint: Double) -> Double {
        clamp(100 * (1 - tippingPoint / max(1, BalanceConfig.societyTippingReference)), 0, 100)
    }

    static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        max(low, min(high, value))
    }

    // MARK: Calibration (§2.12, §8.5)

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

    /// The computed opening beside §2.12 and §8.5's tolerances, as text.
    func calibrationReport() -> String {
        func f(_ value: Double, _ places: Int = 1) -> String { String(format: "%.\(places)f", value) }
        func pad(_ text: String, _ width: Int) -> String { text.padding(toLength: width, withPad: " ", startingAt: 0) }
        var lines: [String] = []
        lines.append("segment        real (tbl)    expr (tbl)    griev (tbl)   org (tbl)      falsif  fear  floor  cov  restr  theta (tbl)   C_s   corrIdx  orgGrowth/decay")
        for segment in SegmentId.allCases {
            let s = segments[segment] ?? Segment()
            let t = Self.designTable[segment] ?? (0, 0, 0, 0, 0)
            lines.append(pad(segment.rawValue, 14) + " "
                + pad("\(f(s.realSupport)) (\(f(t.real)))", 13) + " "
                + pad("\(f(s.expressedSupport)) (\(f(t.expressed)))", 13) + " "
                + pad("\(f(s.grievance)) (\(f(t.grievance, 0)))", 13) + " "
                + pad("\(f(s.organization)) (\(f(t.organization)))", 14) + " "
                + pad(f(s.falsification), 7) + " " + pad(f(s.fear, 0), 5) + " " + pad(f(s.fearFloor), 6) + " "
                + pad(f(s.coverage, 0), 4) + " " + pad(f(s.restricted, 2), 6) + " "
                + pad("\(f(s.threshold)) (\(f(t.theta)))", 13) + " "
                + pad(f(s.governorCorruption), 5) + " " + pad(f(s.corruptionIndex), 8) + " "
                + "\(f(s.organizationGrowth, 2))/\(f(s.organizationDecayRate, 3))")
        }
        lines.append("grievance terms (material, then " + (segments[.workers]?.grievanceTerms.map(\.name).joined(separator: ", ") ?? "") + "; standing flow × 4):")
        for segment in SegmentId.allCases {
            let s = segments[segment] ?? Segment()
            lines.append("  " + pad(segment.rawValue, 14) + " " + f(s.materialGrievance, 2) + " | "
                + s.grievanceTerms.map { f($0.value, 2) }.joined(separator: " ")
                + " | flow \(f(s.standingGrievanceFlow, 2)) → g* \(f(s.grievanceTarget, 2)), g \(f(s.grievance, 2)); pressure \(f(s.pressure, 3)), masking \(f(s.masking, 3))")
        }
        lines.append("national real \(f(nationalReal, 2)) (42.9 ± 0.5)  expressed \(f(nationalExpressed, 2)) (57.1 ± 0.5)  gap \(f(nationalGap, 2)) (14.3)  grievance \(f(nationalGrievance, 2)) (56.7)  org \(f(nationalOrganization, 2)) (28.2)  fear \(f(nationalFear, 2)) (33.6)  coverage \(f(nationalCoverage, 2)) (38.5 ± 1)")
        lines.append("sigma \(f(sigma, 3)) (1.54)  X* national \(f(tippingPointNational, 2)) (13.25)  capital \(tippingPointCapital.map { f($0, 2) } ?? "—") (13.0)  tipping \(f(tippingPoint, 2)) (13)  risk \(f(cascadeRisk)) (35 ± 2)  outlook \(f(cascadeOutlook)) (49; X* \(f(outlookTippingPoint, 2)))  estimate \(f(cascadeRiskEstimate)) ± \(f(cascadeRiskBand))  outlook estimate \(f(cascadeOutlookEstimate))  IQ \(f(BalanceConfig.societyOpeningInformationQuality)) (50 ± 1)")
        lines.append("stress: " + stress.keys.sorted().map { "\($0) \(f(stress[$0] ?? 0))" }.joined(separator: ", ")
            + "; ministers M \(ministerCorruption.map { f($0) } ?? "none"); campaign ×\(f(campaignFactor, 2)); governors "
            + zones.map { "\($0) \(f(governorCorruption[$0] ?? 0, 0))" }.joined(separator: " "))
        if let capitalZone, let dev = deviation[capitalZone] {
            lines.append("dev[\(capitalZone)]: " + SegmentId.allCases.map { "\($0.rawValue) \(f(dev[$0] ?? 0, 2))" }.joined(separator: ", "))
        }
        for zone in zones {
            let aggregate = regionalAggregates(zone)
            lines.append("anchors \(zone): E0 \(f(aggregate.expressed, 2)) R0 \(f(aggregate.real, 2)) G0 \(f(aggregate.grievance, 2))")
        }
        lines.append("inherited survey: " + SegmentId.allCases.map { "\($0.rawValue) \(f(inheritedSurvey[$0]?.value ?? 0)) ± \(f(inheritedSurvey[$0]?.halfWidth ?? 0))" }.joined(separator: ", "))
        lines.append("public number \(Int(nationalExpressed.rounded())) (57)")
        return lines.joined(separator: "\n")
    }
}
