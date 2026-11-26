//
//  Game.swift
//  Nomenklatura
//
//  Core game state model
//

import Foundation
import SwiftData
import os.log

@Model
final class Game {
    // MARK: - Constants
    static let defaultStorySummary = "The new General Secretary takes power after the sudden death of the previous leader. The Standing Committee is fractured, and rivals circle."

    // MARK: - Shared Encoders (Performance Optimization)
    // JSONDecoder/JSONEncoder are Sendable, safe to use across actor boundaries
    private static let sharedDecoder = JSONDecoder()
    private static let sharedEncoder = JSONEncoder()

    // MARK: - Transient Caches (Not Persisted)
    @Transient private var _pendingDynamicEventsCache: [DynamicEvent]?
    @Transient private var _dynamicEventCooldownsCache: [String: Int]?
    @Transient private var _documentConsequencesCache: [ScheduledConsequence]?
    @Transient private var _pendingProjectsCache: [PendingProject]?
    @Transient private var _activeShowTrialsCache: [ShowTrial]?
    @Transient private var _earnedBadgesCache: [EarnedBadge]?
    @Transient private var _trackAffinityCache: TrackAffinityScores?
    @Transient private var _activePlotThreadsCache: [PlotThread]?
    @Transient private var _resolvedPlotThreadsCache: [PlotThread]?
    @Transient private var _aggregatedPolicyEffectsCache: PolicyEffects?

    // Core-loop redesign, step 1 (TurnLoop.swift, Cause.swift, Opinion.swift).
    // Transient: rebuilt from `variables` on load, never part of the schema.
    /// The decoded `turn_loop` (read on every stat change).
    @Transient var turnLoopCache: TurnLoop?
    /// Open cause frames, innermost last.
    @Transient var causeStack: [Cause] = []
    /// Nesting depth of `beginCauseBatch` (the night holds flushes).
    @Transient var causeBatchDepth: Int = 0
    /// Stat changes not yet written to `variables["causal_ledger"]`.
    @Transient var causalBuffer: [CausalEntry] = []
    /// The decoded ledger as last written.
    @Transient var causalLedgerCache: CausalLedger?
    /// The opinion recorder's per-frame snapshots (characterId → feeling
    /// term), innermost last; owned by `OpinionRecorder`.
    @Transient var opinionFrameStack: [[String: Double]] = []
    /// Opinion memories recorded but not yet written; owned by `OpinionRecorder`.
    @Transient var opinionBuffer: [OpinionMemory] = []
    @Transient private var _patronCache: GameCharacter?
    @Transient private var _rivalCache: GameCharacter?
    @Attribute(.unique) var id: UUID
    var campaignId: String
    var replaySeed: String = UUID().uuidString  // Per-game seed mixed into AI scenario cache keys so replays generate fresh content
    var turnNumber: Int
    var phase: String  // briefing, decision, outcome, directive, personalAction

    // National Stats (0-100)
    var stability: Int
    var popularSupport: Int
    var militaryLoyalty: Int
    var eliteLoyalty: Int
    var treasury: Int
    var industrialOutput: Int
    var foodSupply: Int
    var internationalStanding: Int
    var worldTension: Int = 30             // 0-100, the long frost between the blocs baseline tension (HIGH is bad)
    var militaryReadiness: Int = 50        // 0-100, armed forces preparedness

    // Personal Stats (0-100)
    var standing: Int
    var patronFavor: Int
    var rivalThreat: Int
    var network: Int

    // Reputation traits (0-100)
    var reputationCompetent: Int
    var reputationLoyal: Int
    var reputationCunning: Int
    var reputationRuthless: Int

    // Personal Wealth/Corruption (0-100)
    var personalWealth: Int         // Accumulated wealth from corruption
    var wealthVisibility: Int       // How noticed your wealth is
    var corruptionEvidence: Int     // Documented proof against you

    // Position on ladder (index, 0 = bottom)
    var currentPositionIndex: Int
    var currentTrack: String  // CareerTrack.rawValue - "shared", "capital", "regional"
    var currentExpandedTrack: String = "shared"  // ExpandedCareerTrack.rawValue - specific bureau path
    var actionPoints: Int
    var directivePoints: Int  // Points available for issuing bureau directives (default 2 per turn)

    // Bureau neglect tracking — how many consecutive turns each bureau has been
    // ignored, keyed by ExpandedCareerTrack.rawValue. Incremented each turn a
    // bureau receives no directive; reset to 0 when a directive is issued OR
    // after the chief acts on accumulated neglect. See BureauChiefAgencyService.
    // Stored as encoded Data blob (matching the convention for [String: Int]
    // properties on this @Model) and accessed via the `bureauNeglectTurns`
    // computed property below.
    var bureauNeglectTurnsData: Data?

    // Policy/Resistance system
    var resistanceAccumulation: Int  // 0-100, danger of backlash from forced policies
    var policiesForced: Int          // Count of decrees issued
    var coalitionStrength: Int       // Opposition power building against player

    // Flags and variables (flexible state)
    var flags: [String]
    var variables: [String: String]
    var usedFallbacks: [String]
    var usedActionsThisTurn: [String]  // Track actions used this turn to prevent repeats
    var characterInteractionsThisTurn: Int  // Limit interactions per turn (max 2)
    var lastInteractionTurn: Int  // Track last turn with character interaction
    var lastPatronInteractionTurn: Int  // Track last turn player interacted with patron (for decay)

    // Scenario pacing (persisted for proper variety)
    var consecutiveDecisionEvents: Int  // Tracks how many decisions in a row
    var lastNewspaperTurn: Int          // Last turn newspaper appeared
    var recentScenarioCategories: [String]  // Recent categories for variety

    // Achievement streak counters (incremented in recordAllStatHistory).
    // History arrays are capped at 20 entries, so sustained-stat achievements
    // beyond that window (Father of the Nation = 50, Supreme Commander = 30)
    // need dedicated counters. Reset to 0 whenever the stat drops below threshold.
    var consecutiveTurnsStabilityHigh: Int = 0           // stability >= 90 streak
    var consecutiveTurnsMilitaryLoyaltyHigh: Int = 0     // militaryLoyalty >= 90 streak

    // Dynamic events system
    var pendingDynamicEventsData: Data?  // Encoded [DynamicEvent]
    var lastDynamicEventTurn: Int        // Last turn a dynamic event fired
    var consecutiveEventTurns: Int       // For pacing - quiet turns after events
    var dynamicEventCooldownsData: Data? // Encoded [String: Int] for type cooldowns

    // Document decision consequences
    var documentConsequencesData: Data?  // Encoded [ScheduledConsequence] - delayed effects from desk decisions

    // Narrative Memory system
    var storySummary: String             // AI-maintained narrative summary (~1500 chars max)
    var activePlotThreadsData: Data?     // Encoded [PlotThread] - ongoing story threads
    var resolvedPlotThreadsData: Data?   // Encoded [PlotThread] - completed threads (for reference)
    var keyNarrativeMoments: [String]    // Most important story beats (max 10, oldest pruned)

    // Game status
    var status: String  // active, won, lost, abandoned
    var endReason: String?

    // Player faction selection
    var playerFactionId: String?  // ID of chosen player faction

    // Track Affinity System (6-track career branching)
    var trackAffinityData: Data?          // Encoded TrackAffinityScores
    var trackCommitmentStatus: String     // TrackCommitmentStatus.rawValue
    var committedTrack: String?           // ExpandedCareerTrack.rawValue if committed
    var trackApexPositionsHeld: [String]  // Track IDs where player held apex position

    // Badge/Achievement System
    var earnedBadgesData: Data?           // Encoded [EarnedBadge]
    var badgeProgressData: Data?          // Encoded badge progress tracking

    // Dynasty/Heir System
    var designatedHeirId: String?         // Character ID of designated heir
    var heirRelationship: String?         // HeirRelationship.rawValue
    var dynastySuccessions: Int           // Number of times dynasty has passed to heir
    var dynastyStartTurn: Int             // Turn the current dynasty started (for tracking)

    // Power Consolidation (for law changes)
    var powerConsolidationScore: Int      // 0-100, accumulated power for institutional changes
    var lawsModifiedCount: Int            // Number of laws player has changed
    var termLimitsAbolished: Bool         // Has player abolished term limits

    // Show Trials System
    var activeShowTrialsData: Data?       // Encoded [ShowTrial] - ongoing show trials

    // Anti-Corruption Campaign System
    var activeAntiCorruptionCampaignData: Data?  // Encoded AntiCorruptionCampaign

    // Journal System (auto-added noteworthy information)
    var journalEntriesData: Data?  // Encoded [JournalEntry]

    // Intelligence Alert System (player-initiated notes)
    var pendingAlertsData: Data?           // Encoded [IntelligenceAlert] - awaiting player decision
    var dismissedAlertHashesData: Data?    // Encoded Set<String> - hashes of dismissed alerts

    // Multi-turn Projects System (construction, reforms, etc.)
    var pendingProjectsData: Data?  // Encoded [PendingProject]

    // Economy System
    var lastEconomicReport: Data?  // Encoded EconomicReport from EconomyService
    var budgetPrioritiesData: Data?  // Encoded [String: Int] budget allocation percentages

    // Surplus streak — counts consecutive turns with positive EconomicReport.netChange.
    // Every 3 surplus turns awards +1 eliteLoyalty (positive feedback for sustained
    // good governance). Resets to 0 on any deficit turn or after firing the bonus.
    var consecutiveSurplusTurns: Int = 0

    // Per-Sector Budget Allocation (encoded [String: Int] mapping EconomicSector.rawValue -> %)
    var sectorBudgetData: Data?

    // Foreign Loans (encoded [ForeignLoan])
    var foreignLoansData: Data?

    // Economic Macro Indicators (1940s-60s era)
    var gdpIndex: Int = 100                    // National Product index (base 100)
    var inflationRate: Int = 5                 // Annual percentage (0-100+)
    var unemploymentRate: Int = 5              // Percentage (0-50)
    var giniCoefficient: Int = 28              // Inequality measure (0-100)
    var tradeBalance: Int = 0                  // Positive = surplus

    // Trade Policy
    // DEPRECATED 2026-05: The tariff picker UI in TradeManagementView was removed.
    // This stored property is retained for SwiftData schema stability — do not delete
    // (deletion would require a schema migration). Default value is preserved; no service
    // reads it anymore. Future cleanup: drop in a major schema bump.
    var tariffLevel: String = "standard"       // none, low, standard, high, prohibitive
    // DEPRECATED 2026-05: The per-country embargo toggle UI was removed in favor of an
    // auto-rule (relationshipScore < -50 → trade auto-suspended). This property is
    // retained for SwiftData schema stability and existing saves; never mutated by code
    // after removal. Future cleanup: drop in a major schema bump.
    var embargoedCountriesData: Data?          // Encoded [String] of embargoed countryIds

    // Sector breakdown (percentage of National Product)
    var agricultureShare: Int = 20             // Collective farms, state farms
    var industryShare: Int = 50                // Heavy industry, manufacturing
    var servicesShare: Int = 30                // Retail, services

    // Economic system type (derived from policies)
    var economicSystemType: String = "marketSocialism"  // EconomicSystemType.rawValue

    // Five-Year Plan tracking
    var currentFiveYearPlan: Int = 1           // Which plan we're on (1st, 2nd, etc.)
    var fiveYearPlanYear: Int = 1              // Year within current plan (1-5)
    var planTargetsMet: Int = 0                // Cumulative targets met this plan (out of 20 possible)
    var planTargetsData: Data?                 // Encoded FiveYearPlanTargets
    var planPerformanceScore: Int = 50         // 0-100, overall plan performance
    var completedPlanCount: Int = 0            // Plans fully completed (regardless of rating)
    var stakhanovitePlanCount: Int = 0         // Plans completed at the 4/4 Pacesetter rating (stored name kept: schema)

    // Strategic resources (Phase 3.1 + 3.2)
    var currentTechEraRaw: Int = 0             // TechEra.rawValue — advances when plans complete
    var strategicReservesData: Data?           // Encoded [StrategicResource.rawValue: Int]
    var lastSupplyChainResultData: Data?       // Encoded SupplyChainResult — what the engine did last turn

    // Economic history (for trends)
    var gdpHistoryData: Data?                  // Encoded [Int] - last 20 turns of GDP
    var inflationHistoryData: Data?            // Encoded [Int] - last 20 turns of inflation rate
    var unemploymentHistoryData: Data?         // Encoded [Int] - last 20 turns of unemployment rate
    var sectorPerformanceData: Data?           // Encoded [String: SectorPerformance]
    var sectorFocusData: Data?                 // Encoded [String: String] - sector rawValue -> focusId

    // Personal stat history (for sparklines)
    var standingHistoryData: Data?             // Encoded [Int] - last 20 turns
    var networkHistoryData: Data?              // Encoded [Int] - last 20 turns
    var patronFavorHistoryData: Data?          // Encoded [Int] - last 20 turns
    var rivalThreatHistoryData: Data?          // Encoded [Int] - last 20 turns

    // National stat history (for sparklines)
    var stabilityHistoryData: Data?            // Encoded [Int] - last 20 turns
    var popularSupportHistoryData: Data?       // Encoded [Int] - last 20 turns
    var militaryLoyaltyHistoryData: Data?      // Encoded [Int] - last 20 turns
    var eliteLoyaltyHistoryData: Data?         // Encoded [Int] - last 20 turns
    var treasuryHistoryData: Data?             // Encoded [Int] - last 20 turns
    var industrialOutputHistoryData: Data?     // Encoded [Int] - last 20 turns
    var foodSupplyHistoryData: Data?           // Encoded [Int] - last 20 turns
    var internationalStandingHistoryData: Data? // Encoded [Int] - last 20 turns

    // Career events for timeline
    var careerEventsData: Data?                // Encoded [CareerEvent] - all career milestones

    // Term/Tenure tracking
    var termsServed: Int                  // Number of complete terms as General Secretary
    var turnsInCurrentPosition: Int       // Turns in current position
    var turnsAsGeneralSecretary: Int      // Total turns as General Secretary

    // Chairman's Decree pool — unilateral power that bypasses Standing Committee at steep political cost.
    // Regenerates 1 charge every 50 turns, capped at 3 stockpiled.
    var decreeChargesRemaining: Int = 3
    var lastDecreeRegenTurn: Int = 0

    // Pending position offers (encoded)
    var pendingPositionOffersData: Data?

    // Relationships
    @Relationship(deleteRule: .cascade) var characters: [GameCharacter]
    @Relationship(deleteRule: .cascade) var factions: [GameFaction]
    @Relationship(deleteRule: .cascade) var events: [GameEvent]
    @Relationship(deleteRule: .cascade) var positionHistory: [PositionHolder]
    @Relationship(deleteRule: .cascade) var deskDocuments: [DeskDocument]
    @Relationship(deleteRule: .cascade) var successorRelationships: [SuccessionRelationship]
    @Relationship(deleteRule: .cascade) var purgeCampaigns: [PurgeCampaign]

    // New Relationships - Regions, Countries, Laws
    @Relationship(deleteRule: .cascade) var regions: [Region]
    @Relationship(deleteRule: .cascade) var foreignCountries: [ForeignCountry]
    @Relationship(deleteRule: .cascade) var laws: [Law]
    @Relationship(deleteRule: .cascade) var positionOffers: [PositionOffer]
    @Relationship(deleteRule: .cascade) var tradeAgreements: [TradeAgreement]

    // World Event History (persistent record of international events)
    @Relationship(deleteRule: .cascade) var worldEventHistory: [WorldEventRecord]

    // NPC-to-NPC Relationships (for autonomous political dynamics)
    @Relationship(deleteRule: .cascade) var npcRelationships: [NPCRelationship]

    // Policy Slots (institutional policies across 8 institutions)
    @Relationship(deleteRule: .cascade) var policySlots: [PolicySlot]

    // People's Congress sessions (rubber-stamp legislature)
    @Relationship(deleteRule: .cascade) var congressSessions: [CongressSession]

    // Standing Committee (inner circle of power)
    @Relationship(deleteRule: .cascade) var standingCommittee: StandingCommittee?

    // The Chairman's household (family-as-vulnerability system)
    @Relationship(deleteRule: .cascade) var playerFamily: PlayerFamily?

    // Historical Sessions (pre-game history Year 1-43)
    @Relationship(deleteRule: .cascade) var historicalSessions: [HistoricalSession]

    // Codex Communication System (NPC-to-Player messaging)
    @Relationship(deleteRule: .cascade) var codexMessages: [CodexMessage]

    var createdAt: Date
    var updatedAt: Date

    init(campaignId: String) {
        self.id = UUID()
        self.campaignId = campaignId
        self.replaySeed = UUID().uuidString
        self.turnNumber = 1
        self.phase = GamePhase.briefing.rawValue

        // Default national stats (will be overridden by campaign config)
        self.stability = 50
        self.popularSupport = 50
        self.militaryLoyalty = 60
        self.eliteLoyalty = 55
        self.treasury = 55
        self.industrialOutput = 50
        self.foodSupply = 45
        self.internationalStanding = 50
        self.worldTension = 30
        self.militaryReadiness = 50

        // Default personal stats (General Secretary starting values)
        self.standing = 65           // Elected, not dominant
        self.patronFavor = 50        // Establishment support (repurposed from patron concept)
        self.rivalThreat = 60        // Rivals are active from day 1
        self.network = 40            // Existing connections as new leader

        // Default reputation
        self.reputationCompetent = 55
        self.reputationLoyal = 60
        self.reputationCunning = 20
        self.reputationRuthless = 20

        // Default wealth/corruption (start clean)
        self.personalWealth = 0
        self.wealthVisibility = 0
        self.corruptionEvidence = 0

        self.currentPositionIndex = 8  // General Secretary — the game is about keeping power
        self.currentTrack = CareerTrack.shared.rawValue
        self.currentExpandedTrack = ExpandedCareerTrack.shared.rawValue  // Gen Sec is on shared track
        self.actionPoints = BalanceConfig.actionPointsPerTurn
        self.directivePoints = 2
        self.bureauNeglectTurnsData = nil

        // Policy/Resistance system
        self.resistanceAccumulation = 0
        self.policiesForced = 0
        self.coalitionStrength = 0

        // Economic macro indicators (Market Socialism starting state)
        self.gdpIndex = 100
        self.inflationRate = 8        // Moderate inflation typical of socialist transition
        self.unemploymentRate = 4     // Low official unemployment
        self.giniCoefficient = 28     // Moderate inequality
        self.tradeBalance = 5         // Slight surplus

        // Sector breakdown (heavy industry emphasis)
        self.agricultureShare = 20
        self.industryShare = 50
        self.servicesShare = 30

        // Economic system
        self.economicSystemType = EconomicSystemType.marketSocialism.rawValue

        // Five-Year Plan: the game opens in the third year of the 20th plan
        // (Years 102–106), which completes at turn 12.
        self.currentFiveYearPlan = BalanceConfig.openingFiveYearPlan
        self.fiveYearPlanYear = BalanceConfig.openingFiveYearPlanYear
        self.planTargetsMet = 0

        self.flags = []
        self.variables = [:]
        self.usedFallbacks = []
        self.usedActionsThisTurn = []
        self.characterInteractionsThisTurn = 0
        self.lastInteractionTurn = 0
        self.lastPatronInteractionTurn = 0

        // Scenario pacing
        self.consecutiveDecisionEvents = 0
        self.lastNewspaperTurn = 0
        self.recentScenarioCategories = []

        // Dynamic events system
        self.pendingDynamicEventsData = nil
        self.lastDynamicEventTurn = 0
        self.consecutiveEventTurns = 0
        self.dynamicEventCooldownsData = nil

        // Narrative Memory system
        self.storySummary = Game.defaultStorySummary
        self.activePlotThreadsData = nil
        self.resolvedPlotThreadsData = nil
        self.keyNarrativeMoments = []

        self.status = GameStatus.active.rawValue

        // Track Affinity System
        self.trackAffinityData = nil
        self.trackCommitmentStatus = TrackCommitmentStatus.uncommitted.rawValue
        self.committedTrack = nil
        self.trackApexPositionsHeld = []

        // Badge/Achievement System
        self.earnedBadgesData = nil
        self.badgeProgressData = nil

        // Dynasty/Heir System
        self.designatedHeirId = nil
        self.heirRelationship = nil
        self.dynastySuccessions = 0
        self.dynastyStartTurn = 1

        // Power Consolidation
        self.powerConsolidationScore = 20  // Some initial power as new GS, but far from absolute
        self.lawsModifiedCount = 0
        self.termLimitsAbolished = false

        // Term/Tenure tracking
        self.termsServed = 0
        self.turnsInCurrentPosition = 0
        self.turnsAsGeneralSecretary = 0

        // Chairman's Decree pool — start with 3 charges; regen every 50 turns, capped at 3.
        self.decreeChargesRemaining = 3
        self.lastDecreeRegenTurn = 0

        // Position offers
        self.pendingPositionOffersData = nil

        self.characters = []
        self.factions = []
        self.events = []
        self.positionHistory = []
        self.successorRelationships = []
        self.purgeCampaigns = []
        self.deskDocuments = []

        // New relationships
        self.regions = []
        self.foreignCountries = []
        self.laws = []
        self.positionOffers = []
        self.tradeAgreements = []

        // World event history
        self.worldEventHistory = []

        // NPC-to-NPC relationships
        self.npcRelationships = []

        // Policy slots (will be populated by PolicyService.initializePolicies)
        self.policySlots = []

        // People's Congress sessions
        self.congressSessions = []

        // Historical sessions (generated on game start)
        self.historicalSessions = []

        // Codex communication system
        self.codexMessages = []

        self.createdAt = Date()
        self.updatedAt = Date()

        // Pre-populate economic data so the economy feels alive from Turn 1
        seedEconomicData()
    }
}

// MARK: - Strategic Reserves Codec (Phase 3.1)

private let strategicReserveLogger = Logger(subsystem: "com.ryanrudat.Nomenklatura", category: "StrategicReserves")

private func decodeStrategicReserves(from data: Data?) -> [StrategicResource: Int] {
    guard let data = data else { return [:] }
    do {
        let raw = try JSONDecoder().decode([String: Int].self, from: data)
        var result: [StrategicResource: Int] = [:]
        for (key, value) in raw {
            if let resource = StrategicResource(rawValue: key) {
                result[resource] = value
            }
        }
        return result
    } catch {
        strategicReserveLogger.error("Failed to decode strategic reserves: \(error.localizedDescription)")
        return [:]
    }
}

private func encodeStrategicReserves(_ reserves: [StrategicResource: Int]) -> Data? {
    guard !reserves.isEmpty else { return nil }
    let raw = Dictionary(uniqueKeysWithValues: reserves.map { ($0.key.rawValue, $0.value) })
    do {
        return try JSONEncoder().encode(raw)
    } catch {
        strategicReserveLogger.error("Failed to encode strategic reserves: \(error.localizedDescription)")
        return nil
    }
}

// MARK: - Game Phase

enum GamePhase: String, Codable, CaseIterable {
    case briefing
    case standingCommittee
    case decision
    case outcome
    case directive
    case personalAction

    var displayName: String {
        switch self {
        case .briefing: return "Briefing"
        case .standingCommittee: return "Standing Committee"
        case .decision: return "Decision"
        case .outcome: return "Outcome"
        case .directive: return "Directive"
        case .personalAction: return "Personal Action"
        }
    }

    /// 1-indexed step in the canonical 6-phase turn cycle.
    var stepNumber: Int {
        switch self {
        case .briefing: return 1
        case .standingCommittee: return 2
        case .decision: return 3
        case .outcome: return 4
        case .directive: return 5
        case .personalAction: return 6
        }
    }

    /// Compact label for ScreenHeader: "PHASE 4/6 · OUTCOME".
    var badgeText: String {
        "PHASE \(stepNumber)/6 · \(displayName.uppercased())"
    }
}

// MARK: - Game Status

enum GameStatus: String, Codable, CaseIterable {
    case active
    case won
    case lost
    case abandoned
}

// MARK: - Career Track

enum CareerTrack: String, Codable, CaseIterable, Sendable {
    case shared     // Positions before branching (Party Official, Junior Politburo) and after merging (Deputy Gen Sec, Gen Sec)
    case capital    // Central apparatus in Kestrane - ministries, Politburo politics
    case regional   // Provincial/Republic governance - regional first secretaries

    var displayName: String {
        switch self {
        case .shared: return "Party"
        case .capital: return "Kestrane"
        case .regional: return "Provincial"
        }
    }

    var description: String {
        switch self {
        case .shared:
            return "The common path all Party members travel"
        case .capital:
            return "The halls of power in Kestrane - ministries, committees, and Politburo intrigue"
        case .regional:
            return "The distant zones and territories - where you build your own power base"
        }
    }
}

// MARK: - Computed Properties

extension Game {
    /// Phase 3.1: Strategic resource stockpiles held by the state.
    /// Per-resource integer counts (units; abstract scale chosen so
    /// daily-life sectors and military draw from the same pool).
    var strategicReserves: [StrategicResource: Int] {
        get { decodeStrategicReserves(from: strategicReservesData) }
        set { strategicReservesData = encodeStrategicReserves(newValue) }
    }

    /// Convenience: current stockpile of a single resource.
    func reserve(of resource: StrategicResource) -> Int {
        strategicReserves[resource] ?? 0
    }

    /// Phase 3.1: Current technology era. Advances when Five-Year Plans
    /// complete with sufficient ratings (logic in FiveYearPlanService).
    /// Plans completed at the Pacesetter rating, by the setting's name. The
    /// stored property keeps its old name so the SwiftData schema is untouched.
    var pacesetterPlanCount: Int {
        get { stakhanovitePlanCount }
        set { stakhanovitePlanCount = newValue }
    }

    /// At game start: the Networked era. Caps at .autonomous.
    var currentTechEra: TechEra {
        TechEra(rawValue: currentTechEraRaw) ?? .networked
    }

    /// Whether a strategic resource is unlocked for the player's current era.
    func canUse(_ resource: StrategicResource) -> Bool {
        currentTechEra >= resource.minimumTechEra
    }

    /// Decoded SupplyChainResult from the most recent turn's processing.
    /// Returns nil before the engine has run for the first time.
    var lastSupplyChainResult: SupplyChainResult? {
        decodeSupplyChainResult(from: lastSupplyChainResultData)
    }

    var currentPhase: GamePhase {
        GamePhase(rawValue: phase) ?? .briefing
    }

    var currentStatus: GameStatus {
        GameStatus(rawValue: status) ?? .active
    }

    var currentCareerTrack: CareerTrack {
        CareerTrack(rawValue: currentTrack) ?? .shared
    }

    /// The player's current specialized bureau/track (e.g., securityServices, foreignAffairs)
    var playerExpandedTrack: ExpandedCareerTrack {
        ExpandedCareerTrack(rawValue: currentExpandedTrack) ?? .shared
    }

    /// Policy abilities available at current position
    var availablePolicyAbilities: [PolicyAbility] {
        PolicyAbility.availableAbilities(forPositionIndex: currentPositionIndex)
    }

    /// Whether player can participate in policy system at all
    /// Player is General Secretary — always true
    var canParticipateInPolicies: Bool {
        true
    }

    /// The resolved ladder position for the player's current office and rank.
    var resolvedCurrentPosition: LadderPosition? {
        let config = CampaignLoader.shared.loadCampaign(id: campaignId)
            ?? CampaignLoader.shared.currentCampaign()
        let positionsAtIndex = config.ladder.filter { $0.index == currentPositionIndex }

        guard !positionsAtIndex.isEmpty else { return nil }
        if positionsAtIndex.count == 1 { return positionsAtIndex[0] }

        if let exactTrackMatch = positionsAtIndex.first(where: { $0.expandedTrack == playerExpandedTrack }) {
            return exactTrackMatch
        }

        if let committedTrack = currentCommittedTrack,
           let committedMatch = positionsAtIndex.first(where: { $0.expandedTrack == committedTrack }) {
            return committedMatch
        }

        return positionsAtIndex.first(where: { $0.expandedTrack == .shared }) ?? positionsAtIndex[0]
    }

    /// The player's effective office track for authority/document routing.
    var effectiveOfficeTrack: ExpandedCareerTrack {
        if currentPositionIndex >= 7 {
            return .shared
        }

        if playerExpandedTrack != .shared {
            return playerExpandedTrack
        }

        return currentCommittedTrack ?? .shared
    }

    /// The player's current position title from the campaign ladder
    var currentPositionName: String {
        resolvedCurrentPosition?.title ?? "General Secretary"
    }

    var nationalStats: [(name: String, value: Int, key: String)] {
        [
            ("Stability", stability, "stability"),
            ("Popular Support", popularSupport, "popularSupport"),
            ("Military Loyalty", militaryLoyalty, "militaryLoyalty"),
            ("Elite Loyalty", eliteLoyalty, "eliteLoyalty"),
            ("Treasury", treasury, "treasury"),
            ("Industrial Output", industrialOutput, "industrialOutput"),
            ("Food Supply", foodSupply, "foodSupply"),
            ("International Standing", internationalStanding, "internationalStanding")
        ]
    }

    var personalStats: [(name: String, value: Int, key: String)] {
        [
            ("Standing", standing, "standing"),
            ("Patron Favor", patronFavor, "patronFavor"),
            ("Rival Threat", rivalThreat, "rivalThreat"),
            ("Network", network, "network")
        ]
    }

    func statLevel(for value: Int) -> StatLevel {
        switch value {
        case 70...: return .high
        case 40..<70: return .medium
        default: return .low
        }
    }

    var patron: GameCharacter? {
        if let cached = _patronCache, cached.isPatron && cached.status == CharacterStatus.active.rawValue {
            return cached
        }
        let found = characters.first { $0.isPatron && $0.status == CharacterStatus.active.rawValue }
        _patronCache = found
        return found
    }

    var primaryRival: GameCharacter? {
        if let cached = _rivalCache, cached.isRival && cached.status == CharacterStatus.active.rawValue {
            return cached
        }
        let found = characters.first { $0.isRival && $0.status == CharacterStatus.active.rawValue }
        _rivalCache = found
        return found
    }

    /// Invalidate character role caches (call when patron/rival changes)
    func invalidateCharacterRoleCaches() {
        _patronCache = nil
        _rivalCache = nil
    }

    /// The player's selected faction configuration
    var playerFaction: PlayerFactionConfig? {
        guard let factionId = playerFactionId else { return nil }
        return PlayerFactionConfig.faction(withId: factionId)
    }

    // MARK: - Codex Communication

    /// Number of unread Codex messages
    var unreadCodexCount: Int {
        codexMessages.filter { !$0.isRead && !$0.isArchived }.count
    }

    /// Unread Codex messages sorted by priority and time
    var unreadCodexMessages: [CodexMessage] {
        codexMessages
            .filter { !$0.isRead && !$0.isArchived }
            .sorted { msg1, msg2 in
                // Sort by priority first, then by timestamp (newest first)
                if msg1.codexPriority.sortOrder != msg2.codexPriority.sortOrder {
                    return msg1.codexPriority.sortOrder < msg2.codexPriority.sortOrder
                }
                return msg1.timestamp > msg2.timestamp
            }
    }

    /// All active (non-archived) Codex messages
    var activeCodexMessages: [CodexMessage] {
        codexMessages
            .filter { !$0.isArchived }
            .sorted { $0.timestamp > $1.timestamp }
    }

    /// Messages requiring response from the player
    var pendingResponses: [CodexMessage] {
        codexMessages.filter { $0.requiresResponse && $0.playerResponseId == nil && !$0.isArchived }
    }

    /// Get messages in a conversation thread
    func codexThread(for threadId: UUID) -> [CodexMessage] {
        codexMessages
            .filter { $0.threadId == threadId }
            .sorted { $0.timestamp < $1.timestamp }
    }

    /// Get messages from a specific character
    func codexMessages(from characterId: String) -> [CodexMessage] {
        codexMessages
            .filter { $0.senderId == characterId }
            .sorted { $0.timestamp > $1.timestamp }
    }

    /// Get the count of messages in a thread
    func codexThreadCount(for threadId: UUID) -> Int {
        codexMessages.filter { $0.threadId == threadId }.count
    }

    /// Check if thread has unread messages
    func codexThreadHasUnread(for threadId: UUID) -> Bool {
        codexMessages.contains { $0.threadId == threadId && !$0.isRead && !$0.isArchived }
    }

    /// Get unique thread IDs with their latest message (for grouping)
    var codexThreadSummaries: [(threadId: UUID, latestMessage: CodexMessage, messageCount: Int, hasUnread: Bool)] {
        var threadMap: [UUID: [CodexMessage]] = [:]

        for message in codexMessages where !message.isArchived {
            guard let threadId = message.threadId else { continue }
            threadMap[threadId, default: []].append(message)
        }

        return threadMap.compactMap { threadId, messages in
            guard let latest = messages.max(by: { $0.timestamp < $1.timestamp }) else { return nil }
            let hasUnread = messages.contains { !$0.isRead }
            return (threadId, latest, messages.count, hasUnread)
        }.sorted { $0.latestMessage.timestamp > $1.latestMessage.timestamp }
    }

    /// Get the conversation partner name for a thread
    func codexThreadPartner(for threadId: UUID) -> (name: String, title: String?)? {
        let thread = codexThread(for: threadId)
        guard let firstNPC = thread.first(where: { $0.senderId != "player" }) else { return nil }
        return (firstNPC.senderName, firstNPC.senderTitle)
    }

    // MARK: - Policy Slots

    /// Get policy slots for a specific institution
    func policySlots(for institution: Institution) -> [PolicySlot] {
        policySlots.filter { $0.institution == institution }
            .sorted { $0.name < $1.name }
    }

    /// Get a specific policy slot by ID
    func policySlot(withId slotId: String) -> PolicySlot? {
        policySlots.first { $0.slotId == slotId }
    }

    /// Get all current policy effects aggregated (cached)
    var aggregatedPolicyEffects: PolicyEffects {
        if let cached = _aggregatedPolicyEffectsCache { return cached }

        var effects = PolicyEffects()
        for slot in policySlots {
            if let currentOpt = slot.currentOption {
                effects.stabilityModifier += currentOpt.effects.stabilityModifier
                effects.popularSupportModifier += currentOpt.effects.popularSupportModifier
                effects.eliteLoyaltyModifier += currentOpt.effects.eliteLoyaltyModifier
                effects.economicOutputModifier += currentOpt.effects.economicOutputModifier
                effects.militaryLoyaltyModifier += currentOpt.effects.militaryLoyaltyModifier
                effects.internationalStandingModifier += currentOpt.effects.internationalStandingModifier
                effects.securityEffectiveness += currentOpt.effects.securityEffectiveness
                effects.regionalControlModifier += currentOpt.effects.regionalControlModifier

                // Aggregate faction modifiers
                for (factionId, modifier) in currentOpt.effects.factionModifiers {
                    effects.factionModifiers[factionId, default: 0] += modifier
                }

                // Aggregate special flags (any policy enabling counts)
                if currentOpt.effects.enablesDecrees { effects.enablesDecrees = true }
                if currentOpt.effects.enablesPurges { effects.enablesPurges = true }
                if currentOpt.effects.enablesReforms { effects.enablesReforms = true }
                if currentOpt.effects.enablesAutonomy { effects.enablesAutonomy = true }
                if currentOpt.effects.preventsSuccession { effects.preventsSuccession = true }
                if currentOpt.effects.triggersUnrest { effects.triggersUnrest = true }
            }
        }
        _aggregatedPolicyEffectsCache = effects
        return effects
    }

    /// Invalidate policy effects cache (call when policies change)
    func invalidatePolicyCache() {
        _aggregatedPolicyEffectsCache = nil
    }

    /// Invalidate all transient caches (call at turn start or major state change)
    func invalidateAllCaches() {
        _pendingDynamicEventsCache = nil
        _dynamicEventCooldownsCache = nil
        _pendingProjectsCache = nil
        _activeShowTrialsCache = nil
        _earnedBadgesCache = nil
        _trackAffinityCache = nil
        _activePlotThreadsCache = nil
        _resolvedPlotThreadsCache = nil
        _aggregatedPolicyEffectsCache = nil
        _patronCache = nil
        _rivalCache = nil
    }

    /// Count of policies that have been changed from default
    var modifiedPoliciesCount: Int {
        policySlots.filter { $0.hasBeenModified }.count
    }

    /// Whether decrees are currently enabled (by any active policy)
    var decreesEnabled: Bool {
        aggregatedPolicyEffects.enablesDecrees
    }

    /// Whether purges are currently enabled (by any active policy)
    var purgesEnabled: Bool {
        aggregatedPolicyEffects.enablesPurges
    }

    // MARK: - Dynamic Events

    /// Pending dynamic events waiting to be shown (cached)
    var pendingDynamicEvents: [DynamicEvent] {
        get {
            if let cached = _pendingDynamicEventsCache { return cached }
            guard let data = pendingDynamicEventsData else { return [] }
            let decoded = (try? Self.sharedDecoder.decode([DynamicEvent].self, from: data)) ?? []
            _pendingDynamicEventsCache = decoded
            return decoded
        }
        set {
            _pendingDynamicEventsCache = newValue
            pendingDynamicEventsData = try? Self.sharedEncoder.encode(newValue)
        }
    }

    /// Cooldowns by event type (persisted across sessions, cached)
    var dynamicEventCooldowns: [String: Int] {
        get {
            if let cached = _dynamicEventCooldownsCache { return cached }
            guard let data = dynamicEventCooldownsData else { return [:] }
            let decoded = (try? Self.sharedDecoder.decode([String: Int].self, from: data)) ?? [:]
            _dynamicEventCooldownsCache = decoded
            return decoded
        }
        set {
            _dynamicEventCooldownsCache = newValue
            dynamicEventCooldownsData = try? Self.sharedEncoder.encode(newValue)
        }
    }

    // MARK: - Document Consequences

    /// Scheduled consequences from desk document decisions
    var documentConsequences: [ScheduledConsequence] {
        get {
            if let cached = _documentConsequencesCache { return cached }
            guard let data = documentConsequencesData else { return [] }
            let decoded = (try? Self.sharedDecoder.decode([ScheduledConsequence].self, from: data)) ?? []
            _documentConsequencesCache = decoded
            return decoded
        }
        set {
            _documentConsequencesCache = newValue
            documentConsequencesData = try? Self.sharedEncoder.encode(newValue)
        }
    }

    /// Schedule a delayed consequence from a document decision
    func scheduleDocumentConsequence(_ consequence: ScheduledConsequence) {
        var current = documentConsequences
        current.append(consequence)
        documentConsequences = current
    }

    /// Get all document consequences due this turn
    func documentConsequencesDueThisTurn() -> [ScheduledConsequence] {
        documentConsequences.filter { $0.triggerTurn <= turnNumber && !$0.hasTriggered }
    }

    /// Mark a document consequence as triggered
    func markDocumentConsequenceTriggered(id: UUID) {
        var current = documentConsequences
        if let index = current.firstIndex(where: { $0.id == id }) {
            current[index].hasTriggered = true
            documentConsequences = current
        }
    }

    /// Add a dynamic event to the pending queue
    func queueDynamicEvent(_ event: DynamicEvent) {
        var current = pendingDynamicEvents

        // Prevent duplicate prompts in the same turn when multiple systems enqueue
        // effectively identical events (same type/title/body).
        let incomingKey = dynamicEventDeduplicationKey(for: event)
        if current.contains(where: { dynamicEventDeduplicationKey(for: $0) == incomingKey }) {
            return
        }

        current.append(event)
        pendingDynamicEvents = current
    }

    /// Get and remove the next pending dynamic event
    func popNextDynamicEvent() -> DynamicEvent? {
        var current = pendingDynamicEvents
        guard !current.isEmpty else { return nil }

        // Sort by priority and return highest
        current.sort { $0.priority > $1.priority }
        let event = current.removeFirst()
        pendingDynamicEvents = current

        // Update tracking
        lastDynamicEventTurn = turnNumber
        consecutiveEventTurns += 1

        // Update type-specific cooldown
        var cooldowns = dynamicEventCooldowns
        cooldowns[event.eventType.rawValue] = turnNumber
        dynamicEventCooldowns = cooldowns

        return event
    }

    /// Check if an event type is on cooldown
    func isEventTypeOnCooldown(_ type: DynamicEventType) -> Bool {
        guard let lastTurn = dynamicEventCooldowns[type.rawValue] else { return false }
        let cooldown = getCooldownForEventType(type)
        return turnNumber - lastTurn < cooldown
    }

    /// Check if an event type passes the reduced cooldown (for urgent events)
    /// Urgent events wait at least 1 turn instead of full cooldown
    func isEventTypeOnReducedCooldown(_ type: DynamicEventType) -> Bool {
        guard let lastTurn = dynamicEventCooldowns[type.rawValue] else { return true }
        let reducedCooldown = 1  // Urgent events must wait at least 1 turn
        return turnNumber - lastTurn >= reducedCooldown
    }

    private func getCooldownForEventType(_ type: DynamicEventType) -> Int {
        switch type {
        case .patronDirective: return 3
        case .characterSummons: return 4
        case .rivalAction: return 5      // Increased to prevent frequent rival harassment
        case .consequenceCallback: return 2
        case .characterMessage: return 3  // Increased from 2 to space out character interactions
        case .ambientTension: return 3
        case .urgentInterruption: return 4  // Increased from 2 to prevent crisis fatigue
        case .networkIntel: return 3
        case .allyRequest: return 3
        case .worldNews: return 2
        case .institutionalChange: return 5  // SC decisions don't happen frequently
        }
    }

    private func dynamicEventDeduplicationKey(for event: DynamicEvent) -> String {
        let titleKey = event.title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let briefKey = event.briefText
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .prefix(18)
            .joined(separator: " ")
        return "\(event.turnGenerated)|\(event.eventType.rawValue)|\(titleKey)|\(briefKey)"
    }

    /// Reset consecutive event counter (call on quiet turn)
    func resetEventPacing() {
        consecutiveEventTurns = 0
    }

    /// Whether we should force a quiet turn based on pacing
    var shouldForceQuietTurn: Bool {
        consecutiveEventTurns >= 2
    }

    // MARK: - Pending Projects (Multi-turn events)

    /// Active projects that span multiple turns (cached)
    var pendingProjects: [PendingProject] {
        get {
            if let cached = _pendingProjectsCache { return cached }
            guard let data = pendingProjectsData else { return [] }
            let decoded = (try? Self.sharedDecoder.decode([PendingProject].self, from: data)) ?? []
            _pendingProjectsCache = decoded
            return decoded
        }
        set {
            _pendingProjectsCache = newValue
            pendingProjectsData = try? Self.sharedEncoder.encode(newValue)
        }
    }

    /// Add a new project
    func addProject(_ project: PendingProject) {
        var current = pendingProjects
        current.append(project)
        pendingProjects = current
    }

    /// Update a project by ID
    func updateProject(_ project: PendingProject) {
        var current = pendingProjects
        if let index = current.firstIndex(where: { $0.id == project.id }) {
            current[index] = project
            pendingProjects = current
        }
    }

    /// Remove a project by ID
    func removeProject(withId projectId: UUID) {
        var current = pendingProjects
        current.removeAll { $0.id == projectId }
        pendingProjects = current
    }

    /// Get projects that are completing this turn
    func projectsCompletingThisTurn() -> [PendingProject] {
        pendingProjects.filter { $0.shouldComplete(currentTurn: turnNumber) }
    }

    /// Get active (in-progress) projects
    var activeProjects: [PendingProject] {
        pendingProjects.filter { $0.status == .inProgress }
    }

    /// Check if there's a project with matching keywords
    func hasActiveProject(withKeyword keyword: String) -> Bool {
        activeProjects.contains { $0.keywords.contains(keyword.lowercased()) }
    }

    // MARK: - Character Interaction Limits

    /// Maximum character interactions allowed per turn
    static let maxInteractionsPerTurn = 2

    /// Whether player can still interact with characters this turn
    var canInteractWithCharacters: Bool {
        // Reset counter if turn changed
        if lastInteractionTurn != turnNumber {
            return true
        }
        return characterInteractionsThisTurn < Game.maxInteractionsPerTurn
    }

    /// Remaining interactions this turn
    var remainingInteractionsThisTurn: Int {
        if lastInteractionTurn != turnNumber {
            return Game.maxInteractionsPerTurn
        }
        return max(0, Game.maxInteractionsPerTurn - characterInteractionsThisTurn)
    }

    /// Record that an interaction was used this turn
    func useCharacterInteraction() {
        if lastInteractionTurn != turnNumber {
            characterInteractionsThisTurn = 0
            lastInteractionTurn = turnNumber
        }
        characterInteractionsThisTurn += 1
        updatedAt = Date()
    }

    /// Reset interaction counter for new turn (called in GameEngine)
    func resetInteractionsForNewTurn() {
        characterInteractionsThisTurn = 0
        lastInteractionTurn = turnNumber
    }

    /// Check if patron has been neglected (no interaction in 3+ turns)
    /// Used for patron favor decay - favor only decays when neglected
    var isPatronNeglected: Bool {
        let turnsWithoutInteraction = turnNumber - lastPatronInteractionTurn
        return turnsWithoutInteraction >= 3
    }

    // MARK: - Show Trials System

    /// Active show trials in progress (cached)
    var activeShowTrials: [ShowTrial] {
        get {
            if let cached = _activeShowTrialsCache { return cached }
            guard let data = activeShowTrialsData else { return [] }
            let decoded = (try? Self.sharedDecoder.decode([ShowTrial].self, from: data)) ?? []
            _activeShowTrialsCache = decoded
            return decoded
        }
        set {
            _activeShowTrialsCache = newValue
            activeShowTrialsData = try? Self.sharedEncoder.encode(newValue)
        }
    }

    /// Add a new show trial
    func initiateShowTrial(_ trial: ShowTrial) {
        var trials = activeShowTrials
        trials.append(trial)
        activeShowTrials = trials
    }

    /// Update an existing show trial
    func updateShowTrial(_ trial: ShowTrial) {
        var trials = activeShowTrials
        if let index = trials.firstIndex(where: { $0.id == trial.id }) {
            trials[index] = trial
            activeShowTrials = trials
        }
    }

    /// Remove a completed show trial
    func completeShowTrial(id: UUID) {
        var trials = activeShowTrials
        trials.removeAll { $0.id == id }
        activeShowTrials = trials
    }

    /// Get trial for a specific defendant
    func getTrialForDefendant(_ characterId: UUID) -> ShowTrial? {
        activeShowTrials.first { $0.defendantId == characterId }
    }

    // MARK: - Anti-Corruption Campaign System

    /// Active anti-corruption campaign (if any)
    var activeAntiCorruptionCampaign: AntiCorruptionCampaign? {
        get {
            guard let data = activeAntiCorruptionCampaignData else { return nil }
            do {
                return try JSONDecoder().decode(AntiCorruptionCampaign.self, from: data)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to decode activeAntiCorruptionCampaign (\(data.count) bytes): \(error)")
                #endif
                return nil
            }
        }
        set {
            if let campaign = newValue {
                do {
                    activeAntiCorruptionCampaignData = try JSONEncoder().encode(campaign)
                } catch {
                    #if DEBUG
                    print("[Game] WARNING: failed to encode activeAntiCorruptionCampaign: \(error)")
                    #endif
                    activeAntiCorruptionCampaignData = nil
                }
            } else {
                activeAntiCorruptionCampaignData = nil
            }
        }
    }

    /// Launch a new anti-corruption campaign
    func launchAntiCorruptionCampaign(_ campaign: AntiCorruptionCampaign) {
        activeAntiCorruptionCampaign = campaign
    }

    /// End the current campaign
    func endAntiCorruptionCampaign() {
        activeAntiCorruptionCampaign = nil
    }

    // MARK: - Prosecution Pipeline (Unified Coordination Layer)

    /// Convenience accessor for the prosecution registry written by
    /// `ProsecutionPipelineService`. The underlying blob lives in
    /// `variables["prosecution_pipeline"]` (matches the existing
    /// SecurityActionService / BureauChiefAgencyService encoding pattern,
    /// avoiding a schema migration). See `ProsecutionPipelineService` for
    /// the canonical mutation API — direct callers should NOT write through
    /// this accessor; use the service so conflict resolution stays correct.
    var prosecutionPipelineData: Data? {
        get {
            return variables["prosecution_pipeline"]?.data(using: .utf8)
        }
        set {
            if let data = newValue, let string = String(data: data, encoding: .utf8) {
                variables["prosecution_pipeline"] = string
            } else {
                variables.removeValue(forKey: "prosecution_pipeline")
            }
        }
    }
}

// MARK: - Stat Level

enum StatLevel {
    case high, medium, low

    var color: String {
        switch self {
        case .high: return "statHigh"
        case .medium: return "statMedium"
        case .low: return "statLow"
        }
    }
}

// MARK: - Budget Priorities

extension Game {
    static let defaultBudgetPriorities: [String: Int] = [
        "military": 30, "social": 25, "infrastructure": 20, "reserve": 25
    ]

    var budgetPriorities: [String: Int] {
        get {
            guard let data = budgetPrioritiesData else {
                return Self.defaultBudgetPriorities
            }
            do {
                return try JSONDecoder().decode([String: Int].self, from: data)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to decode budgetPriorities (\(data.count) bytes): \(error)")
                #endif
                return Self.defaultBudgetPriorities
            }
        }
        set {
            do {
                budgetPrioritiesData = try JSONEncoder().encode(newValue)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to encode budgetPriorities: \(error)")
                #endif
                budgetPrioritiesData = nil
            }
        }
    }
}

// MARK: - Stat Modifications

extension Game {
    /// Effect keys used by documents, NPC events and interactions that name a
    /// concept rather than a stat. Each maps onto the stat it plainly means;
    /// before this table they fell through `default:` and were silently
    /// dropped (131 effect values, some of them paid for with real costs).
    static let statKeyAliases: [String: String] = [
        "security": "stability",            // internal order
        "military": "militaryLoyalty",
        "diplomatic": "internationalStanding",
        "bureaucracy": "eliteLoyalty",      // the apparatus's satisfaction
        "partyOrthodoxy": "reputationLoyal",
        "influence": "network",
        "wealth": "personalWealth",
    ]

    /// Apply a set of stat effects (a response card, a service's costs) in
    /// sorted-key order, so clamping at a bound resolves the same way on
    /// every launch regardless of dictionary hashing.
    func applyStatEffects(_ effects: [String: Int]) {
        for key in effects.keys.sorted() {
            if let change = effects[key], change != 0 {
                applyStat(key, change: change)
            }
        }
    }

    func applyStat(_ key: String, change: Int) {
        if let alias = Game.statKeyAliases[key] {
            applyStat(alias, change: change)
            return
        }
        let oldValue: Int
        let newValue: Int

        switch key {
        case "stability":
            oldValue = stability
            stability = clampStat(stability + change)
            newValue = stability
        case "popularSupport":
            oldValue = popularSupport
            popularSupport = clampStat(popularSupport + change)
            newValue = popularSupport
        case "militaryLoyalty":
            oldValue = militaryLoyalty
            militaryLoyalty = clampStat(militaryLoyalty + change)
            newValue = militaryLoyalty
        case "eliteLoyalty":
            oldValue = eliteLoyalty
            eliteLoyalty = clampStat(eliteLoyalty + change)
            newValue = eliteLoyalty
        case "treasury":
            oldValue = treasury
            treasury = clampStat(treasury + change)
            newValue = treasury
        case "industrialOutput":
            oldValue = industrialOutput
            industrialOutput = clampStat(industrialOutput + change)
            newValue = industrialOutput
        case "foodSupply":
            oldValue = foodSupply
            foodSupply = clampStat(foodSupply + change)
            newValue = foodSupply
        case "internationalStanding":
            oldValue = internationalStanding
            internationalStanding = clampStat(internationalStanding + change)
            newValue = internationalStanding
        case "standing":
            oldValue = standing
            standing = clampStat(standing + change)
            newValue = standing
        case "patronFavor":
            oldValue = patronFavor
            patronFavor = clampStat(patronFavor + change)
            newValue = patronFavor
            // Track patron interactions (any positive/negative change indicates engagement)
            // This prevents decay when player is actively engaging with patron
            if change != 0 {
                lastPatronInteractionTurn = turnNumber
            }
        case "rivalThreat":
            oldValue = rivalThreat
            rivalThreat = clampStat(rivalThreat + change)
            newValue = rivalThreat
        case "network":
            oldValue = network
            network = clampStat(network + change)
            newValue = network
        case "reputationCompetent":
            oldValue = reputationCompetent
            reputationCompetent = clampStat(reputationCompetent + change)
            newValue = reputationCompetent
        case "reputationLoyal":
            oldValue = reputationLoyal
            reputationLoyal = clampStat(reputationLoyal + change)
            newValue = reputationLoyal
        case "reputationCunning":
            oldValue = reputationCunning
            reputationCunning = clampStat(reputationCunning + change)
            newValue = reputationCunning
        case "reputationRuthless":
            oldValue = reputationRuthless
            reputationRuthless = clampStat(reputationRuthless + change)
            newValue = reputationRuthless
        case "personalWealth":
            oldValue = personalWealth
            personalWealth = clampStat(personalWealth + change)
            newValue = personalWealth
        case "wealthVisibility":
            oldValue = wealthVisibility
            wealthVisibility = clampStat(wealthVisibility + change)
            newValue = wealthVisibility
        case "corruptionEvidence":
            oldValue = corruptionEvidence
            corruptionEvidence = clampStat(corruptionEvidence + change)
            newValue = corruptionEvidence
        case "coalitionStrength":
            oldValue = coalitionStrength
            coalitionStrength = clampStat(coalitionStrength + change)
            newValue = coalitionStrength
        case "resistanceAccumulation":
            oldValue = resistanceAccumulation
            resistanceAccumulation = clampStat(resistanceAccumulation + change)
            newValue = resistanceAccumulation
        case "gdpIndex":
            oldValue = gdpIndex
            gdpIndex = max(50, min(200, gdpIndex + change))
            newValue = gdpIndex
        case "worldTension":
            oldValue = worldTension
            worldTension = clampStat(worldTension + change)
            newValue = worldTension
        case "militaryReadiness":
            oldValue = militaryReadiness
            militaryReadiness = clampStat(militaryReadiness + change)
            newValue = militaryReadiness
        case "reputation":
            // Legacy alias — maps to internationalStanding
            oldValue = internationalStanding
            internationalStanding = clampStat(internationalStanding + change)
            newValue = internationalStanding
        default:
            #if DEBUG
            print("[applyStat] Unknown stat key '\(key)' (change \(change)) — effect dropped. Add it to Game.statKeyAliases or handle it.")
            #endif
            oldValue = 0
            newValue = 0
        }

        // The causal ledger (new loop only): the clamped change, under the
        // canonical key, against the innermost open cause (Cause.swift).
        recordStatChange(stat: key == "reputation" ? "internationalStanding" : key,
                         delta: newValue - oldValue)

        // Check for critical stat levels and notify
        checkStatCritical(key: key, oldValue: oldValue, newValue: newValue)

        updatedAt = Date()
    }

    /// Check if a stat has reached a critical threshold and notify
    private func checkStatCritical(key: String, oldValue: Int, newValue: Int) {
        let statName = formatStatName(key)

        // Critical low threshold (crossed into danger zone)
        let lowThreshold = 25
        // Critical high threshold for negative stats like rivalThreat
        let highThreshold = 75

        // Stats where HIGH is bad
        let negativeStats = ["rivalThreat", "wealthVisibility", "corruptionEvidence", "coalitionStrength", "resistanceAccumulation", "worldTension"]

        if negativeStats.contains(key) {
            // For negative stats, crossing above highThreshold is critical
            if oldValue < highThreshold && newValue >= highThreshold {
                NotificationService.shared.notifyStatCritical(
                    statName: statName,
                    value: newValue,
                    isLow: false,
                    turn: turnNumber
                )
            }
        } else {
            // For positive stats, crossing below lowThreshold is critical
            if oldValue > lowThreshold && newValue <= lowThreshold {
                NotificationService.shared.notifyStatCritical(
                    statName: statName,
                    value: newValue,
                    isLow: true,
                    turn: turnNumber
                )
            }
        }
    }

    /// Format stat key to display name
    private func formatStatName(_ key: String) -> String {
        switch key {
        case "stability": return "Stability"
        case "popularSupport": return "Popular Support"
        case "militaryLoyalty": return "Military Loyalty"
        case "eliteLoyalty": return "Elite Loyalty"
        case "treasury": return "Treasury"
        case "industrialOutput": return "Industrial Output"
        case "foodSupply": return "Food Supply"
        case "internationalStanding": return "International Standing"
        case "standing": return "Standing"
        case "patronFavor": return "Patron Favor"
        case "rivalThreat": return "Rival Threat"
        case "network": return "Network"
        case "reputationCompetent": return "Competence"
        case "reputationLoyal": return "Loyalty"
        case "reputationCunning": return "Cunning"
        case "reputationRuthless": return "Ruthlessness"
        case "personalWealth": return "Personal Wealth"
        case "wealthVisibility": return "Wealth Visibility"
        case "corruptionEvidence": return "Corruption Evidence"
        case "gdpIndex": return "GDP Index"
        case "worldTension": return "World Tension"
        case "militaryReadiness": return "Military Readiness"
        case "reputation": return "International Standing"
        case "coalitionStrength": return "Coalition Strength"
        case "resistanceAccumulation": return "Resistance"
        default: return key
        }
    }

    private func clampStat(_ value: Int) -> Int {
        max(0, min(100, value))
    }

    // MARK: - Narrative Memory Helpers

    /// Get active plot threads (cached)
    func getActivePlotThreads() -> [PlotThread] {
        if let cached = _activePlotThreadsCache { return cached }
        guard let data = activePlotThreadsData else { return [] }
        let decoded = (try? Self.sharedDecoder.decode([PlotThread].self, from: data)) ?? []
        _activePlotThreadsCache = decoded
        return decoded
    }

    /// Set active plot threads
    func setActivePlotThreads(_ threads: [PlotThread]) {
        _activePlotThreadsCache = threads
        activePlotThreadsData = try? Self.sharedEncoder.encode(threads)
    }

    /// Get resolved plot threads (cached)
    func getResolvedPlotThreads() -> [PlotThread] {
        if let cached = _resolvedPlotThreadsCache { return cached }
        guard let data = resolvedPlotThreadsData else { return [] }
        let decoded = (try? Self.sharedDecoder.decode([PlotThread].self, from: data)) ?? []
        _resolvedPlotThreadsCache = decoded
        return decoded
    }

    /// Add or update a plot thread
    func updatePlotThread(_ thread: PlotThread) {
        var threads = getActivePlotThreads()
        if let index = threads.firstIndex(where: { $0.id == thread.id }) {
            threads[index] = thread
        } else {
            threads.append(thread)
        }
        setActivePlotThreads(threads)
    }

    /// Resolve a plot thread (move to resolved list)
    func resolvePlotThread(id: String, resolution: String) {
        var active = getActivePlotThreads()
        guard let index = active.firstIndex(where: { $0.id == id }) else { return }

        var thread = active.remove(at: index)
        thread.status = .resolved
        thread.resolution = resolution
        thread.turnResolved = turnNumber

        var resolved = getResolvedPlotThreads()
        resolved.append(thread)

        setActivePlotThreads(active)
        _resolvedPlotThreadsCache = resolved
        resolvedPlotThreadsData = try? Self.sharedEncoder.encode(resolved)
    }

    /// Add a key narrative moment (maintains max 10, removes oldest)
    func addKeyMoment(_ moment: String) {
        keyNarrativeMoments.append(moment)
        if keyNarrativeMoments.count > 10 {
            keyNarrativeMoments.removeFirst()
        }
    }

    /// Update story summary (called after significant events)
    func appendToStorySummary(_ addition: String) {
        // Keep summary under ~1500 chars by trimming oldest content
        let newSummary = storySummary + " " + addition
        if newSummary.count > 1500 {
            // Find first sentence boundary after first 300 chars and trim
            let trimPoint = newSummary.index(newSummary.startIndex, offsetBy: 300)
            if let periodIndex = newSummary[trimPoint...].firstIndex(of: ".") {
                storySummary = String(newSummary[newSummary.index(after: periodIndex)...]).trimmingCharacters(in: .whitespaces)
            } else {
                storySummary = String(newSummary.suffix(1200))
            }
        } else {
            storySummary = newSummary
        }
    }
}

// MARK: - Plot Thread Model

struct PlotThread: Codable, Identifiable {
    var id: String                    // Unique identifier (e.g., "grain_crisis_t5")
    var title: String                 // "The Northern Grain Crisis"
    var summary: String               // Brief description
    var status: PlotStatus
    var turnIntroduced: Int
    var turnResolved: Int?
    var resolution: String?           // How it ended
    var keyCharacters: [String]       // Character names involved
    var relatedEventIds: [String]     // GameEvent IDs

    init(id: String, title: String, summary: String, turnIntroduced: Int, keyCharacters: [String] = []) {
        self.id = id
        self.title = title
        self.summary = summary
        self.status = .active
        self.turnIntroduced = turnIntroduced
        self.keyCharacters = keyCharacters
        self.relatedEventIds = []
    }
}

enum PlotStatus: String, Codable {
    case active       // Ongoing, can be continued
    case dormant      // Temporarily quiet, may resurface
    case resolved     // Concluded
    case abandoned    // Player ignored it, faded away
}

// MARK: - Track Affinity Helpers

extension Game {
    /// Current track affinity scores (cached)
    var trackAffinityScores: TrackAffinityScores {
        get {
            if let cached = _trackAffinityCache { return cached }
            guard let data = trackAffinityData else { return TrackAffinityScores() }
            let decoded = (try? Self.sharedDecoder.decode(TrackAffinityScores.self, from: data)) ?? TrackAffinityScores()
            _trackAffinityCache = decoded
            return decoded
        }
        set {
            _trackAffinityCache = newValue
            trackAffinityData = try? Self.sharedEncoder.encode(newValue)
        }
    }

    /// Current track commitment status
    var currentTrackCommitment: TrackCommitmentStatus {
        TrackCommitmentStatus(rawValue: trackCommitmentStatus) ?? .uncommitted
    }

    /// The track the player has committed to (if any)
    var currentCommittedTrack: ExpandedCareerTrack? {
        guard let track = committedTrack else { return nil }
        return ExpandedCareerTrack(rawValue: track)
    }

    /// Update affinity for a track
    func addTrackAffinity(track: ExpandedCareerTrack, amount: Int, source: AffinitySignal.AffinitySource, description: String) {
        let oldScores = trackAffinityScores
        var scores = oldScores
        scores.addScore(for: track, amount: amount)
        trackAffinityScores = scores

        // Debug logging for track affinity changes
        #if DEBUG
        let newScore = scores.score(for: track)
        let oldScore = oldScores.score(for: track)
        print("🎯 [AFFINITY] +\(amount) \(track.displayName): \(oldScore) → \(newScore) | Source: \(source.rawValue) | \(description)")
        print("   📊 All scores: Party=\(scores.partyApparatus) State=\(scores.stateMinistry) Security=\(scores.securityServices) Foreign=\(scores.foreignAffairs) Economic=\(scores.economicPlanning) Military=\(scores.militaryPolitical)")
        #endif

        // Check if a dominant track has emerged
        updateTrackCommitmentStatus()
    }

    /// Update commitment status based on current affinities
    private func updateTrackCommitmentStatus() {
        let scores = trackAffinityScores

        if currentTrackCommitment == .uncommitted {
            if scores.dominantTrack != nil {
                // Emerging preference detected
                trackCommitmentStatus = TrackCommitmentStatus.emerging.rawValue
            }
        }
    }

    /// Commit to a specific track
    func commitToTrack(_ track: ExpandedCareerTrack) {
        committedTrack = track.rawValue
        trackCommitmentStatus = TrackCommitmentStatus.committed.rawValue
        updatedAt = Date()
    }

    /// Record that player held an apex position in a track
    func recordApexPosition(track: ExpandedCareerTrack) {
        if !trackApexPositionsHeld.contains(track.rawValue) {
            trackApexPositionsHeld.append(track.rawValue)
            updatedAt = Date()
        }
    }

    /// Number of unique tracks where player held apex position
    var uniqueApexTracksHeld: Int {
        trackApexPositionsHeld.count
    }
}

// MARK: - Badge System Helpers

extension Game {
    /// Earned badges list (cached)
    var earnedBadges: [EarnedBadge] {
        get {
            if let cached = _earnedBadgesCache { return cached }
            guard let data = earnedBadgesData else { return [] }
            let decoded = (try? Self.sharedDecoder.decode([EarnedBadge].self, from: data)) ?? []
            _earnedBadgesCache = decoded
            return decoded
        }
        set {
            _earnedBadgesCache = newValue
            earnedBadgesData = try? Self.sharedEncoder.encode(newValue)
        }
    }

    /// Award a badge to the player
    func awardBadge(_ badgeId: String, circumstance: String? = nil) {
        // Check if already earned
        guard !earnedBadges.contains(where: { $0.badgeId == badgeId }) else { return }

        let config = CampaignLoader.shared.currentCampaign()
        let currentPosition = config.ladder.first(where: { $0.index == currentPositionIndex })

        let badge = EarnedBadge(
            badgeId: badgeId,
            turnEarned: turnNumber,
            positionWhenEarned: currentPosition?.title,
            circumstance: circumstance
        )

        var badges = earnedBadges
        badges.append(badge)
        earnedBadges = badges

        // Notify player
        if let definition = BadgeRegistry.badge(withId: badgeId) {
            NotificationService.shared.notifyBadgeEarned(
                name: definition.name,
                tier: definition.tier.displayName,
                turn: turnNumber
            )
        }

        updatedAt = Date()
    }

    /// Check if player has earned a specific badge
    func hasBadge(_ badgeId: String) -> Bool {
        earnedBadges.contains { $0.badgeId == badgeId }
    }

    /// Get all earned badges of a specific tier
    func badges(ofTier tier: BadgeTier) -> [EarnedBadge] {
        earnedBadges.filter { badge in
            BadgeRegistry.badge(withId: badge.badgeId)?.tier == tier
        }
    }

    /// Check and award any newly earned badges
    func checkAndAwardNewBadges() {
        let newBadges = BadgeChecker.checkNewBadges(game: self, earnedBadges: earnedBadges)
        for badge in newBadges {
            awardBadge(badge.id)
        }
    }
}

// MARK: - Dynasty/Heir System Helpers

extension Game {
    /// Whether player has a designated heir
    var hasDesignatedHeir: Bool {
        designatedHeirId != nil
    }

    /// Get the designated heir character
    var designatedHeir: GameCharacter? {
        guard let heirId = designatedHeirId else { return nil }
        return characters.first { $0.id.uuidString == heirId }
    }

    /// Current heir relationship type
    var currentHeirRelationship: HeirRelationship? {
        guard let rel = heirRelationship else { return nil }
        return HeirRelationship(rawValue: rel)
    }

    /// Designate a character as heir
    func designateHeir(_ character: GameCharacter, relationship: HeirRelationship) {
        designatedHeirId = character.id.uuidString
        heirRelationship = relationship.rawValue

        // Store in variables for game over check compatibility
        variables["designated_heir_id"] = character.id.uuidString
        variables["heir_is_family"] = relationship.isFamily ? "true" : "false"

        updatedAt = Date()
    }

    /// Remove heir designation
    func removeHeirDesignation() {
        designatedHeirId = nil
        heirRelationship = nil
        variables.removeValue(forKey: "designated_heir_id")
        variables.removeValue(forKey: "heir_is_family")
        updatedAt = Date()
    }

    /// The cause the heir's inheritance is recorded under.
    static func successionCauseId(turn: Int) -> String { "succession:t\(turn)" }

    /// Process succession to heir after a personal defeat removes the current ruler.
    @MainActor func processSuccessionToHeir(storyTransition: String? = nil) -> Bool {
        guard let heir = designatedHeir,
              heir.status == CharacterStatus.active.rawValue,
              let relationship = currentHeirRelationship else {
            return false
        }

        // Calculate inheritance via applyStat so clamping, notifications, and
        // history recording all fire correctly. The Morning's succession card
        // reads these changes back by this cause.
        let inheritMultiplier = relationship.inheritanceMultiplier

        withCause(Cause(kind: .event, id: Game.successionCauseId(turn: turnNumber), label: "The succession",
                        actorId: heir.templateId, turn: turnNumber)) {
            let targetStanding = max(15, Int(Double(standing) * inheritMultiplier))
            applyStat("standing", change: targetStanding - standing)

            let targetNetwork = max(5, Int(Double(network) * inheritMultiplier))
            applyStat("network", change: targetNetwork - network)

            // Patron favor resets (new person, new relationships)
            applyStat("patronFavor", change: 40 - patronFavor)

            // Rival threat reduced (new target)
            let targetRival = max(20, rivalThreat - 30)
            applyStat("rivalThreat", change: targetRival - rivalThreat)
        }

        // A new ruler is beginning their tenure in the inherited office.
        turnsInCurrentPosition = 0

        // Record succession
        dynastySuccessions += 1
        flags.append("succession_\(dynastySuccessions)")

        // Award dynasty badge if first succession
        if dynastySuccessions == 1 {
            awardBadge("dynasty_founder", circumstance: "Your heir \(heir.name) continues your legacy")
        }

        // The removal that triggered this succession is spent.
        variables.removeValue(forKey: Game.pendingRemovalKey)

        // The dynasty record: the fallen ruler's chapter closes, the heir's opens.
        let diedInOffice = flags.contains("player_death_imminent")
        SuccessionHandoverService.shared.closeChapter(
            game: self,
            ending: diedInOffice ? "Died in office; \(heir.name) took over the line" : "Fell from power; \(heir.name) took over the line",
            successorName: heir.name,
            exit: diedInOffice ? .diedInOffice : .fell)

        // The heir is the player now: off the board, the committee and the
        // candidate pools, so they cannot inherit a second time.
        NomenklaturaService.shared.heirAssumedLeadership(heir, game: self)

        // The Party's honors for the reign that closed shape the heir's start.
        LegacyService.applyToHeir(game: self)

        // Clear heir (need to designate new one)
        designatedHeirId = nil
        heirRelationship = nil
        variables.removeValue(forKey: "designated_heir_id")
        variables.removeValue(forKey: "heir_is_family")

        // Update story
        let transitionText = storyTransition
            ?? "Following the fall of their predecessor, \(heir.name) has taken control of the political dynasty."
        appendToStorySummary(transitionText)

        updatedAt = Date()
        return true
    }
}

// MARK: - Variable Accessors

extension Game {
    /// Read an integer from the string-typed variables dictionary, defaulting to 0.
    func intVariable(_ key: String) -> Int {
        Int(variables[key] ?? "0") ?? 0
    }

    /// Write an integer into the string-typed variables dictionary.
    func setIntVariable(_ key: String, _ value: Int) {
        variables[key] = "\(value)"
    }

    /// The player's current chairmanship tier — the legible band over
    /// powerConsolidationScore. Reads the "official" tier maintained each turn by
    /// the pipeline (with hysteresis + the Supreme-Chairman gate), falling back to
    /// a direct computation from the score before the first pipeline pass.
    /// See ChairmanshipTier + GameEngine.trackPowerConsolidation.
    var chairmanshipTier: ChairmanshipTier {
        if let raw = variables["official_chairmanship_tier"],
           let value = Int(raw),
           let tier = ChairmanshipTier(rawValue: value) {
            return tier
        }
        return ChairmanshipTier.from(score: powerConsolidationScore)
    }

    /// Per-bureau neglect counters — decoded from `bureauNeglectTurnsData`.
    /// Keyed by `ExpandedCareerTrack.rawValue`. See `BureauChiefAgencyService`
    /// for the mechanic that drives these.
    var bureauNeglectTurns: [String: Int] {
        get {
            guard let data = bureauNeglectTurnsData else { return [:] }
            return (try? JSONDecoder().decode([String: Int].self, from: data)) ?? [:]
        }
        set {
            bureauNeglectTurnsData = newValue.isEmpty ? nil : (try? JSONEncoder().encode(newValue))
        }
    }
}

// MARK: - Power Consolidation Helpers

extension Game {
    /// Calculate current power consolidation score based on game state
    @MainActor func calculatePowerConsolidation() -> Int {
        var score = 0

        // Base from stats
        score += standing / 4           // Max 25
        // Elite backing (max 20): with the nomenklatura board seated, half
        // comes from the elite's mood and half from the Central Committee
        // votes actually with you; otherwise from mood alone.
        if let projection = NomenklaturaService.shared.projection(game: self) {
            score += eliteLoyalty / 10 + projection.withYou * 10 / NomenklaturaCatalog.totalVotes
        } else {
            score += eliteLoyalty / 5
        }
        score += network / 5            // Max 20

        // Position power
        if currentPositionIndex >= 7 {  // General Secretary
            score += 20
        } else if currentPositionIndex >= 6 {  // Deputy General Secretary
            score += 10
        } else if currentPositionIndex >= 4 {
            score += 5
        }

        // Laws already modified (each shows willingness to use power)
        score += lawsModifiedCount * 3  // Max varies

        // Patron support
        if patronFavor > 70 {
            score += 5
        }

        // Military backing
        if militaryLoyalty > 70 {
            score += 10
        }

        // Reduce for opposition
        score -= coalitionStrength / 4

        return max(0, min(100, score))
    }

    /// Whether player has enough power to modify a law
    @MainActor func canModifyLaw(_ law: Law, to newState: LawState) -> Bool {
        let requirements = LawChangeRequirement.requirements(for: law, toState: newState, game: self)
        let currentPower = calculatePowerConsolidation()
        return currentPower >= requirements.powerRequired
    }

    /// Whether player can force a law change (decree vs vote)
    @MainActor func canForceLawChange(_ law: Law, to newState: LawState) -> Bool {
        let requirements = LawChangeRequirement.requirements(for: law, toState: newState, game: self)
        guard requirements.canBeForced else { return false }
        let currentPower = calculatePowerConsolidation()
        return currentPower >= requirements.forcePowerRequired
    }

    /// Update power consolidation score
    @MainActor func updatePowerConsolidation() {
        powerConsolidationScore = calculatePowerConsolidation()
        updatedAt = Date()
    }
}

// MARK: - Region Helpers

extension Game {
    /// Get region by ID
    func region(withId id: String) -> Region? {
        regions.first { $0.regionId == id }
    }

    /// Get capital region
    var capitalRegion: Region? {
        regions.first { $0.type == .capital }
    }

    /// Get all regions in crisis or worse
    var regionsInCrisis: [Region] {
        regions.filter { $0.status.severity >= 2 }
    }

    /// Get all regions actively seceding
    var secedingRegions: [Region] {
        regions.filter { $0.status == .seceding || $0.status == .seceded }
    }

    /// Overall national stability based on regions
    var nationalStabilityFromRegions: Int {
        guard !regions.isEmpty else { return 50 }
        let avgStability = regions.reduce(0) { $0 + $1.stabilityScore } / regions.count
        return avgStability
    }

    /// Check if territorial collapse condition is met
    var hasTerritorialCollapse: Bool {
        let secededCount = regions.filter { $0.status == .seceded }.count
        return secededCount >= 3 // 3+ regions seceded = game over
    }

    /// Process all regions for turn
    func processRegionTurns() {
        let nationalStability = stability
        for region in regions {
            region.updateSecessionProgress(nationalStability: nationalStability, currentTurn: turnNumber)
            region.applyGovernorEffects()
            region.turnsInCurrentStatus += 1
        }
        updatedAt = Date()
    }
}

// MARK: - Foreign Country Helpers

extension Game {
    /// Get country by ID
    func country(withId id: String) -> ForeignCountry? {
        foreignCountries.first { $0.countryId == id }
    }

    /// Get all countries in a bloc
    func countries(inBloc bloc: PoliticalBloc) -> [ForeignCountry] {
        foreignCountries.filter { $0.politicalBloc == bloc }
    }

    /// Get all allied countries
    var alliedCountries: [ForeignCountry] {
        foreignCountries.filter { $0.isAlly }
    }

    /// Get all hostile countries
    var hostileCountries: [ForeignCountry] {
        foreignCountries.filter { $0.isEnemy }
    }

    /// Get countries bordering our regions
    var borderingCountries: [ForeignCountry] {
        foreignCountries.filter { $0.borderingRegionId != nil }
    }

    /// Overall international standing based on relationships
    var internationalStandingFromRelations: Int {
        guard !foreignCountries.isEmpty else { return 50 }
        let avgRelation = foreignCountries.reduce(0) { $0 + $1.relationshipScore } / foreignCountries.count
        return max(0, min(100, 50 + avgRelation / 2))
    }

}

// MARK: - World Event Helpers

extension Game {
    /// Record a new world event to history
    func recordWorldEvent(_ event: WorldEvent) {
        let record = WorldEventRecord(event: event)
        record.game = self
        worldEventHistory.append(record)
    }

    /// Get recent world events (decoded from records)
    func recentWorldEvents(turns: Int = 3) -> [WorldEvent] {
        let minTurn = max(1, turnNumber - turns + 1)
        return worldEventHistory
            .filter { $0.turnOccurred >= minTurn }
            .sorted { $0.turnOccurred > $1.turnOccurred }
            .compactMap { $0.event }
    }

    /// Get world events for a specific turn
    func worldEventsForTurn(_ turn: Int) -> [WorldEvent] {
        worldEventHistory
            .filter { $0.turnOccurred == turn }
            .compactMap { $0.event }
    }

    /// Get world events for a specific country
    func worldEventsForCountry(_ countryId: String) -> [WorldEvent] {
        worldEventHistory
            .filter { $0.countryId == countryId }
            .sorted { $0.turnOccurred > $1.turnOccurred }
            .compactMap { $0.event }
    }

    /// Get unread world events
    func unreadWorldEvents() -> [WorldEvent] {
        worldEventHistory
            .filter { !$0.hasBeenRead }
            .compactMap { $0.event }
    }

    /// Mark a world event as read
    func markWorldEventRead(id: String) {
        if let record = worldEventHistory.first(where: { $0.id.uuidString == id }) {
            record.hasBeenRead = true
        }
    }

    /// Get the most severe recent events (for newspaper headlines)
    func majorWorldEvents(turns: Int = 1) -> [WorldEvent] {
        recentWorldEvents(turns: turns)
            .filter { $0.severity >= .significant }
            .sorted { $0.severity > $1.severity }
    }

    /// Get unclassified events suitable for state press
    func publicWorldEvents(turns: Int = 1) -> [WorldEvent] {
        recentWorldEvents(turns: turns)
            .filter { !$0.isClassified }
    }
}

// MARK: - Law Helpers

extension Game {
    /// Get law by ID
    func law(withId id: String) -> Law? {
        laws.first { $0.lawId == id }
    }

    /// Get all modified laws
    var modifiedLaws: [Law] {
        laws.filter { $0.hasBeenModified }
    }

    /// Get laws by category
    func laws(inCategory category: LawCategory) -> [Law] {
        laws.filter { $0.lawCategory == category }
    }

    /// Get the term limits law specifically
    var termLimitsLaw: Law? {
        law(withId: "term_limits")
    }

    /// Check if term limits are still in effect
    var hasTermLimits: Bool {
        guard let law = termLimitsLaw else { return true }
        return law.lawCurrentState != .abolished
    }

    /// Check if player has exceeded term limits
    var hasExceededTermLimits: Bool {
        guard hasTermLimits else { return false }
        // Two terms, Congress to Congress (PartyCalendar): 40 turns.
        let maxTurns = BalanceConfig.termLimitCongresses * RevolutionaryCalendar.turnsPerCongress
        return turnsAsGeneralSecretary > maxTurns
    }

    /// Get all pending consequences across all laws
    var allPendingConsequences: [(law: Law, consequence: ScheduledConsequence)] {
        var result: [(Law, ScheduledConsequence)] = []
        for law in laws {
            for consequence in law.pendingConsequences {
                result.append((law, consequence))
            }
        }
        return result.sorted { $0.1.triggerTurn < $1.1.triggerTurn }
    }

    /// Get consequences due this turn
    func consequencesDueThisTurn() -> [(law: Law, consequence: ScheduledConsequence)] {
        allPendingConsequences.filter { $0.consequence.triggerTurn <= turnNumber }
    }
}

// MARK: - Position Offer Helpers

extension Game {
    /// Get all pending position offers
    var pendingOffers: [PositionOffer] {
        positionOffers.filter { $0.isPending }
    }

    /// Whether player has any pending offers
    var hasPendingOffers: Bool {
        !pendingOffers.isEmpty
    }

    /// Get offers expiring soon (1 turn left)
    var urgentOffers: [PositionOffer] {
        positionOffers.filter { $0.isPending && $0.isUrgent }
    }

    /// Process offer expirations
    func processOfferExpirations() {
        for offer in positionOffers where offer.isPending {
            offer.checkExpiration(currentTurn: turnNumber)
        }
        updatedAt = Date()
    }

    /// Add a new position offer
    func addPositionOffer(_ offer: PositionOffer) {
        positionOffers.append(offer)
        offer.game = self
        updatedAt = Date()
    }
}

// MARK: - Trade Agreement Helpers

extension Game {
    /// Get all active trade agreements
    var activeTradeAgreements: [TradeAgreement] {
        tradeAgreements.filter { $0.isActive }
    }

    /// Get agreements with a specific country
    func agreements(with countryId: String) -> [TradeAgreement] {
        tradeAgreements.filter { $0.partnerCountryId == countryId }
    }

    /// Net economic impact from all trade agreements
    var netTradeImpact: Int {
        activeTradeAgreements.reduce(0) { $0 + $1.netEconomicImpact }
    }

    // (Per-turn trade processing — expiry, the hostility gate and income —
    // lives in TradeService.processTurn.)

    // MARK: - Trade Policy

    /// Decoded list of embargoed country IDs
    var embargoedCountries: [String] {
        get {
            guard let data = embargoedCountriesData else { return [] }
            do {
                return try JSONDecoder().decode([String].self, from: data)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to decode embargoedCountries (\(data.count) bytes): \(error)")
                #endif
                return []
            }
        }
        set {
            do {
                embargoedCountriesData = try JSONEncoder().encode(newValue)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to encode embargoedCountries: \(error)")
                #endif
                embargoedCountriesData = nil
            }
        }
    }

    /// Whether a specific country is embargoed
    func isEmbargoed(_ countryId: String) -> Bool {
        embargoedCountries.contains(countryId)
    }

    /// Toggle embargo on a country
    func toggleEmbargo(countryId: String) {
        var current = embargoedCountries
        if let index = current.firstIndex(of: countryId) {
            current.remove(at: index)
        } else {
            current.append(countryId)
        }
        embargoedCountries = current
    }

    /// Current tariff level as enum-like accessor
    var currentTariffLevel: TariffLevel {
        TariffLevel(rawValue: tariffLevel) ?? .standard
    }
}

/// Tariff levels for trade policy
enum TariffLevel: String, CaseIterable {
    case none = "none"
    case low = "low"
    case standard = "standard"
    case high = "high"
    case prohibitive = "prohibitive"

    var displayName: String {
        switch self {
        case .none: return "Free Trade"
        case .low: return "Low Tariffs"
        case .standard: return "Standard Tariffs"
        case .high: return "High Tariffs"
        case .prohibitive: return "Prohibitive Tariffs"
        }
    }

    var description: String {
        switch self {
        case .none:
            return "No barriers to foreign goods. Maximum trade volume but minimal state revenue from imports."
        case .low:
            return "Modest duties on foreign goods. Trade flows freely with moderate revenue collection."
        case .standard:
            return "Balanced tariff policy. Normal trade volumes with reasonable state revenue."
        case .high:
            return "Heavy duties on imports. Reduced trade volume but substantial revenue per unit. Strains foreign relations."
        case .prohibitive:
            return "Near-total barrier to imports. Trade almost ceases. Maximum revenue per unit but devastating to relations."
        }
    }

    /// Multiplier on trade volume (1.0 = normal)
    var volumeMultiplier: Double {
        switch self {
        case .none: return 1.3
        case .low: return 1.1
        case .standard: return 1.0
        case .high: return 0.6
        case .prohibitive: return 0.2
        }
    }

    /// Treasury income multiplier per unit traded
    var revenueMultiplier: Double {
        switch self {
        case .none: return 0.3
        case .low: return 0.7
        case .standard: return 1.0
        case .high: return 1.8
        case .prohibitive: return 2.5
        }
    }

    /// Relationship penalty per turn applied to all trading partners
    var relationshipPenalty: Int {
        switch self {
        case .none: return 0
        case .low: return 0
        case .standard: return 0
        case .high: return -2
        case .prohibitive: return -5
        }
    }
}

// MARK: - Save Repair

extension Game {
    /// Repair inconsistent state where player is at a specialized position but currentExpandedTrack wasn't updated
    /// This can happen due to a bug in earlier versions where promotions didn't set the expanded track
    func repairExpandedTrackIfNeeded(ladder: [LadderPosition]) {
        // Only need to repair if position index is in the specialized range (2-6)
        // and current expanded track is still "shared"
        guard currentPositionIndex >= 2 && currentPositionIndex <= 6,
              currentExpandedTrack == ExpandedCareerTrack.shared.rawValue else {
            return
        }

        // Find what position the player should be at
        // First, check if there's any position that matches index and has a specialized track
        let possiblePositions = ladder.filter {
            $0.index == currentPositionIndex && $0.expandedTrack != .shared
        }

        // If there's only one possible specialized track at this index, use it
        // If multiple, we need to infer from game state (track affinity, events, etc.)
        if possiblePositions.count == 1 {
            let correctTrack = possiblePositions[0].expandedTrack
            currentExpandedTrack = correctTrack.rawValue
            currentTrack = possiblePositions[0].track.rawValue
            if currentTrackCommitment != .committed {
                commitToTrack(correctTrack)
            }
            #if DEBUG
            print("[SaveRepair] Fixed expanded track to \(correctTrack.rawValue)")
            #endif
            updatedAt = Date()
            return
        }

        // Multiple possibilities - check track affinity to infer the most likely track
        let scores = trackAffinityScores
        if let dominantTrack = scores.dominantTrack {
            // Check if there's a position at this index in the dominant track
            if let matchingPosition = possiblePositions.first(where: { $0.expandedTrack == dominantTrack }) {
                currentExpandedTrack = matchingPosition.expandedTrack.rawValue
                currentTrack = matchingPosition.track.rawValue
                if currentTrackCommitment != .committed {
                    commitToTrack(matchingPosition.expandedTrack)
                }
                #if DEBUG
                print("[SaveRepair] Fixed expanded track to \(dominantTrack.rawValue) based on affinity")
                #endif
                updatedAt = Date()
                return
            }
        }

        // If we still can't determine, check if there's a committed track
        if let committed = currentCommittedTrack {
            if let matchingPosition = possiblePositions.first(where: { $0.expandedTrack == committed }) {
                currentExpandedTrack = matchingPosition.expandedTrack.rawValue
                currentTrack = matchingPosition.track.rawValue
                #if DEBUG
                print("[SaveRepair] Fixed expanded track to \(committed.rawValue) based on commitment")
                #endif
                updatedAt = Date()
                return
            }
        }

        // Last resort: pick the first one (usually partyApparatus which is the first specialized track)
        if let firstPosition = possiblePositions.first {
            currentExpandedTrack = firstPosition.expandedTrack.rawValue
            currentTrack = firstPosition.track.rawValue
            if currentTrackCommitment != .committed {
                commitToTrack(firstPosition.expandedTrack)
            }
            #if DEBUG
            print("[SaveRepair] Fixed expanded track to \(firstPosition.expandedTrack.rawValue) (fallback)")
            #endif
            updatedAt = Date()
        }
    }
}

// MARK: - Economic System Helpers

extension Game {
    /// Current economic system type
    var currentEconomicSystem: EconomicSystemType {
        EconomicSystemType(rawValue: economicSystemType) ?? .marketSocialism
    }

    /// GDP history for trend display (last 20 turns)
    var gdpHistory: [Int] {
        get {
            guard let data = gdpHistoryData else { return [] }
            do {
                return try JSONDecoder().decode([Int].self, from: data)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to decode gdpHistory (\(data.count) bytes): \(error)")
                #endif
                return []
            }
        }
        set {
            // Keep only last 20 entries
            let trimmed = Array(newValue.suffix(20))
            do {
                gdpHistoryData = try JSONEncoder().encode(trimmed)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to encode gdpHistory: \(error)")
                #endif
                gdpHistoryData = nil
            }
        }
    }

    /// Record current GDP to history
    func recordGDPToHistory() {
        var history = gdpHistory
        history.append(gdpIndex)
        gdpHistory = history
    }

    /// GDP growth rate (percentage change from previous turn)
    var gdpGrowthRate: Double {
        let history = gdpHistory
        guard history.count >= 2 else { return 0.0 }
        let previous = Double(history[history.count - 2])
        let current = Double(history.last ?? 100)
        guard previous > 0 else { return 0.0 }
        return ((current - previous) / previous) * 100.0
    }

    /// Whether economy is in recession (3+ turns of negative growth)
    var isInRecession: Bool {
        let history = gdpHistory
        guard history.count >= 4 else { return false }
        let recent = Array(history.suffix(4))
        var declines = 0
        for i in 1..<recent.count {
            if recent[i] < recent[i-1] { declines += 1 }
        }
        return declines >= 3
    }

    /// Inflation history for trend display (last 20 turns)
    var inflationHistory: [Int] {
        get {
            guard let data = inflationHistoryData else { return [] }
            do {
                return try JSONDecoder().decode([Int].self, from: data)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to decode inflationHistory (\(data.count) bytes): \(error)")
                #endif
                return []
            }
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            do {
                inflationHistoryData = try JSONEncoder().encode(trimmed)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to encode inflationHistory: \(error)")
                #endif
                inflationHistoryData = nil
            }
        }
    }

    /// Unemployment history for trend display (last 20 turns)
    var unemploymentHistory: [Int] {
        get {
            guard let data = unemploymentHistoryData else { return [] }
            do {
                return try JSONDecoder().decode([Int].self, from: data)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to decode unemploymentHistory (\(data.count) bytes): \(error)")
                #endif
                return []
            }
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            do {
                unemploymentHistoryData = try JSONEncoder().encode(trimmed)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to encode unemploymentHistory: \(error)")
                #endif
                unemploymentHistoryData = nil
            }
        }
    }

    // MARK: - Sector Performance Tracking

    /// All sector performance data
    var sectorPerformance: [String: SectorPerformance] {
        get {
            guard let data = sectorPerformanceData else { return initializeDefaultSectors() }
            do {
                return try JSONDecoder().decode([String: SectorPerformance].self, from: data)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to decode sectorPerformance (\(data.count) bytes): \(error)")
                #endif
                return initializeDefaultSectors()
            }
        }
        set {
            do {
                sectorPerformanceData = try JSONEncoder().encode(newValue)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to encode sectorPerformance: \(error)")
                #endif
                sectorPerformanceData = nil
            }
        }
    }

    /// Get performance for a specific sector
    func sectorPerformance(for sector: EconomicSector) -> SectorPerformance {
        return sectorPerformance[sector.rawValue] ?? SectorPerformance(sectorId: sector.rawValue)
    }

    /// Update a sector's performance
    func updateSector(_ sector: EconomicSector, production: Int? = nil, investment: Int? = nil, morale: Int? = nil, efficiency: Int? = nil) {
        var allSectors = sectorPerformance
        var perf = allSectors[sector.rawValue] ?? SectorPerformance(sectorId: sector.rawValue)

        if let production = production {
            perf.productionLevel = max(0, min(100, production))
        }
        if let investment = investment {
            perf.investmentLevel = max(0, min(100, investment))
        }
        if let morale = morale {
            perf.workerMorale = max(0, min(100, morale))
        }
        if let efficiency = efficiency {
            perf.efficiency = max(0, min(100, efficiency))
        }

        allSectors[sector.rawValue] = perf
        sectorPerformance = allSectors
    }

    /// Apply sector performance change
    func applySectorChange(_ sector: EconomicSector, productionChange: Int = 0, investmentChange: Int = 0, moraleChange: Int = 0, efficiencyChange: Int = 0) {
        var allSectors = sectorPerformance
        var perf = allSectors[sector.rawValue] ?? SectorPerformance(sectorId: sector.rawValue)

        perf.productionLevel = max(0, min(100, perf.productionLevel + productionChange))
        perf.investmentLevel = max(0, min(100, perf.investmentLevel + investmentChange))
        perf.workerMorale = max(0, min(100, perf.workerMorale + moraleChange))
        perf.efficiency = max(0, min(100, perf.efficiency + efficiencyChange))

        allSectors[sector.rawValue] = perf
        sectorPerformance = allSectors
    }

    /// Initialize default sector values
    private func initializeDefaultSectors() -> [String: SectorPerformance] {
        var sectors: [String: SectorPerformance] = [:]
        for sector in EconomicSector.allCases {
            sectors[sector.rawValue] = SectorPerformance(sectorId: sector.rawValue)
        }
        return sectors
    }

    /// Average sector health (0-100)
    var averageSectorHealth: Int {
        let sectors = sectorPerformance
        guard !sectors.isEmpty else { return 50 }
        let total = sectors.values.reduce(0) { $0 + $1.actualOutput }
        return total / sectors.count
    }

    /// Weakest sector (for potential crisis triggers)
    var weakestSector: (sector: EconomicSector, performance: SectorPerformance)? {
        let sectors = sectorPerformance
        guard !sectors.isEmpty else { return nil }

        var weakest: (EconomicSector, SectorPerformance)?
        var lowestOutput = 101

        for sector in EconomicSector.allCases {
            if let perf = sectors[sector.rawValue], perf.actualOutput < lowestOutput {
                lowestOutput = perf.actualOutput
                weakest = (sector, perf)
            }
        }

        return weakest
    }

    // MARK: - Sector Focus Tracking

    /// All sector focus assignments (sector rawValue -> focusId)
    var sectorFocuses: [String: String] {
        get {
            guard let data = sectorFocusData else { return initializeDefaultFocuses() }
            do {
                return try JSONDecoder().decode([String: String].self, from: data)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to decode sectorFocuses (\(data.count) bytes): \(error)")
                #endif
                return initializeDefaultFocuses()
            }
        }
        set {
            do {
                sectorFocusData = try JSONEncoder().encode(newValue)
            } catch {
                #if DEBUG
                print("[Game] WARNING: failed to encode sectorFocuses: \(error)")
                #endif
                sectorFocusData = nil
            }
        }
    }

    /// Get the active focus id for a sector
    func sectorFocus(for sector: EconomicSector) -> String {
        sectorFocuses[sector.rawValue] ?? SectorFocus.defaultFocusId(for: sector)
    }

    /// Get the active SectorFocus model for a sector
    func activeFocus(for sector: EconomicSector) -> SectorFocus? {
        let focusId = sectorFocus(for: sector)
        return SectorFocus.focuses(for: sector).first { $0.focusId == focusId }
    }

    /// Set production focus for a sector, applying a one-turn transition penalty
    func setSectorFocus(_ focusId: String, for sector: EconomicSector) {
        var focuses = sectorFocuses
        focuses[sector.rawValue] = focusId
        sectorFocuses = focuses

        // Transition penalty: retooling disrupts production for one turn
        applySectorChange(sector, productionChange: -10)
    }

    /// Initialize all sectors with their default (first) focus
    private func initializeDefaultFocuses() -> [String: String] {
        var focuses: [String: String] = [:]
        for sector in EconomicSector.allCases {
            focuses[sector.rawValue] = SectorFocus.defaultFocusId(for: sector)
        }
        return focuses
    }

    // MARK: - Per-Sector Budget Allocation

    /// Default budget allocations by sector (must sum to 100)
    static let defaultSectorBudget: [String: Int] = [
        EconomicSector.heavyIndustry.rawValue: 20,
        EconomicSector.agriculture.rawValue: 15,
        EconomicSector.lightIndustry.rawValue: 10,
        EconomicSector.energy.rawValue: 12,
        EconomicSector.mining.rawValue: 8,
        EconomicSector.construction.rawValue: 10,
        EconomicSector.transport.rawValue: 8,
        EconomicSector.defense.rawValue: 17
    ]

    /// Current sector budget allocations (rawValue -> percentage)
    var sectorBudget: [String: Int] {
        get {
            guard let data = sectorBudgetData else { return Self.defaultSectorBudget }
            return (try? JSONDecoder().decode([String: Int].self, from: data)) ?? Self.defaultSectorBudget
        }
        set {
            sectorBudgetData = try? JSONEncoder().encode(newValue)
        }
    }

    /// Get budget allocation for a specific sector
    func budgetAllocation(for sector: EconomicSector) -> Int {
        sectorBudget[sector.rawValue] ?? Self.defaultSectorBudget[sector.rawValue] ?? 0
    }

    /// Default allocation for a specific sector
    static func defaultAllocation(for sector: EconomicSector) -> Int {
        defaultSectorBudget[sector.rawValue] ?? 0
    }

    /// Difference between current allocation and default for a sector
    func budgetDeviation(for sector: EconomicSector) -> Int {
        budgetAllocation(for: sector) - Self.defaultAllocation(for: sector)
    }

    // MARK: - Foreign Loans

    /// Active foreign loans
    var foreignLoans: [ForeignLoan] {
        get {
            guard let data = foreignLoansData else { return [] }
            return (try? JSONDecoder().decode([ForeignLoan].self, from: data)) ?? []
        }
        set {
            foreignLoansData = try? JSONEncoder().encode(newValue)
        }
    }

    /// Active (not fully paid) loans -- single decode for all derived properties
    var activeLoans: [ForeignLoan] {
        foreignLoans.filter { !$0.isFullyPaid }
    }

    /// Total debt service per turn (sum of all loan payments)
    var totalDebtService: Int {
        activeLoans.reduce(0) { $0 + $1.paymentPerTurn }
    }

    /// Total outstanding debt (sum of remaining principals)
    var totalOutstandingDebt: Int {
        activeLoans.reduce(0) { $0 + $1.remainingPrincipal }
    }

    /// Number of active (not fully paid) loans
    var activeLoanCount: Int {
        activeLoans.count
    }

    /// Whether the player can take another loan (max 3 concurrent)
    var canTakeNewLoan: Bool {
        activeLoanCount < 3
    }

    /// Debt-to-GDP ratio (0-100+ scale)
    var debtToGDPRatio: Int {
        guard gdpIndex > 0 else { return 0 }
        return totalOutstandingDebt * 100 / (gdpIndex * 10)
    }

    /// Record all economic indicators to history (call once per turn)
    func recordEconomicHistory() {
        recordGDPToHistory()

        var inflation = inflationHistory
        inflation.append(inflationRate)
        inflationHistory = inflation

        var unemployment = unemploymentHistory
        unemployment.append(unemploymentRate)
        unemploymentHistory = unemployment
    }

    /// Pre-populate economic data so the economy feels alive from Turn 1.
    private func seedEconomicData() {
        // A. Varied sector performance (instead of uniform 50/50/50/50)
        var sectors: [String: SectorPerformance] = [:]

        let sectorValues: [(EconomicSector, Int, Int, Int, Int)] = [
            (.heavyIndustry,  62, 55, 48, 58),
            (.agriculture,    42, 38, 55, 45),
            (.defense,        72, 60, 50, 65),
            (.lightIndustry,  35, 42, 60, 38),
            (.energy,         58, 50, 45, 55),
            (.mining,         55, 48, 42, 50),
            (.construction,   45, 50, 55, 48),
            (.transport,      50, 45, 48, 52),
        ]

        for (sector, production, investment, morale, efficiency) in sectorValues {
            var perf = SectorPerformance(sectorId: sector.rawValue)
            perf.productionLevel = production
            perf.investmentLevel = investment
            perf.workerMorale = morale
            perf.efficiency = efficiency
            sectors[sector.rawValue] = perf
        }
        sectorPerformanceData = try? Game.sharedEncoder.encode(sectors)

        // B. Seed 5 turns of economic history for sparklines
        gdpHistory = [95, 97, 98, 100, 100]
        inflationHistory = [12, 10, 9, 8, 8]
        unemploymentHistory = [6, 5, 5, 4, 4]
        treasuryHistory = [48, 50, 52, 54, 55]

        // C. Five-Year Plan progress (year 3 of first plan, moderately behind)
        planPerformanceScore = 45
        var targets = FiveYearPlanTargets()
        targets.gdpTarget = 125
        targets.industrialTarget = 65
        targets.agricultureTarget = 55
        targets.treasuryTarget = 65
        targets.startingGDP = 90
        targets.startingIndustrial = 45
        targets.startingAgriculture = 40
        targets.startingTreasury = 45
        planTargets = targets
    }

    // MARK: - Personal Stat History (for Sparklines)

    /// Standing history for trend display (last 20 turns)
    var standingHistory: [Int] {
        get {
            guard let data = standingHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            standingHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Network history for trend display (last 20 turns)
    var networkHistory: [Int] {
        get {
            guard let data = networkHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            networkHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Patron favor history for trend display (last 20 turns)
    var patronFavorHistory: [Int] {
        get {
            guard let data = patronFavorHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            patronFavorHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Rival threat history for trend display (last 20 turns)
    var rivalThreatHistory: [Int] {
        get {
            guard let data = rivalThreatHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            rivalThreatHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    // MARK: - National Stat History (for Sparklines)

    /// Stability history for trend display (last 20 turns)
    var stabilityHistory: [Int] {
        get {
            guard let data = stabilityHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            stabilityHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Popular support history for trend display (last 20 turns)
    var popularSupportHistory: [Int] {
        get {
            guard let data = popularSupportHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            popularSupportHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Military loyalty history for trend display (last 20 turns)
    var militaryLoyaltyHistory: [Int] {
        get {
            guard let data = militaryLoyaltyHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            militaryLoyaltyHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Elite loyalty history for trend display (last 20 turns)
    var eliteLoyaltyHistory: [Int] {
        get {
            guard let data = eliteLoyaltyHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            eliteLoyaltyHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Treasury history for trend display (last 20 turns)
    var treasuryHistory: [Int] {
        get {
            guard let data = treasuryHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            treasuryHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Industrial output history for trend display (last 20 turns)
    var industrialOutputHistory: [Int] {
        get {
            guard let data = industrialOutputHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            industrialOutputHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// Food supply history for trend display (last 20 turns)
    var foodSupplyHistory: [Int] {
        get {
            guard let data = foodSupplyHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            foodSupplyHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    /// International standing history for trend display (last 20 turns)
    var internationalStandingHistory: [Int] {
        get {
            guard let data = internationalStandingHistoryData else { return [] }
            return (try? JSONDecoder().decode([Int].self, from: data)) ?? []
        }
        set {
            let trimmed = Array(newValue.suffix(20))
            internationalStandingHistoryData = try? JSONEncoder().encode(trimmed)
        }
    }

    // MARK: - Career Events (for Timeline)

    /// Career events for timeline display
    var careerEvents: [CareerEvent] {
        get {
            guard let data = careerEventsData else { return [] }
            return (try? JSONDecoder().decode([CareerEvent].self, from: data)) ?? []
        }
        set {
            careerEventsData = try? JSONEncoder().encode(newValue)
        }
    }

    /// Add a career event to the timeline
    func addCareerEvent(_ event: CareerEvent) {
        var events = careerEvents
        events.append(event)
        careerEvents = events
    }

    /// Record all stats to history (call once per turn)
    func recordAllStatHistory() {
        // Personal stats
        var standing = standingHistory
        standing.append(self.standing)
        standingHistory = standing

        var network = networkHistory
        network.append(self.network)
        networkHistory = network

        var patronFavor = patronFavorHistory
        patronFavor.append(self.patronFavor)
        patronFavorHistory = patronFavor

        var rivalThreat = rivalThreatHistory
        rivalThreat.append(self.rivalThreat)
        rivalThreatHistory = rivalThreat

        // National stats
        var stability = stabilityHistory
        stability.append(self.stability)
        stabilityHistory = stability

        var popularSupport = popularSupportHistory
        popularSupport.append(self.popularSupport)
        popularSupportHistory = popularSupport

        var militaryLoyalty = militaryLoyaltyHistory
        militaryLoyalty.append(self.militaryLoyalty)
        militaryLoyaltyHistory = militaryLoyalty

        var eliteLoyalty = eliteLoyaltyHistory
        eliteLoyalty.append(self.eliteLoyalty)
        eliteLoyaltyHistory = eliteLoyalty

        var treasury = treasuryHistory
        treasury.append(self.treasury)
        treasuryHistory = treasury

        var industrialOutput = industrialOutputHistory
        industrialOutput.append(self.industrialOutput)
        industrialOutputHistory = industrialOutput

        var foodSupply = foodSupplyHistory
        foodSupply.append(self.foodSupply)
        foodSupplyHistory = foodSupply

        var internationalStanding = internationalStandingHistory
        internationalStanding.append(self.internationalStanding)
        internationalStandingHistory = internationalStanding

        // Achievement streak counters — increment when threshold is held, reset
        // to 0 the moment the stat drops below. Drives sustained-stat badges
        // that exceed the 20-turn history window (Father of the Nation,
        // Supreme Commander). Champion of the People uses popularSupportHistory
        // directly since its 20-turn window fits within the rolling history.
        if self.stability >= 90 {
            consecutiveTurnsStabilityHigh += 1
        } else {
            consecutiveTurnsStabilityHigh = 0
        }
        if self.militaryLoyalty >= 90 {
            consecutiveTurnsMilitaryLoyaltyHigh += 1
        } else {
            consecutiveTurnsMilitaryLoyaltyHigh = 0
        }

        // Also record economic history
        recordEconomicHistory()
    }

    /// Economic health score (0-100, composite of all indicators)
    var economicHealthScore: Int {
        var score = 50

        // GDP contribution (base 100 = neutral)
        if gdpIndex > 110 { score += 10 }
        else if gdpIndex > 100 { score += 5 }
        else if gdpIndex < 90 { score -= 10 }
        else if gdpIndex < 100 { score -= 5 }

        // Inflation penalty
        if inflationRate > 30 { score -= 20 }
        else if inflationRate > 15 { score -= 10 }
        else if inflationRate < 5 { score += 5 }

        // Unemployment penalty
        if unemploymentRate > 15 { score -= 15 }
        else if unemploymentRate > 8 { score -= 5 }
        else if unemploymentRate < 3 { score += 5 }

        // Trade balance
        if tradeBalance > 10 { score += 10 }
        else if tradeBalance < -10 { score -= 10 }

        return max(0, min(100, score))
    }

    /// Era-appropriate economic status description
    var economicStatusDescription: String {
        let health = economicHealthScore
        switch health {
        case 80...:
            return "The national economy is thriving. Industrial output exceeds plan targets, and the workers' standard of living improves steadily."
        case 60..<80:
            return "Economic development proceeds satisfactorily. Some sectors face challenges, but overall production remains strong."
        case 40..<60:
            return "The economy shows mixed results. While core industries maintain output, inefficiencies and shortages cause concern."
        case 20..<40:
            return "Economic difficulties mount. Industrial bottlenecks, supply disruptions, and declining productivity threaten stability."
        default:
            return "The national economy is in crisis. Production has collapsed, shortages are widespread, and urgent intervention is required."
        }
    }

    /// Five-Year Plan status
    var fiveYearPlanStatus: String {
        let year = fiveYearPlanYear
        let plan = currentFiveYearPlan
        return "Year \(year) of the \(RevolutionaryCalendar.ordinal(plan)) Five-Year Plan"
    }

    /// Advance Five-Year Plan year (call every 4 turns = 1 year)
    func advanceFiveYearPlanYear() {
        // Evaluate targets for the ending year before advancing
        evaluateYearlyTargets()

        fiveYearPlanYear += 1
        if fiveYearPlanYear > 5 {
            // Plan completion - apply consequences
            completeFiveYearPlan()

            // New plan begins
            currentFiveYearPlan += 1
            fiveYearPlanYear = 1
            planTargetsMet = 0
            planPerformanceScore = 50

            // Initialize new targets
            initializePlanTargets()
        }
        updatedAt = Date()
    }

    /// Five-Year Plan targets for current plan
    var planTargets: FiveYearPlanTargets {
        get {
            guard let data = planTargetsData else { return FiveYearPlanTargets() }
            return (try? JSONDecoder().decode(FiveYearPlanTargets.self, from: data)) ?? FiveYearPlanTargets()
        }
        set {
            planTargetsData = try? JSONEncoder().encode(newValue)
        }
    }

    /// Initialize targets for a new Five-Year Plan
    func initializePlanTargets() {
        var targets = FiveYearPlanTargets()

        // Set targets based on current state + ambitious growth, capped
        // below each stat's ceiling (an industrial target of 115 on a 0-100
        // stat could never be met).
        targets.gdpTarget = min(190, gdpIndex + 25)  // Aim for 25% growth over 5 years
        targets.industrialTarget = min(90, industrialOutput + 15)
        targets.agricultureTarget = min(90, foodSupply + 10)
        targets.treasuryTarget = min(90, max(60, treasury + 10))

        // Track starting values
        targets.startingGDP = gdpIndex
        targets.startingIndustrial = industrialOutput
        targets.startingAgriculture = foodSupply
        targets.startingTreasury = treasury

        planTargets = targets
    }

    /// Evaluate progress against yearly sub-targets
    private func evaluateYearlyTargets() {
        let targets = planTargets

        // Calculate progress toward each target
        let gdpProgress = calculateProgress(current: gdpIndex, start: targets.startingGDP, target: targets.gdpTarget)
        let industrialProgress = calculateProgress(current: industrialOutput, start: targets.startingIndustrial, target: targets.industrialTarget)
        let agricultureProgress = calculateProgress(current: foodSupply, start: targets.startingAgriculture, target: targets.agricultureTarget)

        // Expected progress = fiveYearPlanYear / 5 (e.g., year 3 = 60% progress expected)
        let expectedProgress = Double(fiveYearPlanYear) / 5.0

        // Award targets met for exceeding expected progress
        var yearlyTargetsMet = 0
        if gdpProgress >= expectedProgress { yearlyTargetsMet += 1 }
        if industrialProgress >= expectedProgress { yearlyTargetsMet += 1 }
        if agricultureProgress >= expectedProgress { yearlyTargetsMet += 1 }
        if treasury >= targets.treasuryTarget { yearlyTargetsMet += 1 }

        planTargetsMet += yearlyTargetsMet

        // Update performance score
        let overallProgress = (gdpProgress + industrialProgress + agricultureProgress) / 3.0
        planPerformanceScore = Int((overallProgress / expectedProgress) * 50.0) + 25  // 25-75 range, biased toward 50
        planPerformanceScore = max(0, min(100, planPerformanceScore))

        planTargets = targets
    }

    /// Calculate progress as fraction (0.0 to 1.0+)
    private func calculateProgress(current: Int, start: Int, target: Int) -> Double {
        let needed = target - start
        guard needed > 0 else { return 1.0 }
        let achieved = current - start
        return max(0.0, Double(achieved) / Double(needed))
    }

    /// Complete a Five-Year Plan and apply consequences
    private func completeFiveYearPlan() {
        let performance = planPerformanceScore
        let targets = planTargets

        // Calculate overall success
        let gdpMet = gdpIndex >= targets.gdpTarget
        let industrialMet = industrialOutput >= targets.industrialTarget
        let agricultureMet = foodSupply >= targets.agricultureTarget
        let treasuryMet = treasury >= targets.treasuryTarget

        let targetCount = [gdpMet, industrialMet, agricultureMet, treasuryMet].filter { $0 }.count

        // Apply consequences based on performance
        if targetCount >= 4 {
            // Exceeded all targets - major bonus
            applyStat("standing", change: 15)
            applyStat("popularSupport", change: 10)
            applyStat("eliteLoyalty", change: 10)
            applyStat("reputationCompetent", change: 15)
            flags.append("plan_\(currentFiveYearPlan)_exceeded")
        } else if targetCount >= 3 {
            // Met most targets - good
            applyStat("standing", change: 8)
            applyStat("reputationCompetent", change: 10)
            flags.append("plan_\(currentFiveYearPlan)_success")
        } else if targetCount >= 2 {
            // Partial success - mixed results
            applyStat("standing", change: -5)
            flags.append("plan_\(currentFiveYearPlan)_partial")
        } else if targetCount == 1 {
            // Mostly failed - consequences
            applyStat("standing", change: -15)
            applyStat("patronFavor", change: -10)
            applyStat("reputationCompetent", change: -15)
            flags.append("plan_\(currentFiveYearPlan)_underperformed")
        } else {
            // Complete failure - severe consequences
            applyStat("standing", change: -25)
            applyStat("patronFavor", change: -20)
            applyStat("eliteLoyalty", change: -10)
            applyStat("popularSupport", change: -15)
            applyStat("reputationCompetent", change: -25)
            flags.append("plan_\(currentFiveYearPlan)_failure")
        }

        // Performance modifies treasury (plan bonuses/penalties from central authority)
        if performance >= 80 {
            applyStat("treasury", change: 10)
        } else if performance >= 60 {
            applyStat("treasury", change: 5)
        } else if performance < 40 {
            applyStat("treasury", change: -10)
        }

        // Phase 3.5: increment plan counts and check for tech era advancement
        if targetCount >= 2 {
            completedPlanCount += 1
        }
        if targetCount >= 4 {
            stakhanovitePlanCount += 1
        }

        let previousEra = currentTechEra
        let newEra = TechEra.era(
            forCompletedPlans: completedPlanCount,
            pacesetterPlans: stakhanovitePlanCount
        )
        if newEra > previousEra {
            currentTechEraRaw = newEra.rawValue
            flags.append("tech_era_\(newEra.rawValue)_unlocked")

            let event = GameEvent(
                turnNumber: turnNumber,
                eventType: .gameStart,
                summary: "Technology era advanced: \(newEra.unlockHeadline). \(newEra.description)"
            )
            event.importance = 9
            event.details = [
                "type": "tech_era_unlock",
                "era": String(newEra.rawValue),
                "eraName": newEra.displayName,
                "previousEra": String(previousEra.rawValue)
            ]
            event.game = self
            events.append(event)

            NotificationService.shared.notify(
                .promotionAvailable,
                title: newEra.unlockHeadline.uppercased(),
                detail: newEra.description,
                turn: turnNumber
            )
        }
    }

    /// Current Five-Year Plan phase (based on year)
    var fiveYearPlanPhase: String {
        switch fiveYearPlanYear {
        case 1: return FiveYearPlanPhase.launching.rawValue
        case 2, 3: return FiveYearPlanPhase.accelerating.rawValue
        case 4: return FiveYearPlanPhase.consolidating.rawValue
        case 5: return FiveYearPlanPhase.completing.rawValue
        default: return FiveYearPlanPhase.launching.rawValue
        }
    }

    /// Apply GDP change
    func applyGDPChange(_ change: Int) {
        gdpIndex = max(50, min(200, gdpIndex + change))
        updatedAt = Date()
    }

    /// Apply inflation change
    func applyInflationChange(_ change: Int) {
        inflationRate = max(0, min(100, inflationRate + change))
        updatedAt = Date()
    }

    /// Apply unemployment change
    func applyUnemploymentChange(_ change: Int) {
        unemploymentRate = max(0, min(50, unemploymentRate + change))
        updatedAt = Date()
    }

    /// Economic stats for display
    var economicStats: [(name: String, value: Int, key: String)] {
        [
            ("National Product", gdpIndex, "gdpIndex"),
            ("Inflation", inflationRate, "inflationRate"),
            ("Unemployment", unemploymentRate, "unemploymentRate"),
            ("Trade Balance", tradeBalance, "tradeBalance")
        ]
    }

    /// Check for economic crisis conditions
    var hasEconomicCrisis: Bool {
        inflationRate >= 50 ||          // Hyperinflation
        unemploymentRate >= 20 ||       // Mass unemployment
        gdpIndex <= 70 ||               // Economic collapse
        foodSupply <= 30 ||             // Food crisis
        treasury <= 15 ||               // Financial collapse
        (isInRecession && gdpIndex <= 85) ||  // Prolonged recession
        hasShortage ||                  // Consumer goods crisis
        hasBlackMarketCrisis            // Underground economy dominates
    }

    /// Whether there's a consumer goods shortage
    var hasShortage: Bool {
        // Shortage occurs when light industry is weak AND services share is low
        if let lightIndustry = sectorPerformance["lightIndustry"] {
            return lightIndustry.actualOutput <= 25 && servicesShare <= 20
        }
        return false
    }

    /// Whether black market has overtaken official economy
    var hasBlackMarketCrisis: Bool {
        // Black market dominates when price controls are strict + shortages exist + inflation is high
        let hasStrictControls = policySlot(withId: "economy_price_controls")?.currentOptionId == "price_full_control"
        let hasModerateInflation = inflationRate >= 25
        let hasLowOutput = sectorPerformance["lightIndustry"]?.actualOutput ?? 50 <= 35

        return hasStrictControls && hasModerateInflation && hasLowOutput
    }

    /// Type of current economic crisis (if any) - returns most severe crisis
    var currentEconomicCrisisType: EconomicCrisisType? {
        // Check in order of severity (most severe first)

        // 1. Hyperinflation (Severity 5) - currency collapse
        if inflationRate >= 50 {
            return .hyperinflation
        }

        // 2. Bank Run (Severity 4) - financial panic
        if treasury <= 15 && inflationRate >= 30 {
            return .bankRun
        }

        // 3. Harvest Failure (Severity 4) - agricultural crisis
        if foodSupply <= 30 {
            return .harvestFailure
        }

        // 4. Industrial Collapse (Severity 4) - factory closures
        if gdpIndex <= 70 {
            return .industrialCollapse
        }

        // 5. Trade Blockade (Severity 3) - external trade cut off
        if tradeBalance <= -20 {
            return .tradeBlockade
        }

        // 6. Labor Unrest (Severity 3) - strikes and work stoppages
        if unemploymentRate >= 20 {
            return .laborUnrest
        }

        // 7. Shortage (Severity 2) - consumer goods unavailable
        if hasShortage {
            return .shortage
        }

        // 8. Black Market (Severity 2) - underground economy dominates
        if hasBlackMarketCrisis {
            return .blackMarket
        }

        return nil
    }

    /// All current economic crises (there can be multiple)
    var currentEconomicCrises: [EconomicCrisisType] {
        var crises: [EconomicCrisisType] = []

        if inflationRate >= 50 { crises.append(.hyperinflation) }
        if treasury <= 15 && inflationRate >= 30 { crises.append(.bankRun) }
        if foodSupply <= 30 { crises.append(.harvestFailure) }
        if gdpIndex <= 70 { crises.append(.industrialCollapse) }
        if tradeBalance <= -20 { crises.append(.tradeBlockade) }
        if unemploymentRate >= 20 { crises.append(.laborUnrest) }
        if hasShortage { crises.append(.shortage) }
        if hasBlackMarketCrisis { crises.append(.blackMarket) }

        return crises
    }
}

// MARK: - Deterministic RNG

extension Game {
    /// Mutable seeded RNG for deterministic turn-pipeline randomness.
    ///
    /// Seed is persisted through `variables["rng_seed"]` (the only existing
    /// flexible-state dictionary on `Game`) so saves stay reproducible across
    /// launches without adding a new stored property.
    ///
    /// On first read for a brand-new game (no stored seed yet) the seed
    /// bootstraps from `replaySeed.hashValue` — the per-game UUID already
    /// generated at init and already persisted. This means a freshly
    /// installed game gets a unique seed; a save/load reuses the persisted
    /// seed; and tests can override the seed by assigning
    /// `variables["rng_seed"]` directly.
    ///
    /// USAGE (mutation-write-back pattern):
    /// ```
    /// var rng = game.rng
    /// let roll = Int.random(in: 1...100, using: &rng)
    /// game.rng = rng  // persist mutated state
    /// ```
    /// The `set` captures `currentState` from the post-use generator so the
    /// next read continues from where the previous mutation left off — this
    /// is what makes the stream deterministic across method calls.
    var rng: SeededRNG {
        get {
            if let stored = variables["rng_seed"].flatMap({ UInt64($0) }) {
                return SeededRNG(seed: stored)
            }
            // Bootstrap from replaySeed (already a persisted per-game UUID).
            // hashValue is process-local in Swift, but the resulting seed is
            // immediately written back below the next time `rng` is assigned,
            // so the persisted stream becomes stable from that point on.
            return SeededRNG(seed: UInt64(truncatingIfNeeded: replaySeed.hashValue))
        }
        set {
            variables["rng_seed"] = String(newValue.currentState)
        }
    }

    /// A generator for texture that must never move the pipeline's stream:
    /// newspapers, samizdat, Grid texture (design §8.2.7). Seeded from the
    /// saved seed, the turn and a hash of `salt`, so the same save, turn and
    /// salt give the same draws while `rng` is neither advanced nor written.
    /// Callers hold the result locally and never assign it back. The saved
    /// seed moves with every pipeline draw, so derive once at a fixed point
    /// in the turn (or cache by turn) rather than on every view refresh.
    func derivedRNG(salt: String) -> SeededRNG {
        // A game that has not drawn yet has no saved seed; the per-game
        // replay seed is persisted, unlike `hashValue`, so it stands in.
        let base = variables["rng_seed"] ?? replaySeed
        return SeededRNG(seed: Self.fnv1a("\(base)|\(turnNumber)|\(salt)"))
    }

    /// 64-bit FNV-1a over UTF-8. Stable across launches and platforms, which
    /// `Hasher` is not (its seed changes per process).
    static func fnv1a(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return hash
    }
}

// MARK: - Staged Removal

extension Game {
    static let pendingRemovalKey = "pending_removal_reason"

    /// End the player's tenure by a political act (plenum vote, committee
    /// verdict, successful coup) WITHOUT writing the final status directly:
    /// the next end-of-game check turns it into a loss that a designated heir
    /// can still inherit, through the same path as every other personal loss.
    func stageRemoval(reason: String) {
        variables[Game.pendingRemovalKey] = reason
    }

    var hasStagedRemoval: Bool { variables[Game.pendingRemovalKey] != nil }
}
