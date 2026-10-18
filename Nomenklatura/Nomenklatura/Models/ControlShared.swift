//
//  ControlShared.swift
//  Nomenklatura
//
//  Shared types for the near-future control state
//  (docs/plans/NEAR_FUTURE_CONTROL_STATE_DESIGN.md: spine §0.3–0.4, §2.1, §2.4,
//  §7.1.7, §8.1, §10.1). Defined once here so the society, surveillance,
//  thought-work, credit, firm and bureau services agree on names. Nothing in
//  this file reads or writes game state except the two small helpers at the
//  end (StatCarry on Game, JudgmentLedger).
//

import Foundation

// MARK: - Society (spine 0.3)

/// The seven groups the Party rules. Party members and the security forces are
/// not segments: they are the board (`eliteLoyalty`) and `militaryLoyalty`.
enum SegmentId: String, Codable, CaseIterable, Hashable {
    case urbanMiddle
    case workers
    case rural
    case youth
    case entrepreneurs
    case retirees
    case periphery

    var displayName: String {
        switch self {
        case .urbanMiddle: return "Urban middle class"
        case .workers: return "Workers"
        case .rural: return "Rural"
        case .youth: return "Youth"
        case .entrepreneurs: return "Entrepreneurs"
        case .retirees: return "Retirees"
        case .periphery: return "The periphery"
        }
    }

    /// Share of the population at the opening; the seven sum to 100.
    var openingShare: Int {
        switch self {
        case .urbanMiddle: return 18
        case .workers: return 27
        case .rural: return 24
        case .youth: return 12
        case .entrepreneurs: return 6
        case .retirees: return 9
        case .periphery: return 4
        }
    }
}

// MARK: - Surveillance (spine 0.4)

/// The ten layers of the surveillance umbrella. Each has a level 0–4, kept in
/// one place (the surveillance state); §4, §5 and §6 own the rules for their
/// layers but keep no second copy of the level.
enum LayerId: String, Codable, CaseIterable, Hashable {
    case identity
    case sensors
    case platforms
    case finance
    case mobility
    case grid
    case fusion
    case firewall
    case credit
    case overseas

    var displayName: String {
        switch self {
        case .identity: return "Identity"
        case .sensors: return "Sensors"
        case .platforms: return "Platforms"
        case .finance: return "Finance"
        case .mobility: return "Mobility"
        case .grid: return "Grid"
        case .fusion: return "Fusion"
        case .firewall: return "Firewall"
        case .credit: return "Credit"
        case .overseas: return "Overseas"
        }
    }

    /// The predecessor's half-built Grid: the level each layer starts at.
    var openingLevel: Int {
        switch self {
        case .identity: return 3
        case .sensors: return 2
        case .platforms: return 2
        case .finance: return 1
        case .mobility: return 2
        case .grid: return 2
        case .fusion: return 1
        case .firewall: return 3
        case .credit: return 1
        case .overseas: return 1
        }
    }
}

// MARK: - Impulses into society (§2.4)

/// How an act lands on society. Other systems act on society only through
/// `SocietyService.enqueue(_:game:)` (impulses) and `setTimedTerm(_:game:)`.
enum SocietyImpulseKind: String, Codable {
    case visibleRepression     // crackdowns, troops, sweeps: fear, injustice, falsification
    case quietPreemption       // a discrete act that removes organizers unseen
    case wrongfulDetention     // innocents detained: fear, injustice, grievance
    case coordinationSignal    // "they watch all of us": organization up
    case mobilizingNews        // rumors, leaks, storms: grievance and organization
    case informationShock      // national: the regime's information quality moves
    case restriction           // Δ points on a §2 list (watch list, register)
    case release               // the reverse
    case concession            // grievance down, thresholds down for 4 turns
    case consultation          // grievance down a little, information up
    case grievanceShock        // a direct grievance flow (negative = relief)
    case fearShock             // a direct fear flow
}

struct SocietyImpulse: Codable, Equatable {
    var kind: SocietyImpulseKind
    /// Which segments receive it, as weights 0–1 keyed by `SegmentId` raw
    /// value. Applied in sorted key order.
    var segmentWeights: [String: Double]
    /// The region it happened in; nil for a national act (reach 1).
    var regionId: String?
    /// Local intensity I_loc.
    var intensity: Double
    /// Visible acts carry to the rest of the segment as news; quiet ones do not.
    var visible: Bool
    /// The tool that sent it; selects a row of the segment reaction table.
    var source: String

    init(kind: SocietyImpulseKind, segmentWeights: [String: Double], regionId: String? = nil,
         intensity: Double, visible: Bool, source: String) {
        self.kind = kind
        self.segmentWeights = segmentWeights
        self.regionId = regionId
        self.intensity = intensity
        self.visible = visible
        self.source = source
    }

    /// Convenience: one segment at weight 1.
    static func on(_ segment: SegmentId, kind: SocietyImpulseKind, regionId: String? = nil,
                   intensity: Double, visible: Bool, source: String) -> SocietyImpulse {
        SocietyImpulse(kind: kind, segmentWeights: [segment.rawValue: 1], regionId: regionId,
                       intensity: intensity, visible: visible, source: source)
    }
}

/// Per-segment target terms (§2.3): levels inside the targets, never flows.
struct SocietyTermDelta: Codable, Equatable {
    var real: Double = 0
    var grievance: Double = 0
    var expressed: Double = 0
    var fear: Double = 0
    var org: Double = 0

    static let zero = SocietyTermDelta()
}

/// An effect with an end date (§2.3, ruling R15). "Real +1 for 6 turns" is a
/// timed term, never a per-turn write. A second term with the same source
/// replaces the first, so a repeat refreshes rather than stacks.
struct SocietyTimedTerm: Codable, Equatable {
    var source: String
    var segments: [String: SocietyTermDelta]   // keyed by SegmentId raw value
    var iq: Double = 0
    var untilTurn: Int
}

// MARK: - What the society step reads (§8.1.4)

/// Everything the society step takes from §3–§6, rebuilt at the start of the
/// step from the owners' saved outputs. P1 ships `.opening`, every row frozen
/// at its Year 104 value; each later phase replaces its rows with live outputs.
struct SocietyInputs {
    // §3
    var coverage: [SegmentId: Double]
    var gridReach: [SegmentId: Double]
    var disruption: [SegmentId: Double]          // organization points a turn, calibrated at org 25
    var flaggedShare: [SegmentId: Double]        // % of the segment
    var travelBanShare: [SegmentId: Double]
    var detainedShare: [SegmentId: Double]
    var backlog: Double                          // thousands
    var capacity: Double                         // P, thousands a turn
    var custodyPlaces: Double                    // thousands
    var held: Double                             // thousands
    var surveillanceInformation: Double          // IQ points
    var assessmentBias: Double                   // the Data Administration's shading
    var assessmentHalfWidth: Double
    var revealBoost: [SegmentId: Double]
    var zoneAssemblyFactor: [String: Double]     // regionId → ×p on incidents (1 = none)
    var zoneBlackout: Set<String>                // regionIds under a connectivity suspension
    var preemptBonus: [String: [String: Double]] // regionId → incident type → +preemptability
    var standingGrievanceShocks: [SegmentId: Double]  // flows a turn (strain arrears, identity, finance, mobility, program)
    /// §2.1's `fearImpulse_s` (§3.4): the fear the standing apparatus renews
    /// each turn, a flow that saturates as `(1 − fear/100)` (§2.3). Frozen
    /// at the flow that holds §2.3's stated equilibria at the opening floor
    /// (`fearRenewal(coverage:creditTerms:)`); the outlook ("8 turns in which
    /// no fear is renewed", §2.7) leaves it out.
    var fearRenewal: [SegmentId: Double]
    var securityStructureSplit: Bool
    // §4
    var targetOffsets: [SegmentId: SocietyTermDelta]  // real and grievance used
    var falsificationPressureMult: [SegmentId: Double]
    var orgRate: [SegmentId: Double]
    var undergroundShare: [SegmentId: Double]
    var deleteRate: Double
    var infoQualityTerm: Double
    var sentimentBias: [SegmentId: Double]
    var cascadeTerm: Double
    var credibility: Double
    // §5
    var creditTerms: [SegmentId: SocietyTermDelta]
    var listedShare: [SegmentId: Double]
    var interception: [String: Double]           // regionId → I_r
    // §6
    var regulatoryRaids: Double
    var diasporaPull: Double

    private static func bySegment(_ values: [Double]) -> [SegmentId: Double] {
        Dictionary(uniqueKeysWithValues: zip(SegmentId.allCases, values))
    }

    private static let zoneIds = ["zone_1", "zone_2", "zone_3", "zone_4", "zone_5", "zone_6", "zone_7"]

    /// §3.1's Year 104 coverage, the one copy `.opening`'s coverage row and
    /// its fear renewal read.
    private static let openingCoverage = bySegment([53, 39, 22, 51, 42, 24, 65])

    /// The fear renewal that holds `societyFearEquilibrium` (§2.3: "at the
    /// opening each segment's fear is above its equilibrium under §4's
    /// settings, 32, 29, 28, 28, 29, 36, 37") against §2.3's decay at the
    /// opening floor: r_s = decay_s·(E_s − floor_s)/(1 − E_s/100), with
    /// floor_s = coverageFloor·coverage_s + injusticeFloor·injustice_s +
    /// credit_s.fear read from the same constants the per-turn step uses,
    /// and the opening injustice no lower than its memory floor (as the
    /// bootstrap seeds it). The saturation is read at E_s rather than at the
    /// decayed value the step applies it to, so at that floor the step's
    /// fixed point sits 0.1–0.3 above E_s (32.2, 29.2, 28.3, 28.2, 29.2,
    /// 36.3, 37.1). As injustice depreciates toward its memory floors the
    /// level fear settles at falls with it (the periphery's to about 34.7 in
    /// the long run, the others within 1 of E_s): §2.3's depreciating asset.
    /// Derived rather than typed in, so a later coverage ruling keeps the
    /// equilibria. Never negative: a floor above the equilibrium renews
    /// nothing.
    static func fearRenewal(coverage: [SegmentId: Double],
                            creditTerms: [SegmentId: SocietyTermDelta] = [:]) -> [SegmentId: Double] {
        var renewal: [SegmentId: Double] = [:]
        for segment in SegmentId.allCases {
            let key = segment.rawValue
            let equilibrium = BalanceConfig.societyFearEquilibrium[key] ?? 30
            let injustice = max(BalanceConfig.societyMemoryFloors[key] ?? 0,
                                BalanceConfig.societyOpeningInjustice[key] ?? 0)
            let floor = BalanceConfig.societyFearCoverageFloor * (coverage[segment] ?? 0)
                + BalanceConfig.societyFearInjusticeFloor * injustice
                + (creditTerms[segment]?.fear ?? 0)
            let decay = BalanceConfig.societyFearDecay[key] ?? 0.06
            let saturation = max(0.01, 1 - equilibrium / 100)
            renewal[segment] = max(0, decay * (equilibrium - floor) / saturation)
        }
        return renewal
    }

    /// Year 104, in `SegmentId.allCases` order (urbanMiddle, workers, rural,
    /// youth, entrepreneurs, retirees, periphery). Sources: §3.1 coverage and
    /// grid reach; §3.4 funnel stocks; §3.2 travel bans (0.5% × ban affinity
    /// at mobility 2) and the inherited identity-3 and stage-1 shocks; §3.4's
    /// fear renewal (`fearRenewal(coverage:)`: 1.48, 1.50, 1.49, 1.59, 1.48,
    /// 1.38, 1.00 at this coverage); §4.15
    /// settings (deleteRate 0.60, IQ term −18.7, Sentiment Engine bias 13 ×
    /// platform exposure, credibility 55, underground shares); §5.12 lists and
    /// interception 30 where a first secretary is seated; §6 raids 5, pull 19.
    /// The restricted components sum to §2.12's totals.
    static let opening = SocietyInputs(
        coverage: openingCoverage,
        gridReach: bySegment([54, 50, 48, 53, 53, 50, 73]),
        disruption: bySegment([0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2]),
        flaggedShare: bySegment([1.58, 0.83, 0.48, 0.53, 1.53, 0.23, 4.28]),
        travelBanShare: bySegment([0.5, 0.15, 0.1, 0.25, 0.75, 0.15, 2.0]),
        detainedShare: bySegment([0.02, 0.02, 0.02, 0.02, 0.02, 0.02, 0.02]),
        backlog: 0,
        capacity: 15.1,
        custodyPlaces: 60,
        held: 27,
        surveillanceInformation: 29.5,
        assessmentBias: 2,
        assessmentHalfWidth: 16,
        revealBoost: bySegment([0, 0, 0, 0, 0, 0, 0]),
        zoneAssemblyFactor: Dictionary(uniqueKeysWithValues: zoneIds.map { ($0, 1.0) }),
        zoneBlackout: [],
        preemptBonus: [:],
        standingGrievanceShocks: bySegment([0, 0, 0.2, 0, 0, 0.2, 0.19]),
        fearRenewal: fearRenewal(coverage: openingCoverage),
        securityStructureSplit: true,
        targetOffsets: Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, SocietyTermDelta.zero) }),
        falsificationPressureMult: bySegment([1, 1, 1, 1, 1, 1, 1]),
        orgRate: bySegment([0, 0, 0, 0, 0, 0, 0]),
        undergroundShare: bySegment([15, 10, 6, 25, 5, 2, 1]),
        deleteRate: 0.60,
        infoQualityTerm: -18.7,
        sentimentBias: bySegment([13.0, 9.1, 4.55, 13.0, 11.7, 3.9, 6.5]),
        cascadeTerm: 0,
        credibility: 55,
        creditTerms: Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0, SocietyTermDelta.zero) }),
        listedShare: bySegment([0.8, 0.6, 0.4, 0.4, 6.4, 0.2, 1.0]),
        interception: ["zone_1": 30, "zone_2": 30, "zone_3": 30, "zone_4": 0, "zone_5": 30, "zone_6": 0, "zone_7": 0],
        regulatoryRaids: 5,
        diasporaPull: 19
    )
}

// MARK: - Fractional stat changes (§2.6, §3.8)

/// Fractional per-turn changes to Int stats accumulate here and land as whole
/// points through `Game.applyStat`, so a −0.3 a turn costs a point every
/// third turn instead of vanishing in rounding.
struct StatCarry: Codable, Equatable {
    var values: [String: Double] = [:]

    /// Add a change and return the whole points to apply now; the remainder
    /// stays in the carry.
    mutating func add(_ change: Double, to key: String) -> Int {
        let total = (values[key] ?? 0) + change
        let whole = total.rounded(.towardZero)
        values[key] = total - whole
        return Int(whole)
    }
}

extension Game {
    /// Apply a fractional change to a stat through a carry.
    func applyCarried(_ change: Double, to key: String, carry: inout StatCarry) {
        let whole = carry.add(change, to: key)
        if whole != 0 {
            applyStat(key, change: whole)
        }
    }
}

// MARK: - The lever contract (§7.1.7)

/// Every control tool states these four costs, and what overuse does.
struct FourCosts: Codable, Equatable {
    var fiscal: String
    var informational: String
    var agent: String
    var backlash: String
    var overused: String
}

/// When a lever executes and what it spends (§7.1.7's table).
enum LeverCostClass: String, Codable {
    case attention      // any phase, executes at once, AP
    case agencyOrder    // drafted any time, signed in the directive phase, directive points
    case law            // sponsored for 1 AP, voted at the next Standing Committee meeting
    case decree         // a decree charge where the owner allows one
    case policySlot     // a policy-slot change: drafted on the Grid, the vote is the cost
}

/// What a lever is projected to do, from the owner's `preview` (no RNG).
/// `estimateDeltas` are the regime's estimates, never the truth.
struct LeverPreview: Equatable {
    var statDeltas: [String: Int] = [:]
    var estimateDeltas: [String: Double] = [:]
    var leverageDeltas: [String: Double] = [:]
}

/// A lever as the Grid, the portals and the harness see it.
struct GridLever: Identifiable {
    var id: String
    var owner: String
    var costClass: LeverCostClass
    var ap: Int = 0
    var dp: Int = 0
    var treasury: Int = 0
    var decree: Bool = false
    var cooldownRemaining: Int = 0
    var lockReason: LockReason? = nil
    var fourCosts: FourCosts
    var preview: LeverPreview? = nil

    var isAvailable: Bool { lockReason == nil && cooldownRemaining == 0 }
}

// MARK: - Bureau plumbing (§10.1)

/// One target for every bureau directive. Replaces the per-bureau target
/// parameters on `TurnCoordinator.executeDirective`.
enum DirectiveTarget: Codable, Equatable {
    case character(UUID)
    case faction(String)
    case segment(SegmentId)
    case region(String)
    case post(String, publish: Bool)
    case issue(String)
    case cadre(UUID)
    case country(String)
    case treaty(String)
    case detention(UUID)
    case sector(String)           // EconomicSector raw value

    /// The target part of a lever id (ruling R21).
    var leverKey: String {
        switch self {
        case .character(let id), .cadre(let id), .detention(let id): return id.uuidString
        case .faction(let s), .region(let s), .issue(let s), .country(let s), .treaty(let s), .sector(let s): return s
        case .segment(let s): return s.rawValue
        case .post(let s, let publish): return publish ? "\(s)+publish" : s
        }
    }
}

/// One bureau move, as a strategy or a portal draft states it.
struct BureauMove: Equatable {
    var bureau: ExpandedCareerTrack
    var actionId: String
    var variantId: String? = nil
    var target: DirectiveTarget? = nil
    var viaCommittee: Bool = false
}

/// The agenda-item id a Committee-flagged bureau action is put to the vote
/// under (ruling R21): `lever:<bureau>.<actionId>:<target|none>:<turn>`.
enum LeverAgendaId {
    static func key(for bureau: ExpandedCareerTrack) -> String? {
        switch bureau {
        case .securityServices: return "security"
        case .partyApparatus: return "party"
        case .economicPlanning: return "economic"
        case .militaryPolitical: return "military"
        case .foreignAffairs: return "foreign"
        case .stateMinistry: return "ministry"
        case .shared, .regional: return nil
        }
    }

    static func bureau(forKey key: String) -> ExpandedCareerTrack? {
        ExpandedCareerTrack.allCases.first { self.key(for: $0) == key }
    }

    static func make(bureau: ExpandedCareerTrack, actionId: String, target: DirectiveTarget?, turn: Int) -> String? {
        guard let key = key(for: bureau) else { return nil }
        return "lever:\(key).\(actionId):\(target?.leverKey ?? "none"):\(turn)"
    }

    /// Parse `lever:<bureau>.<actionId>:<target|none>:<turn>`; nil for any other id.
    static func parse(_ id: String) -> (bureau: ExpandedCareerTrack, actionId: String, targetKey: String?, turn: Int)? {
        guard id.hasPrefix("lever:") else { return nil }
        let body = String(id.dropFirst("lever:".count))
        let parts = body.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, let turn = Int(parts[2]) else { return nil }
        let head = parts[0].split(separator: ".", maxSplits: 1).map(String.init)
        guard head.count == 2, let bureau = bureau(forKey: head[0]) else { return nil }
        return (bureau, head[1], parts[1] == "none" ? nil : parts[1], turn)
    }
}

/// What every bureau service exposes, so the directive phase, the portals and
/// the harness see one price, one availability and one preview per action.
protocol BureauActionOwner: AnyObject {
    var bureau: ExpandedCareerTrack { get }
    /// nil when the action can be signed now with this target.
    func availability(of actionId: String, target: DirectiveTarget?, game: Game) -> LockReason?
    /// The projected effects, with no RNG.
    func preview(_ actionId: String, target: DirectiveTarget?, game: Game) -> LeverPreview
    func fourCosts(for actionId: String) -> FourCosts?
    /// A Committee-flagged action that was put to the vote (ruling R21).
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game)
}

/// The bureau services register here (P0 stubs; each lane fills its own), so
/// `StandingCommitteeMeetingService.completeMeeting` and the directive phase
/// can dispatch by bureau without knowing the services.
enum BureauActionRegistry {
    private static var owners: [ExpandedCareerTrack: BureauActionOwner] = [:]

    static func register(_ owner: BureauActionOwner) {
        owners[owner.bureau] = owner
    }

    static func owner(for bureau: ExpandedCareerTrack) -> BureauActionOwner? {
        owners[bureau]
    }

    /// The owner of a `lever:<bureau>.…` agenda item, if any.
    static func owner(forAgendaItemId id: String) -> BureauActionOwner? {
        guard let parsed = LeverAgendaId.parse(id) else { return nil }
        return owners[parsed.bureau]
    }
}

// MARK: - History's Judgment (ruling R10)

/// Permanent entries in History's Judgment, `"<kind>@<turn>"`, written by the
/// owner of the act and moved into the ruler's chapter when it closes. The
/// periphery kinds block Rule by Consent and the Reformer win (§8.1.3).
enum JudgmentLedger {
    static func record(kind: String, game: Game) {
        let service = SuccessionHandoverService.shared
        var record = service.record(in: game)
        var pending = record.pendingJudgmentEntries ?? []
        pending.append("\(kind)@\(game.turnNumber)")
        record.pendingJudgmentEntries = pending
        service.save(record, in: game)
    }

    /// The current ruler's entries so far.
    static func entries(in game: Game) -> [String] {
        SuccessionHandoverService.shared.record(in: game).pendingJudgmentEntries ?? []
    }

    static func kind(of entry: String) -> String {
        String(entry.split(separator: "@", maxSplits: 1).first ?? Substring(entry))
    }

    static func isPeripheryKind(_ kind: String) -> Bool {
        kind.hasPrefix("periphery_") || kind.hasPrefix("varesh_abroad_")
    }

    /// Whether the current ruler has any entry of the given kind.
    static func has(kind: String, in game: Game) -> Bool {
        entries(in: game).contains { self.kind(of: $0) == kind }
    }
}

// MARK: - Seams into systems later phases ship

/// Writes into the §2–§6 services that later phases build. Each is a no-op
/// with its final signature until its owner lands (P1 society, P2
/// surveillance, P3 thought work, P4 credit, P5 firms), so the bureau lanes
/// and the harness can call the final seam now. Owners replace the body, not
/// the callers.
enum ControlHooks {
    /// §2: an impulse into society (SocietyService.enqueue).
    static func enqueueSocietyImpulse(_ impulse: SocietyImpulse, game: Game) {
        SocietyService.shared.enqueue(impulse, game: game)
    }
    /// §2: a timed target term (SocietyService.setTimedTerm).
    static func setSocietyTimedTerm(_ term: SocietyTimedTerm, game: Game) {
        SocietyService.shared.setTimedTerm(term, game: game)
    }
    /// §3.5: reliance on a guardian post (SurveillanceService.addReliance).
    static func addReliance(postId: String, amount: Double, game: Game) { }
    /// §3.5: a one-off leverage modifier (SurveillanceService.addLeverageMod).
    static func addLeverageMod(postId: String, amount: Double, game: Game) { }
    /// §3.5: depth added to the keeper's file on the player (SurveillanceService.addPlayerFile).
    static func addPlayerFile(_ amount: Double, game: Game) { }
    /// §4.6: a credibility shock (ThoughtWorkService.shockCredibility).
    static func shockCredibility(_ amount: Double, reason: String, game: Game) { }
    /// §6.4: Concord alarm (TechFirmService.addConcordAlarm).
    static func addConcordAlarm(_ amount: Double, source: String, game: Game) { }
}

// MARK: - Tending a bureau (§10.1, §9.3 #2)

extension Game {
    private static let bureauUseKey = "bureau_last_directed"

    /// Record a priced act of a bureau: a signed directive, an Economic AP
    /// action, or a Grid order whose operator post sits on the bureau's track.
    /// The neglect check reads this instead of counting operations started.
    func recordBureauUse(_ track: ExpandedCareerTrack) {
        var map = bureauLastDirected
        map[track.rawValue] = turnNumber
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(map), let raw = String(data: data, encoding: .utf8) {
            variables[Self.bureauUseKey] = raw
        }
    }

    /// The turn each bureau was last directed, by track raw value.
    var bureauLastDirected: [String: Int] {
        guard let raw = variables[Self.bureauUseKey], let data = raw.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: Int].self, from: data) else { return [:] }
        return map
    }

    func lastBureauUseTurn(_ track: ExpandedCareerTrack) -> Int? {
        bureauLastDirected[track.rawValue]
    }
}

// MARK: - Levers from the control state put to the vote

extension LeverAgendaId {
    /// Parse any `lever:<prefix>.<leverId>:<target|none>:<turn>` id, whether the
    /// prefix is a bureau key or a control-state owner (society, srv, tw, credit, firm).
    static func parseAny(_ id: String) -> (prefix: String, leverId: String, targetKey: String?, turn: Int)? {
        guard id.hasPrefix("lever:") else { return nil }
        let body = String(id.dropFirst("lever:".count))
        let parts = body.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, let turn = Int(parts[2]) else { return nil }
        let head = parts[0].split(separator: ".", maxSplits: 1).map(String.init)
        guard head.count == 2, !head[0].isEmpty, !head[1].isEmpty else { return nil }
        return (head[0], head[1], parts[1] == "none" ? nil : parts[1], turn)
    }

    static func make(prefix: String, leverId: String, targetKey: String?, turn: Int) -> String {
        "lever:\(prefix).\(leverId):\(targetKey ?? "none"):\(turn)"
    }
}

/// Owners outside the bureaus register a resolver for their lever prefix
/// (`society`, `srv`, `tw`, `credit`, `firm`); `completeMeeting` dispatches
/// a voted `lever:<prefix>.…` item to it, passed or not, the way
/// BureauActionRegistry serves the bureaus.
enum LeverOwnerRegistry {
    typealias Resolver = (CommitteeAgendaItem, Bool, Game) -> Void
    private static var resolvers: [String: Resolver] = [:]

    static func register(prefix: String, resolver: @escaping Resolver) {
        resolvers[prefix] = resolver
    }

    static func resolver(for prefix: String) -> Resolver? {
        resolvers[prefix]
    }
}
