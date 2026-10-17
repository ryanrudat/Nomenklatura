//
//  SecurityAction.swift
//  Nomenklatura
//
//  Position-gated security actions modeled on the Zimograd Communist Party's
//  Central Commission for Discipline Inspection (CCDI) structure.
//
//  Key CCP concepts implemented:
//  - Rank-gated targets (can't investigate seniors without approval)
//  - Shuanggui/Liuzhi detention (designated location, no lawyers, 6 months)
//  - Vertical management (central teams inspect lower levels)
//  - Chain investigations (confessions implicate others)
//

import Foundation

// MARK: - Security Action Category

/// Security action tiers following CCP CCDI hierarchy
enum SecurityActionCategory: String, Codable, CaseIterable {
    case operative      // Position 1-2: Local Discipline Inspector
    case investigator   // Position 2-3: Case Handler
    case caseOfficer    // Position 3-4: Section Chief
    case directorate    // Position 4-5: Department Director
    case command        // Position 5-6: CCDI Standing Committee
    case director       // Position 7-8: CCDI/CPLAC Secretary

    var displayName: String {
        switch self {
        case .operative: return "Operative"
        case .investigator: return "Investigator"
        case .caseOfficer: return "Case Officer"
        case .directorate: return "Directorate"
        case .command: return "Command"
        case .director: return "Director"
        }
    }

    var ccpEquivalent: String {
        switch self {
        case .operative: return "Local Discipline Inspector"
        case .investigator: return "Case Handler"
        case .caseOfficer: return "Section Chief"
        case .directorate: return "Department Director"
        case .command: return "Discipline Inspectorate Directorate"
        case .director: return "Discipline Inspectorate Secretary"
        }
    }

    var minimumPositionIndex: Int {
        switch self {
        case .operative: return 1
        case .investigator: return 2
        case .caseOfficer: return 3
        case .directorate: return 4
        case .command: return 5
        case .director: return 7
        }
    }

    var color: String {
        switch self {
        case .operative: return "808080"      // Gray
        case .investigator: return "607D8B"   // Blue-gray
        case .caseOfficer: return "1976D2"    // Blue
        case .directorate: return "7B1FA2"    // Purple
        case .command: return "C62828"        // Red
        case .director: return "FFD700"       // Gold
        }
    }
}

// MARK: - Security Target Type

/// What can be targeted by a security action
enum SecurityTargetType: String, Codable {
    case character      // Target a specific NPC
    case faction        // Target entire faction
    case department     // Target bureau/track members
    case sector         // Target purge sector (partyApparatus, military, etc.)
    case country        // Counter-intel against foreign power
    case none           // No target required
}

// MARK: - Security Risk Level

/// Risk level affecting success chance and blowback
enum SecurityRiskLevel: String, Codable, CaseIterable {
    case minimal        // +5% success, low blowback
    case low            // No modifier
    case moderate       // -5% success
    case high           // -10% success, significant blowback if failed
    case extreme        // -15% success, severe consequences

    var successModifier: Int {
        switch self {
        case .minimal: return 5
        case .low: return 0
        case .moderate: return -5
        case .high: return -10
        case .extreme: return -15
        }
    }

    var displayName: String {
        switch self {
        case .minimal: return "Minimal Risk"
        case .low: return "Low Risk"
        case .moderate: return "Moderate Risk"
        case .high: return "High Risk"
        case .extreme: return "Extreme Risk"
        }
    }
}

// MARK: - Security Effects

/// Effects applied when a security action succeeds or fails
struct SecurityEffects: Codable {
    // Target effects
    var suspicionIncrease: Int = 0          // Target's suspicion level (+)
    var evidenceGathered: Int = 0           // Evidence against target (0-100)
    var loyaltyRevealed: Bool = false       // Learn target's true loyalty
    var targetDemoted: Bool = false         // Target loses position
    var targetDetained: Bool = false        // Target enters shuanggui
    var targetExecuted: Bool = false        // Target dies (extreme)
    var targetDismissed: Bool = false       // Target removed from position

    // Player effects
    var standingChange: Int = 0
    var networkChange: Int = 0
    var patronFavorChange: Int = 0
    var corruptionRisk: Int = 0             // Risk of becoming target yourself

    // Game state effects
    var stabilityChange: Int = 0
    var eliteLoyaltyChange: Int = 0         // Fear/intimidation
    var popularSupportChange: Int = 0
    var internationalStandingChange: Int = 0

    // Triggers
    var initiatesShuanggui: Bool = false    // Begin CCP-style detention
    var initiatesTrial: Bool = false        // Begin show trial
    var createsFlag: String? = nil
    var removesFlag: String? = nil
    var triggersEvent: String? = nil
    var implicatesOthers: Bool = false      // Confession chains to new targets

    init(
        suspicionIncrease: Int = 0,
        evidenceGathered: Int = 0,
        loyaltyRevealed: Bool = false,
        targetDemoted: Bool = false,
        targetDetained: Bool = false,
        targetExecuted: Bool = false,
        targetDismissed: Bool = false,
        standingChange: Int = 0,
        networkChange: Int = 0,
        patronFavorChange: Int = 0,
        corruptionRisk: Int = 0,
        stabilityChange: Int = 0,
        eliteLoyaltyChange: Int = 0,
        popularSupportChange: Int = 0,
        internationalStandingChange: Int = 0,
        initiatesShuanggui: Bool = false,
        initiatesTrial: Bool = false,
        createsFlag: String? = nil,
        removesFlag: String? = nil,
        triggersEvent: String? = nil,
        implicatesOthers: Bool = false
    ) {
        self.suspicionIncrease = suspicionIncrease
        self.evidenceGathered = evidenceGathered
        self.loyaltyRevealed = loyaltyRevealed
        self.targetDemoted = targetDemoted
        self.targetDetained = targetDetained
        self.targetExecuted = targetExecuted
        self.targetDismissed = targetDismissed
        self.standingChange = standingChange
        self.networkChange = networkChange
        self.patronFavorChange = patronFavorChange
        self.corruptionRisk = corruptionRisk
        self.stabilityChange = stabilityChange
        self.eliteLoyaltyChange = eliteLoyaltyChange
        self.popularSupportChange = popularSupportChange
        self.internationalStandingChange = internationalStandingChange
        self.initiatesShuanggui = initiatesShuanggui
        self.initiatesTrial = initiatesTrial
        self.createsFlag = createsFlag
        self.removesFlag = removesFlag
        self.triggersEvent = triggersEvent
        self.implicatesOthers = implicatesOthers
    }
}

// MARK: - Security Action

/// A position-gated security action following CCP CCDI structure
struct SecurityAction: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let detailedDescription: String
    let iconName: String
    let actionVerb: String

    let category: SecurityActionCategory
    var minimumPositionIndex: Int
    let targetType: SecurityTargetType
    let requiredTrack: String?              // "securityServices" for some actions

    // CCP rank-gating: Maximum target position without approval
    let maxTargetPosition: Int?             // Highest position you can target freely
    let requiresApprovalAbove: Int?         // Targets above this need Standing Committee

    let cooldownTurns: Int
    let executionTurns: Int                 // Multi-turn operations (shuanggui lasts weeks)
    let baseSuccessChance: Int
    let riskLevel: SecurityRiskLevel

    let requiresCommitteeApproval: Bool
    let canBeDecree: Bool                   // General Secretary can bypass committee

    let successEffects: SecurityEffects
    let failureEffects: SecurityEffects

    // Intensified variant (Tier B merge): some actions carry a second, harsher
    // effect profile behind a toggle — e.g. enhanced interrogation methods or
    // sweeping mass detentions. Trades success chance / severity for political cost.
    let intensifiedLabel: String?           // Toggle label shown in UI; nil = no variant
    let intensifiedSuccessBonus: Int        // Added to success chance when intensified
    let intensifiedSuccessEffects: SecurityEffects?
    let intensifiedFailureEffects: SecurityEffects?

    // Computed properties
    var effectiveMinimumPosition: Int {
        return max(minimumPositionIndex, category.minimumPositionIndex)
    }

    var hasIntensifiedVariant: Bool {
        return intensifiedLabel != nil
    }

    init(
        id: String,
        name: String,
        description: String,
        detailedDescription: String,
        iconName: String,
        actionVerb: String,
        category: SecurityActionCategory,
        minimumPositionIndex: Int? = nil,
        targetType: SecurityTargetType,
        requiredTrack: String? = nil,
        maxTargetPosition: Int? = nil,
        requiresApprovalAbove: Int? = nil,
        cooldownTurns: Int = 1,
        executionTurns: Int = 0,
        baseSuccessChance: Int = 80,
        riskLevel: SecurityRiskLevel = .low,
        requiresCommitteeApproval: Bool = false,
        canBeDecree: Bool = false,
        successEffects: SecurityEffects = SecurityEffects(),
        failureEffects: SecurityEffects = SecurityEffects(),
        intensifiedLabel: String? = nil,
        intensifiedSuccessBonus: Int = 0,
        intensifiedSuccessEffects: SecurityEffects? = nil,
        intensifiedFailureEffects: SecurityEffects? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.detailedDescription = detailedDescription
        self.iconName = iconName
        self.actionVerb = actionVerb
        self.category = category
        self.minimumPositionIndex = minimumPositionIndex ?? category.minimumPositionIndex
        self.targetType = targetType
        self.requiredTrack = requiredTrack
        self.maxTargetPosition = maxTargetPosition
        self.requiresApprovalAbove = requiresApprovalAbove
        self.cooldownTurns = cooldownTurns
        self.executionTurns = executionTurns
        self.baseSuccessChance = baseSuccessChance
        self.riskLevel = riskLevel
        self.requiresCommitteeApproval = requiresCommitteeApproval
        self.canBeDecree = canBeDecree
        self.successEffects = successEffects
        self.failureEffects = failureEffects
        self.intensifiedLabel = intensifiedLabel
        self.intensifiedSuccessBonus = intensifiedSuccessBonus
        self.intensifiedSuccessEffects = intensifiedSuccessEffects
        self.intensifiedFailureEffects = intensifiedFailureEffects
    }
}

// MARK: - Security Action Record

/// Tracks pending and completed security actions
struct SecurityActionRecord: Identifiable, Codable {
    let id: UUID
    let actionId: String
    let initiatedTurn: Int
    let completionTurn: Int
    let initiatedBy: String                 // "player" or character ID
    let targetCharacterId: String?
    let targetFactionId: String?
    let targetDepartment: String?

    var status: SecurityActionStatus
    var successChance: Int
    var result: SecurityActionResult?
    // Whether the intensified variant was selected at initiation (optional so
    // records saved before the Tier B merge decode as nil = standard).
    var intensified: Bool?

    enum SecurityActionStatus: String, Codable {
        case pending
        case inProgress
        case awaitingApproval
        case completed
        case cancelled
        case blocked                        // Patron intervened
    }

    struct SecurityActionResult: Codable {
        let succeeded: Bool
        let roll: Int
        let description: String
        let implicatedCharacterIds: [String]
    }
}

// MARK: - Shuanggui Detention (CCP-Accurate)

/// CCP-style "double designation" detention following CCDI practices
struct ShuangguiDetention: Codable, Identifiable {
    let id: UUID
    let targetCharacterId: String
    let targetName: String
    let targetPosition: Int
    let initiatedByCharacterId: String
    let initiatedByName: String
    let initiatedTurn: Int

    var phase: ShuangguiPhase
    var turnsInDetention: Int               // Each turn ≈ 2 weeks
    var evidenceAccumulated: Int            // 0-100
    var confessionObtained: Bool
    var confessionType: ConfessionType?
    var implicatedCharacterIds: [String]    // Chain investigations

    // CCP-accurate details
    var location: ShuangguiLocation
    var accompanyingProtectors: Int         // 6-9 guards on 8-hour rotations
    var suicideWatchActive: Bool            // Always true in real CCDI
    var lawyerAccessDenied: Bool            // Always true
    var familyNotified: Bool                // Usually false until conclusion

    // Outcome
    var outcome: ShuangguiOutcome?
    var referredToTrial: Bool

    init(
        targetCharacterId: String,
        targetName: String,
        targetPosition: Int,
        initiatedByCharacterId: String,
        initiatedByName: String,
        turn: Int,
        using rng: inout SeededRNG
    ) {
        self.id = UUID()
        self.targetCharacterId = targetCharacterId
        self.targetName = targetName
        self.targetPosition = targetPosition
        self.initiatedByCharacterId = initiatedByCharacterId
        self.initiatedByName = initiatedByName
        self.initiatedTurn = turn

        self.phase = .isolation
        self.turnsInDetention = 0
        self.evidenceAccumulated = 0
        self.confessionObtained = false
        self.confessionType = nil
        self.implicatedCharacterIds = []

        // CCP-accurate defaults
        self.location = ShuangguiLocation.allCases.randomElement(using: &rng) ?? .guestHouse
        self.accompanyingProtectors = Int.random(in: 6...9, using: &rng)
        self.suicideWatchActive = true
        self.lawyerAccessDenied = true
        self.familyNotified = false

        self.outcome = nil
        self.referredToTrial = false
    }

    /// Maximum turns before resolution required (CCP: ~6 months = ~12 turns)
    var maxDetentionTurns: Int { 12 }

    /// Whether detention has exceeded normal limits
    var isOverdue: Bool { turnsInDetention > maxDetentionTurns }
}

enum ShuangguiPhase: String, Codable, CaseIterable {
    case isolation          // Initial detention, psychological pressure (1-2 turns)
    case interrogation      // Active questioning (2-4 turns)
    case confession         // Seeking admission (1-3 turns)
    case documentation      // Recording evidence (1-2 turns)
    case referral           // Preparing for trial or release (1 turn)

    var displayName: String {
        switch self {
        case .isolation: return "Isolation"
        case .interrogation: return "Interrogation"
        case .confession: return "Confession Extraction"
        case .documentation: return "Documentation"
        case .referral: return "Case Referral"
        }
    }

    var description: String {
        switch self {
        case .isolation:
            return "Subject is isolated from outside contact. Psychological pressure applied."
        case .interrogation:
            return "Active questioning by discipline inspectors. Evidence presented."
        case .confession:
            return "Subject is encouraged to confess and implicate others."
        case .documentation:
            return "Statements recorded. Evidence compiled for prosecution."
        case .referral:
            return "Case prepared for show trial or administrative disposition."
        }
    }
}

enum ShuangguiLocation: String, Codable, CaseIterable {
    case guestHouse         // "Provincial Guest House" - common euphemism
    case trainingCenter     // "Party School Training Center"
    case sanitarium         // "Rest and Recovery Facility"
    case hotelAnnex         // "Conference Center Annex"
    case undisclosed        // Location not specified

    var displayName: String {
        switch self {
        case .guestHouse: return "Provincial Guest House"
        case .trainingCenter: return "Party School Training Center"
        case .sanitarium: return "Rest and Recovery Facility"
        case .hotelAnnex: return "Conference Center Annex"
        case .undisclosed: return "Undisclosed Location"
        }
    }
}

// Note: ConfessionType is defined in HistoricalMechanics.swift
// Using that existing enum for shuanggui confessions

enum ShuangguiOutcome: String, Codable {
    case cleared            // Released, no findings (rare)
    case warned             // Released with warning, career damaged
    case demoted            // Loses position levels
    case expelled           // Expelled from Party
    case referredToTrial    // Goes to show trial
    case diedInDetention    // "Suicide" or "accident" (extreme)
    case imprisoned         // Administrative detention without trial
}

// MARK: - All Security Actions

extension SecurityAction {

    /// The 12 position-gated security actions following CCP CCDI structure.
    /// (Tier B merge 2026-07: 28 → 12 — surveillance, investigation, detention,
    /// prosecution, interrogation, campaign, and inspection clusters each
    /// collapsed into a single survivor; `control_security_apparatus` cut.)
    static let allActions: [SecurityAction] = [
        // TIER 1-2: Operative Actions (Local Discipline Inspector)
        // Absorbed: request_surveillance_warrant, file_suspicious_activity,
        // search_personnel_records, authorize_communications_intercept,
        // interview_associates, read_security_briefing.
        SecurityAction(
            id: "conduct_surveillance",
            name: "Conduct Surveillance",
            description: "Watch a target for suspicious activity",
            detailedDescription: "Assign operatives to monitor a target's movements, contacts, communications, and records. Results reported to superiors.",
            iconName: "eye.fill",
            actionVerb: "Surveil",
            category: .operative,
            targetType: .character,
            maxTargetPosition: 5,
            cooldownTurns: 1,
            executionTurns: 1,
            baseSuccessChance: 85,
            riskLevel: .low,
            successEffects: SecurityEffects(suspicionIncrease: 5, evidenceGathered: 10, networkChange: 3),
            failureEffects: SecurityEffects(standingChange: -3)
        ),

        // TIER 3-4: Case Officer Actions (Section Chief)
        // Absorbed: open_case_file, initiate_senior_investigation,
        // investigate_politburo_member. Rank-scaled: duration and stakes grow
        // with target rank (see SecurityActionService); committee approval is
        // auto-required above Position 4; can reach Position 8.
        SecurityAction(
            id: "launch_formal_investigation",
            name: "Launch Formal Investigation",
            description: "Full evidence gathering operation",
            detailedDescription: "Initiate a comprehensive discipline inspection with full investigative powers. Duration and stakes scale with the target's rank; targets above Position 4 require Standing Committee approval.",
            iconName: "magnifyingglass.circle.fill",
            actionVerb: "Launch",
            category: .caseOfficer,
            targetType: .character,
            maxTargetPosition: 8,
            requiresApprovalAbove: 4,
            cooldownTurns: 3,
            executionTurns: 2,
            baseSuccessChance: 60,
            riskLevel: .moderate,
            successEffects: SecurityEffects(suspicionIncrease: 25, evidenceGathered: 30, standingChange: 5),
            failureEffects: SecurityEffects(standingChange: -10, corruptionRisk: 10)
        ),

        SecurityAction(
            id: "recruit_informant",
            name: "Recruit Informant",
            description: "Turn someone into an asset",
            detailedDescription: "Attempt to recruit a target as an informant using leverage, ideological appeal, or coercion. Success can place a persistent informant inside the apparatus — but informants risk exposure over time.",
            iconName: "person.badge.key.fill",
            actionVerb: "Recruit",
            category: .caseOfficer,
            targetType: .character,
            maxTargetPosition: 4,
            cooldownTurns: 3,
            baseSuccessChance: 50,
            riskLevel: .high,
            successEffects: SecurityEffects(standingChange: 5, networkChange: 10),
            failureEffects: SecurityEffects(standingChange: -10, corruptionRisk: 15)
        ),

        // Absorbed: authorize_enhanced_interrogation — now the "Enhanced Methods"
        // toggle, trading international standing for success chance.
        SecurityAction(
            id: "conduct_interrogation",
            name: "Conduct Interrogation",
            description: "Question detained subject",
            detailedDescription: "Personally conduct interrogation of a detained subject. Results depend on subject's resistance and your methods. Enhanced methods are effective but carry international risk.",
            iconName: "person.crop.circle.badge.questionmark.fill",
            actionVerb: "Interrogate",
            category: .caseOfficer,
            targetType: .character,
            requiredTrack: "securityServices",
            cooldownTurns: 1,
            baseSuccessChance: 60,
            riskLevel: .moderate,
            successEffects: SecurityEffects(evidenceGathered: 25, implicatesOthers: true),
            failureEffects: SecurityEffects(standingChange: -5, internationalStandingChange: -2),
            intensifiedLabel: "Enhanced Methods",
            intensifiedSuccessBonus: 20,
            intensifiedSuccessEffects: SecurityEffects(evidenceGathered: 40, eliteLoyaltyChange: 5, internationalStandingChange: -3, implicatesOthers: true),
            intensifiedFailureEffects: SecurityEffects(standingChange: -5, popularSupportChange: -5, internationalStandingChange: -10)
        ),

        // TIER 4-5: Directorate Actions (Department Director)
        // Absorbed: issue_arrest_warrant, request_shuanggui. Reaches Position 5;
        // targets above Position 4 require Standing Committee approval.
        SecurityAction(
            id: "order_shuanggui",
            name: "Order Special Measures Detention",
            description: "Detain at a designated location",
            detailedDescription: "Exercise authority to detain targets up to Position 5 under special measures. Detaining targets above Position 4 requires Standing Committee approval.",
            iconName: "lock.shield.fill",
            actionVerb: "Order",
            category: .directorate,
            targetType: .character,
            maxTargetPosition: 5,
            requiresApprovalAbove: 4,
            cooldownTurns: 2,
            baseSuccessChance: 100,
            riskLevel: .moderate,
            successEffects: SecurityEffects(targetDetained: true, eliteLoyaltyChange: 10, initiatesShuanggui: true),
            failureEffects: SecurityEffects()
        ),

        // Absorbed: prepare_show_trial (same trial, +2 turns, committee tax).
        SecurityAction(
            id: "recommend_prosecution",
            name: "Recommend Prosecution",
            description: "Refer case to show trial",
            detailedDescription: "Submit formal recommendation that detained subject be referred to show trial. Requires sufficient evidence.",
            iconName: "building.columns.fill",
            actionVerb: "Recommend",
            category: .directorate,
            targetType: .character,
            cooldownTurns: 3,
            baseSuccessChance: 75,
            riskLevel: .moderate,
            successEffects: SecurityEffects(standingChange: 10, eliteLoyaltyChange: 10, initiatesTrial: true),
            failureEffects: SecurityEffects(standingChange: -10)
        ),

        SecurityAction(
            id: "plant_evidence",
            name: "Plant Evidence",
            description: "Frame a target",
            detailedDescription: "Fabricate or plant incriminating evidence against a target. Planted material enters the target's evidence file and strengthens a later formal investigation. If discovered, the exposure attaches to YOUR office.",
            iconName: "exclamationmark.shield.fill",
            actionVerb: "Plant",
            category: .directorate,
            targetType: .character,
            maxTargetPosition: 5,
            cooldownTurns: 5,
            baseSuccessChance: 40,
            riskLevel: .extreme,
            successEffects: SecurityEffects(evidenceGathered: 50, standingChange: 5),
            failureEffects: SecurityEffects(standingChange: -30, corruptionRisk: 30)
        ),

        SecurityAction(
            id: "dismiss_subordinate",
            name: "Dismiss Subordinate",
            description: "Remove an official from position",
            detailedDescription: "Exercise authority to remove a subordinate official from their position for disciplinary reasons.",
            iconName: "person.crop.circle.badge.minus",
            actionVerb: "Dismiss",
            category: .directorate,
            targetType: .character,
            maxTargetPosition: 3,
            cooldownTurns: 2,
            baseSuccessChance: 90,
            riskLevel: .moderate,
            successEffects: SecurityEffects(targetDismissed: true, standingChange: 3, eliteLoyaltyChange: 5),
            failureEffects: SecurityEffects(standingChange: -10)
        ),

        // TIER 5-6: Command Actions (CCDI Standing Committee Level)
        // Absorbed: order_mass_detention — now the "Mass Detentions" severity
        // dial, trading stability and standing abroad for elite fear.
        SecurityAction(
            id: "launch_anti_corruption_campaign",
            name: "Launch Anti-Corruption Campaign",
            description: "Target sector or faction",
            detailedDescription: "Initiate a comprehensive anti-corruption campaign against a sector or faction. Spare neither the highest official nor the lowest clerk.",
            iconName: "flame.fill",
            actionVerb: "Launch",
            category: .command,
            targetType: .faction,
            cooldownTurns: 10,
            executionTurns: 5,
            baseSuccessChance: 75,
            riskLevel: .high,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: SecurityEffects(standingChange: 20, stabilityChange: -10, eliteLoyaltyChange: 25, popularSupportChange: 10),
            failureEffects: SecurityEffects(standingChange: -25, stabilityChange: -15),
            intensifiedLabel: "Mass Detentions",
            intensifiedSuccessBonus: 15,
            intensifiedSuccessEffects: SecurityEffects(stabilityChange: -20, eliteLoyaltyChange: 40, popularSupportChange: -15, internationalStandingChange: -15),
            intensifiedFailureEffects: SecurityEffects(standingChange: -30, stabilityChange: -25)
        ),

        // Absorbed: approve_mass_surveillance.
        SecurityAction(
            id: "order_vertical_inspection",
            name: "Order Vertical Inspection",
            description: "Central team to provinces",
            detailedDescription: "Deploy central inspection team with full authority over provincial apparatus. 'Vertical management' enforcement.",
            iconName: "arrow.up.arrow.down.circle.fill",
            actionVerb: "Order",
            category: .command,
            targetType: .sector,
            cooldownTurns: 6,
            executionTurns: 2,
            baseSuccessChance: 85,
            riskLevel: .moderate,
            canBeDecree: true,
            successEffects: SecurityEffects(evidenceGathered: 30, networkChange: 15, stabilityChange: 3),
            failureEffects: SecurityEffects(standingChange: -10)
        ),

        // TIER 7-8: Director Actions (CCDI/CPLAC Secretary Level)
        SecurityAction(
            id: "execute_without_trial",
            name: "Order Extrajudicial Elimination",
            description: "Target dies in 'accident'",
            detailedDescription: "Order the elimination of a target without trial. Officially recorded as 'suicide during detention' or 'accident'.",
            iconName: "xmark.seal.fill",
            actionVerb: "Eliminate",
            category: .director,
            targetType: .character,
            maxTargetPosition: 6,
            cooldownTurns: 10,
            baseSuccessChance: 85,
            riskLevel: .extreme,
            canBeDecree: true,
            successEffects: SecurityEffects(targetExecuted: true, stabilityChange: -5, eliteLoyaltyChange: 30, internationalStandingChange: -10),
            failureEffects: SecurityEffects(standingChange: -40, popularSupportChange: -20, internationalStandingChange: -20)
        ),

        SecurityAction(
            id: "fabricate_conspiracy",
            name: "Fabricate Conspiracy",
            description: "Manufacture case against faction",
            detailedDescription: "Create an elaborate fabricated conspiracy case against an entire faction. The manufactured plot enters the security files as real — its senior members will face the full conspiracy machinery. If the fabrication ever surfaces, the scandal is yours.",
            iconName: "theatermask.and.paintbrush.fill",
            actionVerb: "Fabricate",
            category: .director,
            targetType: .faction,
            cooldownTurns: 15,
            executionTurns: 5,
            baseSuccessChance: 45,
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: SecurityEffects(standingChange: 25, stabilityChange: -15, eliteLoyaltyChange: 35),
            failureEffects: SecurityEffects(standingChange: -50, corruptionRisk: 50, stabilityChange: -20)
        )
    ]

    /// Get actions available for a given position level
    static func actionsForPosition(_ positionIndex: Int) -> [SecurityAction] {
        return allActions.filter { $0.effectiveMinimumPosition <= positionIndex }
    }

    /// Get actions by category
    static func actionsForCategory(_ category: SecurityActionCategory) -> [SecurityAction] {
        return allActions.filter { $0.category == category }
    }

    /// Get a specific action by ID
    static func action(withId id: String) -> SecurityAction? {
        return allActions.first { $0.id == id }
    }
}

