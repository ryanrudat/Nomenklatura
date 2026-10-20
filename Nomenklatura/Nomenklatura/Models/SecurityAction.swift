//
//  SecurityAction.swift
//  Nomenklatura
//
//  The Security Services bureau's elite toolkit (design §10.2): cases,
//  Special Measures, trials, sources, forgeries, the accident and the exit
//  gate for officials. Society-wide control (sweeps, freezes, the periphery)
//  is the Grid's, not this bureau's (§10.1 rule 1).
//
//  Every action names an operator post whose holder's competence sets the
//  odds and who gains the reliance (§10.1 rules 5 and 6). Ids are logic keys
//  (`order_shuanggui`, `recruit_informant`) and never reach game text.
//

import Foundation

// MARK: - Security Action Category

/// Security action tiers. A General Secretary sits above every minimum, so the
/// position term is folded into each base (§10.1 rule 5); the minimums stay
/// as documentation of the rank that would run each tier.
enum SecurityActionCategory: String, Codable, CaseIterable {
    case operative      // Position 1-2
    case investigator   // Position 2-3
    case caseOfficer    // Position 3-4
    case directorate    // Position 4-5
    case command        // Position 5-6
    case director       // Position 7-8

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

/// Effects applied when a security action succeeds or fails. The dead fields
/// (suspicion, loyalty reveal, demotion, dismissal, patron favor, event
/// triggers) went with their last writers (§10.2.4).
struct SecurityEffects: Codable {
    // Target effects
    var evidenceGathered: Int = 0           // Evidence against target (0-100)
    var targetExecuted: Bool = false        // Target dies (extreme)

    // Player effects
    var standingChange: Int = 0
    var networkChange: Int = 0
    var corruptionRisk: Int = 0             // Risk of becoming target yourself

    // Game state effects
    var stabilityChange: Int = 0
    var eliteLoyaltyChange: Int = 0         // Fear/intimidation
    var popularSupportChange: Int = 0
    var internationalStandingChange: Int = 0

    // Triggers
    var initiatesShuanggui: Bool = false    // Begin a Special Measures hold
    var initiatesTrial: Bool = false        // Begin show trial
    var createsFlag: String? = nil
    var removesFlag: String? = nil
    var implicatesOthers: Bool = false      // Confession chains to new targets

    init(
        evidenceGathered: Int = 0,
        targetExecuted: Bool = false,
        standingChange: Int = 0,
        networkChange: Int = 0,
        corruptionRisk: Int = 0,
        stabilityChange: Int = 0,
        eliteLoyaltyChange: Int = 0,
        popularSupportChange: Int = 0,
        internationalStandingChange: Int = 0,
        initiatesShuanggui: Bool = false,
        initiatesTrial: Bool = false,
        createsFlag: String? = nil,
        removesFlag: String? = nil,
        implicatesOthers: Bool = false
    ) {
        self.evidenceGathered = evidenceGathered
        self.targetExecuted = targetExecuted
        self.standingChange = standingChange
        self.networkChange = networkChange
        self.corruptionRisk = corruptionRisk
        self.stabilityChange = stabilityChange
        self.eliteLoyaltyChange = eliteLoyaltyChange
        self.popularSupportChange = popularSupportChange
        self.internationalStandingChange = internationalStandingChange
        self.initiatesShuanggui = initiatesShuanggui
        self.initiatesTrial = initiatesTrial
        self.createsFlag = createsFlag
        self.removesFlag = removesFlag
        self.implicatesOthers = implicatesOthers
    }
}

// MARK: - Security Action

/// A security action: one id, one operator post, one price on every surface.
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
    let requiredTrack: String?

    // Rank-gating: Maximum target position without approval
    let maxTargetPosition: Int?             // Highest position you can target freely
    let requiresApprovalAbove: Int?         // Targets above this need Standing Committee

    let cooldownTurns: Int
    let executionTurns: Int                 // Multi-turn operations
    /// Year 104 base: the Position-8 bonus is folded in (§10.2.1's odds table).
    let baseSuccessChance: Int
    let riskLevel: SecurityRiskLevel

    let requiresCommitteeApproval: Bool
    let canBeDecree: Bool                   // General Secretary can bypass committee

    let successEffects: SecurityEffects
    let failureEffects: SecurityEffects

    // Intensified variant (Tier B merge): some actions carry a second, harsher
    // effect profile behind a toggle. Trades success chance / severity for
    // political cost.
    let intensifiedLabel: String?           // Toggle label shown in UI; nil = no variant
    let intensifiedSuccessBonus: Int        // Added to success chance when intensified
    let intensifiedSuccessEffects: SecurityEffects?
    let intensifiedFailureEffects: SecurityEffects?

    /// The post that runs the action (§10.2.1's operator table). Its holder's
    /// competence and stance set the odds and it gains the reliance. nil only
    /// for an action no named post runs.
    let operatorPostId: String?
    /// One-off treasury charged at signing, before any roll (R5, R17).
    /// Fractions accumulate through the bureau's stat carry.
    let treasuryCost: Double
    /// True for an action that always takes effect (Hold the Passport).
    let noRoll: Bool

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
        intensifiedFailureEffects: SecurityEffects? = nil,
        operatorPostId: String? = nil,
        treasuryCost: Double = 0,
        noRoll: Bool = false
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
        self.operatorPostId = operatorPostId
        self.treasuryCost = treasuryCost
        self.noRoll = noRoll
    }
}

// MARK: - Operators (§10.2.1)

extension SecurityAction {
    /// Post ids on the bureau's operator table.
    enum OperatorPost {
        static let director = "first_deputy_protection"   // the Data Administration (keeper)
        static let secretary = "party_control"             // the Discipline Commission
        static let chair = "state_protection"              // the Chair of the Commission
        static let generalOffice = "general_department"
        static let borderGuard = "border_troops"
        static let publicSecurity = "internal_affairs"
    }

    /// The operator-is-target rule: when the target holds the operator post,
    /// the action falls back to the named second operator, and if that
    /// holder is not loyal enough to act it is refused ("his own people
    /// would run it").
    static func fallbackOperatorPost(for postId: String) -> String? {
        switch postId {
        case OperatorPost.director, OperatorPost.secretary: return OperatorPost.chair
        case OperatorPost.chair: return OperatorPost.secretary
        case OperatorPost.generalOffice, OperatorPost.borderGuard: return OperatorPost.director
        default: return nil
        }
    }

    /// Reliance credited to the operator when the action is signed (R19; the
    /// Border Guard and the General Office hold no reliance key).
    var operatorReliance: Double {
        switch id {
        case "conduct_surveillance": return BalanceConfig.secTrailReliance
        case "plant_evidence": return BalanceConfig.secSeedReliance
        case "fabricate_conspiracy": return BalanceConfig.secPlotReliance
        case "launch_formal_investigation", "order_shuanggui": return BalanceConfig.secCaseReliance
        case "recommend_prosecution": return BalanceConfig.secTrialReliance
        case "launch_anti_corruption_campaign": return BalanceConfig.secCampaignReliance
        case "order_vertical_inspection": return BalanceConfig.secInspectionReliance
        case "rectify_the_organs": return BalanceConfig.secRectifyCdcReliance
        case "execute_without_trial": return BalanceConfig.secAccidentReliance
        default: return 0
        }
    }
}

// MARK: - Press the Case (§10.2.3)

extension SecurityAction {
    /// The control on a live Special Measures hold. Not a card and not a row:
    /// an Attention lever at 1 AP + treasury, executed at once.
    enum Press {
        static let id = "press_the_case"
        static let name = "Press the Case"
        /// The renamed toggle (formerly "Enhanced Methods").
        static let fullPressureLabel = "Full Pressure"
        static let description = "Interrogators lean on a held official: the file grows, the confession comes sooner."
        static let fullPressureDescription = "Harsher methods. More evidence, a faster confession, names drawn from anyone, and a resisted confession that fights harder at trial. Standing abroad pays."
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

// MARK: - Special Measures Detention

/// A Special Measures hold: an official held at a designated facility, no
/// lawyer, no notice to the family, phone and accounts sealed. It lasts at
/// most `maxDetentionTurns` (§9.3 #10), one quarter a turn.
struct ShuangguiDetention: Codable, Identifiable {
    let id: UUID
    let targetCharacterId: String
    let targetName: String
    let targetPosition: Int
    let initiatedByCharacterId: String
    let initiatedByName: String
    let initiatedTurn: Int

    var phase: ShuangguiPhase
    var turnsInDetention: Int
    var evidenceAccumulated: Int            // 0-100
    var confessionObtained: Bool
    var confessionType: ConfessionType?
    var implicatedCharacterIds: [String]    // Chain investigations

    // Facility details
    var location: ShuangguiLocation
    var accompanyingProtectors: Int         // 6-9 guards on 8-hour rotations
    var suicideWatchActive: Bool            // Always true
    var lawyerAccessDenied: Bool            // Always true
    var familyNotified: Bool                // Usually false until conclusion

    // Outcome
    var outcome: ShuangguiOutcome?
    var referredToTrial: Bool

    // Press the Case (§10.2.3). Optional so holds saved before it decode.
    /// Confession chance added at the next advance by Press the Case.
    var pressBonus: Int?
    /// The turn the hold was last pressed (once every `secPressInterval`).
    var lastPressedTurn: Int?
    /// Full Pressure was used: names are drawn from anyone, not tail-first,
    /// and a resisted confession fights harder at trial.
    var fullPressureUsed: Bool?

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

        self.location = ShuangguiLocation.allCases.randomElement(using: &rng) ?? .guestHouse
        self.accompanyingProtectors = Int.random(in: 6...9, using: &rng)
        self.suicideWatchActive = true
        self.lawyerAccessDenied = true
        self.familyNotified = false

        self.outcome = nil
        self.referredToTrial = false
        self.pressBonus = nil
        self.lastPressedTurn = nil
        self.fullPressureUsed = nil
    }

    /// The hold resolves at this many turns: a referral if a confession was
    /// obtained, a release with a warning if not.
    var maxDetentionTurns: Int { BalanceConfig.secSpecialMeasuresMaxTurns }

    /// Press the Case applies in these phases.
    var canBePressed: Bool {
        outcome == nil && (phase == .interrogation || phase == .confession)
    }
}

enum ShuangguiPhase: String, Codable, CaseIterable {
    case isolation          // Initial detention, psychological pressure
    case interrogation      // Active questioning
    case confession         // Seeking admission
    case documentation      // Recording evidence
    case referral           // Preparing for trial or release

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
    case guestHouse
    case trainingCenter
    case sanitarium
    case hotelAnnex
    case undisclosed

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

// MARK: - Sources, holds and accidents (§10.2.3)

/// A placed source: a named mole on a named board holder, keyed by UUID
/// strings (never templateId). Stored under `security_informants`.
struct SourceRecord: Codable, Equatable {
    /// The source's own id (a fresh UUID string; the source is not a character).
    let sourceId: String
    /// The official the source sits beside.
    let targetId: String
    let placedTurn: Int
    /// The turn of the last SOURCE REPORT, if any.
    var lastReportTurn: Int?
    /// Whether the last report was invented (§5.9: a case opened on it is a false finding).
    var lastReportInvented: Bool?
}

/// An official whose exit papers are held. Stored under `security_passport_holds`.
/// A hold stands until the official leaves the apparatus; ended holds stay on
/// the books so a repeat within `secHoldRepeatWindow` is remembered.
struct PassportHold: Codable, Equatable {
    let targetId: String
    let heldTurn: Int
    /// A corrupt Border Guard commander sold permits: the hold leaks (effect halved).
    var leaked: Bool
    var endedTurn: Int?

    var isActive: Bool { endedTurn == nil }
}

/// An arranged accident, kept so surfacing (P2) and the Archive can find it.
struct AccidentRecord: Codable, Equatable {
    let victimId: String
    let victimName: String
    let turn: Int
    var surfaced: Bool
}

// MARK: - All Security Actions

extension SecurityAction {

    /// The 12 Security actions of Year 104 (§10.2.1), in code order. Every
    /// base carries the folded Position-8 bonus, so the odds at Position 8
    /// are unchanged from the pre-fold game.
    static let allActions: [SecurityAction] = [
        // TIER 1-2: Operative. RE-SKIN → Open a Trail (lane C text).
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
            baseSuccessChance: 120,
            riskLevel: .low,
            successEffects: SecurityEffects(evidenceGathered: 10, networkChange: 3),
            failureEffects: SecurityEffects(standingChange: -3),
            operatorPostId: OperatorPost.director,
            treasuryCost: BalanceConfig.secTrailTreasury
        ),

        // TIER 3-4: Case Officer. RE-SKIN → Open a Discipline Case. Duration
        // and stakes scale with the target's rank (see SecurityActionService);
        // committee approval is auto-required above Position 4; reaches 8.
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
            baseSuccessChance: 85,
            riskLevel: .moderate,
            successEffects: SecurityEffects(evidenceGathered: 30, standingChange: 5),
            failureEffects: SecurityEffects(standingChange: -10, corruptionRisk: 10),
            operatorPostId: OperatorPost.secretary
        ),

        // REPLACE → Place a Source (id kept as the logic key). A named mole on
        // a named board holder, with a report channel and a burn risk.
        SecurityAction(
            id: "recruit_informant",
            name: "Place a Source",
            description: "Cultivate someone close to an official",
            detailedDescription: "The General Office cultivates someone close to an official: a driver, a secretary, the aide who carries the second phone. A placed source reports every few quarters on what the principal says aloud, and can be burned at any time. At most three sources at once; a burn tells the board the General Secretary spies on it.",
            iconName: "person.badge.key.fill",
            actionVerb: "Place",
            category: .caseOfficer,
            targetType: .character,
            maxTargetPosition: BalanceConfig.secSourceMaxPosition,
            cooldownTurns: 3,
            baseSuccessChance: 75,
            riskLevel: .high,
            successEffects: SecurityEffects(networkChange: 5),
            failureEffects: SecurityEffects(standingChange: -10, corruptionRisk: 15),
            operatorPostId: OperatorPost.generalOffice,
            treasuryCost: BalanceConfig.secSourceTreasury
        ),

        // conduct_interrogation was merged into Press the Case, a control on
        // each live Special Measures hold (SecurityAction.Press).

        // TIER 4-5: Directorate. RE-SKIN → Order Special Measures. Reaches
        // Position 5; targets above Position 4 require committee approval.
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
            baseSuccessChance: 120,
            riskLevel: .moderate,
            successEffects: SecurityEffects(eliteLoyaltyChange: 10, initiatesShuanggui: true),
            failureEffects: SecurityEffects(),
            operatorPostId: OperatorPost.secretary,
            treasuryCost: BalanceConfig.secSpecialMeasuresTreasury
        ),

        // RE-SKIN + gate → Refer for Public Trial. Needs a live hold, or a
        // prosecution at arrest with evidence; ends its own detention.
        SecurityAction(
            id: "recommend_prosecution",
            name: "Recommend Prosecution",
            description: "Refer case to show trial",
            detailedDescription: "Submit formal recommendation that detained subject be referred to show trial. Requires sufficient evidence.",
            iconName: "building.columns.fill",
            actionVerb: "Recommend",
            category: .directorate,
            targetType: .character,
            requiresApprovalAbove: 4,
            cooldownTurns: 3,
            baseSuccessChance: 95,
            riskLevel: .moderate,
            successEffects: SecurityEffects(standingChange: 10, eliteLoyaltyChange: 10, initiatesTrial: true),
            failureEffects: SecurityEffects(standingChange: -10),
            operatorPostId: OperatorPost.secretary,
            treasuryCost: BalanceConfig.secTrialTreasury
        ),

        // RE-SKIN + hook → Seed the File. The old success standing +5 is gone:
        // a forgery buys nothing in the open.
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
            baseSuccessChance: 60,
            riskLevel: .extreme,
            successEffects: SecurityEffects(evidenceGathered: 50),
            failureEffects: SecurityEffects(standingChange: -30, corruptionRisk: 30),
            operatorPostId: OperatorPost.director,
            treasuryCost: BalanceConfig.secSeedTreasury
        ),

        // NEW → Hold the Passport. The Border & Frontier Guard's one elite
        // lever: it controls an official's exit and foreign exposure. No roll.
        SecurityAction(
            id: "hold_passport",
            name: "Hold the Passport",
            description: "Pull an official's exit papers",
            detailedDescription: "The Border & Frontier Guard pulls an official's exit papers and the family's, \"for safekeeping,\" and flags their accounts abroad. The official stays in the country and in post. They also learn what the Guard thinks of them, and so does the family. A repeat on the same official within six quarters is remembered twice.",
            iconName: "wallet.pass.fill",
            actionVerb: "Hold",
            category: .directorate,
            targetType: .character,
            maxTargetPosition: BalanceConfig.secHoldMaxPosition,
            cooldownTurns: BalanceConfig.secHoldCooldown,
            baseSuccessChance: 100,
            riskLevel: .low,
            successEffects: SecurityEffects(),
            failureEffects: SecurityEffects(),
            operatorPostId: OperatorPost.borderGuard,
            treasuryCost: BalanceConfig.secHoldTreasury,
            noRoll: true
        ),

        // dismiss_subordinate was cut: its role is the board's Dismiss on
        // Dossier → BOARD (1 AP, grudge, reserve).

        // TIER 5-6: Command. RE-SKIN → Launch a Discipline Campaign. Runs
        // with a faction on every path; sends §2.4's visibleRepression once.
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
            baseSuccessChance: 90,
            riskLevel: .high,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: SecurityEffects(standingChange: 20, stabilityChange: -10, eliteLoyaltyChange: 25, popularSupportChange: 10),
            failureEffects: SecurityEffects(standingChange: -25, stabilityChange: -15),
            intensifiedLabel: "Mass Detentions",
            intensifiedSuccessBonus: 15,
            intensifiedSuccessEffects: SecurityEffects(stabilityChange: -20, eliteLoyaltyChange: 40, popularSupportChange: -15, internationalStandingChange: -15),
            intensifiedFailureEffects: SecurityEffects(standingChange: -30, stabilityChange: -25),
            operatorPostId: OperatorPost.secretary
        ),

        // RE-SKIN → Send an Inspection Team. P4a gives it §5.10's region
        // target and auditRegion(waiveCosts:); until then it runs as today.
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
            baseSuccessChance: 100,
            riskLevel: .moderate,
            canBeDecree: true,
            successEffects: SecurityEffects(evidenceGathered: 30, networkChange: 15, stabilityChange: 3),
            failureEffects: SecurityEffects(standingChange: -10),
            operatorPostId: OperatorPost.secretary,
            treasuryCost: BalanceConfig.secInspectionTreasury
        ),

        // NEW → The Self-Account. Commission work teams enter the organs.
        // Locked while the organs police themselves (investigation_bps_self).
        SecurityAction(
            id: "rectify_the_organs",
            name: "The Self-Account",
            description: "Commission work teams enter the organs",
            detailedDescription: "Commission work teams enter State Security and Public Security. Every officer above captain accounts for themselves; three years of case files are re-read. The Chair's grip on their own organs loosens and the Commission's grows, and the organs answer the way organs do: by arresting more. It cannot begin while the organs police themselves.",
            iconName: "doc.text.magnifyingglass",
            actionVerb: "Order",
            category: .command,
            targetType: .none,
            cooldownTurns: BalanceConfig.secRectifyCooldown,
            executionTurns: BalanceConfig.secRectifyTurns,
            baseSuccessChance: BalanceConfig.secRectifyBaseChance,
            riskLevel: .high,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: SecurityEffects(stabilityChange: BalanceConfig.secRectifyStability, eliteLoyaltyChange: BalanceConfig.secRectifyFear),
            failureEffects: SecurityEffects(standingChange: BalanceConfig.secRectifyFailureStanding, stabilityChange: BalanceConfig.secRectifyStability, eliteLoyaltyChange: BalanceConfig.secRectifyFear),
            operatorPostId: OperatorPost.secretary,
            treasuryCost: BalanceConfig.secRectifyTreasury
        ),

        // TIER 7-8: Director. RE-SKIN + hook → Arrange an Accident. The
        // accident charges once (executeCharacter runs with chargeCosts: false).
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
            baseSuccessChance: 90,
            riskLevel: .extreme,
            canBeDecree: true,
            successEffects: SecurityEffects(targetExecuted: true, stabilityChange: -5, eliteLoyaltyChange: 30, internationalStandingChange: -10),
            failureEffects: SecurityEffects(standingChange: -40, popularSupportChange: -20, internationalStandingChange: -20),
            operatorPostId: OperatorPost.chair,
            treasuryCost: BalanceConfig.secAccidentTreasury
        ),

        // RE-SKIN + fix → Fabricate a Plot. Runs with a faction, so the
        // conspiracy record is written and the plot fires.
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
            baseSuccessChance: 50,
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: SecurityEffects(standingChange: 25, stabilityChange: -15, eliteLoyaltyChange: 35),
            failureEffects: SecurityEffects(standingChange: -50, corruptionRisk: 50, stabilityChange: -20),
            operatorPostId: OperatorPost.director,
            treasuryCost: BalanceConfig.secPlotTreasury
        )
    ]

    /// Get a specific action by ID
    static func action(withId id: String) -> SecurityAction? {
        return allActions.first { $0.id == id }
    }
}
