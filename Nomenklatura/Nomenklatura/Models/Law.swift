//
//  Law.swift
//  Nomenklatura
//
//  Laws and constitutional rules that can be modified by the General Secretary
//

import Foundation
import SwiftData

// MARK: - Law Category

enum LawCategory: String, Codable, CaseIterable {
    case institutional    // Term limits, voting rules, power structure
    case economic         // Property, labor, production systems
    case political        // Party structure, elections, censorship
    case social           // Religion, education, family, culture

    var displayName: String {
        switch self {
        case .institutional: return "Institutional"
        case .economic: return "Economic"
        case .political: return "Political"
        case .social: return "Social"
        }
    }

    var description: String {
        switch self {
        case .institutional:
            return "Fundamental rules governing state structure, succession, and power distribution"
        case .economic:
            return "Policies governing production, labor, property, and resource allocation"
        case .political:
            return "Regulations on Party organization, elections, media, and expression"
        case .social:
            return "Laws affecting culture, religion, education, and family life"
        }
    }

    /// Minimum power consolidation required to modify laws in this category
    var modificationDifficulty: Int {
        switch self {
        case .institutional: return 80  // Hardest - threatens everyone
        case .political: return 60
        case .economic: return 50
        case .social: return 40         // Easiest
        }
    }

    var iconName: String {
        switch self {
        case .institutional: return "building.columns.fill"
        case .economic: return "chart.bar.fill"
        case .political: return "person.3.fill"
        case .social: return "house.fill"
        }
    }
}

// MARK: - Law State

enum LawState: String, Codable, CaseIterable {
    case defaultState       // Original law as enacted
    case modifiedWeak       // Minor modification
    case modifiedStrong     // Major modification
    case abolished          // Completely removed
    case strengthened       // Made more restrictive

    var displayName: String {
        switch self {
        case .defaultState: return "Standard"
        case .modifiedWeak: return "Modified"
        case .modifiedStrong: return "Significantly Changed"
        case .abolished: return "Abolished"
        case .strengthened: return "Strengthened"
        }
    }
}

// MARK: - Consequence Type

enum ConsequenceType: String, Codable {
    case coalitionForms         // Opposition organizes
    case factionRebellion       // Specific faction acts
    case popularUnrest          // Mass discontent
    case eliteBacklash          // Politburo resistance
    case internationalPressure  // Foreign condemnation
    case economicEffect         // Delayed economic impact
    case characterAction        // Specific NPC responds
    case militaryUnrest         // Army concerns
    case regionalTension        // Regional instability increases

    // Document decision consequences
    case bureaucraticBlowback   // Decision comes back to haunt you
    case investigationOpened    // Your decision triggers scrutiny
    case gratitude              // Someone remembers your help
    case resentment             // Someone remembers your slight
    case resourceShortage       // Approved spending causes problems
    case operationalSuccess     // Approved operation succeeds
    case operationalFailure     // Approved operation fails
    case politicalFavor         // Decision earns you allies
    case politicalEnmity        // Decision earns you enemies

    // Diplomatic action consequences
    case diplomaticRetaliation      // Country retaliates after hostile action
    case allianceResponse           // Allied countries respond to action
    case tradeAdjustmentFeedback    // Economic effects from diplomatic changes
    case militaryBuildupResponse    // Military escalation from hostile actions

    var displayName: String {
        switch self {
        case .coalitionForms: return "Coalition Forms"
        case .factionRebellion: return "Faction Rebellion"
        case .popularUnrest: return "Popular Unrest"
        case .eliteBacklash: return "Elite Backlash"
        case .internationalPressure: return "International Pressure"
        case .economicEffect: return "Economic Effect"
        case .characterAction: return "Character Action"
        case .militaryUnrest: return "Military Unrest"
        case .regionalTension: return "Regional Tension"
        case .bureaucraticBlowback: return "Bureaucratic Blowback"
        case .investigationOpened: return "Investigation Opened"
        case .gratitude: return "Gratitude"
        case .resentment: return "Resentment"
        case .resourceShortage: return "Resource Shortage"
        case .operationalSuccess: return "Operational Success"
        case .operationalFailure: return "Operational Failure"
        case .politicalFavor: return "Political Favor"
        case .politicalEnmity: return "Political Enmity"
        case .diplomaticRetaliation: return "Diplomatic Retaliation"
        case .allianceResponse: return "Alliance Response"
        case .tradeAdjustmentFeedback: return "Trade Adjustment"
        case .militaryBuildupResponse: return "Military Buildup"
        }
    }
}

// MARK: - Scheduled Consequence

struct ScheduledConsequence: Codable, Identifiable {
    var id: UUID = UUID()
    var triggerTurn: Int
    var type: ConsequenceType
    var magnitude: Int              // Severity of the consequence (1-100)
    var description: String
    var hasTriggered: Bool = false
    var relatedLawId: String?
    var relatedCharacterId: String?
    var relatedDocumentId: String?  // For document-originated consequences
    var relatedOptionId: String?    // Which option was selected
    var statEffects: [String: Int]? // Stats to modify when triggered

    init(
        triggerTurn: Int,
        type: ConsequenceType,
        magnitude: Int,
        description: String,
        relatedLawId: String? = nil,
        relatedCharacterId: String? = nil,
        relatedDocumentId: String? = nil,
        relatedOptionId: String? = nil,
        statEffects: [String: Int]? = nil
    ) {
        self.id = UUID()
        self.triggerTurn = triggerTurn
        self.type = type
        self.magnitude = magnitude
        self.description = description
        self.hasTriggered = false
        self.relatedLawId = relatedLawId
        self.relatedCharacterId = relatedCharacterId
        self.relatedDocumentId = relatedDocumentId
        self.relatedOptionId = relatedOptionId
        self.statEffects = statEffects
    }

    /// Check if this is a document-originated consequence
    var isDocumentConsequence: Bool {
        relatedDocumentId != nil
    }
}

// MARK: - Law Model

@Model
final class Law {
    @Attribute(.unique) var id: UUID
    var lawId: String                   // Unique identifier like "term_limits"
    var name: String
    var lawDescription: String
    var category: String                // LawCategory.rawValue
    var currentState: String            // LawState.rawValue
    var defaultState: String            // LawState.rawValue - original state

    var turnEnacted: Int?               // When the current state was set
    var enactedBy: String?              // Character name who changed it
    var wasForced: Bool                 // Was decreed vs voted

    // Who benefits/loses from this law
    var beneficiaries: [String]         // Faction IDs that benefit
    var losers: [String]                // Faction IDs that lose

    // Resistance tracking
    var resistanceGenerated: Int        // Cumulative resistance since enactment

    // Scheduled consequences (encoded)
    var scheduledConsequencesData: Data?

    var game: Game?

    init(lawId: String, name: String, description: String, category: LawCategory) {
        self.id = UUID()
        self.lawId = lawId
        self.name = name
        self.lawDescription = description
        self.category = category.rawValue
        self.currentState = LawState.defaultState.rawValue
        self.defaultState = LawState.defaultState.rawValue
        self.wasForced = false
        self.beneficiaries = []
        self.losers = []
        self.resistanceGenerated = 0
    }

    // MARK: - Computed Properties

    var lawCategory: LawCategory {
        LawCategory(rawValue: category) ?? .institutional
    }

    var lawCurrentState: LawState {
        LawState(rawValue: currentState) ?? .defaultState
    }

    var lawDefaultState: LawState {
        LawState(rawValue: defaultState) ?? .defaultState
    }

    var hasBeenModified: Bool {
        currentState != defaultState
    }

    var scheduledConsequences: [ScheduledConsequence] {
        get {
            guard let data = scheduledConsequencesData else { return [] }
            return (try? JSONDecoder().decode([ScheduledConsequence].self, from: data)) ?? []
        }
        set {
            scheduledConsequencesData = try? JSONEncoder().encode(newValue)
        }
    }

    var pendingConsequences: [ScheduledConsequence] {
        scheduledConsequences.filter { !$0.hasTriggered }
    }

    // MARK: - Methods

    func addConsequence(_ consequence: ScheduledConsequence) {
        var consequences = scheduledConsequences
        consequences.append(consequence)
        scheduledConsequences = consequences
    }

    func markConsequenceTriggered(id: UUID) {
        var consequences = scheduledConsequences
        if let index = consequences.firstIndex(where: { $0.id == id }) {
            consequences[index].hasTriggered = true
            scheduledConsequences = consequences
        }
    }

    func modify(to newState: LawState, by characterName: String, forced: Bool, turn: Int) {
        self.currentState = newState.rawValue
        self.turnEnacted = turn
        self.enactedBy = characterName
        self.wasForced = forced
    }

    func restore() {
        self.currentState = defaultState
        self.turnEnacted = nil
        self.enactedBy = nil
        self.wasForced = false
        self.resistanceGenerated = 0
        self.scheduledConsequences = []
    }
}

// MARK: - Default Laws

extension Law {

    /// Create default laws for a new game
    static func createDefaultLaws() -> [Law] {
        var laws: [Law] = []

        // INSTITUTIONAL LAWS
        let termLimits = Law(
            lawId: "term_limits",
            name: "Term Limits for General Secretary",
            description: "By Party convention the General Secretary serves two terms, each from one Party Congress to the next, five years apart. At the second Congress the leader steps down and allows for orderly succession.",
            category: .institutional
        )
        termLimits.beneficiaries = ["youth_league"]  // Meritocrats benefit from regular turnover
        laws.append(termLimits)

        let collectiveLeadership = Law(
            lawId: "collective_leadership",
            name: "Collective Leadership Principle",
            description: "Major state decisions require consensus of the Standing Committee. No single individual may act unilaterally on matters of war, peace, or constitutional change.",
            category: .institutional
        )
        collectiveLeadership.beneficiaries = ["youth_league", "princelings"]  // Prevents any one faction from dominating
        laws.append(collectiveLeadership)

        let appointmentApproval = Law(
            lawId: "appointment_approval",
            name: "Appointment Confirmation Process",
            description: "Senior appointments to ministerial and regional leadership positions require approval by the Standing Committee.",
            category: .institutional
        )
        appointmentApproval.beneficiaries = ["youth_league"]  // Merit-based appointments help meritocrats
        laws.append(appointmentApproval)

        let leadershipSuccession = Law(
            lawId: "leadership_succession",
            name: "Leadership Succession Protocol",
            description: "Defines how leadership transitions occur upon death, removal, or retirement of senior officials. The Standing Committee collectively selects successors from approved candidates.",
            category: .institutional
        )
        leadershipSuccession.beneficiaries = ["youth_league", "reformists"]  // Meritocrats prefer competitive selection
        leadershipSuccession.losers = ["princelings"]  // Dynasties prefer family privilege
        laws.append(leadershipSuccession)

        // POLITICAL LAWS
        let partyElections = Law(
            lawId: "party_elections",
            name: "Internal Party Elections",
            description: "Local Party committees are elected by registered Party members. Regional and national leadership is selected through delegate congresses.",
            category: .political
        )
        partyElections.beneficiaries = ["youth_league"]  // Meritocrats benefit from electoral advancement
        laws.append(partyElections)

        let pressControl = Law(
            lawId: "press_control",
            name: "State Media Guidelines",
            description: "All publications, broadcasts, and public communications require editorial approval from the Propaganda Department. Counter-revolutionary content is prohibited.",
            category: .political
        )
        pressControl.beneficiaries = ["old_guard", "youth_league"]  // Ideological guardians and party apparatus control media
        laws.append(pressControl)

        let assemblyRights = Law(
            lawId: "assembly_rights",
            name: "Public Assembly Regulations",
            description: "Public gatherings require advance permission from local authorities. Unauthorized assemblies may be dispersed.",
            category: .political
        )
        assemblyRights.beneficiaries = ["old_guard"]  // Security-focused ideological guardians enforce assembly rules
        laws.append(assemblyRights)

        // ECONOMIC LAWS
        let enterpriseQuotas = Law(
            lawId: "enterprise_quotas",
            name: "Production Quota System",
            description: "State enterprises must meet centrally-set production quotas. Managers are responsible for plan fulfillment and may face consequences for failure.",
            category: .economic
        )
        enterpriseQuotas.beneficiaries = ["reformists"]  // Economic pragmatists manage quotas
        laws.append(enterpriseQuotas)

        let privatePlots = Law(
            lawId: "private_plots",
            name: "Agri-Conglomerate Private Plots",
            description: "Agri-conglomerate members may cultivate small personal plots for household consumption. Surplus may be sold at local markets.",
            category: .economic
        )
        privatePlots.losers = ["old_guard"]  // Ideological purists oppose private enterprise
        laws.append(privatePlots)

        let foreignTrade = Law(
            lawId: "foreign_trade",
            name: "State Monopoly on Foreign Trade",
            description: "All international trade must be conducted through state trading organizations. Private foreign commerce is prohibited.",
            category: .economic
        )
        foreignTrade.beneficiaries = ["reformists"]  // Economic pragmatists control trade
        laws.append(foreignTrade)

        // SOCIAL LAWS
        let religiousTolerance = Law(
            lawId: "religious_tolerance",
            name: "Religious Practice Policy",
            description: "Limited religious observance is permitted in registered places of worship. Religious education of minors and proselytizing are restricted.",
            category: .social
        )
        laws.append(religiousTolerance)

        let educationControl = Law(
            lawId: "education_control",
            name: "State Education System",
            description: "All education is provided by the state according to socialist principles. Private and religious schools are prohibited.",
            category: .social
        )
        educationControl.beneficiaries = ["old_guard"]  // Ideological guardians control education
        laws.append(educationControl)

        let internalPassport = Law(
            lawId: "internal_passport",
            name: "Internal Passport System",
            description: "Citizens must carry internal passports and register their residence. Travel between regions requires authorization.",
            category: .social
        )
        internalPassport.beneficiaries = ["old_guard"]  // Security apparatus controls movement
        laws.append(internalPassport)

        // REFORM-AXIS LAWS — the regime itself as a ladder (see ReformLaws)
        laws.append(ReformLaws.makeConstitutionalOrderLaw())
        laws.append(ReformLaws.makeEconomicConstitutionLaw())

        return laws
    }
}

// MARK: - Law Change Requirements

struct LawChangeRequirement {
    var powerRequired: Int
    var factionSupportRequired: [String: Int]?  // Faction ID -> minimum standing
    var canBeForced: Bool                        // Can be decreed without vote
    var forcePowerRequired: Int                  // Extra power needed to force

    static func requirements(for law: Law, toState: LawState, game: Game? = nil) -> LawChangeRequirement {
        let category = law.lawCategory
        var basepower = category.modificationDifficulty

        // A successful pilot zone makes the next liberalizing economic step
        // cheaper — tested reform beats ideological reform (see PilotZone).
        let pilotDiscount = (game?.flags.contains(PilotZone.reformCreditFlag) ?? false)
            && law.lawId == ReformLaws.economicLawId
            && (toState == .modifiedWeak || toState == .modifiedStrong)
            ? PilotZone.reformCreditDiscount : 0

        // Abolishing is harder than modifying
        if toState == .abolished {
            basepower += 15
        }

        // Special case: term limits are the hardest
        if law.lawId == "term_limits" && toState == .abolished {
            return LawChangeRequirement(
                powerRequired: 85,
                factionSupportRequired: ["princelings": 60, "youth_league": 70],  // Need military elite and party support
                canBeForced: true,
                forcePowerRequired: 95
            )
        }

        // Special case: the Appointment Confirmation Process can be put to the
        // Committee from the paramount tier. Its whole effect is the price of
        // signing a senior post past the Committee, and at the supreme tier
        // (85+) that price is already nothing, so the institutional gate of 95
        // would only open once abolishing it changed nothing. At 45 the bypass
        // still costs Elite Loyalty −3, and the Chairman's 3 votes cannot
        // carry the sitting alone (see ChairmanshipTier, committeeBypassCost).
        if law.lawId == "appointment_approval" && toState == .abolished {
            return LawChangeRequirement(
                powerRequired: BalanceConfig.appointmentLawAbolitionPower,
                factionSupportRequired: nil,
                canBeForced: false,
                forcePowerRequired: BalanceConfig.appointmentLawAbolitionPower + 20
            )
        }

        // Special case: leadership succession has different requirements per state
        if law.lawId == "leadership_succession" {
            switch toState {
            case .modifiedWeak:  // Designated Successor - player can name heir, SC confirms
                return LawChangeRequirement(
                    powerRequired: 70,
                    factionSupportRequired: ["princelings": 50],  // Dynasties support this
                    canBeForced: false,
                    forcePowerRequired: 85
                )
            case .modifiedStrong:  // Family Privilege - children get priority
                return LawChangeRequirement(
                    powerRequired: 80,
                    factionSupportRequired: ["princelings": 40, "youth_league": 60],  // Strong opposition from meritocrats
                    canBeForced: true,
                    forcePowerRequired: 92
                )
            case .strengthened:  // Party Election - open competition
                return LawChangeRequirement(
                    powerRequired: 65,
                    factionSupportRequired: ["reformists": 50, "youth_league": 40],  // Reformists and meritocrats support
                    canBeForced: false,
                    forcePowerRequired: 80
                )
            case .abolished:  // Revolutionary Continuity - autocratic succession
                return LawChangeRequirement(
                    powerRequired: 90,
                    factionSupportRequired: ["old_guard": 60],  // Only old guard accepts autocracy
                    canBeForced: true,
                    forcePowerRequired: 98
                )
            default:
                break
            }
        }

        // Reform-axis laws: escalating gates per rung. Democratization is the
        // hardest road in the game — it cannot be decreed (a legislature
        // imposed by fiat is not one), and it needs both reformers AND enough
        // of the old elite bought in (the transition pact). Hardening back is
        // easier and CAN be forced. .abolished is unreachable by vote.
        if law.lawId == ReformLaws.politicalLawId {
            switch toState {
            case .modifiedWeak:  // hybrid assembly
                return LawChangeRequirement(
                    powerRequired: 65,
                    factionSupportRequired: ["reformists": 50, "youth_league": 50],
                    canBeForced: false,
                    forcePowerRequired: 99
                )
            case .modifiedStrong:  // electoral democracy
                return LawChangeRequirement(
                    powerRequired: 85,
                    factionSupportRequired: ["reformists": 60, "youth_league": 60, "princelings": 45],
                    canBeForced: false,
                    forcePowerRequired: 99
                )
            case .strengthened:  // reinforced party-state
                return LawChangeRequirement(
                    powerRequired: 70,
                    factionSupportRequired: ["old_guard": 50],
                    canBeForced: true,
                    forcePowerRequired: 88
                )
            case .defaultState:  // restore standard one-party order
                return LawChangeRequirement(
                    powerRequired: 65,
                    factionSupportRequired: nil,
                    canBeForced: true,
                    forcePowerRequired: 85
                )
            case .abolished:
                return LawChangeRequirement(
                    powerRequired: 999, factionSupportRequired: nil,
                    canBeForced: false, forcePowerRequired: 999
                )
            }
        }
        if law.lawId == ReformLaws.economicLawId {
            switch toState {
            case .modifiedWeak:  // mixed economy
                return LawChangeRequirement(
                    powerRequired: 60 - pilotDiscount,
                    factionSupportRequired: ["reformists": 45],
                    canBeForced: true,
                    forcePowerRequired: 80 - pilotDiscount
                )
            case .modifiedStrong:  // free market
                return LawChangeRequirement(
                    powerRequired: 80 - pilotDiscount,
                    factionSupportRequired: ["reformists": 60, "youth_league": 50],
                    canBeForced: true,
                    forcePowerRequired: 92 - pilotDiscount
                )
            case .strengthened:  // full command economy
                return LawChangeRequirement(
                    powerRequired: 65,
                    factionSupportRequired: ["old_guard": 50],
                    canBeForced: true,
                    forcePowerRequired: 82
                )
            case .defaultState:  // restore market socialism
                return LawChangeRequirement(
                    powerRequired: 60,
                    factionSupportRequired: nil,
                    canBeForced: true,
                    forcePowerRequired: 80
                )
            case .abolished:
                return LawChangeRequirement(
                    powerRequired: 999, factionSupportRequired: nil,
                    canBeForced: false, forcePowerRequired: 999
                )
            }
        }

        // Determine faction support needed based on beneficiaries/losers
        var factionSupport: [String: Int]? = nil
        if !law.losers.isEmpty {
            factionSupport = [:]
            for faction in law.losers {
                factionSupport?[faction] = 40  // Need at least neutral standing
            }
        }

        return LawChangeRequirement(
            powerRequired: basepower,
            factionSupportRequired: factionSupport,
            canBeForced: category != .institutional,
            forcePowerRequired: basepower + 20
        )
    }
}
