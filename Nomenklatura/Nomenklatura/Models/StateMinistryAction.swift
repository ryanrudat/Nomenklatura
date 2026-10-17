//
//  StateMinistryAction.swift
//  Nomenklatura
//
//  State Ministry bureau action definitions: the Council of Ministers, the
//  government that builds, pays, counts and delivers (design §10.7).
//
//  Year 104 (P0): the bureau's nine rows become six. `recommend_appointments`
//  (the board owns appointments), `coordinate_commission_work` and
//  `issue_state_council_decree` are cut (§10.7.5, §10.7.7). The surviving ids
//  are logic keys and stay; their replacements arrive by phase (§8.8).
//  Targets are `DirectiveTarget` cases (§10.1): `.region`, `.post(_, publish:)`
//  and `.issue`. The per-level position term is folded into each base
//  (§10.7.1), so the odds are unchanged for a General Secretary.
//

import Foundation

// MARK: - State Ministry Action Category

/// Position-gated categories for state ministry actions
enum StateMinistryActionCategory: String, Codable, CaseIterable {
    case clerk           // Position 1-2: Ministry clerk, junior bureaucrat
    case officer         // Position 2-3: Section officer, department staff
    case director        // Position 3-4: Division director, department head
    case minister        // Position 4-5: Vice minister, bureau chief
    case stateCouncilor  // Position 5-6: Minister, commission director
    case premier         // Position 7+: Vice premier, premier authority

    var displayName: String {
        switch self {
        case .clerk: return "Ministry Clerk"
        case .officer: return "Section Officer"
        case .director: return "Division Director"
        case .minister: return "Vice Minister"
        case .stateCouncilor: return "State Councilor"
        case .premier: return "Premier Level"
        }
    }

    var minimumPositionIndex: Int {
        switch self {
        case .clerk: return 1
        case .officer: return 2
        case .director: return 3
        case .minister: return 4
        case .stateCouncilor: return 5
        case .premier: return 7
        }
    }

    var stateCouncilEquivalent: String {
        switch self {
        case .clerk: return "Ministry Staff"
        case .officer: return "Division Staff"
        case .director: return "Bureau Director"
        case .minister: return "Vice Minister/Director-General"
        case .stateCouncilor: return "Minister/State Councilor"
        case .premier: return "Vice Premier/Premier"
        }
    }

    var color: String {
        switch self {
        case .clerk: return "#6B7280"       // Gray
        case .officer: return "#059669"     // Green
        case .director: return "#2563EB"    // Blue
        case .minister: return "#7C3AED"    // Purple
        case .stateCouncilor: return "#DC2626" // Red
        case .premier: return "#B91C1C"     // Dark red
        }
    }
}

// MARK: - Ministry Department

/// Government departments and commissions under the Council of Ministers.
/// Departments label an action and its project record; they are not targets
/// (targets are `DirectiveTarget`, below).
enum MinistryDepartment: String, Codable, CaseIterable {
    case generalOffice          // the Council's own secretariat: coordination
    case developmentReform      // growth and planning commission
    case finance
    case industry
    case civilAffairs
    case justice
    case humanResources
    case naturalResources
    case housing
    case transport
    case agriculture
    case commerce
    case culture
    case health
    case audit

    var displayName: String {
        switch self {
        case .generalOffice: return "General Office"
        case .developmentReform: return "Development & Reform Commission"
        case .finance: return "Ministry of Finance"
        case .industry: return "Ministry of Industry"
        case .civilAffairs: return "Ministry of Civil Affairs"
        case .justice: return "Ministry of Justice"
        case .humanResources: return "Ministry of Human Resources"
        case .naturalResources: return "Ministry of Natural Resources"
        case .housing: return "Ministry of Housing"
        case .transport: return "Ministry of Transport"
        case .agriculture: return "Ministry of Agriculture"
        case .commerce: return "Ministry of Commerce"
        case .culture: return "Ministry of Culture"
        case .health: return "National Health Commission"
        case .audit: return "National Audit Office"
        }
    }

    var iconName: String {
        switch self {
        case .generalOffice: return "building.columns.fill"
        case .developmentReform: return "chart.line.uptrend.xyaxis"
        case .finance: return "banknote.fill"
        case .industry: return "gearshape.2.fill"
        case .civilAffairs: return "person.3.fill"
        case .justice: return "scalemass.fill"
        case .humanResources: return "person.crop.rectangle.stack.fill"
        case .naturalResources: return "leaf.fill"
        case .housing: return "house.fill"
        case .transport: return "car.fill"
        case .agriculture: return "carrot.fill"
        case .commerce: return "cart.fill"
        case .culture: return "theatermasks.fill"
        case .health: return "cross.case.fill"
        case .audit: return "doc.text.magnifyingglass"
        }
    }

    /// Whether this is a commission (outranks ministries)
    var isCommission: Bool {
        switch self {
        case .developmentReform, .health:
            return true
        default:
            return false
        }
    }
}

// MARK: - Targets

/// The kind of `DirectiveTarget` an action is signed with (§10.7.1). There is
/// no separate ministry target type: a region, a post (with Publish or
/// Quiet) and an issue are the bureau's three target kinds.
enum MinistryTargetKind: String, Codable {
    case none
    case region     // DirectiveTarget.region(regionId)
    case post       // DirectiveTarget.post(postId, publish:) — one of the five sector-minister posts
    case issue      // DirectiveTarget.issue(MinistryRedressIssue raw value)

    /// Whether a target is of this kind. A nil target matches every kind in
    /// P0: the directive pickers for region, post and issue land with the
    /// plumbing lane, and until then the actions run untargeted as they
    /// always have. P2/P4a make the target required where the mechanics need it.
    func accepts(_ target: DirectiveTarget?) -> Bool {
        guard let target else { return true }
        switch (self, target) {
        case (.region, .region), (.post, .post), (.issue, .issue): return true
        default: return false
        }
    }

    var displayName: String {
        switch self {
        case .none: return "none"
        case .region: return "a region"
        case .post: return "a ministry post"
        case .issue: return "an issue"
        }
    }
}

/// Legacy target type, read by `DirectivePhaseView.directiveNeedsTarget`
/// (not this lane's file) to choose a picker. Kept so that view compiles;
/// no action carries `.ministry`, `.official`, `.policy` or `.sector` any
/// more. Delete with the DirectivePhaseView change in LANE-NOTES.md.
enum MinistryTargetType: String, Codable {
    case ministry
    case official
    case policy
    case region
    case sector
    case none
}

/// The abuses a Redress Drive (`launch_national_campaign`, §10.7.9) can
/// answer. The mechanics ship with P2; the ids and the `.issue` target
/// options are P0 so the directive plumbing can name them.
enum MinistryRedressIssue: String, Codable, CaseIterable {
    case wageArrears = "wage_arrears"
    case landRequisition = "land_requisition"
    case frozenSavings = "frozen_savings"
    case arbitraryFees = "arbitrary_fees"
    case firstPosts = "first_posts"
    case finishTheFlats = "finish_the_flats"

    var displayName: String {
        switch self {
        case .wageArrears: return "Clear the Wage Ledgers"
        case .landRequisition: return "Fair Price for Land"
        case .frozenSavings: return "Safe Deposits"
        case .arbitraryFees: return "No Arbitrary Levies"
        case .firstPosts: return "First Posts"
        case .finishTheFlats: return "Finish the Flats"
        }
    }

    /// The segments the drive relieves (§10.7.9's table).
    var relievedSegments: [SegmentId] {
        switch self {
        case .wageArrears: return [.workers]
        case .landRequisition: return [.rural]
        case .frozenSavings: return [.urbanMiddle, .retirees]
        case .arbitraryFees: return [.entrepreneurs, .rural]
        case .firstPosts: return [.youth]
        case .finishTheFlats: return [.urbanMiddle]
        }
    }
}

// MARK: - Risk Level

/// Risk levels for state ministry actions
enum MinistryRiskLevel: String, Codable {
    case routine        // Normal administrative work
    case moderate       // May create friction
    case significant    // Could backfire politically
    case major          // High stakes, visible consequences
    case extreme        // Career-defining risk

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
        case .significant: return -10
        case .major: return -20
        case .extreme: return -30
        }
    }
}

// MARK: - Ministry Effects

/// Effects of state ministry actions
struct MinistryEffects: Codable {
    // Government/state effects
    var stabilityChange: Int = 0
    var popularSupportChange: Int = 0
    var treasuryChange: Int = 0
    var industrialOutputChange: Int = 0

    // Personal effects
    var standingChange: Int = 0
    var networkChange: Int = 0
    var patronFavorChange: Int = 0

    // Target effects (the holder of a `.post` target)
    var targetDispositionChange: Int = 0
    var targetStandingChange: Int = 0

    // Special triggers
    var initiatesReform: Bool = false
    var initiatesAudit: Bool = false
    var initiatesProject: Bool = false
    var createsFlag: String? = nil
    var removesFlag: String? = nil
    var triggersEvent: String? = nil

    /// The stat deltas as `Game.applyStat` keys, for previews.
    var statDeltas: [String: Int] {
        var deltas: [String: Int] = [:]
        if stabilityChange != 0 { deltas["stability"] = stabilityChange }
        if popularSupportChange != 0 { deltas["popularSupport"] = popularSupportChange }
        if treasuryChange != 0 { deltas["treasury"] = treasuryChange }
        if industrialOutputChange != 0 { deltas["industrialOutput"] = industrialOutputChange }
        if standingChange != 0 { deltas["standing"] = standingChange }
        if networkChange != 0 { deltas["network"] = networkChange }
        if patronFavorChange != 0 { deltas["patronFavor"] = patronFavorChange }
        return deltas
    }
}

// MARK: - Ministry State (game.variables["ministry_state"])

/// The bureau's own saved state (§10.7.12), one Codable root written with
/// sorted keys. Neglect is not kept here: it lives in
/// `bureau_last_directed["stateMinistry"]` (§10.1). Cooldowns and projects
/// keep their own keys (`ministry_cooldowns`, `ministry_projects`).
struct MinistryState: Codable, Equatable {
    /// The Statistics Order (§10.7.10) is in force.
    var verticalStatistics: Bool = false
    var verticalSinceTurn: Int? = nil
    /// Turns a Revenue Recall succeeded (§10.7.3's repeat window).
    var recallTurns: [Int] = []
    /// Turns a Debt Swap succeeded (§10.7.4's hazard and repeat windows).
    var swapTurns: [Int] = []
    /// Redress Drives completed, by issue id (§10.7.9's ×0.7 per repeat).
    var driveCount: [String: Int] = [:]
    /// The other ministries pad faster until this turn after an audit (§10.7.6).
    var auditBacklashUntil: Int? = nil
    /// Project ids whose installment was charged this turn (§10.7.1 billing).
    var projectsPaid: [String] = []
}

// MARK: - State Ministry Action

/// An action available in the State Ministry Bureau
struct StateMinistryAction: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let detailedDescription: String
    let iconName: String
    let actionVerb: String

    let category: StateMinistryActionCategory
    /// Documentation only: a General Secretary is always at Position 8, so
    /// the odds no longer read it (§10.1 rule 5).
    var minimumPositionIndex: Int
    let targetKind: MinistryTargetKind
    let department: MinistryDepartment?
    let requiredTrack: String?

    let cooldownTurns: Int
    let executionTurns: Int
    /// The Position-8 bonus is folded in (§10.7.1); the chief's competence
    /// modifier is applied inside `calculateSuccessChance`.
    let baseSuccessChance: Int
    let riskLevel: MinistryRiskLevel

    let requiresCommitteeApproval: Bool

    let successEffects: MinistryEffects
    let failureEffects: MinistryEffects

    /// Legacy picker key for `DirectivePhaseView` (see `MinistryTargetType`).
    /// Every kind collapses to a no-picker value until the region, post and
    /// issue pickers land; the directive then signs the action untargeted.
    var targetType: MinistryTargetType {
        switch targetKind {
        case .region: return .region
        case .none, .post, .issue: return .none
        }
    }

    // MARK: - All Actions

    static let allActions: [StateMinistryAction] = [
        // TIER 4-5: Vice Minister Actions
        // Flagship Project slot (REPLACE in P2, §10.7.2); id kept.
        StateMinistryAction(
            id: "direct_major_project",
            name: "Direct Major State Project",
            description: "Oversee implementation of major initiative",
            detailedDescription: "Take command of a major state project involving significant resources and multiple departments. High visibility means high stakes—success brings recognition, failure brings blame.",
            iconName: "building.2.fill",
            actionVerb: "Direct",
            category: .minister,
            minimumPositionIndex: 4,
            targetKind: .region,
            department: .developmentReform,
            requiredTrack: nil,
            cooldownTurns: 5,
            executionTurns: 3,
            baseSuccessChance: 75,   // 55 + the folded +20
            riskLevel: .major,
            requiresCommitteeApproval: false,
            successEffects: MinistryEffects(stabilityChange: 3, industrialOutputChange: 5, standingChange: 10, initiatesProject: true),
            failureEffects: MinistryEffects(stabilityChange: -3, standingChange: -8)
        ),

        // Revenue Recall slot (REPLACE in P2, §10.7.3); id kept. National.
        StateMinistryAction(
            id: "negotiate_budget",
            name: "Negotiate Ministry Budget",
            description: "Secure funding in budget negotiations",
            detailedDescription: "Represent your ministry in budget negotiations with the Ministry of Finance. Securing adequate funding is essential for ministry effectiveness and your own reputation.",
            iconName: "banknote.fill",
            actionVerb: "Negotiate",
            category: .minister,
            minimumPositionIndex: 4,
            targetKind: .none,
            department: .finance,
            requiredTrack: nil,
            cooldownTurns: 6,
            executionTurns: 1,
            baseSuccessChance: 80,   // 60 + the folded +20
            riskLevel: .significant,
            requiresCommitteeApproval: false,
            successEffects: MinistryEffects(treasuryChange: 5, standingChange: 8, patronFavorChange: 3),
            failureEffects: MinistryEffects(treasuryChange: -3, standingChange: -5)
        ),

        // Ministry Audit slot (REPLACE in P4a, §10.7.6); id kept. Targets one
        // of the five sector-minister posts, Publish or Quiet.
        StateMinistryAction(
            id: "initiate_audit",
            name: "Initiate Department Audit",
            description: "Order formal audit of subordinate units",
            detailedDescription: "Exercise your authority to initiate a formal audit of departments under your jurisdiction. Audits can expose problems—or be used strategically against rivals.",
            iconName: "doc.text.magnifyingglass",
            actionVerb: "Audit",
            category: .minister,
            minimumPositionIndex: 4,
            targetKind: .post,
            department: .audit,
            requiredTrack: nil,
            cooldownTurns: 5,
            executionTurns: 1,       // was 2, display only: the audit resolves at once
            baseSuccessChance: 90,   // 70 + the folded +20
            riskLevel: .major,
            requiresCommitteeApproval: false,
            successEffects: MinistryEffects(stabilityChange: 2, standingChange: 7, initiatesAudit: true),
            failureEffects: MinistryEffects(standingChange: -5, patronFavorChange: -2)
        ),

        // TIER 7+: Premier Level Actions
        // Dashboard Session slot (RE-SKIN, retuned in P1, §10.7.8); id kept.
        StateMinistryAction(
            id: "chair_executive_meeting",
            name: "Chair State Council Executive Meeting",
            description: "Lead State Council executive session",
            detailedDescription: "Chair the State Council Executive Meeting that guides government work between plenary sessions. This is the heart of executive power in the state apparatus.",
            iconName: "person.3.sequence.fill",
            actionVerb: "Chair",
            category: .premier,
            minimumPositionIndex: 7,
            targetKind: .none,
            department: .generalOffice,
            requiredTrack: nil,
            cooldownTurns: 5,
            executionTurns: 1,
            baseSuccessChance: 90,   // 85 + the folded +5
            riskLevel: .moderate,
            requiresCommitteeApproval: false,
            successEffects: MinistryEffects(stabilityChange: 5, standingChange: 15),
            failureEffects: MinistryEffects(stabilityChange: -3, standingChange: -5)
        ),

        // Remaking of the Administrations slot (RE-SKIN, retuned in P1,
        // §10.7.8); id kept. National.
        StateMinistryAction(
            id: "reorganize_ministry",
            name: "Reorganize Ministry Structure",
            description: "Restructure ministry organization",
            detailedDescription: "Exercise premier-level authority to reorganize ministry structures, merge departments, or create new administrative units. Organizational changes reshape the bureaucratic landscape.",
            iconName: "rectangle.3.group.fill",
            actionVerb: "Reorganize",
            category: .premier,
            minimumPositionIndex: 7,
            targetKind: .none,
            department: nil,
            requiredTrack: nil,
            cooldownTurns: 8,
            executionTurns: 1,       // was 3, display only: it resolves at once
            baseSuccessChance: 70,   // 65 + the folded +5
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            successEffects: MinistryEffects(stabilityChange: -5, standingChange: 20, networkChange: 10, initiatesReform: true),
            failureEffects: MinistryEffects(stabilityChange: -8, standingChange: -15)
        ),

        // Redress Drive slot (REPLACE in P2, §10.7.9); id kept. Targets one
        // `MinistryRedressIssue`.
        StateMinistryAction(
            id: "launch_national_campaign",
            name: "Launch National Administrative Campaign",
            description: "Initiate nationwide government campaign",
            detailedDescription: "Launch a national campaign mobilizing the entire state apparatus toward a specific goal. Campaigns demonstrate the reach of your authority and can achieve dramatic results.",
            iconName: "flag.fill",
            actionVerb: "Launch",
            category: .premier,
            minimumPositionIndex: 7,
            targetKind: .issue,
            department: nil,
            requiredTrack: nil,
            cooldownTurns: 10,
            executionTurns: 4,
            baseSuccessChance: 60,   // 55 + the folded +5
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            // TIER D: initiatesProject makes this the real 4-turn campaign it
            // claims to be — executeAction routes it through initiateProject and
            // the outcome resolves via advanceProjects (was an instant-resolve bug).
            successEffects: MinistryEffects(stabilityChange: 8, popularSupportChange: 10, industrialOutputChange: 8, standingChange: 20, initiatesProject: true),
            failureEffects: MinistryEffects(stabilityChange: -10, popularSupportChange: -8, standingChange: -15)
        )
    ]

    static func action(_ id: String) -> StateMinistryAction? {
        allActions.first { $0.id == id }
    }

    // MARK: - The four costs (§10.7, §7.1.7)

    /// What each action costs the regime, as the portal and the directive
    /// card show it before signing. The texts describe the Year 104 version
    /// of each slot; the mechanics behind them land by phase (§8.8).
    static func fourCosts(for actionId: String) -> FourCosts? {
        switch actionId {
        case "direct_major_project":
            return FourCosts(
                fiscal: "Six treasury over three installments, and the province's borrowing lands in the credit bubble.",
                informational: "Two points of padded growth that the regional reports and the governors' reviews read as real.",
                agent: "Construction answers to the premier: his corruption rises with every project.",
                backlash: "Land is requisitioned. Rural grievance in the zone, and in the March the periphery's as well.",
                overused: "Every flagship adds to the bubble. A run of them drives it past 60 and into a credit crash that falls on savers."
            )
        case "negotiate_budget":
            return FourCosts(
                fiscal: "Four to ten treasury to the center, paid by the counties; a leaky Finance Ministry keeps part of it.",
                informational: "Counties past strain 50 relabel clerks as wardens and pad their targets. The March relabels at once.",
                agent: "Every seated first secretary cools toward you and the Provincials lose standing; the Finance holder's leak sets the yield.",
                backlash: "The counties pass the recall on as fees: entrepreneurs and the countryside pay, and arrears begin past strain 75.",
                overused: "A second recall within twelve turns lands double, and a county already on the edge tips into arrears."
            )
        case "assume_county_debt":
            return FourCosts(
                fiscal: "Ten treasury: the center takes the counties' financing-vehicle bonds onto its own books.",
                informational: "The counties book the relief as growth and learn that the center pays: a point of distortion in every zone, and padding for eight turns.",
                agent: "The Finance holder places the bonds with the savings banks; his corruption rises.",
                backlash: "The savings banks pay with lower deposit rates: retirees and the urban middle class notice.",
                overused: "Moral hazard. For sixteen turns every flagship borrows half again as much, and a second swap within twenty-four turns relieves only half."
            )
        case "initiate_audit":
            return FourCosts(
                fiscal: "Four treasury for the Chamber, plus the restated output and the revenue that was never there.",
                informational: "The other four ministries hurry their books: padding +5 for eight turns, +8 if the audit is buried.",
                agent: "The Chamber reports to the premier. He shields his clients, and auditing his own ministries costs his goodwill.",
                backlash: "A published figure, a minister's grudge and a sector's lost output.",
                overused: "Audit one ministry and the rest pad faster. Rotate through all five and the premier, who compiles every audit, becomes the bottleneck."
            )
        case "chair_executive_meeting":
            return FourCosts(
                fiscal: "None. The cooldown is the only limit.",
                informational: "Every ministry prepares a dashboard, and the figures read aloud are padded: padding +2 for four turns.",
                agent: "The General Secretary takes the premier's chair. His disposition falls with every session.",
                backlash: "None outside the room.",
                overused: "Session after session turns the premier against you."
            )
        case "reorganize_ministry":
            return FourCosts(
                fiscal: "Two treasury in severance for the administrations that close.",
                informational: "Records are lost in the moves: the regime's information quality falls for four turns.",
                agent: "The two least competent ministers see their administrations merged and resent it.",
                backlash: "Stability −5 while the apparatus is remade.",
                overused: "The reform credit does not stack. Each remaking costs the same stability and unsettles the ministries again."
            )
        case "launch_national_campaign":
            return FourCosts(
                fiscal: "Four treasury to the center for the redress teams, and about sixteen points of strain in every county by the fourth turn.",
                informational: "Quota reports drown the signal: the regime's information quality falls for six turns, and the counties pad.",
                agent: "The counties report their quotas met, and cadres use the drive to settle local scores.",
                backlash: "The side-effect segment pays; a drive after a strike teaches that protest works; a failed drive raises the grievance it promised to relieve.",
                overused: "Governing by campaign. Each repeat on the same issue buys less, each drive tips poor counties toward relabeling and arrears, and strikes come sooner."
            )
        default:
            return nil
        }
    }
}
