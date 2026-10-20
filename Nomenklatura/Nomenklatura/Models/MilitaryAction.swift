//
//  MilitaryAction.swift
//  Nomenklatura
//
//  Military-Political Bureau action model: the Party's hold on the army
//  (docs/plans/NEAR_FUTURE_CONTROL_STATE_DESIGN.md §10.5).
//
//  The bureau does four jobs: it decides who commands the guns (Recommend
//  for Command, the clearance hold), it polices the corps (the Inspectorate,
//  Remove from Command, Clean Ranks), it sets frontier posture (the exercise)
//  and it runs barracks political work. Every action is a bureau directive
//  priced at one directive point and signed in the directive phase (R17);
//  the four military policy slots are the bureau's structural levers.
//

import Foundation

// MARK: - Military Action

/// A military-political action of the bureau.
struct MilitaryAction: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let detailedDescription: String
    let iconName: String
    let actionVerb: String

    let category: MilitaryActionCategory
    var minimumPositionIndex: Int
    let targetType: MilitaryTargetType
    let requiredTrack: String?          // "militaryPolitical" for some actions

    let cooldownTurns: Int
    let executionTurns: Int             // Campaigns run over several turns; everything else is 1
    let baseSuccessChance: Int
    let riskLevel: MilitaryRiskLevel
    /// One-off treasury charged at signing, before any roll; the action is
    /// refused when the treasury is short (R5). `frontier_exercise` reads
    /// its figure from the budget slot instead (MilitaryActionService).
    var treasuryCost: Int = 0

    /// Needs Standing Committee approval: *Act now* at the bypass cost, or
    /// *Put to the Committee* as a `lever:military.…` agenda item (R21).
    let requiresCommitteeApproval: Bool

    let successEffects: MilitaryEffects
    let failureEffects: MilitaryEffects
}

// MARK: - Action Categories (Political Work Hierarchy)

/// Categories of military-political actions based on the political-work hierarchy
enum MilitaryActionCategory: String, Codable, CaseIterable {
    case unitCommissar          // Unit Party committees
    case regimentCommand        // Political work
    case divisionCommand        // The Inspectorate
    case theaterCommand         // The commands
    case cmcAuthority           // The Defense Council

    var displayName: String {
        switch self {
        case .unitCommissar: return "Unit Commissar"
        case .regimentCommand: return "Regiment Command"
        case .divisionCommand: return "Division Command"
        case .theaterCommand: return "Theater Command"
        case .cmcAuthority: return "CMC Authority"
        }
    }

    var minimumPositionIndex: Int {
        switch self {
        case .unitCommissar: return 2
        case .regimentCommand: return 3
        case .divisionCommand: return 4
        case .theaterCommand: return 5
        case .cmcAuthority: return 7
        }
    }

    /// The office that runs this group of actions.
    var officeLabel: String {
        switch self {
        case .unitCommissar: return "Battalion Commissar"
        case .regimentCommand: return "Regiment Political Officer"
        case .divisionCommand: return "Division Political Officer"
        case .theaterCommand: return "Theater Political Work Dept"
        case .cmcAuthority: return "CMC Political Work Department"
        }
    }

    var color: String {
        switch self {
        case .unitCommissar: return "#2196F3"       // Blue
        case .regimentCommand: return "#9C27B0"     // Purple
        case .divisionCommand: return "#FF9800"     // Orange
        case .theaterCommand: return "#F44336"      // Red
        case .cmcAuthority: return "#FFD700"        // Gold
        }
    }
}

// MARK: - Target Types

/// What the military action targets
enum MilitaryTargetType: String, Codable {
    case officer        // An officer on the military track
    case cadre          // Any active cadre who holds no army command (the clearance hold)
    case theater        // A theater command
    case none           // No target required
}

// MARK: - Risk Levels

/// Risk level for military-political actions
enum MilitaryRiskLevel: String, Codable, CaseIterable {
    case routine        // Normal political work
    case moderate       // Some career risk
    case significant    // Could backfire
    case major          // High stakes operation
    case extreme        // Could end career or worse

    var displayName: String {
        switch self {
        case .routine: return "Routine"
        case .moderate: return "Moderate"
        case .significant: return "Significant"
        case .major: return "Major"
        case .extreme: return "Extreme"
        }
    }

    var successModifier: Int {
        switch self {
        case .routine: return 10
        case .moderate: return 0
        case .significant: return -5
        case .major: return -10
        case .extreme: return -15
        }
    }
}

// MARK: - Military Effects

/// Effects of military-political actions
struct MilitaryEffects: Codable {
    // National military effects
    var militaryLoyaltyChange: Int = 0
    var militaryReadinessChange: Int = 0
    var stabilityChange: Int = 0

    // Support effects
    var eliteLoyaltyChange: Int = 0
    var popularSupportChange: Int = 0

    // Personal effects
    var standingChange: Int = 0
    var networkChange: Int = 0
    var patronFavorChange: Int = 0

    // International effects
    var internationalStandingChange: Int = 0

    // Target effects (when targeting officers or cadres)
    var targetDispositionChange: Int = 0
    /// GameCharacter.grudgeLevel: negative = grudge, so a cost here is negative.
    var targetGrudgeChange: Int = 0
    var initiatesPurge: Bool = false
    var initiatesPromotion: Bool = false

    // Flags and triggers
    var createsFlag: String? = nil
    var removesFlag: String? = nil
    var triggersEvent: String? = nil
    var startsCampaign: Bool = false
}

// MARK: - Theater Command

/// Theater commands of the armed forces. The cases are logic keys (the purge
/// scope, the exercise's target, saved campaigns); `zoneId` and
/// `neighborCountryId` tie each command to §1's map (§10.5.5).
enum TheaterCommand: String, Codable, CaseIterable {
    case eastern    // The coast
    case southern   // The dams and the southern border
    case western    // The March and the rival's line
    case northern   // The mines and the ally's border
    case central    // Capital/strategic reserve

    var displayName: String {
        switch self {
        case .eastern: return "Eastern Theater"
        case .southern: return "Southern Theater"
        case .western: return "Concord Theater"
        case .northern: return "Northern Theater"
        case .central: return "Central Theater"
        }
    }

    var strategicFocus: String {
        switch self {
        case .eastern: return "Maritime frontier operations"
        case .southern: return "Southern sea lanes defense"
        case .western: return "Concord border security"
        case .northern: return "Northern frontier defense"
        case .central: return "Capital defense/Strategic reserve"
        }
    }

    /// The region the command stands in.
    var zoneId: String {
        switch self {
        case .eastern: return "zone_5"
        case .southern: return "zone_6"
        case .western: return "zone_7"
        case .northern: return "zone_4"
        case .central: return "zone_1"
        }
    }

    /// The country across the command's line; nil for the capital's reserve,
    /// which the exercise refuses.
    var neighborCountryId: String? {
        switch self {
        case .eastern: return "atlantic_union"
        case .southern: return "marzovia"
        case .western: return "korvath"
        case .northern: return "zimograd"
        case .central: return nil
        }
    }

    /// A March exercise is a hawkish act toward the rival and needs approval
    /// (fix 10): *Act now* or *Put to the Committee*.
    var exerciseNeedsApproval: Bool { self == .western }
}

// MARK: - Action Definitions

extension MilitaryAction {

    /// All available military-political actions
    static let allActions: [MilitaryAction] = [

        // MARK: - Unit Party committees

        // Discipline Order (RE-SKIN, retuned §10.5.10)
        MilitaryAction(
            id: "enforce_discipline",
            name: "Enforce Discipline",
            description: "Implement disciplinary measures",
            detailedDescription: "As political commissar, enforce Party discipline and military regulations in your unit. This includes formal reprimands, confinement, and recommendations for more serious action. The commissar has final say on discipline matters.",
            iconName: "hand.raised.fill",
            actionVerb: "Enforce",
            category: .unitCommissar,
            minimumPositionIndex: 2,
            targetType: .officer,
            requiredTrack: nil,
            cooldownTurns: 3,
            executionTurns: 1,
            baseSuccessChance: 75,
            riskLevel: .moderate,
            requiresCommitteeApproval: false,
            successEffects: MilitaryEffects(militaryLoyaltyChange: 1, standingChange: 2, targetDispositionChange: -15, targetGrudgeChange: -5),
            failureEffects: MilitaryEffects(militaryLoyaltyChange: -2, standingChange: -3)
        ),

        // Recommend for Command (RE-SKIN, scoped to the army commands §10.5.10)
        MilitaryAction(
            id: "recommend_promotion",
            name: "Recommend Promotion",
            description: "Submit promotion recommendation",
            detailedDescription: "Submit a formal recommendation to promote an officer. In the dual command system, the political commissar's recommendation carries significant weight - often more than the military commander's. Building allies through patronage is key. Recommendations for senior officers carry higher stakes and require committee approval.",
            iconName: "arrow.up.circle.fill",
            actionVerb: "Recommend",
            category: .unitCommissar,
            minimumPositionIndex: 3,
            targetType: .officer,
            requiredTrack: nil,
            cooldownTurns: 4,
            executionTurns: 1,
            baseSuccessChance: 70,
            riskLevel: .moderate,
            requiresCommitteeApproval: false,
            successEffects: MilitaryEffects(standingChange: 5, networkChange: 8, targetDispositionChange: 30, initiatesPromotion: true),
            failureEffects: MilitaryEffects(standingChange: -5, networkChange: -3)
        ),

        // MARK: - Political work

        // Barracks Study Drive (RE-SKIN, retuned §10.5.10). A two-turn
        // campaign; readiness pays for the study hours.
        MilitaryAction(
            id: "launch_ideological_campaign",
            name: "Launch Ideological Campaign",
            description: "Initiate political education campaign",
            detailedDescription: "Launch a comprehensive ideological education campaign in your command. Campaigns focus on Party loyalty, the Chairman's Doctrine, or specific themes like anti-corruption. These demonstrate political reliability to superiors.",
            iconName: "megaphone.fill",
            actionVerb: "Launch",
            category: .regimentCommand,
            minimumPositionIndex: 3,
            targetType: .none,
            requiredTrack: nil,
            cooldownTurns: 5,
            executionTurns: 2,
            baseSuccessChance: 65,
            riskLevel: .moderate,
            treasuryCost: 1,
            requiresCommitteeApproval: false,
            successEffects: MilitaryEffects(militaryLoyaltyChange: 5, militaryReadinessChange: -3, stabilityChange: 2, standingChange: 4, startsCampaign: true),
            failureEffects: MilitaryEffects(militaryLoyaltyChange: -3, standingChange: -4)
        ),

        // Army Inspectorate Case (RE-SKIN §10.5.10): resolves at once.
        MilitaryAction(
            id: "investigate_corruption",
            name: "Investigate Corruption",
            description: "Launch anti-corruption investigation",
            detailedDescription: "Initiate an investigation into suspected corruption - selling ranks, bribery, or misappropriation. Anti-corruption work is a priority of the current leadership. A successful case is forwarded to the procuracy, opening formal prosecution proceedings; failure may expose your own networks.",
            iconName: "magnifyingglass",
            actionVerb: "Investigate",
            category: .regimentCommand,
            minimumPositionIndex: 3,
            targetType: .officer,
            requiredTrack: nil,
            cooldownTurns: 4,
            executionTurns: 1,
            baseSuccessChance: 60,
            riskLevel: .significant,
            treasuryCost: 1,
            requiresCommitteeApproval: false,
            successEffects: MilitaryEffects(eliteLoyaltyChange: -5, standingChange: 10, targetDispositionChange: -40),
            failureEffects: MilitaryEffects(standingChange: -10, networkChange: -5)
        ),

        // Political Clearance Hold (REPLACE `block_promotion` §10.5.3). The
        // hold itself is placed by MilitaryActionService.applyHooks.
        MilitaryAction(
            id: "political_vetting",
            name: "Political Clearance Hold",
            description: "Withhold a cadre's clearance for an army command",
            detailedDescription: "The Army Political Department reads the Data Administration's file on a cadre and withholds the cadre's political clearance for eight quarters. While the hold stands, no fill route on the board can seat them as Director of the Department, Commander of the Capital Garrison or Chief of the Joint Staff. The cadre hears about it. The Director's own clients tend to come back clean, and every hold reads from the Director's files.",
            iconName: "hand.raised.slash.fill",
            actionVerb: "Hold",
            category: .regimentCommand,
            minimumPositionIndex: 4,
            targetType: .cadre,
            requiredTrack: nil,
            cooldownTurns: 4,
            executionTurns: 1,
            baseSuccessChance: 70,
            riskLevel: .moderate,
            treasuryCost: 1,
            requiresCommitteeApproval: false,
            successEffects: MilitaryEffects(targetDispositionChange: -30, targetGrudgeChange: -10),
            failureEffects: MilitaryEffects(standingChange: -3, targetDispositionChange: -15)
        ),

        // MARK: - The Inspectorate

        // Remove from Command (REPLACE, id kept §10.5.4): a real vacancy.
        MilitaryAction(
            id: "purge_officer",
            name: "Remove from Command",
            description: "Expel an officer and vacate the command",
            detailedDescription: "The unit Party committee expels the officer. The army's own tribunal holds the officer in a garrison guardhouse, and the command falls vacant at once. It needs no case and no evidence, and State Security never holds them; the corps remembers, the patron remembers, and one in five comes back embittered. A second removal within two years costs the army's loyalty: the officers close ranks.",
            iconName: "person.fill.xmark",
            actionVerb: "Remove",
            category: .divisionCommand,
            minimumPositionIndex: 4,
            targetType: .officer,
            requiredTrack: nil,
            cooldownTurns: 6,
            executionTurns: 1,
            baseSuccessChance: 60,
            riskLevel: .major,
            treasuryCost: 1,
            requiresCommitteeApproval: true,
            successEffects: MilitaryEffects(stabilityChange: -5, eliteLoyaltyChange: -8, standingChange: 15, initiatesPurge: true),
            failureEffects: MilitaryEffects(stabilityChange: -3, standingChange: -15, networkChange: -10)
        ),

        // MARK: - The commands

        // Frontier Readiness Exercise (REPLACE `theater_political_directive`,
        // absorbs `service_arm_inspection` §10.5.5). Treasury 3, or 1 under
        // `budget_military_staff`; the March needs approval. Readiness and the
        // neighbor's answer are applied by applyFrontierExercise.
        MilitaryAction(
            id: "frontier_exercise",
            name: "Frontier Readiness Exercise",
            description: "March one command's divisions up to the line",
            detailedDescription: "One command's divisions maneuver up to the line for a week, in full view of the neighbor's border posts, and go back to barracks. The troops stay at the line: it writes nothing into the border zone. Readiness rises and the Joint Staff gets its plan; the neighbor's posts read your order of battle, its tension rises, and it may answer with an exercise of its own. The fuel and munitions contracts go where they always go.",
            iconName: "scope",
            actionVerb: "Exercise",
            category: .theaterCommand,
            minimumPositionIndex: 5,
            targetType: .theater,
            requiredTrack: nil,
            cooldownTurns: 6,
            executionTurns: 1,
            baseSuccessChance: 70,
            riskLevel: .moderate,
            treasuryCost: 3,
            requiresCommitteeApproval: false,
            successEffects: MilitaryEffects(militaryLoyaltyChange: 2),
            failureEffects: MilitaryEffects(militaryReadinessChange: -3, standingChange: -5)
        ),

        // MARK: - The Defense Council

        // Clean Ranks Campaign (RE-SKIN §10.5.10). Optional theater scope.
        MilitaryAction(
            id: "nationwide_military_purge",
            name: "Nationwide Military Purge",
            description: "Launch military-wide anti-corruption purge",
            detailedDescription: "Initiate a purge of the armed forces targeting corruption networks, disloyal officers, and factional enemies. Can be scoped to a single theater command or unleashed nationwide. On a successful conclusion the least loyal senior officers are detained and their commands fall vacant. This is the ultimate demonstration of power over the military.",
            iconName: "flame.fill",
            actionVerb: "Launch",
            category: .cmcAuthority,
            minimumPositionIndex: 7,
            targetType: .none,
            requiredTrack: nil,
            cooldownTurns: 12,
            executionTurns: 4,
            baseSuccessChance: 55,
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            successEffects: MilitaryEffects(militaryLoyaltyChange: -10, stabilityChange: -15, eliteLoyaltyChange: -20, standingChange: 30, startsCampaign: true),
            failureEffects: MilitaryEffects(militaryLoyaltyChange: -15, stabilityChange: -20, standingChange: -30)
        )

        // P1: §10.5.8 `garrison_rotation` (Rotate the Capital Garrison) joins
        // here with `garrison_rotated_until` and the Square's rotation term.
    ]

    /// Get actions available for a given position
    static func actions(forPosition positionIndex: Int) -> [MilitaryAction] {
        allActions.filter { $0.minimumPositionIndex <= positionIndex }
    }

    /// Find action by ID
    static func action(withId id: String) -> MilitaryAction? {
        allActions.first { $0.id == id }
    }

    /// Whether the action needs a character target (an officer or a cadre).
    var needsCharacterTarget: Bool {
        targetType == .officer || targetType == .cadre
    }

    /// Whether signing needs any target at all (fix 2). Clean Ranks is
    /// `.none`: its theater scope is optional.
    var needsTarget: Bool {
        targetType != .none
    }
}

// MARK: - Board keys (§10.5.3, §10.5.4)

extension MilitaryAction {

    /// The army commands: every move on them also costs princeling standing,
    /// and Recommend for Command fills only these.
    static let armyCommandPostIds = ["capital_district", "general_staff", "defense_industry"]

    /// The posts a Political Clearance Hold blocks on every fill route.
    static let vettingHeldPostIds = ["mpd_head", "capital_district", "general_staff"]

    /// `game.variables` keys this bureau owns (§8.1 data model). The third is
    /// an addition to §8.1's row: Remove from Command's repeat window
    /// (§10.5.4) needs the turn of the last removal, and no removals list exists.
    static let vettingHoldsKey = "vetting_holds"            // {characterId: untilTurn}, sorted keys
    static let exerciseTurnsKey = "military_exercise_turns" // [{turn, countryId}] in issue order
    static let lastRemovalTurnKey = "military_last_removal_turn"
}

// MARK: - Merged-Action Profiles

extension MilitaryAction {

    /// Target rank at or above which `recommend_promotion` uses the senior
    /// profile and requires committee approval (rank-scaled merge of the old
    /// general-promotion and appointment actions).
    static let seniorPromotionRankThreshold = 4

    /// Senior-officer success profile for `recommend_promotion`.
    static let seniorPromotionSuccessEffects = MilitaryEffects(
        standingChange: 15, networkChange: 12, targetDispositionChange: 50, initiatesPromotion: true
    )

    /// Senior-officer failure profile for `recommend_promotion`.
    static let seniorPromotionFailureEffects = MilitaryEffects(
        standingChange: -10, networkChange: -5
    )

    /// Campaign duration when `nationwide_military_purge` is scoped to a single theater.
    static let theaterPurgeExecutionTurns = 3

    /// Theater-scoped success profile for `nationwide_military_purge`.
    static let theaterPurgeSuccessEffects = MilitaryEffects(
        militaryLoyaltyChange: -5, stabilityChange: -8, eliteLoyaltyChange: -15,
        standingChange: 20, startsCampaign: true
    )

    /// Theater-scoped failure profile for `nationwide_military_purge`.
    static let theaterPurgeFailureEffects = MilitaryEffects(
        stabilityChange: -5, standingChange: -20, networkChange: -15
    )
}
