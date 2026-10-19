//
//  Society.swift
//  Nomenklatura
//
//  The society model's stored types (design §2, §8.1.1): the seven segments'
//  fields, the incidents pressure produces, the cascade, the five
//  instruments' readings and the levers' state, all under
//  game.variables["society_state"]. Schema-free (spine 0.7): Codable JSON
//  that SocietyService saves with sorted keys, every map keyed by a raw
//  string. SegmentId, SocietyImpulse, SocietyTimedTerm and SocietyInputs
//  live in ControlShared.swift because other services name them.
//
//  Nothing here reads or writes game state; the rules are SocietyService's.
//

import Foundation

// MARK: - Segments (spine 0.3, §2.3)

/// One segment's fields, all 0–100: the spine's seven plus §2.3's
/// `injustice` (a slow memory of political wrongs) and `withdrawal` (people
/// who stop trying). Falsification is the stock expressed − real.
struct SegmentState: Codable, Equatable {
    /// Hidden truth: what people privately think.
    var realSupport: Double = 50
    /// What people say and do in public.
    var expressedSupport: Double = 50
    /// Material plus political grievance.
    var grievance: Double = 50
    /// Capacity for collective action: networks, leaders, channels.
    var organization: Double = 25
    /// Memory of visible repression; decays toward a floor.
    var fear: Double = 30
    /// Surveillance reach into this segment, derived each turn from §3.
    var coverage: Double = 30
    /// Share of the segment under some restriction (a sum of components).
    var restricted: Double = 0
    var injustice: Double = 10
    var withdrawal: Double = 0

    var falsification: Double { expressedSupport - realSupport }
}

// MARK: - Incidents (§2.6)

enum IncidentType: String, Codable, CaseIterable {
    case petitionWave
    case strike
    case protest
    case riot
    case onlineStorm
    case withdrawal
    case capitalFlight
    case emigration
    case minorityUnrest

    var displayName: String {
        switch self {
        case .petitionWave: return "Petition wave"
        case .strike: return "Strike"
        case .protest: return "Protest"
        case .riot: return "Riot"
        case .onlineStorm: return "Online storm"
        case .withdrawal: return "Withdrawal"
        case .capitalFlight: return "Capital flight"
        case .emigration: return "Emigration"
        case .minorityUnrest: return "Minority unrest"
        }
    }
}

/// How an incident resolved (§2.6's outcome table).
enum IncidentOutcome: String, Codable {
    case visible      // happened and was seen: a spark; the regime knows
    case suppressed   // happened, censored: a local spark; the pent stock grows
    case preempted    // never happened: quietPreemption with I = m
}

struct SocietyIncident: Codable, Equatable, Identifiable {
    var id: String
    var turn: Int
    var regionId: String
    /// `SegmentId` raw value.
    var segment: String
    var type: IncidentType
    var magnitude: Int
    var outcome: IncidentOutcome
    /// Visible and preempted incidents are always known; a suppressed one
    /// only with chance coverage/100 × (1 − the governor's hide share).
    var regimeKnows: Bool
}

// MARK: - Cascades (§2.7)

/// Stages by national participation: quiet < 0.5%, stirring 0.5–2%,
/// spreading 2–5%, mass 5–10%, uprising ≥ 10% (or the capital ≥ 15%).
enum CascadeStage: String, Codable, CaseIterable, Comparable {
    case quiet
    case stirring
    case spreading
    case mass
    case uprising

    var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    static func < (lhs: CascadeStage, rhs: CascadeStage) -> Bool { lhs.rank < rhs.rank }

    var displayName: String {
        switch self {
        case .quiet: return "Quiet"
        case .stirring: return "Stirring"
        case .spreading: return "Spreading"
        case .mass: return "Mass"
        case .uprising: return "Uprising"
        }
    }
}

// MARK: - Instruments (spine 0.3, §2.8)

/// How the regime learns. Nothing is redacted; every source has its own bias,
/// shown in words beside the band.
enum SocietyInstrument: String, Codable, CaseIterable {
    case regionalReport
    case sentimentEngine
    case portal
    case dataAdministration
    case survey

    var displayName: String {
        switch self {
        case .regionalReport: return "Regional report"
        case .sentimentEngine: return "Sentiment Engine"
        case .portal: return "Petition & Complaint Portal"
        case .dataAdministration: return "Data Administration assessment"
        case .survey: return "Anonymous survey"
        }
    }

    /// The systematic bias of this source, in one sentence (§2.8's table).
    var biasNote: String {
        switch self {
        case .regionalReport:
            return "Padded by the first secretary; suppressed incidents may be hidden."
        case .sentimentEngine:
            return "Reads public speech, not private belief; blind to pretending."
        case .portal:
            return "Complainants are the angriest; the fearful stay silent."
        case .dataAdministration:
            return "Bent by the Director's agenda; wide until the archives are fused."
        case .survey:
            return "Anonymous; overstates hidden dissent a little."
        }
    }
}

/// What a reading or an estimate is about.
enum SocietyField: String, Codable, CaseIterable {
    case realSupport
    case expressedSupport
    case grievance
    case organization
    case fear
    case coverage
    case restricted
    case cascadeRisk
    case tippingPoint
    case regionalMood

    var displayName: String {
        switch self {
        case .realSupport: return "Private support"
        case .expressedSupport: return "Public support"
        case .grievance: return "Grievance"
        case .organization: return "Organization"
        case .fear: return "Fear"
        case .coverage: return "Coverage"
        case .restricted: return "Restricted"
        case .cascadeRisk: return "Cascade risk"
        case .tippingPoint: return "Tipping point"
        case .regionalMood: return "Regional mood"
        }
    }
}

/// One instrument's report: truth + bias + noise, drawn in the step, never in
/// the UI. `halfWidth` is the 90% band; the bias is not inside it.
struct SocietyReading: Codable, Equatable {
    var turn: Int
    var instrument: SocietyInstrument
    var field: SocietyField
    /// `SegmentId` raw value; nil for a national or regional reading.
    var segment: String?
    var regionId: String?
    var value: Double
    var halfWidth: Double
    var biasNote: String
}

/// The best current estimate of a field: what the Grid, the strategies and
/// the chips read. Never the truth.
struct SocietyEstimate: Equatable {
    var value: Double
    var halfWidth: Double
    var source: SocietyInstrument
    var turn: Int
    var biasNote: String
}

/// A KNOWN DRIVERS line (§7.1.6): what moved a field this turn, in words.
struct SocietyDriver: Codable, Equatable {
    var turn: Int
    var field: SocietyField
    var segment: String?
    var text: String
}

// MARK: - Queues and levers (§2.6, §2.9)

/// A visible incident large enough for a crisis card, merged into
/// `generateRegionalEvents`' list before its one-card cap.
struct SocietyCardCandidate: Codable, Equatable {
    var regionId: String
    var segment: String
    var type: IncidentType
    var magnitude: Int
}

/// A targeted benefit for one segment (§2.9): six turns, at most two.
struct SocietyBenefit: Codable, Equatable {
    var segment: String
    var startedTurn: Int
    var untilTurn: Int
}

/// A threshold shift with an end date (§2.4's concessions, §2.7's
/// anniversary, §2.9's reassessment), and for a concession a start date:
/// the lesson that pressure works takes hold once the crowd has gone home
/// (ruling R22).
struct ThresholdShift: Codable, Equatable {
    /// `SegmentId` raw value; nil shifts every segment.
    var segment: String?
    var amount: Double
    var untilTurn: Int
    /// The first turn the shift is in force; nil from the turn it was written.
    var fromTurn: Int? = nil

    /// Whether the shift moves θ on `turn`.
    func isLive(on turn: Int) -> Bool {
        untilTurn >= turn && (fromTurn ?? turn) <= turn
    }
}

// MARK: - The state (§8.1.1)

/// Everything under `society_state`. Every field has a default, so
/// `SocietyState()` is the empty state and a lane can add a field without
/// touching the others. No `credibility` (ruling R1: §4 holds the one copy).
struct SocietyState: Codable, Equatable {
    var version: Int = 1

    /// Keyed by `SegmentId` raw value.
    var segments: [String: SegmentState] = [:]

    // National
    var informationQuality: Double = 50
    /// What people believe the falsification gap is; moves a quarter a turn.
    var gapBelief: Double = 0
    /// True values drive nothing but tests and the epilogue.
    var cascadeRisk: Double = 0
    var cascadeRiskEstimate: Double = 0
    /// Half-width of the estimate's band.
    var cascadeRiskBand: Double = 0
    /// The risk after eight turns in which no fear is renewed.
    var cascadeOutlook: Double = 0
    var cascadeOutlookEstimate: Double = 0
    /// X*, in % of the street.
    var tippingPoint: Double = 0
    var stage: CascadeStage = .quiet
    /// Consecutive steps that ended at the uprising stage.
    var uprisingTurns: Int = 0
    /// Consecutive Hold answers at the Square (at most two).
    var holdsInRow: Int = 0

    // Cells: regionId → segment raw value → participation %
    var cells: [String: [String: Double]] = [:]
    /// Local deterrence from visible repression; decays 15% a turn.
    var regionRepression: [String: Double] = [:]
    /// What everyone heard about and nobody could post; decays 10% a turn.
    var pent: [String: Double] = [:]
    /// The most-suppressed segment of each region (where a release sparks).
    var pentSegment: [String: String] = [:]

    // Anchors, per regionId (§2.5): loyalty, expressed, real, grievance at bootstrap
    var L0: [String: Double] = [:]
    var E0: [String: Double] = [:]
    var R0: [String: Double] = [:]
    var G0: [String: Double] = [:]
    var popularSupport0: Int = 50

    // Ledgers (§2.5)
    /// Other systems' direct writes to popularSupport, fading 10% a turn.
    var publicShock: Double = 0
    /// The public number when society last wrote it.
    var lastPublicWritten: Int = 0
    var regionShock: [String: Double] = [:]
    var lastLoyaltyWritten: [String: Int] = [:]
    /// Effort follows private support: what regional production reads.
    var effort: [String: Double] = [:]

    // Levers (§2.9)
    var welfareLevel: Int = 2
    var welfareTurnsAtLevel: Int = 0
    var welfareExpectation: Double = 0
    var benefits: [SocietyBenefit] = []
    /// The targeted-benefit watch list, a `restricted` component.
    var benefitWatch: [String: Double] = [:]
    /// The religious-law register, a `restricted` component.
    var lawList: [String: Double] = [:]
    /// The Year-99 memory floors lift only if the verdict is reassessed.
    var memoryFloorActive: Bool = true
    var thresholdShifts: [ThresholdShift] = []
    /// Portal responsiveness r, 0–3 (ruling R2).
    var portalResponsiveness: Int = 1
    var equalHearing: Bool = false
    var protestLearning: Double = 5
    /// Keyed by source (ruling R15).
    var timedTerms: [String: SocietyTimedTerm] = [:]
    /// Cumulative coercive intensity on the periphery; a victim's file at 5.
    var peripheryFileMeter: Double = 0
    /// Fractional writes to stability, eliteLoyalty, industrialOutput,
    /// internationalStanding and worldTension. Never treasury.
    var statCarry = StatCarry()

    // Queues and history
    var pendingImpulses: [SocietyImpulse] = []
    var cardCandidates: [SocietyCardCandidate] = []
    /// The last 12 turns, at most 80.
    var incidents: [SocietyIncident] = []
    /// The last 12 turns; bootstrap seeds the inherited Year 103 survey.
    var readings: [SocietyReading] = []
    var drivers: [SocietyDriver] = []
    /// National real support, rounded, one entry a turn (at most 200).
    var realHistory: [Int] = []
    /// The public number, one entry a turn (at most 200).
    var publicHistory: [Int] = []
    /// Turns a survey ran (cooldown, IQ bonus); the inherited one is not listed.
    var surveyTurns: [Int] = []

    static let incidentCap = 80
    static let historyCap = 200
    /// How many turns of incidents, readings and drivers are kept.
    static let keptTurns = 12

    /// A segment's fields; the empty state's defaults for an unseeded one.
    subscript(_ segment: SegmentId) -> SegmentState {
        get { segments[segment.rawValue] ?? SegmentState() }
        set { segments[segment.rawValue] = newValue }
    }
}

// MARK: - Moves (§2.9, §2.10)

/// A society lever as the Grid and the harness play it, through
/// `SocietyService.apply(_:game:)`. Codable so a drafted Grid order can
/// carry it as JSON in `game.variables["grid_orders"]` (§7.1.7).
enum SocietyMove: Equatable, Codable {
    case welfare(Int)
    case benefit(SegmentId)
    case survey
    case assessment
    case portal(Int)
    case equalHearing(Bool)
}

/// The answers at Founders' Square (§2.7).
enum SquareAnswer: String, Codable, CaseIterable {
    case force
    case concede
    case hold
}

// MARK: - Geography (§1.2, §2.2)

/// Where the segments live: each zone's population (millions) and segment
/// mix (percent), from the design's RegionCatalog table (§1.2). Until the
/// content pass lands RegionCatalog this is the single source; it stays the
/// society model's own table either way, so the equilibria never depend on
/// region prose. `distribution` is d[s][r] (§2.2): the share of a segment
/// living in each zone, in percent.
enum SocietyGeography {
    static let zoneIds = ["zone_1", "zone_2", "zone_3", "zone_4", "zone_5", "zone_6", "zone_7"]

    /// Population in millions.
    static let populations: [String: Double] = [
        "zone_1": 25, "zone_2": 36, "zone_3": 33, "zone_4": 7, "zone_5": 22, "zone_6": 9, "zone_7": 8,
    ]

    /// mix[zone][segment], percent of the zone's people; each zone sums to 100.
    static let mix: [String: [SegmentId: Double]] = [
        "zone_1": [.urbanMiddle: 38, .workers: 21, .rural: 3, .youth: 18, .entrepreneurs: 9, .retirees: 10, .periphery: 1],
        "zone_2": [.urbanMiddle: 16, .workers: 43, .rural: 11, .youth: 12, .entrepreneurs: 5, .retirees: 11, .periphery: 2],
        "zone_3": [.urbanMiddle: 4, .workers: 14, .rural: 62, .youth: 7, .entrepreneurs: 3, .retirees: 9, .periphery: 1],
        "zone_4": [.urbanMiddle: 12, .workers: 39, .rural: 23, .youth: 9, .entrepreneurs: 5, .retirees: 9, .periphery: 3],
        "zone_5": [.urbanMiddle: 29, .workers: 29, .rural: 7, .youth: 16, .entrepreneurs: 11, .retirees: 6, .periphery: 2],
        "zone_6": [.urbanMiddle: 9, .workers: 25, .rural: 43, .youth: 9, .entrepreneurs: 4, .retirees: 8, .periphery: 2],
        "zone_7": [.urbanMiddle: 7, .workers: 14, .rural: 18, .youth: 9, .entrepreneurs: 3, .retirees: 6, .periphery: 43],
    ]

    /// d[s][r]: the share of segment `segment` that lives in each zone, in
    /// percent (sums to 100 over the zones).
    static func distribution(_ segment: SegmentId) -> [String: Double] {
        var raw: [String: Double] = [:]
        for zone in zoneIds {
            raw[zone] = (populations[zone] ?? 0) * (mix[zone]?[segment] ?? 0)
        }
        // Summed in zone order, never Dictionary order (§8.2.7: bit-stable).
        let total = zoneIds.reduce(0.0) { $0 + (raw[$1] ?? 0) }
        guard total > 0 else { return [:] }
        return raw.mapValues { $0 / total * 100 }
    }

    /// The zones a game actually has, in sorted order; a bare game with no
    /// regions runs on the pseudo-zone the bootstrap seeds.
    static func zones(in game: Game) -> [String] {
        let ids = game.regions.map(\.regionId).sorted()
        return ids.isEmpty ? [SocietyService.pseudoRegionId] : ids
    }
}
