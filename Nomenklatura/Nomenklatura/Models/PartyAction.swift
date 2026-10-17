//
//  PartyAction.swift
//  Nomenklatura
//
//  Model for Party Apparatus Bureau actions: the Party's machine for governing
//  its own governors (design §10.3). Every action costs one directive point on
//  every surface (ruling R17) plus its one-off treasury; there is no AP price.
//  Ids are logic keys: a renamed id comes with every reference updated.
//

import Foundation

// MARK: - Party Action Category

/// Rank tiers of the Party ladder. Cosmetic for a General Secretary (always
/// Position 8); kept for the portal's rank banner.
enum PartyActionCategory: String, Codable, CaseIterable {
    case partyWorker       // Position 1-2: Grassroots party work
    case partySecretary    // Position 2-3: Party cell/branch leadership
    case departmentCadre   // Position 3-4: Department-level party work
    case bureauDirector    // Position 4-5: Bureau-level authority
    case provincialLevel   // Position 5-6: Provincial party leadership
    case centralLevel      // Position 7+: Central Committee authority

    var displayName: String {
        switch self {
        case .partyWorker: return "Party Worker"
        case .partySecretary: return "Party Secretary"
        case .departmentCadre: return "Department Cadre"
        case .bureauDirector: return "Bureau Director"
        case .provincialLevel: return "Provincial Level"
        case .centralLevel: return "Central Level"
        }
    }

    var minimumPositionIndex: Int {
        switch self {
        case .partyWorker: return 1
        case .partySecretary: return 2
        case .departmentCadre: return 3
        case .bureauDirector: return 4
        case .provincialLevel: return 5
        case .centralLevel: return 7
        }
    }

    /// The rank the tier corresponds to on the Party ladder
    var rankTitle: String {
        switch self {
        case .partyWorker: return "Grassroots Party Member"
        case .partySecretary: return "Party Branch Secretary"
        case .departmentCadre: return "Department-Level Cadre"
        case .bureauDirector: return "Bureau Director-General"
        case .provincialLevel: return "Provincial Standing Committee"
        case .centralLevel: return "Central Committee Member"
        }
    }

    /// Color for UI display
    var color: String {
        switch self {
        case .partyWorker: return "#6B7280"      // Gray
        case .partySecretary: return "#3B82F6"   // Blue
        case .departmentCadre: return "#8B5CF6"  // Purple
        case .bureauDirector: return "#F59E0B"   // Amber
        case .provincialLevel: return "#EF4444"  // Red
        case .centralLevel: return "#FFD700"     // Gold
        }
    }
}

// MARK: - Party Action Target Type

/// What a party action acts on. The target itself travels as a
/// `DirectiveTarget` (`.faction` or `.segment`).
enum PartyTargetType: String, Codable {
    case faction        // One faction: the Snap Check, Dissolve a Faction
    case segment        // One society segment: Common Cause Work
    case none           // No target required
    /// P0-merge: no action uses this; delete with the `.department` branch of
    /// BureauOperationsService.executePartyTask (§10.3.3).
    case department
}

// MARK: - Party Risk Level

/// Risk level for party actions
enum PartyRiskLevel: String, Codable {
    case routine        // Standard party work
    case moderate       // Some political exposure
    case significant    // Could attract attention
    case major          // High-stakes party politics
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
        case .significant: return -5
        case .major: return -10
        case .extreme: return -15
        }
    }
}

// MARK: - Party Effects

/// Flat stat effects of a rolled party action. The Year 104 actions write the
/// new systems through their owners instead (§10.1 rule 4); only the two
/// propaganda actions that leave in P3 and Dissolve a Faction still carry these.
struct PartyEffects: Codable {
    // National/Party effects
    var eliteLoyaltyChange: Int = 0         // Party elite loyalty
    var stabilityChange: Int = 0            // Political stability
    var popularSupportChange: Int = 0       // Popular support

    // Personal effects
    var standingChange: Int = 0             // Player's political capital
    var networkChange: Int = 0              // Player's connections
    var patronFavorChange: Int = 0          // Patron relationship

    // Triggers
    var initiatesCampaign: Bool = false     // Starts a multi-turn campaign
}

// MARK: - Party Organ Type

/// The organs of the Central Committee apparatus that run party actions
enum PartyOrgan: String, Codable, CaseIterable {
    case organizationDept       // Personnel/cadre management
    case propagandaDept         // Ideology and media
    case unitedFrontDept        // Community leaders and the consultative councils
    case centralPartySchool     // Cadre training and the survey office
    case secretariat            // Daily operations
    case generalOffice          // Administrative support
    case disciplineInspection   // Internal discipline

    var displayName: String {
        switch self {
        case .organizationDept: return "Organization Department"
        case .propagandaDept: return "Propaganda Department"
        case .unitedFrontDept: return "United Front Work Dept"
        case .centralPartySchool: return "Central Party School"
        case .secretariat: return "Secretariat"
        case .generalOffice: return "General Office"
        case .disciplineInspection: return "Discipline Inspection"
        }
    }

    var iconName: String {
        switch self {
        case .organizationDept: return "person.crop.rectangle.stack"
        case .propagandaDept: return "megaphone.fill"
        case .unitedFrontDept: return "person.3.sequence.fill"
        case .centralPartySchool: return "graduationcap.fill"
        case .secretariat: return "doc.text.fill"
        case .generalOffice: return "building.2.fill"
        case .disciplineInspection: return "checkmark.shield.fill"
        }
    }
}

// MARK: - Party Action Model

/// A single party apparatus action
struct PartyAction: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let detailedDescription: String
    let iconName: String
    let actionVerb: String              // "EXECUTE", "CONVENE", "DIRECT"

    let category: PartyActionCategory
    var minimumPositionIndex: Int
    let organ: PartyOrgan               // Which organ runs this
    let targetType: PartyTargetType
    let requiredTrack: String?          // Optional track requirement

    let cooldownTurns: Int
    let executionTurns: Int             // For multi-turn campaigns
    /// One-off treasury charged at signing (R17); the action is refused when short.
    let treasuryCost: Int
    /// Base chance before the network, standing, mood and chief terms. The
    /// Position-8 bonus is folded in (§10.1 rule 5). Unused when `rollsDice` is false.
    let baseSuccessChance: Int
    /// False for the no-roll actions: they take effect whenever they are signed.
    let rollsDice: Bool
    let riskLevel: PartyRiskLevel

    let requiresCommitteeApproval: Bool

    let successEffects: PartyEffects
    let failureEffects: PartyEffects

    /// The lever contract (§7.1.7): the four costs and what overuse does.
    let fourCosts: FourCosts
}

// MARK: - Static Party Actions

extension PartyAction {
    static let commonCauseId = "common_cause_work"
    static let snapCheckId = "discipline_snap_check"
    static let plenumId = "convene_party_plenum"
    static let vetAppraisalsId = "vet_cadre_appraisals"
    static let dissolveFactionId = "purge_faction"

    /// All party apparatus actions. The plumbing lane generates the directive
    /// phase's `dir_<id>` cards from this list, so it must stay accurate.
    static let allActions: [PartyAction] = [
        PartyAction(
            id: commonCauseId,
            name: "Common Cause Work",
            description: "Seat a community's own leaders on consultative councils",
            detailedDescription: "The Common Cause Department seats a community's own leaders on consultative councils, with titles, stipends and a line to the center. The members get a channel; the Party gets their leaders. While the councils sit, the community's capacity to organize on its own falls and what it says in public warms. Held too long, the councils teach the members how to organize.",
            iconName: "person.3.sequence.fill",
            actionVerb: "CONVENE",
            category: .departmentCadre,
            minimumPositionIndex: 3,
            organ: .unitedFrontDept,
            targetType: .segment,
            requiredTrack: nil,
            cooldownTurns: 4,
            executionTurns: 1,
            treasuryCost: BalanceConfig.partyCommonCauseTreasury,
            baseSuccessChance: 100,
            rollsDice: false,
            riskLevel: .moderate,
            requiresCommitteeApproval: false,
            successEffects: PartyEffects(),
            failureEffects: PartyEffects(),
            fourCosts: FourCosts(
                fiscal: "1 treasury for the seats, then stipends each turn for every council that sits",
                informational: "The councils perform: the community's public voice reads warmer than its private one",
                agent: "The channel's holder seats his own clients, and his faction gains power",
                backlash: "Bought voices are heard as bought: credibility slips a little each time",
                overused: "When the councils lapse, the members have learned to organize through them, and a repeat within twelve turns returns organization with interest"
            )
        ),

        PartyAction(
            id: snapCheckId,
            name: "Order a Snap Check",
            description: "The Discipline Commission checks one faction's office-holders now, out of cycle",
            detailedDescription: "The Discipline Commission runs its checks now, out of cycle, on one faction's office-holders: their asset declarations against the property and vehicle registries. Findings go into the Commission's files and reach you as a digest. Every holder feels the chill, and the checked faction knows who ordered it.",
            iconName: "checkmark.shield.fill",
            actionVerb: "CHECK",
            category: .bureauDirector,
            minimumPositionIndex: 4,
            organ: .disciplineInspection,
            targetType: .faction,
            requiredTrack: nil,
            cooldownTurns: 5,
            executionTurns: 1,
            treasuryCost: BalanceConfig.partySnapTreasury,
            baseSuccessChance: 100,
            rollsDice: false,
            riskLevel: .significant,
            requiresCommitteeApproval: false,
            successEffects: PartyEffects(),
            failureEffects: PartyEffects(),
            fourCosts: FourCosts(
                fiscal: "1 treasury for the team",
                informational: "False positives look exactly like real findings",
                agent: "Every check deepens your reliance on the Commission's Secretary, and she spares her patron's clients",
                backlash: "Every holder feels the chill, and the checked faction's standing with you falls for good",
                overused: "Checking every cooldown is the fastest way to arm the third guardian: her files grow until they walk"
            )
        ),

        PartyAction(
            id: plenumId,
            name: "Convene Party Plenum",
            description: "Convene provincial party committee plenum",
            detailedDescription: "Call a full plenum of the provincial party committee to discuss major decisions, approve personnel changes, and transmit central directives. A display of authority.",
            iconName: "building.columns.fill",
            actionVerb: "CONVENE",
            category: .provincialLevel,
            minimumPositionIndex: 5,
            organ: .secretariat,
            targetType: .none,
            requiredTrack: nil,
            cooldownTurns: 8,
            executionTurns: 1,
            treasuryCost: BalanceConfig.partyPlenumTreasury,
            baseSuccessChance: 100,
            rollsDice: false,
            riskLevel: .major,
            requiresCommitteeApproval: true,
            successEffects: PartyEffects(),
            failureEffects: PartyEffects(),
            fourCosts: FourCosts(
                fiscal: "1 treasury for the delegates' journey",
                informational: "The count is by delegation, so a carried motion hides which delegations split",
                agent: "The blockers you overrule remember it; a censured guardian may turn",
                backlash: "The Standing Committee is bypassed, and a defeat is public: elite mood and standing fall",
                overused: "Each item carried over the Committee makes the next carry harder: the Committee digs in"
            )
        ),

        PartyAction(
            id: vetAppraisalsId,
            name: "Vet the Appraisals",
            description: "The General Office strips the Organization Department's adjustments from the next review",
            detailedDescription: "The General Office strips the Organization Department's adjustments from the appraisals before they are entered into the Annual Cadre Review. The Department answers by withholding its appraisals of unposted cadres, and its head remembers the insult.",
            iconName: "doc.text.magnifyingglass",
            actionVerb: "VET",
            category: .centralLevel,
            minimumPositionIndex: 7,
            organ: .generalOffice,
            targetType: .none,
            requiredTrack: nil,
            cooldownTurns: 4,
            executionTurns: 1,
            treasuryCost: BalanceConfig.partyVetTreasury,
            baseSuccessChance: 100,
            rollsDice: false,
            riskLevel: .moderate,
            requiresCommitteeApproval: false,
            successEffects: PartyEffects(),
            failureEffects: PartyEffects(),
            fourCosts: FourCosts(
                fiscal: "1 treasury",
                informational: "The Department withholds its appraisals of unposted cadres for four turns: you appoint blind",
                agent: "The vetter's own bias replaces the compiler's; a hostile vetter favors his patron's clients",
                backlash: "The Organization Department's head and his faction take it personally, for good",
                overused: "Vetted twice running, the next unvetted review runs the compiler's bias harder and withholds for longer"
            )
        ),

        // Leaves the portal in P3 with the Thought Work service (§10.3.2).
        PartyAction(
            id: "direct_national_propaganda",
            name: "Direct National Propaganda",
            description: "Direct nationwide propaganda operations",
            detailedDescription: "Command the entire propaganda apparatus: issue instructions to all media, define the official narrative, coordinate nationwide messaging campaigns. Tonight's line goes out to every broadcaster and every feed.",
            iconName: "tv.and.mediabox",
            actionVerb: "DIRECT",
            category: .centralLevel,
            minimumPositionIndex: 7,
            organ: .propagandaDept,
            targetType: .none,
            requiredTrack: nil,
            cooldownTurns: 4,
            executionTurns: 1,
            treasuryCost: 0,
            baseSuccessChance: 90,
            rollsDice: true,
            riskLevel: .significant,
            requiresCommitteeApproval: false,
            successEffects: PartyEffects(stabilityChange: 5, popularSupportChange: 10, standingChange: 15),
            failureEffects: PartyEffects(popularSupportChange: -8, standingChange: -10),
            fourCosts: FourCosts(
                fiscal: "None",
                informational: "The public number rises while private support stands still",
                agent: "The Propaganda Department sets the line you asked for, in its own words",
                backlash: "A line that fails is noticed: support and standing fall",
                overused: "Every push spends the regime's credibility; the audience learns to discount the line"
            )
        ),

        // Leaves the portal in P3 with the Thought Work service (§10.3.2).
        PartyAction(
            id: "launch_nationwide_campaign",
            name: "Launch Nationwide Campaign",
            description: "Launch nationwide ideological campaign",
            detailedDescription: "Initiate a major nationwide campaign of political study, ideological rectification, or party building. Mobilize the entire apparatus for a campaign that will define an era.",
            iconName: "flag.2.crossed.fill",
            actionVerb: "LAUNCH",
            category: .centralLevel,
            minimumPositionIndex: 7,
            organ: .propagandaDept,
            targetType: .none,
            requiredTrack: nil,
            cooldownTurns: 10,
            executionTurns: 5,
            treasuryCost: 0,
            baseSuccessChance: 75,
            rollsDice: true,
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            successEffects: PartyEffects(eliteLoyaltyChange: 10, stabilityChange: -5, popularSupportChange: 5, standingChange: 25, initiatesCampaign: true),
            failureEffects: PartyEffects(eliteLoyaltyChange: -10, stabilityChange: -10, standingChange: -20),
            fourCosts: FourCosts(
                fiscal: "None",
                informational: "Five turns of study sessions report what the campaign wants to hear",
                agent: "The apparatus is mobilized behind the Propaganda Department's reading of the line",
                backlash: "Stability dips while it runs, and a campaign that fails costs elite mood, stability and standing",
                overused: "One campaign at a time: while it runs, no faction can be dissolved"
            )
        ),

        PartyAction(
            id: dissolveFactionId,
            name: "Purge Faction",
            description: "Orchestrate purge of opposing faction",
            detailedDescription: "Use the full power of the party apparatus to systematically dismantle an opposing faction. Its most disloyal member faces formal prosecution, its cadres are marked and embittered, and the faction's power is broken — but the survivors will remember.",
            iconName: "person.3.fill",
            actionVerb: "PURGE",
            category: .centralLevel,
            minimumPositionIndex: 7,
            organ: .organizationDept,
            targetType: .faction,
            requiredTrack: nil,
            cooldownTurns: 12,
            executionTurns: 4,
            treasuryCost: BalanceConfig.partyDissolveTreasury,
            baseSuccessChance: 65,
            rollsDice: true,
            riskLevel: .extreme,
            requiresCommitteeApproval: true,
            successEffects: PartyEffects(eliteLoyaltyChange: -15, stabilityChange: -10, standingChange: 30, initiatesCampaign: true),
            failureEffects: PartyEffects(eliteLoyaltyChange: BalanceConfig.partyDissolveFailureElite, stabilityChange: -15, standingChange: -30),
            fourCosts: FourCosts(
                fiscal: "3 treasury for the Organization Department's teams",
                informational: "The faction's members are warned: the Crosscheck is blind to them for twelve turns",
                agent: "The Organization Department runs it and resists when its head is one of them; the Commission's Secretary gains reliance",
                backlash: "Elite mood falls, every holder feels the fear, the cadres' families see a political case, and the survivors leave with grudges the plotters can use",
                overused: "Each dissolution fills the conspiracy pool with grudges that nothing decays, exactly while the Crosscheck cannot see them"
            )
        )
    ]

    /// Get actions available at a given position
    static func actions(forPosition position: Int) -> [PartyAction] {
        allActions.filter { $0.minimumPositionIndex <= position }
    }

    /// Get actions for a specific organ
    static func actions(forOrgan organ: PartyOrgan) -> [PartyAction] {
        allActions.filter { $0.organ == organ }
    }

    static func action(withId id: String) -> PartyAction? {
        allActions.first { $0.id == id }
    }
}
