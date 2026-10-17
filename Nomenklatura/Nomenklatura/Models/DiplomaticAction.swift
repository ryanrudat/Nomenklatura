//
//  DiplomaticAction.swift
//  Nomenklatura
//
//  The Foreign Affairs bureau's actions (design §10.6): what the Ministry of
//  Foreign Affairs can be directed to do to one country or one treaty, each
//  at one price (1 directive point, R17). Fifteen actions: the fourteen
//  survivors of the Year 104 review and the rare-earth squeeze that replaced
//  nuclear posturing. Ids are logic keys; the harness pins the fourteen.
//

import Foundation

// MARK: - Action Category

/// The authority tier an action was authored at. The General Secretary is
/// always Position 8, so the tier no longer gates anything or adds to the
/// odds (its bonus is folded into each base chance, §10.1 rule 5); it
/// survives as a grouping for the portal and the result text.
enum DiplomaticActionCategory: String, Codable, CaseIterable {
    case departmental   // Position 3-4: Propose exchanges, lodge protests
    case senior         // Position 4-5: Negotiate, sponsor treaties
    case executive      // Position 5-6: Direct authority, manage operations
    case supreme        // Position 7-8: Measures, operations, treaty withdrawal

    var displayName: String {
        switch self {
        case .departmental: return "Departmental"
        case .senior: return "Senior Official"
        case .executive: return "Executive"
        case .supreme: return "Supreme Authority"
        }
    }

    /// The tier's floor. Kept for the legacy card builders' filter
    /// (`DirectivePhaseView`, the harness mirror); the odds no longer read it.
    var minimumPositionIndex: Int {
        switch self {
        case .departmental: return 3
        case .senior: return 4
        case .executive: return 5
        case .supreme: return 7
        }
    }

    var color: String {
        switch self {
        case .departmental: return "1976D2" // Blue
        case .senior: return "7B1FA2"       // Purple
        case .executive: return "C62828"    // Red
        case .supreme: return "FFD700"      // Gold
        }
    }
}

// MARK: - Target Type

/// What the diplomatic action targets
enum DiplomaticTargetType: String, Codable {
    case country        // Specific foreign nation
    case bloc           // Political bloc (socialist, capitalist, etc.)
    case treaty         // Existing or proposed treaty
    case organization   // International organization
    case none           // No specific target (e.g., request briefing)
}

// MARK: - Risk Level

/// How risky the action is
enum DiplomaticRiskLevel: String, Codable {
    case minimal        // Safe, routine action
    case low            // Minor consequences possible
    case moderate       // Noticeable consequences likely
    case high           // Significant consequences expected
    case extreme        // Major international incident possible

    var failureConsequenceMultiplier: Double {
        switch self {
        case .minimal: return 0.5
        case .low: return 1.0
        case .moderate: return 1.5
        case .high: return 2.0
        case .extreme: return 3.0
        }
    }
}

// MARK: - Diplomatic Effects

/// Effects of a diplomatic action
struct DiplomaticEffects: Codable {
    // Relationship changes
    var relationshipChange: Int = 0         // Target country relationship
    var blocRelationshipChange: Int = 0     // Target's bloc partners (DiplomaticRippleService; 0 = they follow 30% of relationshipChange)
    var tensionChange: Int = 0              // Diplomatic tension

    // Resource costs/gains
    var treasuryCost: Int = 0               // Immediate cost
    var standingChange: Int = 0             // Player standing
    var networkChange: Int = 0              // Player network

    // Special flags
    var createsFlag: String? = nil          // Game flag to set
    var removesFlag: String? = nil          // Game flag to remove
    var triggersTreaty: TreatyType? = nil   // Treaty to propose
    var triggersEvent: String? = nil        // Event to generate

    // Espionage effects
    var intelligenceChange: Int = 0         // Our assets in target
    var counterIntelChange: Int = 0         // Their activity against us
}

// MARK: - Diplomatic Action

/// A diplomatic action the player can take
struct DiplomaticAction: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let detailedDescription: String

    // Grouping
    let category: DiplomaticActionCategory
    /// The tier floor, for the legacy card builders' filter only (see
    /// `DiplomaticActionCategory.minimumPositionIndex`).
    let minimumPositionIndex: Int
    let targetType: DiplomaticTargetType

    // Timing
    let cooldownTurns: Int                  // Turns before can use again
    let executionTurns: Int                 // Turns to complete (0 = immediate)

    // Success/Failure
    /// The chance before the shared modifiers, with the Position-8 tier bonus
    /// already folded in (§10.1 rule 5). The Minister's competence scales it
    /// inside the 5–95 clamp, so a base above 95 is a way of saying "fails
    /// only on a bad Minister", never a certainty.
    let baseSuccessChance: Int
    let riskLevel: DiplomaticRiskLevel

    /// Needs the Standing Committee: *Put to the Committee* (a vote, R21) or
    /// *Act now* at the tiered bypass price.
    let requiresCommitteeApproval: Bool

    // Effects
    let successEffects: DiplomaticEffects
    let failureEffects: DiplomaticEffects

    // UI
    let iconName: String
    let actionVerb: String                  // "Request", "Propose", "Declare"

    init(
        id: String,
        name: String,
        description: String,
        detailedDescription: String = "",
        category: DiplomaticActionCategory,
        minimumPositionIndex: Int? = nil,
        targetType: DiplomaticTargetType,
        cooldownTurns: Int = 1,
        executionTurns: Int = 0,
        baseSuccessChance: Int = 80,
        riskLevel: DiplomaticRiskLevel = .low,
        requiresCommitteeApproval: Bool = false,
        successEffects: DiplomaticEffects = DiplomaticEffects(),
        failureEffects: DiplomaticEffects = DiplomaticEffects(),
        iconName: String = "globe",
        actionVerb: String = "Execute"
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.detailedDescription = detailedDescription.isEmpty ? description : detailedDescription
        self.category = category
        self.minimumPositionIndex = minimumPositionIndex ?? category.minimumPositionIndex
        self.targetType = targetType
        self.cooldownTurns = cooldownTurns
        self.executionTurns = executionTurns
        self.baseSuccessChance = baseSuccessChance
        self.riskLevel = riskLevel
        self.requiresCommitteeApproval = requiresCommitteeApproval
        self.successEffects = successEffects
        self.failureEffects = failureEffects
        self.iconName = iconName
        self.actionVerb = actionVerb
    }
}

// MARK: - Action Execution Record

/// Record of a diplomatic action being executed. Every executed action
/// writes one (immediate ones complete at once), so the newspaper reads one
/// store of the player's diplomacy (10.6.6 item 6).
struct DiplomaticActionRecord: Codable, Identifiable {
    let id: String
    let actionId: String
    let actionName: String
    let targetCountryId: String?
    let targetBlocId: String?
    /// The treaty a withdrawal was aimed at (item 7).
    var targetTreatyId: String? = nil
    let initiatedTurn: Int
    let completionTurn: Int
    let initiatedBy: String                 // Character ID or "player"

    var succeeded: Bool?
    var resultDescription: String?
    var effectsApplied: DiplomaticEffects?

    var isComplete: Bool {
        succeeded != nil
    }

    var isPending: Bool {
        !isComplete
    }

    init(
        actionId: String,
        actionName: String,
        targetCountryId: String? = nil,
        targetBlocId: String? = nil,
        targetTreatyId: String? = nil,
        initiatedTurn: Int,
        completionTurn: Int,
        initiatedBy: String
    ) {
        self.id = UUID().uuidString
        self.actionId = actionId
        self.actionName = actionName
        self.targetCountryId = targetCountryId
        self.targetBlocId = targetBlocId
        self.targetTreatyId = targetTreatyId
        self.initiatedTurn = initiatedTurn
        self.completionTurn = completionTurn
        self.initiatedBy = initiatedBy
    }
}

// MARK: - Military Occupation

/// Persistent state for an authorized military intervention. Created when
/// `authorize_intervention` resolves successfully; drains treasury and
/// military loyalty each turn until the player executes `withdraw_forces`.
/// After `decisionTurn` a withdrawal-decision event fires, but the drain
/// keeps running until the player actually withdraws.
struct MilitaryOccupation: Codable, Identifiable {
    let id: String
    let countryId: String
    let countryName: String
    let startedTurn: Int
    let decisionTurn: Int
    var decisionEventFired: Bool

    init(countryId: String, countryName: String, startedTurn: Int, decisionTurn: Int) {
        self.id = UUID().uuidString
        self.countryId = countryId
        self.countryName = countryName
        self.startedTurn = startedTurn
        self.decisionTurn = decisionTurn
        self.decisionEventFired = false
    }
}

// MARK: - Action Cooldown Tracker

/// Tracks cooldowns for diplomatic actions
struct ActionCooldownTracker: Codable {
    var cooldowns: [String: Int] = [:]      // actionId -> turn available

    mutating func setCooldown(actionId: String, availableTurn: Int) {
        cooldowns[actionId] = availableTurn
    }

    func isOnCooldown(actionId: String, currentTurn: Int) -> Bool {
        guard let availableTurn = cooldowns[actionId] else { return false }
        return currentTurn < availableTurn
    }

    func turnsRemaining(actionId: String, currentTurn: Int) -> Int {
        guard let availableTurn = cooldowns[actionId] else { return 0 }
        return max(0, availableTurn - currentTurn)
    }

    mutating func clearExpired(currentTurn: Int) {
        cooldowns = cooldowns.filter { $0.value > currentTurn }
    }
}

// MARK: - Default Actions

extension DiplomaticAction {

    /// The fourteen ids that survive the Year 104 review unchanged. The
    /// harness's legacy strategies see only these (§10.1, 10.6.7), so their
    /// acceptance windows hold while the bureau grows.
    static let legacyIds: [String] = [
        "propose_cultural_exchange",
        "recommend_protest",
        "negotiate_trade",
        "expand_embassy",
        "authorize_backchannel",
        "propose_defense_pact",
        "negotiate_aid",
        "expel_diplomats",
        "summit_diplomacy",
        "declare_sanctions",
        "lift_sanctions",
        "authorize_intervention",
        "withdraw_forces",
        "abrogate_treaty"
    ]

    /// All diplomatic actions, in tier order. Base chances carry the folded
    /// Position-8 tier bonus (+25 departmental, +20 senior, +15 executive,
    /// +5 supreme), so the odds before the Minister are what they were.
    static let allActions: [DiplomaticAction] = [
        // === TIER 3: DEPARTMENTAL ===

        DiplomaticAction(
            id: "propose_cultural_exchange",
            name: "Propose Cultural Exchange",
            description: "Propose a cultural exchange program with a foreign nation.",
            detailedDescription: "Submit a proposal for cultural exchange including student programs, artistic delegations, and scientific cooperation. Requires Standing Committee approval.",
            category: .departmental,
            targetType: .country,
            cooldownTurns: 5,
            executionTurns: 2,
            baseSuccessChance: 95,
            riskLevel: .low,
            requiresCommitteeApproval: true,
            successEffects: DiplomaticEffects(relationshipChange: 8, treasuryCost: 5, standingChange: 3),
            failureEffects: DiplomaticEffects(standingChange: -2),
            iconName: "theatermasks.fill",
            actionVerb: "Propose"
        ),

        DiplomaticAction(
            id: "recommend_protest",
            name: "Recommend Diplomatic Protest",
            description: "Recommend that the Foreign Ministry issue a diplomatic protest.",
            category: .departmental,
            targetType: .country,
            cooldownTurns: 2,
            baseSuccessChance: 105,
            riskLevel: .moderate,
            successEffects: DiplomaticEffects(tensionChange: 5, standingChange: 2),
            iconName: "exclamationmark.bubble.fill",
            actionVerb: "Recommend"
        ),

        // === TIER 4: SENIOR ===

        DiplomaticAction(
            id: "negotiate_trade",
            name: "Negotiate Trade Agreement",
            description: "Directly negotiate trade terms with a foreign nation.",
            detailedDescription: "Lead negotiations for a trade agreement. Success improves economic ties and treasury income. Failure may strain relations.",
            category: .senior,
            targetType: .country,
            cooldownTurns: 5,
            executionTurns: 3,
            baseSuccessChance: 85,
            riskLevel: .moderate,
            requiresCommitteeApproval: true,
            successEffects: DiplomaticEffects(
                relationshipChange: 10,
                treasuryCost: -15,
                standingChange: 5,
                triggersTreaty: .tradeAgreement
            ),
            failureEffects: DiplomaticEffects(relationshipChange: -5, standingChange: -3),
            iconName: "dollarsign.circle.fill",
            actionVerb: "Negotiate"
        ),

        DiplomaticAction(
            id: "expand_embassy",
            name: "Approve Embassy Expansion",
            description: "Approve expansion of embassy staff and facilities in a country.",
            category: .senior,
            targetType: .country,
            cooldownTurns: 10,
            baseSuccessChance: 105,
            riskLevel: .low,
            successEffects: DiplomaticEffects(
                relationshipChange: 5,
                treasuryCost: 10,
                intelligenceChange: 10
            ),
            iconName: "building.columns.fill",
            actionVerb: "Approve"
        ),

        DiplomaticAction(
            id: "authorize_backchannel",
            name: "Authorize Back-Channel",
            description: "Authorize secret back-channel communications with foreign officials.",
            category: .senior,
            targetType: .country,
            cooldownTurns: 5,
            baseSuccessChance: 90,
            riskLevel: .high,
            successEffects: DiplomaticEffects(relationshipChange: 5, intelligenceChange: 8),
            failureEffects: DiplomaticEffects(relationshipChange: -10, tensionChange: 10),
            iconName: "lock.fill",
            actionVerb: "Authorize"
        ),

        // === TIER 5-6: EXECUTIVE ===

        DiplomaticAction(
            id: "propose_defense_pact",
            name: "Propose Mutual Defense Pact",
            description: "Propose a mutual defense treaty with an allied nation.",
            detailedDescription: "Initiate negotiations for a mutual defense pact. This is a major commitment that binds the nation to military cooperation.",
            category: .executive,
            targetType: .country,
            cooldownTurns: 15,
            executionTurns: 5,
            baseSuccessChance: 65,
            riskLevel: .high,
            requiresCommitteeApproval: true,
            successEffects: DiplomaticEffects(
                relationshipChange: 25,
                blocRelationshipChange: 5,      // the ally's bloc partners are reassured
                tensionChange: 15,
                standingChange: 10,
                triggersTreaty: .mutualDefense
            ),
            failureEffects: DiplomaticEffects(relationshipChange: -10, standingChange: -5),
            iconName: "shield.fill",
            actionVerb: "Propose"
        ),

        DiplomaticAction(
            id: "negotiate_aid",
            name: "Negotiate Aid Package",
            description: "Negotiate foreign aid to give or receive from another nation.",
            category: .executive,
            targetType: .country,
            cooldownTurns: 8,
            executionTurns: 2,
            baseSuccessChance: 85,
            riskLevel: .moderate,
            requiresCommitteeApproval: true,
            successEffects: DiplomaticEffects(
                relationshipChange: 15,
                blocRelationshipChange: 5,
                treasuryCost: 20,
                triggersTreaty: .aidPackage
            ),
            iconName: "gift.fill",
            actionVerb: "Negotiate"
        ),

        DiplomaticAction(
            id: "expel_diplomats",
            name: "Expel Foreign Diplomats",
            description: "Expel diplomats from a foreign nation, often as counterintelligence measure.",
            category: .executive,
            targetType: .country,
            cooldownTurns: 8,
            baseSuccessChance: 115,
            riskLevel: .high,
            successEffects: DiplomaticEffects(
                relationshipChange: -25,
                tensionChange: 20,
                counterIntelChange: -20
            ),
            iconName: "person.fill.xmark",
            actionVerb: "Expel"
        ),

        // === TIER 7-8: SUPREME AUTHORITY ===

        DiplomaticAction(
            id: "summit_diplomacy",
            name: "Summit Diplomacy",
            description: "Conduct direct leader-to-leader summit negotiations.",
            detailedDescription: "As General Secretary, personally negotiate with foreign leaders. High stakes but potential for breakthrough agreements.",
            category: .supreme,
            targetType: .country,
            cooldownTurns: 20,
            executionTurns: 3,
            baseSuccessChance: 65,
            riskLevel: .extreme,
            successEffects: DiplomaticEffects(
                relationshipChange: 30,
                tensionChange: -20,
                standingChange: 15
            ),
            failureEffects: DiplomaticEffects(
                relationshipChange: -15,
                tensionChange: 10,
                standingChange: -10
            ),
            iconName: "person.2.wave.2.fill",
            actionVerb: "Conduct"
        ),

        DiplomaticAction(
            id: "declare_sanctions",
            name: "Declare Economic Sanctions",
            description: "Impose comprehensive economic sanctions on a nation.",
            category: .supreme,
            targetType: .country,
            cooldownTurns: 15,
            baseSuccessChance: 105,
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            successEffects: DiplomaticEffects(
                relationshipChange: -40,
                blocRelationshipChange: -10,    // the target's bloc closes ranks
                tensionChange: 35,
                createsFlag: "sanctions_active"
            ),
            iconName: "xmark.seal.fill",
            actionVerb: "Declare"
        ),

        DiplomaticAction(
            id: "lift_sanctions",
            name: "Lift Economic Sanctions",
            description: "End the sanctions regime against a nation, restoring trade.",
            detailedDescription: "Rescind active sanctions against a nation. Ends the per-turn trade losses on both sides and begins diplomatic normalization.",
            category: .supreme,
            targetType: .country,
            cooldownTurns: 3,
            baseSuccessChance: 105,
            riskLevel: .minimal,
            successEffects: DiplomaticEffects(
                relationshipChange: 10,
                tensionChange: -15
            ),
            iconName: "checkmark.seal.fill",
            actionVerb: "Lift"
        ),

        DiplomaticAction(
            id: "authorize_intervention",
            name: "Authorize Military Intervention",
            description: "Authorize military intervention in a foreign conflict.",
            detailedDescription: "Commit military forces to a proxy war or direct intervention. Extremely high stakes with potential for escalation.",
            category: .supreme,
            targetType: .country,
            cooldownTurns: 25,
            executionTurns: 5,
            baseSuccessChance: 55,
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            successEffects: DiplomaticEffects(
                relationshipChange: -50,
                tensionChange: 50,
                treasuryCost: 50,
                standingChange: 15,
                createsFlag: "military_intervention"
            ),
            failureEffects: DiplomaticEffects(
                relationshipChange: -60,
                tensionChange: 60,
                treasuryCost: 75,
                standingChange: -20
            ),
            iconName: "airplane.circle.fill",
            actionVerb: "Authorize"
        ),

        DiplomaticAction(
            id: "withdraw_forces",
            name: "Withdraw Forces",
            description: "End a military occupation and bring the troops home.",
            detailedDescription: "Order withdrawal from an active intervention. Stops the per-turn treasury and military-loyalty drain of the occupation, at a cost to your standing.",
            category: .supreme,
            targetType: .country,
            cooldownTurns: 5,
            baseSuccessChance: 105,
            riskLevel: .low,
            successEffects: DiplomaticEffects(
                relationshipChange: 5,
                tensionChange: -10,
                standingChange: -5
            ),
            iconName: "arrow.uturn.backward.circle.fill",
            actionVerb: "Withdraw"
        ),

        // REPLACE (10.6.3): the +50-tension nuclear lever becomes an export
        // measure aimed at the Concord's leading state. Its gates and odds are
        // in DiplomaticActionService; its §6 ties (the freeze, the leverage,
        // the Brechtland reprisal) land in P5.
        DiplomaticAction(
            id: "rare_earth_squeeze",
            name: "Withhold Rare-Earth Licenses",
            description: "Hold Ulmark's concentrate at the port until the Concord reconsiders its next Denial Roll listing.",
            detailedDescription: "The export licenses for Ulmark's rare-earth concentrate are suspended. The Maritime Union's fabs feel the shortfall within the quarter, and Brechtland answers for the Concord by holding our machine-tool deliveries. The measure buys time against the next export-control step, not a reversal, and every use teaches the Concord to diversify its supply. Requires Standing Committee approval.",
            category: .supreme,
            targetType: .country,
            cooldownTurns: BalanceConfig.concordRareEarthCooldown,
            baseSuccessChance: BalanceConfig.concordRareEarthBaseChance,
            riskLevel: .high,
            requiresCommitteeApproval: true,
            successEffects: DiplomaticEffects(
                relationshipChange: -10,
                tensionChange: 10
            ),
            failureEffects: DiplomaticEffects(
                relationshipChange: -15,
                tensionChange: 15
            ),
            iconName: "shippingbox.fill",
            actionVerb: "Withhold"
        ),

        DiplomaticAction(
            id: "abrogate_treaty",
            name: "Abrogate Treaty",
            description: "Unilaterally withdraw from an existing treaty.",
            category: .supreme,
            targetType: .treaty,
            cooldownTurns: 15,
            baseSuccessChance: 105,
            riskLevel: .high,
            successEffects: DiplomaticEffects(
                relationshipChange: -35,
                blocRelationshipChange: -10,
                tensionChange: 25
            ),
            iconName: "doc.text.fill.viewfinder",
            actionVerb: "Abrogate"
        )
    ]

    /// Get a specific action by ID
    static func action(withId id: String) -> DiplomaticAction? {
        allActions.first { $0.id == id }
    }
}
