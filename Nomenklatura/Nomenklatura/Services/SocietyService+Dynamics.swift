//
//  SocietyService+Dynamics.swift
//  Nomenklatura
//
//  P1 lane: Dynamics (design §2.3 per-turn dynamics, §2.4 impulses).
//  Owns the segment fields: how impulses and timed terms land, the stress
//  indices, grievance, real support, fear, injustice and restricted,
//  organization, falsification and expressed support, and the 49 regional
//  cells (grievance deviations, dissent pools, the local threshold term).
//  Reads `SocietyInputs` for §3–§6's terms (rulings R3, R4: never
//  recomputed here). Its only Game-stat writes are the periphery arc's
//  standing cost and a concession's eliteLoyalty cost, both through
//  `state.statCarry` and `Game.applyCarried`. Draws no RNG.
//
//  Flows and targets (§2.1). Every impulse, and §3's standing shocks, is a
//  flow into a stock that drifts back toward its target; §4's offsets, §5's
//  terms and the timed terms (R15) are levels inside those targets. §2.3
//  adds a step's impulse flows after each field's drift ("grievance +=
//  (g* − grievance)/4 + impulses"), so a sustained flow d moves the
//  equilibrium by d × the drift divisor. `applyPendingImpulsesAndTerms`
//  therefore lands each act's local and national terms at once and leaves
//  its segment flows in the queue as carriers (source `society.flow.<field>`),
//  which each field update takes after its own drift. Everything stays in
//  `SocietyState`: nothing is held between calls outside it, and a full
//  step leaves the queue empty.
//
//  Ownership settled at the P1 merge. The visible-incident organization
//  bump (+0.3·m/5, last turn's incidents) and quietPreemption's pent
//  +0.25·I_loc are applied here only; the Incidents lane enqueues the
//  impulse and applies neither. One-off IQ effects (`informationShock`,
//  consultation) are applied here only, whole and unclamped: the
//  Instruments lane drifts IQ from the stock the step started with and
//  clamps after, which gives §2.8's "IQ += (IQ* − IQ)/4 + Σ one-offs".
//
//  Cells. dev[r][s] is derived each step and stored beside the cascade's
//  participation as `state.cells[r]["<segment>.dev"]`; every reader goes
//  through `storedCellDeviation(_:regionId:segment:)` (Σ_r d·dev = 0).
//
//  KNOWN DRIVERS (§7.1.6) name what moved a field in words, never with
//  magnitudes: printing the true deltas would leak the truth.
//
//  Two keys outside `society_state` (spine 0.7; candidates for SocietyState
//  fields): `society_economy_anchors` (the decline term's bootstrap values)
//  and `society_grievance_reference` (what grievance has absorbed of each
//  g* term, for the drivers).
//

import Foundation

/// One region × segment cell as §2.3 derives it. `thresholdOffset` is the
/// local deterrence term 0.2·regionRepression_r. The Cascade lane's
/// θ[r][s] already adds it, so a reader never adds both.
struct SocietyCellTerms: Equatable {
    var deviation: Double
    var grievance: Double
    var dissentPool: Double
    var thresholdOffset: Double
}

/// What impulses send into one segment's fields (§2.4), as flows. Fear is
/// before its saturation (1 − fear/100) and falsification before m_s, the
/// way §2.3's formulas apply them.
struct SocietyImpulseFlows: Equatable {
    var grievance: Double = 0
    var fear: Double = 0
    var injustice: Double = 0
    var organization: Double = 0
    var falsification: Double = 0

    mutating func add(_ other: SocietyImpulseFlows) {
        grievance += other.grievance
        fear += other.fear
        injustice += other.injustice
        organization += other.organization
        falsification += other.falsification
    }
}

/// The five fields impulse flows go into, as they wait in the queue
/// between landing and their field update.
private enum DynamicsFlowComponent: String, CaseIterable {
    case grievance
    case fear
    case injustice
    case organization
    case falsification

    var keyPath: WritableKeyPath<SocietyImpulseFlows, Double> {
        switch self {
        case .grievance: return \.grievance
        case .fear: return \.fear
        case .injustice: return \.injustice
        case .organization: return \.organization
        case .falsification: return \.falsification
        }
    }
}

/// One zone's local, non-redistributive causes (§2.3's localAdd).
private struct DynamicsLocalCauses {
    /// Workers: 0.5 per point of industrialCapacity below the anchor.
    var industry: Double = 0
    /// Rural: 0.5 per point of agriculturalOutput below the anchor.
    var farms: Double = 0
    /// Rural and retirees: §5's interception I_r/25.
    var interception: Double = 0

    func value(for segment: SegmentId) -> Double {
        switch segment {
        case .workers: return industry
        case .rural: return farms + interception
        case .retirees: return interception
        default: return 0
        }
    }
}

/// The parts of one cell's deviation, for the drivers.
private struct DynamicsCellParts {
    var role: Double
    var governor: Double
    var local: Double
    var deviation: Double { role + governor + local }
}

/// One term of g*, with the words a KNOWN DRIVERS line uses when it pushes
/// grievance up and when it eases it.
private struct DynamicsGrievanceTerm {
    var key: String
    var value: Double
    var rising: String
    var easing: String
}

extension SocietyService {

    /// `game.variables` key for each region's economic anchors (the decline
    /// term's reference): regionId → {industrialCapacity, agriculturalOutput}.
    static let economyAnchorsKey = "society_economy_anchors"

    /// `game.variables` key for what grievance has absorbed of each g* term:
    /// segment → term → level. It follows each term with grievance's own lag,
    /// so (term − absorbed)/4 is exactly that term's share of a turn's drift.
    static let grievanceReferenceKey = "society_grievance_reference"

    /// Suffix of the deviation stored beside a cell's participation.
    private static let dynamicsDeviationSuffix = ".dev"

    /// Source prefix of the flow carriers `applyPendingImpulsesAndTerms`
    /// leaves in the queue for the field updates. Reserved: no tool uses it.
    private static let dynamicsFlowSourcePrefix = "society.flow."

    /// §2.8's IQ range (`societyIQMin`…`societyIQMax`, the Instruments
    /// group's), for an impulse landed outside the step.
    private static var dynamicsIQRange: ClosedRange<Double> {
        BalanceConfig.societyIQMin...max(BalanceConfig.societyIQMin, BalanceConfig.societyIQMax)
    }

    // MARK: - 1. Impulses and timed terms (§2.3, §2.4)

    /// Drop timed terms whose `untilTurn` has passed, fade the stocks this
    /// turn's acts renew, apply every queued impulse through §2.4's table
    /// (reach by region, segment weights, the tool reaction row, bystander
    /// terms, the periphery's standing and file meter), feed
    /// `protestLearning` from concessions (§2.9), and replace the queue with
    /// the segment flows the field updates add after their drift.
    /// Impulses apply in queue order; segments in `SegmentId.allCases` order.
    func applyPendingImpulsesAndTerms(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        let turn = game.turnNumber
        state.timedTerms = state.timedTerms.filter { $0.value.untilTurn >= turn }

        // Stocks fade before this turn's acts renew them, so an act's
        // addition lands whole: local deterrence 15% a turn ("+I_loc per
        // visible repression, decays 15%"), §2's own lists 10% (a benefit's
        // +0.3 watch list a turn settles at 3, the register's "+2 once" is
        // 2). The pent stock's 10% is the Incidents lane's, after the draws.
        dynDecayRegionRepression(&state)
        dynDecayLists(&state)

        let queue = state.pendingImpulses
        state.pendingImpulses.removeAll()
        var flows: [SegmentId: SocietyImpulseFlows] = [:]
        var concessions = 0
        for impulse in queue {
            if let component = dynFlowComponent(of: impulse) {
                // Flows a partial step carried and no field update took:
                // they enter with this step's.
                for segment in SegmentId.allCases {
                    guard let value = impulse.segmentWeights[segment.rawValue] else { continue }
                    flows[segment, default: SocietyImpulseFlows()][keyPath: component.keyPath] += value * impulse.intensity
                }
                continue
            }
            let landed = dynLand(impulse, in: &state, inputs: inputs, game: game, beforeIQDrift: true)
            for segment in SegmentId.allCases {
                if let flow = landed[segment] {
                    flows[segment, default: SocietyImpulseFlows()].add(flow)
                }
            }
            if impulse.kind == .concession { concessions += 1 }
        }
        // The segment flows enter after each field's drift (§2.3).
        state.pendingImpulses.append(contentsOf: dynFlowCarriers(flows))

        // Protest learning (§2.9, ruling R2), computed here only:
        // PL ← clamp(PL·0.95 + 3·concessions + 0.5·max(0, r − 1), 0, 100).
        // Answering teaches that pressure works.
        let answering = Double(max(0, state.portalResponsiveness - 1))
        let learned = state.protestLearning * (1 - BalanceConfig.societyProtestLearningDecay)
            + BalanceConfig.societyProtestLearningPerConcession * Double(concessions)
            + BalanceConfig.societyPortalLearning * answering
        state.protestLearning = dynClamp(learned)
    }

    /// Land one impulse in full now, through §2.4's table: its local and
    /// national terms and its segment flows, with no drift around them.
    /// For SocietyService's own callers that resolve an act outside the
    /// step's field updates, and for its tests; every other service acts
    /// on society only through `enqueue` and `setTimedTerm` (§2.1's two
    /// doors). A concession landed here does not count toward a step's
    /// `protestLearning`. The caller saves `state` (its `statCarry` included).
    /// Returns true for a concession.
    @discardableResult
    func landImpulse(_ impulse: SocietyImpulse, in state: inout SocietyState, inputs: SocietyInputs, game: Game) -> Bool {
        let flows = dynLand(impulse, in: &state, inputs: inputs, game: game, beforeIQDrift: false)
        let participation = dynSegmentParticipation(state, zones: SocietyGeography.zones(in: game))
        let reveal = dynReveal(state, participation: participation)
        for segment in SegmentId.allCases {
            guard let flow = flows[segment] else { continue }
            var fields = state[segment]
            fields.grievance = dynClamp(fields.grievance + flow.grievance)
            fields.fear = dynClamp(fields.fear + flow.fear * (1 - fields.fear / 100))
            let floor = dynMemoryFloor(for: segment, state: state)
            fields.injustice = dynClamp(max(min(fields.injustice, floor), fields.injustice + flow.injustice))
            fields.organization = dynClamp(fields.organization + flow.organization)
            if flow.falsification != 0 {
                let m = dynMasking(for: segment, fields: fields, inputs: inputs, reveal: reveal, participation: participation)
                let falsification = dynClampFalsification(fields.falsification + m * flow.falsification, real: fields.realSupport)
                fields.expressedSupport = fields.realSupport + falsification
            }
            state[segment] = fields
        }
        return impulse.kind == .concession
    }

    /// §2.4's table for one impulse: applies the local and national terms
    /// (lists, local deterrence, the pent stock, threshold shifts, the elite
    /// and standing carries, IQ, the periphery's file meter) and returns the
    /// segment flows, targets and bystanders alike. `beforeIQDrift` is true
    /// inside the step, where the Instruments lane's IQ drift follows.
    private func dynLand(_ impulse: SocietyImpulse, in state: inout SocietyState, inputs: SocietyInputs,
                         game: Game, beforeIQDrift: Bool) -> [SegmentId: SocietyImpulseFlows] {
        let kind = impulse.kind
        let effects = BalanceConfig.societyImpulseEffects[kind.rawValue] ?? [:]
        let reaction = BalanceConfig.societyToolReactions[impulse.source] ?? [:]
        // A reaction row can scale the kind's own target effects (0 keeps
        // only the row's own terms, as for the show trial's martyr).
        let ownEffects = reaction["effects"] ?? 1
        let zones = SocietyGeography.zones(in: game)
        let turn = game.turnNumber
        // A bare game runs on one pseudo-region carrying the whole nation,
        // so a regional act lands there in full.
        let regionId: String? = impulse.regionId.map { game.regions.isEmpty ? Self.pseudoRegionId : $0 }

        // Intensity is local: I_s = I_loc × weight × reach, reach = d for a
        // quiet act, d + (1 − d)·0.3·(1 − spreadCut) for a visible one, 1 for
        // a national act. Mobilizing news always carries as news.
        let spreadCut = min(1, max(0, BalanceConfig.societySpreadCutPerDelete * inputs.deleteRate))
        let carriesAsNews = impulse.visible || kind == .mobilizingNews
        var intensities: [SegmentId: Double] = [:]
        for segment in SegmentId.allCases {
            guard let weight = impulse.segmentWeights[segment.rawValue], weight > 0 else { continue }
            var reach = 1.0
            if let regionId {
                let d = dynZoneShares(of: segment, zones: zones)[regionId] ?? 0
                reach = carriesAsNews ? d + (1 - d) * BalanceConfig.societyNewsReach * (1 - spreadCut) : d
            }
            let value = impulse.intensity * weight * reach
            if value != 0 { intensities[segment] = value }
        }
        // The I of the act's national terms (θ, the elite, consultation's IQ,
        // bystanders): its largest segment intensity I_s, so a regional act
        // weighs by how far it carried. §2.4 does not say which I these
        // terms read for a regional act; this reading is recorded for a
        // ruling in docs/plans/lanes/p1-integration.md.
        let headline = SegmentId.allCases.compactMap { intensities[$0] }.max { abs($0) < abs($1) } ?? 0

        let useGains = (effects["useGains"] ?? 0) > 0
        let place = regionId.flatMap { dynRegionName($0, game: game) }
        var flows: [SegmentId: SocietyImpulseFlows] = [:]

        // Targets.
        for segment in SegmentId.allCases {
            guard let intensity = intensities[segment] else { continue }
            let key = segment.rawValue
            let own = ownEffects * intensity
            var flow = SocietyImpulseFlows()
            if let c = effects["fear"] {
                flow.fear = c * own * (useGains ? (BalanceConfig.societyFearGain[key] ?? 1) : 1)
            }
            if let c = effects["injustice"] {
                flow.injustice = c * own
                    * (useGains ? (BalanceConfig.societyInjusticeGain[key] ?? 1) : 1)
                    * (reaction["injusticeMult.\(key)"] ?? 1)
            }
            // The tool's own injustice: a flat amount per use, or per unit of I_s.
            flow.injustice += (reaction["injusticeAdd"] ?? 0) + (reaction["injusticePerI"] ?? 0) * intensity
            if let c = effects["grievance"] { flow.grievance = c * own }
            if let c = effects["org"] { flow.organization = c * own }
            if let c = effects["falsification"] { flow.falsification = c * own }
            if let c = effects["list"], own != 0 {
                dynAdjustList(for: segment, by: c * own, source: impulse.source, state: &state)
            }
            flows[segment] = flow
            if let words = dynImpulseWords(kind, intensity: intensity, place: place) {
                recordDriver(&state, field: dynDriverField(for: kind), segment: segment, text: words, game: game)
            }
        }

        // Bystanders (visible repression): the rest of society sees it.
        let bystanderFear = effects["bystanderFear"] ?? 0
        let bystanderInjustice = effects["bystanderInjustice"] ?? 0
        let bystanderFalsification = effects["bystanderFalsification"] ?? 0
        if bystanderFear != 0 || bystanderInjustice != 0 || bystanderFalsification != 0,
           let seen = intensities.values.max(), seen > 0 {
            for segment in SegmentId.allCases where intensities[segment] == nil {
                var flow = SocietyImpulseFlows()
                flow.fear = bystanderFear * seen
                flow.injustice = bystanderInjustice * seen
                flow.falsification = bystanderFalsification * seen
                flows[segment] = flow
            }
        }

        // Local terms, at I_loc.
        if let c = effects["regionRepression"] {
            // Local deterrence through θ; a national act deters everywhere.
            for zone in regionId.map({ [$0] }) ?? zones {
                state.regionRepression[zone, default: 0] += c * impulse.intensity
            }
            // P2: §3 records 0.05·I_loc thousand held (SurveillanceService).
        }
        if let c = effects["pent"], let regionId {
            // What the region heard about and nobody could post (§2.6). This
            // row is the only writer of a preemption's pent (the Incidents
            // lane enqueues the impulse). It lands at the start of the next
            // step, before the draws, which so see it whole, as they see a
            // suppressed incident's; the stock's 10% decay is the Incidents
            // lane's, after the draws.
            state.pent[regionId, default: 0] += c * impulse.intensity
            // P2: SurveillanceService.absorbPreemption(0.2·I thousand organizers):
            // they enter next turn's disruption, fear and detainedShare. The IQ
            // cost is the −0.3-per-preemption term in IQ* (§2.8), not a one-off.
        }

        // National terms.
        if let c = effects["thresholdShift"] {
            // Concessions teach that protest works (ruling R22): each conceded
            // segment's threshold falls by c·I_s for `thresholdTurns`, from
            // `thresholdDelay` turns after the act lands, once the crowd it
            // answered has gone home. The segments that won nothing learn nothing.
            // A source's reaction row can cap the lesson (`thresholdCap`, in θ points).
            let turns = max(1, Int(effects["thresholdTurns"] ?? 4))
            let from = turn + max(0, Int(effects["thresholdDelay"] ?? 0))
            let cap = reaction["thresholdCap"].map(abs)
            for segment in SegmentId.allCases {
                guard let intensity = intensities[segment], intensity != 0 else { continue }
                var amount = c * intensity
                if let cap { amount = max(-cap, min(cap, amount)) }
                state.thresholdShifts.append(ThresholdShift(segment: segment.rawValue, amount: amount,
                                                            untilTurn: from + turns - 1,
                                                            fromTurn: from > turn ? from : nil))
            }
        }
        if let c = effects["eliteLoyalty"], headline != 0 {
            game.applyCarried(c * headline, to: "eliteLoyalty", carry: &state.statCarry)
        }
        if let c = effects["iq"] {
            // The one-off IQ effects §2.8 adds to the stock: an information
            // shock's I is national; consultation's +0.1·I reads the headline.
            let base = kind == .informationShock ? impulse.intensity : headline
            if base != 0 {
                if beforeIQDrift {
                    // §2.8: IQ += (IQ* − IQ)/4 + Σ one-offs. The Instruments
                    // lane's update later in the step takes the drift from
                    // the stock the step started with (the saved state) and
                    // clamps 5–95 after it, so the one-off lands whole and
                    // unclamped here: a clamp now would cut a shock near the
                    // bounds that the drift would have brought back inside.
                    state.informationQuality += c * base
                } else {
                    let range = Self.dynamicsIQRange
                    state.informationQuality = min(range.upperBound, max(range.lowerBound, state.informationQuality + c * base))
                }
            }
        }

        // The periphery arc (§2.2, spine 0.9): its costs are built into §2's
        // own math. Coercive: repression, preemption, wrongful detention, and
        // an intimidation fearShock (§3.7's sweeps, inspections and lockdowns
        // arrive as fearShock, §2.4's last row).
        let coercive: Set<SocietyImpulseKind> = [.visibleRepression, .quietPreemption, .wrongfulDetention, .fearShock]
        if let onPeriphery = intensities[.periphery], onPeriphery > 0 {
            if coercive.contains(kind) {
                game.applyCarried(-BalanceConfig.societyPeripheryStandingCost * onPeriphery,
                                  to: "internationalStanding", carry: &state.statCarry)
                // P5: TechFirmService diasporaMobilization += societyPeripheryDiasporaCost × I (§6.6).
            }
            if coercive.contains(kind) || kind == .restriction {
                state.peripheryFileMeter += onPeriphery
                var files = 0
                while state.peripheryFileMeter >= BalanceConfig.societyVictimFileMeter {
                    state.peripheryFileMeter -= BalanceConfig.societyVictimFileMeter
                    files += 1
                }
                if files > 0 {
                    // P7: queue a victim's file for CaseFileView (§7.1.6); at most
                    // one periphery file reaches the Desk a turn across sources
                    // (ruling R11), in priority §3 → §6 → §5 → this meter.
                    recordDriver(&state, field: .restricted, segment: .periphery,
                                 text: "a victim's file from the March", game: game)
                }
            }
        }

        return flows
    }

    // MARK: - 2. Stress indices (§2.3)

    /// §2.3's stress indices (food, jobs, youthJobs, prices, inequality,
    /// welfare, corruption per segment, growth), clamped 0–100 (growth
    /// −6…8), keyed by name (corruption as "corruption.<segment>").
    func stressIndices(game: Game) -> [String: Double] {
        let saved = state(in: game)
        return dynStressIndices(game: game, welfareLevel: saved.welfareLevel, welfareExpectation: saved.welfareExpectation)
    }

    /// The indices for given welfare settings, so the step reads its working
    /// copy's welfare level and expectation rather than the saved ones.
    private func dynStressIndices(game: Game, welfareLevel: Int, welfareExpectation: Double) -> [String: Double] {
        var indices: [String: Double] = [:]
        let unemployment = Double(game.unemploymentRate)
        indices["food"] = dynClamp((BalanceConfig.societyStressFoodPivot - Double(game.foodSupply)) * BalanceConfig.societyStressFoodScale)
        indices["jobs"] = dynClamp((unemployment - BalanceConfig.societyStressJobsPivot) * BalanceConfig.societyStressJobsScale)
        indices["youthJobs"] = dynClamp((unemployment * BalanceConfig.societyYouthJobsMultiplier + BalanceConfig.societyYouthJobsGlut) * BalanceConfig.societyStressJobsScale)
        let shelves = BalanceConfig.societyShelvesWeight * max(0, BalanceConfig.societyShelvesPivot - Double(game.servicesShare))
        indices["prices"] = dynClamp((Double(game.inflationRate) - BalanceConfig.societyStressPricesPivot) * BalanceConfig.societyStressPricesScale + shelves)
        indices["inequality"] = dynClamp((Double(game.giniCoefficient) - BalanceConfig.societyStressInequalityPivot) * BalanceConfig.societyStressInequalityScale)
        indices["welfare"] = dynWelfareIndex(game: game, welfareLevel: welfareLevel, welfareExpectation: welfareExpectation)
        indices["growth"] = dynGrowthIndex(game: game)
        let corruption = dynCorruptionIndices(game: game)
        for segment in SegmentId.allCases {
            indices["corruption.\(segment.rawValue)"] = corruption[segment] ?? 0
        }
        return indices
    }

    /// 30 − 10·(welfare level − 2)·k_fin + welfareExpectation, +25 in a
    /// treasury crisis, +10 under strain (arrears).
    private func dynWelfareIndex(game: Game, welfareLevel: Int, welfareExpectation: Double) -> Double {
        var index = BalanceConfig.societyWelfareIndexBase
            - BalanceConfig.societyWelfareIndexStep
                * (Double(welfareLevel) - BalanceConfig.societyWelfareReferenceLevel)
                * dynFinanceSkim(game: game)
            + welfareExpectation
        if game.treasury < BalanceConfig.treasuryCrisisThreshold {
            index += BalanceConfig.societyWelfareArrearsCrisis
        } else if game.treasury < BalanceConfig.societyWelfareArrearsWarningTreasury {
            index += BalanceConfig.societyWelfareArrearsWarning
        }
        return dynClamp(index)
    }

    /// k_fin = clamp(1 − 0.15·(financeLeakPercent − 100)/100, 0.85, 1.15):
    /// the Finance minister's skim on delivered relief; neutral with no board.
    private func dynFinanceSkim(game: Game) -> Double {
        guard NomenklaturaService.shared.board(in: game) != nil else { return 1 }
        let leak = Double(MinistryEconomy.financeLeakPercent(in: game))
        let raw = 1 - BalanceConfig.societyFinanceSkimWeight * (leak - 100) / 100
        return min(BalanceConfig.societyFinanceSkimMax, max(BalanceConfig.societyFinanceSkimMin, raw))
    }

    /// gdpIndex − the gdpHistory entry `societyGrowthLookback` turns back
    /// (the oldest while fewer exist), clamped −6…8; 0 with no history.
    private func dynGrowthIndex(game: Game) -> Double {
        let history = game.gdpHistory
        guard !history.isEmpty else { return 0 }
        let index = max(0, history.count - 1 - BalanceConfig.societyGrowthLookback)
        let growth = Double(game.gdpIndex) - Double(history[index])
        return min(BalanceConfig.societyGrowthIndexMax, max(BalanceConfig.societyGrowthIndexMin, growth))
    }

    /// corruption[s] = 2·(C_s − 25) + max(0, M − 50)/2 + wealthVisibility/5,
    /// ×0.75 for every segment but entrepreneurs while an anti-corruption
    /// campaign runs (×0.9 instead when the Party Control chairman is
    /// corrupt). C_s weights the first secretaries' corruption by d[s][r];
    /// M is the seated Government ministers' mean.
    private func dynCorruptionIndices(game: Game) -> [SegmentId: Double] {
        let zones = SocietyGeography.zones(in: game)
        let governors = dynGovernorCorruption(zones: zones, game: game)
        let weights = BalanceConfig.societyCorruptionWeights
        let service = NomenklaturaService.shared

        var total = 0.0
        var seated = 0.0
        for post in NomenklaturaCatalog.posts(in: .government) {
            if let holder = service.holder(of: post.id, in: game) {
                total += Double(holder.personalityCorrupt)
                seated += 1
            }
        }
        let ministerMean = seated > 0 ? total / seated : 0
        let ministerTerm = (weights["minister"] ?? 0.5) * max(0, ministerMean - BalanceConfig.societyCorruptionMinisterPivot)
        let wealthTerm = (weights["wealth"] ?? 0.2) * Double(game.wealthVisibility)

        let campaignRuns = game.activeAntiCorruptionCampaign?.isActive ?? false
        let chairCorrupt = (service.holder(of: "party_control", in: game)?.personalityCorrupt ?? 0) > BalanceConfig.societyCorruptChairThreshold
        let campaignFactor = chairCorrupt ? (weights["campaignCorruptChair"] ?? 0.9) : (weights["campaign"] ?? 0.75)

        var indices: [SegmentId: Double] = [:]
        for segment in SegmentId.allCases {
            let shares = dynZoneShares(of: segment, zones: zones)
            var regional = 0.0
            for zone in zones {
                regional += (shares[zone] ?? 0) * (governors[zone] ?? BalanceConfig.societyGovernorCorruptionNoBoard)
            }
            var index = (weights["governor"] ?? 2) * (regional - BalanceConfig.societyCorruptionPivot) + ministerTerm + wealthTerm
            if campaignRuns && segment != .entrepreneurs {
                index *= campaignFactor
            }
            indices[segment] = dynClamp(index)
        }
        return indices
    }

    /// Each zone's first secretary's corruption (`Region.governor`, which
    /// `NomenklaturaService.syncRegionGovernors` keeps in step with the
    /// board's regional committees); a vacant seat 55, no board 40.
    private func dynGovernorCorruption(zones: [String], game: Game) -> [String: Double] {
        let fallback = NomenklaturaService.shared.board(in: game) != nil
            ? BalanceConfig.societyGovernorCorruptionVacant
            : BalanceConfig.societyGovernorCorruptionNoBoard
        var result: [String: Double] = [:]
        for zone in zones {
            if let region = game.regions.first(where: { $0.regionId == zone }), let governor = region.governor {
                result[zone] = Double(governor.corruption)
            } else {
                result[zone] = fallback
            }
        }
        return result
    }

    // MARK: - 3. Grievance (§2.3)

    /// grievance_s += (g*_s − grievance_s)/4 + §3's grievance impulse + Σ impulses.
    func updateGrievance(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        // The decline term's anchors are the bootstrap's (`storeCellDeviations`
        // records them at the seed); a region that has none yet anchors now.
        dynEnsureEconomyAnchors(game: game)
        let stress = dynStressIndices(game: game, welfareLevel: state.welfareLevel, welfareExpectation: state.welfareExpectation)
        let zones = SocietyGeography.zones(in: game)
        let causes = dynLocalCauses(zones: zones, inputs: inputs, game: game)
        let laws = dynLawGrievance(game: game)
        let massOrg = dynMassOrganization(game: game)
        let growth = stress["growth"] ?? 0
        let flows = dynTakeFlows(.grievance, from: &state)
        let divisor = BalanceConfig.societyGrievanceDriftDivisor
        var reference = dynGrievanceReference(game: game)

        for segment in SegmentId.allCases {
            let key = segment.rawValue
            var fields = state[segment]
            // Coverage is §3's, read each turn from the inputs (never §2.12's column).
            fields.coverage = inputs.coverage[segment] ?? fields.coverage

            let weights = BalanceConfig.societyGrievanceWeights[key] ?? [:]
            let jobs = (segment == .youth ? stress["youthJobs"] : stress["jobs"]) ?? 0
            let shares = dynZoneShares(of: segment, zones: zones)
            var local = 0.0
            for zone in zones {
                local += (shares[zone] ?? 0) * (causes[zone]?.value(for: segment) ?? 0)
            }
            let growthTerm = -(weights["growth"] ?? 0) * BalanceConfig.societyGrowthReliefScale * growth
            let watched = BalanceConfig.societyWatchedGrievance
                * max(0, fields.coverage - BalanceConfig.societyWatchedGrievancePivot)
                * (BalanceConfig.societySophistication[key] ?? 1)

            // Every term of g*, with the words a KNOWN DRIVERS line uses for it.
            let terms: [DynamicsGrievanceTerm] = [
                .init(key: "base", value: BalanceConfig.societyStructuralBase[key] ?? 0,
                      rising: "longstanding grievances", easing: "longstanding grievances"),
                .init(key: "food", value: (weights["food"] ?? 0) * (stress["food"] ?? 0),
                      rising: "food shortages", easing: "food easier to find"),
                .init(key: "jobs", value: (weights["jobs"] ?? 0) * jobs,
                      rising: segment == .youth ? "no jobs for graduates" : "unemployment",
                      easing: segment == .youth ? "graduate jobs opening" : "more jobs"),
                .init(key: "prices", value: (weights["prices"] ?? 0) * (stress["prices"] ?? 0),
                      rising: "prices and empty shelves", easing: "prices steadying"),
                .init(key: "inequality", value: (weights["inequality"] ?? 0) * (stress["inequality"] ?? 0),
                      rising: "inequality", easing: "inequality narrowing"),
                .init(key: "welfare", value: (weights["welfare"] ?? 0) * (stress["welfare"] ?? 0),
                      rising: "welfare and pensions", easing: "welfare and pensions improving"),
                .init(key: "corruption", value: (weights["corruption"] ?? 0) * (stress["corruption.\(key)"] ?? 0),
                      rising: "officials' corruption", easing: "officials less corrupt"),
                .init(key: "growth", value: growthTerm,
                      rising: "the economy slowing", easing: "growth"),
                .init(key: "injustice", value: BalanceConfig.societyInjusticeGrievanceWeight * fields.injustice,
                      rising: "old wrongs remembered", easing: "old wrongs fading"),
                .init(key: "restricted", value: BalanceConfig.societyRestrictedGrievanceWeight * fields.restricted,
                      rising: "the lists and restrictions", easing: "names off the lists"),
                .init(key: "watched", value: watched,
                      rising: "being watched", easing: "less watching"),
                .init(key: "law", value: laws[segment] ?? 0,
                      rising: "the law", easing: "the law relaxed"),
                .init(key: "massOrg", value: massOrg[segment]?.term ?? 0,
                      rising: "the official organizations failing them", easing: "the official organizations listening"),
                .init(key: "credit", value: inputs.creditTerms[segment]?.grievance ?? 0,
                      rising: "credit scores and blacklists", easing: "credit pressure easing"),
                .init(key: "raids", value: segment == .entrepreneurs ? BalanceConfig.societyRaidsGrievance * inputs.regulatoryRaids : 0,
                      rising: "raids on business", easing: "fewer raids"),
                .init(key: "local", value: local,
                      rising: "local troubles", easing: "local troubles easing"),
                .init(key: "offsets", value: inputs.targetOffsets[segment]?.grievance ?? 0,
                      rising: "the official line failing", easing: "the official line"),
                .init(key: "timed", value: dynLiveTimedTerm(for: segment, in: state, turn: game.turnNumber).grievance,
                      rising: "recent measures", easing: "recent measures"),
            ]
            let target = terms.reduce(0) { $0 + $1.value }

            let before = fields.grievance
            let shock = inputs.standingGrievanceShocks[segment] ?? 0
            let flow = flows[segment] ?? 0
            fields.grievance = dynClamp(before + (target - before) / divisor + shock + flow)
            state[segment] = fields

            // KNOWN DRIVERS. §3's standing shock is a flow a turn: it counts
            // as the level divisor × shock, so the drift splits exactly into
            // each term's (term − absorbed)/divisor plus what the stock has
            // yet to give back of earlier impulses. The impulses wrote their
            // own lines.
            let decomposed = terms + [
                DynamicsGrievanceTerm(key: "programs", value: divisor * shock,
                                      rising: "the security programs and arrears", easing: "the security programs easing"),
            ]
            var absorbed = reference[key] ?? [:]
            for term in decomposed where absorbed[term.key] == nil {
                // A term with no reference yet counts as absorbed: the
                // bootstrap opens at the equilibrium.
                absorbed[term.key] = term.value
            }
            dynRecordGrievanceDriver(&state, segment: segment, terms: decomposed, absorbed: absorbed,
                                     before: before, divisor: divisor, game: game)
            for term in decomposed {
                let level = absorbed[term.key] ?? term.value
                absorbed[term.key] = divisor > 0 ? level + (term.value - level) / divisor : term.value
            }
            reference[key] = absorbed
        }
        dynSaveGrievanceReference(reference, game: game)
    }

    /// Name what moved a segment's grievance this turn, without magnitudes:
    /// the one or two parts of the drift that pushed it the way it went.
    private func dynRecordGrievanceDriver(_ state: inout SocietyState, segment: SegmentId, terms: [DynamicsGrievanceTerm],
                                          absorbed: [String: Double], before: Double, divisor: Double, game: Game) {
        guard divisor > 0 else { return }
        var parts: [(words: String, size: Double, order: Int)] = []
        var movement = 0.0
        var level = 0.0
        for (order, term) in terms.enumerated() {
            let reference = absorbed[term.key] ?? term.value
            let part = (term.value - reference) / divisor
            movement += part
            level += reference
            if part != 0 { parts.append((part > 0 ? term.rising : term.easing, part, order)) }
        }
        // The stock below what its terms have built: earlier relief wearing
        // off; above it: an earlier shock fading.
        let residue = (level - before) / divisor
        movement += residue
        if residue != 0 {
            parts.append((residue > 0 ? "earlier relief wearing off" : "an earlier shock fading", residue, terms.count))
        }
        guard abs(movement) >= BalanceConfig.societyDriverGrievanceMinMove else { return }

        let movers = parts
            .filter { $0.size * movement > 0 }
            .sorted { abs($0.size) != abs($1.size) ? abs($0.size) > abs($1.size) : $0.order < $1.order }
        var named: [String] = []
        for (index, mover) in movers.prefix(2).enumerated() {
            if index == 0 || abs(mover.size) >= BalanceConfig.societyDriverSecondShare * abs(movement) {
                named.append(mover.words)
            }
        }
        guard !named.isEmpty else { return }
        recordDriver(&state, field: .grievance, segment: segment, text: named.joined(separator: "; "), game: game)
    }

    /// `lawTerm_s` (§2.9): `religious_tolerance` for the periphery (+5 at its
    /// default) and `assembly_rights` by its state, read from game.laws.
    private func dynLawGrievance(game: Game) -> [SegmentId: Double] {
        let assembly = game.law(withId: "assembly_rights")?.lawCurrentState ?? .defaultState
        let religious = game.law(withId: "religious_tolerance")?.lawCurrentState ?? .defaultState
        var terms: [SegmentId: Double] = [:]
        terms[.periphery] = BalanceConfig.societyReligiousLawTerm[religious.rawValue] ?? 0
        if let bySegment = BalanceConfig.societyAssemblyLawGrievance[assembly.rawValue] {
            for segment in SegmentId.allCases {
                if let term = bySegment[segment.rawValue] {
                    terms[segment, default: 0] += term
                }
            }
        }
        return terms
    }

    /// The mass organizations' hook (§2.3): the `trade_unions` holder for
    /// workers and the `youth_league` holder for youth, read the
    /// `MinistryEconomy.occupancy(of:in:)` way. A capable, clean holder gives
    /// −2 and growth ×0.8, a corrupt one +3 and ×1.2, a vacancy +1 and ×1.1.
    private func dynMassOrganization(game: Game) -> [SegmentId: (term: Double, factor: Double)] {
        let terms = BalanceConfig.societyMassOrgTerms
        let factors = BalanceConfig.societyMassOrgFactors
        var result: [SegmentId: (term: Double, factor: Double)] = [:]
        for (segment, postId) in [(SegmentId.workers, "trade_unions"), (SegmentId.youth, "youth_league")] {
            switch MinistryEconomy.occupancy(of: postId, in: game) {
            case .noBoard:
                result[segment] = (0, 1)
            case .vacant:
                result[segment] = (terms["vacant"] ?? 1, factors["vacant"] ?? 1.1)
            case .held(let holder):
                if holder.personalityCompetent >= BalanceConfig.societyMassOrgCompetence
                    && holder.personalityCorrupt <= BalanceConfig.societyMassOrgCleanCorruption {
                    result[segment] = (terms["capable"] ?? -2, factors["capable"] ?? 0.8)
                } else if holder.personalityCorrupt > BalanceConfig.societyMassOrgCorruptCorruption {
                    result[segment] = (terms["corrupt"] ?? 3, factors["corrupt"] ?? 1.2)
                } else {
                    result[segment] = (0, 1)
                }
            }
        }
        return result
    }

    // MARK: - 4. Real support (§2.3)

    /// realSupport_s drifts toward 100 − grievance (plus §4's and §5's and
    /// the timed real terms) with the segment's lag. Falsification is a
    /// stock, so expressed support moves with it.
    func updateRealSupport(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        for segment in SegmentId.allCases {
            let key = segment.rawValue
            var fields = state[segment]
            let falsification = fields.falsification
            let credit = inputs.creditTerms[segment]?.real ?? 0
            let offset = inputs.targetOffsets[segment]?.real ?? 0
            let timed = dynLiveTimedTerm(for: segment, in: state, turn: game.turnNumber).real
            let target = dynClamp(100 - fields.grievance + credit + offset + timed)
            let lag = max(1, BalanceConfig.societyRealLag[key] ?? 6)
            let before = fields.realSupport
            fields.realSupport = dynClamp(before + (target - before) / lag)
            fields.expressedSupport = fields.realSupport + dynClampFalsification(falsification, real: fields.realSupport)
            state[segment] = fields

            let change = fields.realSupport - before
            if abs(change) >= BalanceConfig.societyDriverFieldMinMove {
                recordDriver(&state, field: .realSupport, segment: segment,
                             text: change < 0 ? "grievance settling into private disloyalty" : "grievance easing in private",
                             game: game)
            }
        }
    }

    // MARK: - 5. Fear, injustice, restricted (§2.3)

    /// Fear decays toward its floor (0.25·coverage + 0.1·injustice + terms)
    /// and §3.4's renewal (`inputs.fearRenewal`, §2.1's fearImpulse_s) and
    /// the impulses flow back in, saturating as (1 − fear/100), so fear
    /// settles near §2.3's equilibria rather than at the floor; injustice decays
    /// 1.5% a turn above its memory floor, restricted is the sum of §3's,
    /// §5's and §2's components. §2's own lists faded at the start of the
    /// step, before this turn's additions.
    func updateFearInjusticeRestricted(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        let fearFlows = dynTakeFlows(.fear, from: &state)
        let injusticeFlows = dynTakeFlows(.injustice, from: &state)

        for segment in SegmentId.allCases {
            let key = segment.rawValue
            var fields = state[segment]
            let fearBefore = fields.fear
            let drifted = unrenewedFearAndInjustice(fields, segment: segment, state: state, inputs: inputs, turn: game.turnNumber)

            // Fear: being watched, plus memory; §2.3's
            // fear += (fearImpulse_s(§3) + impulses)·(1 − fear/100). The
            // renewal is §3.4's standing flow (frozen in P1; P2's funnel
            // supplies it live), the impulses this turn's acts.
            let saturation = 1 - drifted.fear / 100
            let renewalFlow = (inputs.fearRenewal[segment] ?? 0) * saturation
            let fearFlow = ((fearFlows[segment] ?? 0) + (inputs.fearRenewal[segment] ?? 0)) * saturation
            fields.fear = dynClamp(drifted.fear + fearFlow)

            // Injustice: a slow memory with a floor no relief goes below.
            let memory = dynMemoryFloor(for: segment, state: state)
            fields.injustice = dynClamp(max(memory, drifted.injustice + (injusticeFlows[segment] ?? 0)))

            // Restricted: a sum of components, never a stock of its own.
            let components = (inputs.flaggedShare[segment] ?? 0)
                + (inputs.travelBanShare[segment] ?? 0)
                + (inputs.detainedShare[segment] ?? 0)
                + (inputs.listedShare[segment] ?? 0)
                + (state.benefitWatch[key] ?? 0)
                + (state.lawList[key] ?? 0)
            fields.restricted = min(100, max(0, components))
            state[segment] = fields

            if segment == .periphery,
               fields.restricted >= BalanceConfig.societyPeripheryJudgmentRestricted,
               !JudgmentLedger.has(kind: "periphery_restricted", in: game) {
                JudgmentLedger.record(kind: "periphery_restricted", game: game)
                recordDriver(&state, field: .restricted, segment: .periphery,
                             text: "a quarter of the March under restriction; History's Judgment records it", game: game)
            }

            // The impulses wrote their own lines; this names the drift, the
            // standing renewal included, so fear held at its equilibrium
            // reads as no movement rather than as fading memory.
            let drift = drifted.fear + renewalFlow - fearBefore
            if abs(drift) >= BalanceConfig.societyDriverFieldMinMove {
                recordDriver(&state, field: .fear, segment: segment,
                             text: drift < 0 ? "the memory of repression fading" : "the sense of being watched",
                             game: game)
            }
        }
    }

    /// One turn of §2.3's fear and injustice with no impulses: fear moves
    /// toward its floor, read from the injustice the turn starts with, then
    /// injustice loses 1.5% above its memory floor. The step adds §3.4's
    /// renewal and the impulse flows on top; a projection (the Cascade
    /// lane's outlook, "8 turns in which no fear is renewed") calls it turn
    /// by turn without either, so the two share one order and one set of
    /// tunables. Pure.
    func unrenewedFearAndInjustice(_ fields: SegmentState, segment: SegmentId, state: SocietyState,
                                   inputs: SocietyInputs, turn: Int) -> (fear: Double, injustice: Double) {
        let coverage = inputs.coverage[segment] ?? fields.coverage
        let floor = BalanceConfig.societyFearCoverageFloor * coverage
            + BalanceConfig.societyFearInjusticeFloor * fields.injustice
            + (inputs.creditTerms[segment]?.fear ?? 0)
            + dynLiveTimedTerm(for: segment, in: state, turn: turn).fear
        var fear = fields.fear
        if fear > floor {
            fear -= (BalanceConfig.societyFearDecay[segment.rawValue] ?? 0.06) * (fear - floor)
        } else {
            fear += (floor - fear) / BalanceConfig.societyFearRiseDivisor
        }
        let memory = dynMemoryFloor(for: segment, state: state)
        let injustice = max(memory, fields.injustice * (1 - BalanceConfig.societyInjusticeDecay))
        return (dynClamp(fear), dynClamp(injustice))
    }

    /// Every memory floor while `memoryFloorActive` (the Year-99 file and the
    /// Removal of Year 35); after the reassessment only the permanent ones.
    private func dynMemoryFloor(for segment: SegmentId, state: SocietyState) -> Double {
        let table = state.memoryFloorActive ? BalanceConfig.societyMemoryFloors : BalanceConfig.societyMemoryFloorsPermanent
        return table[segment.rawValue] ?? 0
    }

    /// §2's own lists (the benefit watch list, the religious-law register)
    /// fade 10% a turn.
    private func dynDecayLists(_ state: inout SocietyState) {
        for key in state.benefitWatch.keys.sorted() {
            state.benefitWatch[key] = dynDecayedList(state.benefitWatch[key])
        }
        for key in state.lawList.keys.sorted() {
            state.lawList[key] = dynDecayedList(state.lawList[key])
        }
    }

    private func dynDecayedList(_ value: Double?) -> Double? {
        guard let value, value > 0 else { return nil }
        let decayed = value * (1 - BalanceConfig.societyListDecay)
        return decayed < 0.005 ? nil : decayed
    }

    /// A `restriction` or `release` impulse changes one of §2's own lists by
    /// Δ: the benefit watch list when the source names a benefit, else the
    /// religious-law register.
    private func dynAdjustList(for segment: SegmentId, by delta: Double, source: String, state: inout SocietyState) {
        let key = segment.rawValue
        if source.lowercased().contains("benefit") {
            state.benefitWatch[key] = max(0, (state.benefitWatch[key] ?? 0) + delta)
        } else {
            state.lawList[key] = max(0, (state.lawList[key] ?? 0) + delta)
        }
    }

    // MARK: - 6. Organization (§2.3)

    /// Organization grows with grievance through the segment's channels and
    /// decays at 0.02 + §4's orgRate + §3's disruption/25 (a rate, ruling R4).
    /// §5's and the timed organization terms enter at the decay rate; last
    /// turn's visible own-segment incidents add 0.3·m/5 each, at most +2
    /// (the only place this bump is applied).
    func updateOrganization(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        let zones = SocietyGeography.zones(in: game)
        let massOrg = dynMassOrganization(game: game)
        let lawMultipliers = dynLawOrganizationMultipliers(game: game)
        let lastTurn = game.turnNumber - 1
        let visibleLastTurn = state.incidents.filter { $0.turn == lastTurn && $0.outcome == .visible }
        let flows = dynTakeFlows(.organization, from: &state)

        for segment in SegmentId.allCases {
            let key = segment.rawValue
            var fields = state[segment]
            let credit = inputs.creditTerms[segment]?.org ?? 0
            let timed = dynLiveTimedTerm(for: segment, in: state, turn: game.turnNumber).org

            // §3's connectivity suspension: blackout_s = 1 − Σ_{r ∈ blackout} d[s][r].
            let shares = dynZoneShares(of: segment, zones: zones)
            var blackout = 1.0
            for zone in inputs.zoneBlackout.sorted() {
                blackout -= shares[zone] ?? 0
            }
            blackout = max(0, blackout)

            let orgRate = inputs.orgRate[segment] ?? 0
            let disruptionRate = (inputs.disruption[segment] ?? 0) / BalanceConfig.societyOrgDisruptionReference
            let standingRate = max(BalanceConfig.societyOrgDecayFloor, BalanceConfig.societyOrgDecay + orgRate)
            let decayRate = max(BalanceConfig.societyOrgDecayFloor, BalanceConfig.societyOrgDecay + orgRate + disruptionRate)
            let growth = BalanceConfig.societyOrgGrowthBase
                * (BalanceConfig.societyChannelCapacity[key] ?? 1)
                * (fields.grievance / 100)
                * (massOrg[segment]?.factor ?? 1)
                * blackout
                * (lawMultipliers[segment] ?? 1)
            let standing = (credit + timed) * standingRate

            var incidentBoost = 0.0
            for incident in visibleLastTurn where incident.segment == key {
                incidentBoost += BalanceConfig.societyOrgIncidentGain * Double(incident.magnitude) / 5
            }
            incidentBoost = min(BalanceConfig.societyOrgIncidentCap, incidentBoost)

            let before = fields.organization
            let flow = flows[segment] ?? 0
            fields.organization = dynClamp(before + growth - decayRate * before + standing + incidentBoost + flow)
            state[segment] = fields

            let drift = fields.organization - before - flow
            if abs(drift) >= BalanceConfig.societyDriverFieldMinMove {
                let words: String
                if drift > 0 {
                    words = incidentBoost > 0
                        ? "organizing after last turn's incidents"
                        : "organizing in \(dynChannels(segment))"
                } else {
                    words = disruptionRate > standingRate ? "arrests of organizers" : "networks drifting apart"
                }
                recordDriver(&state, field: .organization, segment: segment, text: words, game: game)
            }
        }
    }

    /// Organization growth multipliers of the two society laws (§2.9).
    private func dynLawOrganizationMultipliers(game: Game) -> [SegmentId: Double] {
        var multipliers: [SegmentId: Double] = [:]
        let table = BalanceConfig.societyLawOrgGrowthMultipliers
        for lawId in table.keys.sorted() {
            let lawState = game.law(withId: lawId)?.lawCurrentState ?? .defaultState
            guard let bySegment = table[lawId]?[lawState.rawValue] else { continue }
            for segment in SegmentId.allCases {
                if let factor = bySegment[segment.rawValue] {
                    multipliers[segment] = (multipliers[segment] ?? 1) * factor
                }
            }
        }
        return multipliers
    }

    // MARK: - 7. Falsification and expressed support (§2.3)

    /// Falsification drifts toward 0.55·(100 − real)·pressure, damped by
    /// restriction, reveal and mobilization; expressed = real + falsification.
    func updateFalsification(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        let flows = dynTakeFlows(.falsification, from: &state)
        let zones = SocietyGeography.zones(in: game)
        let participation = dynSegmentParticipation(state, zones: zones)
        let reveal = dynReveal(state, participation: participation)

        for segment in SegmentId.allCases {
            var fields = state[segment]
            let credit = inputs.creditTerms[segment]?.expressed ?? 0
            let timed = dynLiveTimedTerm(for: segment, in: state, turn: game.turnNumber).expressed

            let pressure = pow(max(0, fields.fear) / 100, BalanceConfig.societyFalsificationFearExponent)
                * (BalanceConfig.societyFalsificationCoverageBase
                    + (1 - BalanceConfig.societyFalsificationCoverageBase) * fields.coverage / 100)
                * (inputs.falsificationPressureMult[segment] ?? 1)
            let target = BalanceConfig.societyFalsificationScale * (100 - fields.realSupport) * pressure + credit + timed
            let m = dynMasking(for: segment, fields: fields, inputs: inputs, reveal: reveal, participation: participation)

            let expressedBefore = fields.expressedSupport
            let before = fields.falsification
            let flow = m * (flows[segment] ?? 0)
            let falsification = dynClampFalsification(
                before + (m * target - before) / BalanceConfig.societyFalsificationDriftDivisor + flow,
                real: fields.realSupport)
            fields.expressedSupport = fields.realSupport + falsification
            state[segment] = fields

            let drift = fields.expressedSupport - expressedBefore - flow
            if abs(drift) >= BalanceConfig.societyDriverFieldMinMove {
                let words: String
                if drift < 0 && m < 0.5 {
                    words = "visible dissent: pretending collapses"
                } else if drift < 0 {
                    words = "less fear of speaking"
                } else {
                    words = "fear of speaking"
                }
                recordDriver(&state, field: .expressedSupport, segment: segment, text: words, game: game)
            }
        }
    }

    /// m_s = (1 − restricted/100)·(1 − min(1, reveal + revealBoost_s))·(1 − mobilized_s):
    /// a listed person gains nothing by pretending, and pretending collapses
    /// once dissent is visible.
    private func dynMasking(for segment: SegmentId, fields: SegmentState, inputs: SocietyInputs,
                            reveal: Double, participation: [SegmentId: Double]) -> Double {
        let dissent = max(0, 100 - fields.realSupport)
        let mobilized = dissent > 0 ? min(1, (participation[segment] ?? 0) / dissent) : 1
        let revealed = min(1, max(0, reveal + (inputs.revealBoost[segment] ?? 0)))
        return max(0, 1 - fields.restricted / 100) * (1 - revealed) * (1 - mobilized)
    }

    /// reveal = min(0.8, 4·P_nat/D_nat): the cells' participation against
    /// national real support's dissent pool (§2.7).
    private func dynReveal(_ state: SocietyState, participation: [SegmentId: Double]) -> Double {
        var national = 0.0
        for segment in SegmentId.allCases {
            national += Double(segment.openingShare) / 100 * (participation[segment] ?? 0)
        }
        let dissent = 100 - nationalReal(state)
        guard dissent > 0 else { return BalanceConfig.societyRevealMax }
        return min(BalanceConfig.societyRevealMax, BalanceConfig.societyRevealWeight * national / dissent)
    }

    /// P_s: the share of each segment out on the street, from the cells'
    /// participation weighted by where the segment lives.
    private func dynSegmentParticipation(_ state: SocietyState, zones: [String]) -> [SegmentId: Double] {
        var result: [SegmentId: Double] = [:]
        for segment in SegmentId.allCases {
            let shares = dynZoneShares(of: segment, zones: zones)
            var total = 0.0
            for zone in zones {
                total += (shares[zone] ?? 0) * (state.cells[zone]?[segment.rawValue] ?? 0)
            }
            result[segment] = total
        }
        return result
    }

    // MARK: - 8. Regional cells (§2.3)

    /// Rebuild the regional deviations dev[r][s] so Σ_r d·g[r][s] = g_s,
    /// store them beside the cascade's participation, and name the cells
    /// whose deviation moved this step.
    func recomputeCells(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        let zones = SocietyGeography.zones(in: game)
        let causes = dynLocalCauses(zones: zones, inputs: inputs, game: game)
        let parts = dynCellParts(state, zones: zones, causes: causes, game: game)
        // What the cells held before this step (nil where none was stored).
        var previous: [String: [SegmentId: Double]] = [:]
        for zone in zones {
            for segment in SegmentId.allCases {
                previous[zone, default: [:]][segment] = state.cells[zone]?[segment.rawValue + Self.dynamicsDeviationSuffix]
            }
        }
        dynStore(parts, in: &state)

        // KNOWN DRIVERS: a cell whose deviation moved by a point or more,
        // named by the part that sits furthest the way it moved (the role
        // offsets never move).
        var departures: [(zone: String, segment: SegmentId, size: Double, words: String)] = []
        for zone in zones {
            let name = dynRegionName(zone, game: game) ?? "the region"
            let seated = game.regions.first { $0.regionId == zone }?.governor != nil
            for segment in SegmentId.allCases {
                guard let cell = parts[zone]?[segment], let before = previous[zone]?[segment] else { continue }
                let change = cell.deviation - before
                guard abs(change) >= BalanceConfig.societyDriverCellMinChange else { continue }
                let localMoved = change > 0 ? cell.local > cell.governor : cell.local < cell.governor
                let words: String
                if localMoved {
                    if change < 0 {
                        words = "local troubles easing, \(name)"
                    } else {
                        switch segment {
                        case .workers: words = "factories idling, \(name)"
                        case .rural:
                            let cause = causes[zone] ?? DynamicsLocalCauses()
                            words = cause.farms >= cause.interception ? "harvests falling, \(name)" : "petitioners turned away, \(name)"
                        default: words = "petitioners turned away, \(name)"
                        }
                    }
                } else if change > 0 {
                    words = seated ? "a corrupt first secretary, \(name)" : "no first secretary, \(name)"
                } else {
                    words = "a new first secretary, \(name)"
                }
                departures.append((zone, segment, abs(change), words))
            }
        }
        departures.sort { $0.size != $1.size ? $0.size > $1.size : ($0.zone, $0.segment.rawValue) < ($1.zone, $1.segment.rawValue) }
        for departure in departures.prefix(3) {
            recordDriver(&state, field: .grievance, segment: departure.segment, text: departure.words, game: game)
        }
    }

    /// Write dev[r][s] into `state.cells[r]["<segment>.dev"]` for every zone
    /// the game has, keeping the cascade's keys. For the bootstrap, so the
    /// opening anchors read the same figure the step will. Records the
    /// decline term's economic anchors first where none are stored, so they
    /// are the seed's values (§2.3: "below its bootstrap value").
    func storeCellDeviations(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        dynEnsureEconomyAnchors(game: game)
        let zones = SocietyGeography.zones(in: game)
        let causes = dynLocalCauses(zones: zones, inputs: inputs, game: game)
        dynStore(dynCellParts(state, zones: zones, causes: causes, game: game), in: &state)
    }

    /// dev[r][s], as the last `recomputeCells` (or the bootstrap's
    /// `storeCellDeviations`) stored it; 0 before one ran. The one reader
    /// of `state.cells[r]["<segment>.dev"]` every lane uses.
    func storedCellDeviation(_ state: SocietyState, regionId: String, segment: SegmentId) -> Double {
        state.cells[regionId]?[segment.rawValue + Self.dynamicsDeviationSuffix] ?? 0
    }

    /// dev, g, D and the θ offset for every region × segment (§2.3), zero
    /// on average by construction, computed afresh from the state. Pure;
    /// inside the step, read `storedCellDeviation` instead.
    func derivedCells(_ state: SocietyState, inputs: SocietyInputs, game: Game) -> [String: [String: SocietyCellTerms]] {
        let zones = SocietyGeography.zones(in: game)
        let causes = dynLocalCauses(zones: zones, inputs: inputs, game: game)
        let parts = dynCellParts(state, zones: zones, causes: causes, game: game)
        var table: [String: [String: SocietyCellTerms]] = [:]
        for zone in zones {
            for segment in SegmentId.allCases {
                let deviation = parts[zone]?[segment]?.deviation ?? 0
                let fields = state[segment]
                table[zone, default: [:]][segment.rawValue] = SocietyCellTerms(
                    deviation: deviation,
                    grievance: dynClamp(fields.grievance + deviation),
                    dissentPool: dynClamp(100 - fields.realSupport + deviation),
                    thresholdOffset: BalanceConfig.societyRegionRepressionThetaWeight * (state.regionRepression[zone] ?? 0)
                )
            }
        }
        return table
    }

    /// dev[r][s] = role[r][s] − Σ_r' d·role + 2·w_corr[s]·(govCorr_r − C_s)
    /// + localAdd[r][s] − local_s, in its three parts.
    private func dynCellParts(_ state: SocietyState, zones: [String], causes: [String: DynamicsLocalCauses],
                              game: Game) -> [String: [SegmentId: DynamicsCellParts]] {
        let governors = dynGovernorCorruption(zones: zones, game: game)
        let governorWeight = BalanceConfig.societyCorruptionWeights["governor"] ?? 2
        let roles = BalanceConfig.societyRoleOffsets
        var parts: [String: [SegmentId: DynamicsCellParts]] = [:]
        for segment in SegmentId.allCases {
            let key = segment.rawValue
            let shares = dynZoneShares(of: segment, zones: zones)
            let corruptionWeight = BalanceConfig.societyGrievanceWeights[key]?["corruption"] ?? 0

            var roleMean = 0.0, corruptionMean = 0.0, localMean = 0.0
            for zone in zones {
                let share = shares[zone] ?? 0
                roleMean += share * (roles[zone]?[key] ?? 0)
                corruptionMean += share * (governors[zone] ?? BalanceConfig.societyGovernorCorruptionNoBoard)
                localMean += share * (causes[zone]?.value(for: segment) ?? 0)
            }
            for zone in zones {
                parts[zone, default: [:]][segment] = DynamicsCellParts(
                    role: (roles[zone]?[key] ?? 0) - roleMean,
                    governor: governorWeight * corruptionWeight
                        * ((governors[zone] ?? BalanceConfig.societyGovernorCorruptionNoBoard) - corruptionMean),
                    local: (causes[zone]?.value(for: segment) ?? 0) - localMean
                )
            }
        }
        return parts
    }

    private func dynStore(_ parts: [String: [SegmentId: DynamicsCellParts]], in state: inout SocietyState) {
        for zone in parts.keys.sorted() {
            var cells = state.cells[zone] ?? [:]
            for segment in SegmentId.allCases {
                if let cell = parts[zone]?[segment] {
                    cells[segment.rawValue + Self.dynamicsDeviationSuffix] = cell.deviation
                }
            }
            state.cells[zone] = cells
        }
    }

    /// localAdd[r][s]: local, non-redistributive causes. The region's
    /// economic decline (workers +0.5 per point of industrialCapacity below
    /// its anchor, rural +0.5 per point of agriculturalOutput below it) and
    /// §5's interception (rural and retirees +I_r/25).
    private func dynLocalCauses(zones: [String], inputs: SocietyInputs, game: Game) -> [String: DynamicsLocalCauses] {
        let anchors = economyAnchors(game: game)
        var result: [String: DynamicsLocalCauses] = [:]
        for zone in zones {
            var causes = DynamicsLocalCauses()
            if let region = game.regions.first(where: { $0.regionId == zone }) {
                let industry = Double(region.industrialCapacity)
                let industryAnchor = anchors[zone]?["industrialCapacity"] ?? industry
                causes.industry = BalanceConfig.societyDeclineGrievance * max(0, industryAnchor - industry)
                let farms = Double(region.agriculturalOutput)
                let farmsAnchor = anchors[zone]?["agriculturalOutput"] ?? farms
                causes.farms = BalanceConfig.societyDeclineGrievance * max(0, farmsAnchor - farms)
            }
            causes.interception = (inputs.interception[zone] ?? 0) / BalanceConfig.societyInterceptionDivisor
            // P2: + §3's arrears for workers where the zone's strain ≥ 75.
            result[zone] = causes
        }
        return result
    }

    /// The regions' economic anchors, regionId → {industrialCapacity,
    /// agriculturalOutput}; empty until recorded.
    func economyAnchors(game: Game) -> [String: [String: Double]] {
        guard let raw = game.variables[Self.economyAnchorsKey], let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: [String: Double]].self, from: data) else { return [:] }
        return decoded
    }

    /// Record industrialCapacity and agriculturalOutput as the decline
    /// term's anchors for every region that has none; recorded anchors are
    /// kept. `storeCellDeviations` calls it at the seed; the step calls it
    /// for a region that appears later.
    func recordEconomyAnchors(game: Game) {
        var anchors = economyAnchors(game: game)
        for region in game.regions.sorted(by: { $0.regionId < $1.regionId }) where anchors[region.regionId] == nil {
            anchors[region.regionId] = [
                "industrialCapacity": Double(region.industrialCapacity),
                "agriculturalOutput": Double(region.agriculturalOutput),
            ]
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(anchors), let raw = String(data: data, encoding: .utf8) else { return }
        if game.variables[Self.economyAnchorsKey] != raw {
            game.variables[Self.economyAnchorsKey] = raw
        }
    }

    /// Anchor any region that has no economic anchor yet.
    private func dynEnsureEconomyAnchors(game: Game) {
        guard !game.regions.isEmpty else { return }
        let anchors = economyAnchors(game: game)
        if game.regions.contains(where: { anchors[$0.regionId] == nil }) {
            recordEconomyAnchors(game: game)
        }
    }

    /// Local deterrence fades 15% a turn.
    private func dynDecayRegionRepression(_ state: inout SocietyState) {
        for regionId in state.regionRepression.keys.sorted() {
            let decayed = (state.regionRepression[regionId] ?? 0) * (1 - BalanceConfig.societyRegionRepressionDecay)
            state.regionRepression[regionId] = decayed < 0.01 ? 0 : decayed
        }
    }

    // MARK: - Shared helpers

    /// The sum of the live timed terms for a segment, in sorted source order
    /// (ruling R15): entries with untilTurn ≥ `turn`, or every entry when no
    /// turn is given (inside the step, where expired ones are already gone).
    func liveTimedTerm(for segment: SegmentId, in state: SocietyState, turn: Int? = nil) -> SocietyTermDelta {
        dynLiveTimedTerm(for: segment, in: state, turn: turn)
    }

    private func dynLiveTimedTerm(for segment: SegmentId, in state: SocietyState, turn: Int?) -> SocietyTermDelta {
        var total = SocietyTermDelta.zero
        for source in state.timedTerms.keys.sorted() {
            guard let entry = state.timedTerms[source] else { continue }
            if let turn, entry.untilTurn < turn { continue }
            guard let term = entry.segments[segment.rawValue] else { continue }
            total.real += term.real
            total.grievance += term.grievance
            total.expressed += term.expressed
            total.fear += term.fear
            total.org += term.org
        }
        return total
    }

    /// d[s][r] as fractions over the zones this game has, renormalized so a
    /// bare game's single pseudo-region carries the whole segment.
    func zoneShares(of segment: SegmentId, zones: [String]) -> [String: Double] {
        dynZoneShares(of: segment, zones: zones)
    }

    private func dynZoneShares(of segment: SegmentId, zones: [String]) -> [String: Double] {
        let distribution = SocietyGeography.distribution(segment)
        var raw: [String: Double] = [:]
        var total = 0.0
        for zone in zones {
            let share = distribution[zone] ?? 0
            raw[zone] = share
            total += share
        }
        guard total > 0 else {
            // Zones the geography does not know: spread evenly.
            let even = zones.isEmpty ? 0 : 1.0 / Double(zones.count)
            return Dictionary(uniqueKeysWithValues: zones.map { ($0, even) })
        }
        return raw.mapValues { $0 / total }
    }

    // MARK: Flow carriers

    /// One carrier per field with a nonzero flow: the flow values as
    /// segment weights at intensity 1, under `society.flow.<field>`.
    private func dynFlowCarriers(_ flows: [SegmentId: SocietyImpulseFlows]) -> [SocietyImpulse] {
        var carriers: [SocietyImpulse] = []
        for component in DynamicsFlowComponent.allCases {
            var weights: [String: Double] = [:]
            for segment in SegmentId.allCases {
                let value = flows[segment]?[keyPath: component.keyPath] ?? 0
                if value != 0 { weights[segment.rawValue] = value }
            }
            guard !weights.isEmpty else { continue }
            carriers.append(SocietyImpulse(kind: .grievanceShock, segmentWeights: weights, regionId: nil,
                                           intensity: 1, visible: false,
                                           source: Self.dynamicsFlowSourcePrefix + component.rawValue))
        }
        return carriers
    }

    private func dynFlowComponent(of impulse: SocietyImpulse) -> DynamicsFlowComponent? {
        guard impulse.source.hasPrefix(Self.dynamicsFlowSourcePrefix) else { return nil }
        return DynamicsFlowComponent(rawValue: String(impulse.source.dropFirst(Self.dynamicsFlowSourcePrefix.count)))
    }

    /// Take one field's carried flows out of the queue, for the update that
    /// adds them after its drift. Real impulses in the queue stay.
    private func dynTakeFlows(_ component: DynamicsFlowComponent, from state: inout SocietyState) -> [SegmentId: Double] {
        guard state.pendingImpulses.contains(where: { dynFlowComponent(of: $0) == component }) else { return [:] }
        var result: [SegmentId: Double] = [:]
        var kept: [SocietyImpulse] = []
        for impulse in state.pendingImpulses {
            guard dynFlowComponent(of: impulse) == component else {
                kept.append(impulse)
                continue
            }
            for segment in SegmentId.allCases {
                if let value = impulse.segmentWeights[segment.rawValue] {
                    result[segment, default: 0] += value * impulse.intensity
                }
            }
        }
        state.pendingImpulses = kept
        return result
    }

    // MARK: Grievance reference

    private func dynGrievanceReference(game: Game) -> [String: [String: Double]] {
        guard let raw = game.variables[Self.grievanceReferenceKey], let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: [String: Double]].self, from: data) else { return [:] }
        return decoded
    }

    private func dynSaveGrievanceReference(_ reference: [String: [String: Double]], game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(reference), let raw = String(data: data, encoding: .utf8) else { return }
        game.variables[Self.grievanceReferenceKey] = raw
    }

    private func dynClamp(_ value: Double) -> Double {
        min(100, max(0, value))
    }

    /// clamp(falsification, 0, min(35, 100 − real)).
    private func dynClampFalsification(_ value: Double, real: Double) -> Double {
        min(min(BalanceConfig.societyFalsificationCap, max(0, 100 - real)), max(0, value))
    }

    /// The region's name, or nil for a zone the game does not have (a bare
    /// game's pseudo-region carries the whole country).
    private func dynRegionName(_ regionId: String, game: Game) -> String? {
        game.regions.first { $0.regionId == regionId }?.name
    }

    /// §2.2's channels for collective action, in words.
    private func dynChannels(_ segment: SegmentId) -> String {
        switch segment {
        case .urbanMiddle: return "homeowner committees and alumni groups"
        case .workers: return "shop floors and dormitories"
        case .rural: return "villages and lineage halls"
        case .youth: return "campuses and fan communities"
        case .entrepreneurs: return "chambers and business associations"
        case .retirees: return "pensioner clubs and faith houses"
        case .periphery: return "faith houses and kin networks"
        }
    }

    /// A KNOWN DRIVERS line for an act on a segment: what happened and
    /// where, never how much. nil for an act with no segment effect.
    private func dynImpulseWords(_ kind: SocietyImpulseKind, intensity: Double, place: String?) -> String? {
        let at = place.map { ", \($0)" } ?? ""
        switch kind {
        case .visibleRepression: return "the crackdown\(at)"
        case .quietPreemption: return "organizers taken quietly\(at)"
        case .wrongfulDetention: return "innocents detained\(at)"
        case .coordinationSignal: return "word that the state watches everyone"
        case .mobilizingNews: return "news and rumors spreading\(at)"
        case .restriction: return "names added to the lists\(at)"
        case .release: return "names taken off the lists\(at)"
        case .concession: return "a concession won\(at)"
        case .consultation: return "a hearing granted\(at)"
        case .grievanceShock: return intensity >= 0 ? "a new hardship\(at)" : "relief measures\(at)"
        case .fearShock: return intensity >= 0 ? "intimidation\(at)" : "pressure easing\(at)"
        case .informationShock: return nil
        }
    }

    private func dynDriverField(for kind: SocietyImpulseKind) -> SocietyField {
        switch kind {
        case .visibleRepression, .wrongfulDetention, .fearShock: return .fear
        case .coordinationSignal, .quietPreemption: return .organization
        case .restriction, .release: return .restricted
        case .mobilizingNews, .concession, .consultation, .grievanceShock, .informationShock: return .grievance
        }
    }
}
