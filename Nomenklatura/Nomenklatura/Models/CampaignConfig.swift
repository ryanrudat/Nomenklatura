//
//  CampaignConfig.swift
//  Nomenklatura
//
//  Campaign configuration models loaded from JSON
//

import Foundation

// MARK: - Campaign Configuration

struct CampaignConfig: Codable, Identifiable {
    var id: String
    var name: String
    var era: String
    var description: String

    var nationName: String
    var leaderTitle: String
    var currencyName: String?

    var startingPosition: Int
    var startingStats: StartingStats
    var startingPersonalStats: StartingPersonalStats

    var tone: String
    var toneKeywords: [String]
    var avoidKeywords: [String]

    var factions: [FactionConfig]
    var ladder: [LadderPosition]
    var startingCharacters: [CharacterTemplate]
    var personalActions: [PersonalAction]

    // Multi-era support
    var statNameOverrides: [String: String]?
    var themeId: String?
    var newspaperConfig: NewspaperConfig?

    // Player faction selection
    var playerFactions: [PlayerFactionConfig]?

    // Leadership dynamics configuration
    var leadershipConfig: LeadershipConfig?
}

// MARK: - Leadership Configuration

/// Configures the power dynamics between the General Secretary and Standing Committee
struct LeadershipConfig: Codable {
    /// How much power the GS has relative to the SC (0.0-1.0)
    /// 0.0 = Pure collective leadership (SC can override GS)
    /// 0.5 = Balanced (GS leads but needs SC consensus)
    /// 1.0 = Near-absolute (GS can override SC; personalist rule)
    var generalSecretaryPower: Double = 0.5

    /// GS vote weight in SC decisions (1 = normal, 2 = double, 3 = triple)
    // audit-tuning: GS should genuinely matter on the committee, not be one vote among seven
    var gsVoteWeight: Int = 2

    /// Can GS issue decrees without SC vote?
    var gsCanDecree: Bool = true

    /// Political capital cost multiplier for decrees (higher = more expensive)
    var decreeCostMultiplier: Double = 1.5

    /// Frequency of SC meetings in turns (default: every 5 turns)
    var meetingFrequency: Int = 5

    /// Minimum agenda items required to convene a meeting
    var minimumAgendaItems: Int = 1

    /// Can SC override GS decisions?
    var scCanOverrideGs: Bool = true

    /// Threshold for SC to override GS (votes needed as fraction of total members)
    var overrideThreshold: Double = 0.75

    static var collectiveLeadership: LeadershipConfig {
        LeadershipConfig(
            generalSecretaryPower: 0.3,
            gsVoteWeight: 1,
            gsCanDecree: false,
            decreeCostMultiplier: 2.0,
            meetingFrequency: 4,
            minimumAgendaItems: 1,
            scCanOverrideGs: true,
            overrideThreshold: 0.6
        )
    }

    static var strongLeader: LeadershipConfig {
        LeadershipConfig(
            generalSecretaryPower: 0.8,
            gsVoteWeight: 2,
            gsCanDecree: true,
            decreeCostMultiplier: 1.0,
            meetingFrequency: 6,
            minimumAgendaItems: 2,
            scCanOverrideGs: true,
            overrideThreshold: 0.9
        )
    }

    /// First Among Equals: the GS chairs the committee and sets the agenda,
    /// but needs consensus and can be overridden by a determined majority.
    /// Appropriate for a newly elected General Secretary who hasn't consolidated power.
    static var firstAmongEquals: LeadershipConfig {
        LeadershipConfig(
            generalSecretaryPower: 0.5,
            // audit-tuning: bumped from 1 to 2 alongside the default change.
            // This is the typical starting preset (campaignConfig.leadership at
            // CampaignConfig.swift:489), so leaving it at 1 would mean the
            // new default never took effect at game start.
            gsVoteWeight: 2,
            gsCanDecree: true,
            decreeCostMultiplier: 1.5,
            meetingFrequency: 5,
            minimumAgendaItems: 1,
            scCanOverrideGs: true,
            overrideThreshold: 0.65
        )
    }

    static var absoluteLeader: LeadershipConfig {
        LeadershipConfig(
            generalSecretaryPower: 1.0,
            gsVoteWeight: 3,
            gsCanDecree: true,
            decreeCostMultiplier: 0.5,
            meetingFrequency: 8,
            minimumAgendaItems: 3,
            scCanOverrideGs: false,
            overrideThreshold: 1.0
        )
    }
}

// MARK: - Starting Stats

struct StartingStats: Codable {
    var stability: Int
    var popularSupport: Int
    var militaryLoyalty: Int
    var eliteLoyalty: Int
    var treasury: Int
    var industrialOutput: Int
    var foodSupply: Int
    var internationalStanding: Int
}

struct StartingPersonalStats: Codable {
    var standing: Int
    var patronFavor: Int
    var rivalThreat: Int
    var network: Int
}

// MARK: - Faction Configuration

struct FactionConfig: Codable, Identifiable {
    var id: String
    var name: String
    var description: String
    var startingPower: Int
    var startingPlayerStanding: Int
}

// MARK: - Ladder Position

struct LadderPosition: Codable, Identifiable {
    var id: String { "\(expandedTrack.rawValue)_\(index)" }
    var index: Int
    var track: CareerTrack                  // Legacy simple track (shared, capital, regional)
    var expandedTrack: ExpandedCareerTrack  // New 6-track system
    var title: String
    var description: String
    var requiredStanding: Int
    var requiredPatronFavor: Int?
    var requiredNetwork: Int?
    var requiredFactionSupport: [String: Int]?
    var maxHolders: Int
    var unlockedActions: [String]
    var canBranchTo: [String]?              // IDs of positions player can transfer to
    var canReceiveOffersFrom: [String]?     // Character IDs who can offer this position
    var requiredAffinityScore: Int?         // Minimum track affinity to be offered
    var isApexPosition: Bool                // Is this the top of a track?
    var minimumTurnsInPosition: Int?        // Minimum turns player must serve before next promotion

    // Support decoding without track for backwards compatibility
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.index = try container.decode(Int.self, forKey: .index)
        self.track = try container.decodeIfPresent(CareerTrack.self, forKey: .track) ?? .shared
        self.expandedTrack = try container.decodeIfPresent(ExpandedCareerTrack.self, forKey: .expandedTrack) ?? .shared
        self.title = try container.decode(String.self, forKey: .title)
        self.description = try container.decode(String.self, forKey: .description)
        self.requiredStanding = try container.decode(Int.self, forKey: .requiredStanding)
        self.requiredPatronFavor = try container.decodeIfPresent(Int.self, forKey: .requiredPatronFavor)
        self.requiredNetwork = try container.decodeIfPresent(Int.self, forKey: .requiredNetwork)
        self.requiredFactionSupport = try container.decodeIfPresent([String: Int].self, forKey: .requiredFactionSupport)
        self.maxHolders = try container.decode(Int.self, forKey: .maxHolders)
        self.unlockedActions = try container.decode([String].self, forKey: .unlockedActions)
        self.canBranchTo = try container.decodeIfPresent([String].self, forKey: .canBranchTo)
        self.canReceiveOffersFrom = try container.decodeIfPresent([String].self, forKey: .canReceiveOffersFrom)
        self.requiredAffinityScore = try container.decodeIfPresent(Int.self, forKey: .requiredAffinityScore)
        self.isApexPosition = try container.decodeIfPresent(Bool.self, forKey: .isApexPosition) ?? false
        self.minimumTurnsInPosition = try container.decodeIfPresent(Int.self, forKey: .minimumTurnsInPosition)
    }

    private enum CodingKeys: String, CodingKey {
        case index, track, expandedTrack, title, description, requiredStanding
        case requiredPatronFavor, requiredNetwork, requiredFactionSupport
        case maxHolders, unlockedActions, canBranchTo
        case canReceiveOffersFrom, requiredAffinityScore, isApexPosition
        case minimumTurnsInPosition
    }

    init(
        index: Int,
        track: CareerTrack = .shared,
        expandedTrack: ExpandedCareerTrack = .shared,
        title: String,
        description: String,
        requiredStanding: Int,
        requiredPatronFavor: Int? = nil,
        requiredNetwork: Int? = nil,
        requiredFactionSupport: [String: Int]? = nil,
        maxHolders: Int,
        unlockedActions: [String],
        canBranchTo: [String]? = nil,
        canReceiveOffersFrom: [String]? = nil,
        requiredAffinityScore: Int? = nil,
        isApexPosition: Bool = false
    ) {
        self.index = index
        self.track = track
        self.expandedTrack = expandedTrack
        self.title = title
        self.description = description
        self.requiredStanding = requiredStanding
        self.requiredPatronFavor = requiredPatronFavor
        self.requiredNetwork = requiredNetwork
        self.requiredFactionSupport = requiredFactionSupport
        self.maxHolders = maxHolders
        self.unlockedActions = unlockedActions
        self.canBranchTo = canBranchTo
        self.canReceiveOffersFrom = canReceiveOffersFrom
        self.requiredAffinityScore = requiredAffinityScore
        self.isApexPosition = isApexPosition
    }
}

// MARK: - Character Template

struct CharacterTemplate: Codable, Identifiable {
    var id: String
    var name: String
    var title: String
    var role: String
    var positionIndex: Int?
    var positionTrack: String?  // Explicit track assignment (e.g., "securityServices", "regional")
    var personality: CharacterPersonality
    var speechPattern: String
    var factionId: String?
    var isPatron: Bool
    var isRival: Bool
    var startingDisposition: Int

    // Lore System Fields
    var backstory: String?                      // Character's personal history
    var ageCategory: String?                    // "elderly", "middle-aged", "young", "very young"
    var originLocation: String?                 // Where they came from
    var familyBackground: String?               // Family details
    var secrets: [CharacterSecretTemplate]?     // Tiered secrets
    var relationships: [CharacterRelationshipTemplate]?  // Pre-existing connections
    var historicalConnections: [String]?        // Links to historical events/founders
}

/// Template for character secrets
struct CharacterSecretTemplate: Codable {
    var title: String
    var content: String
    var tier: String                            // "discoverable" or "narrativeOnly"
    var category: String                        // crime, betrayal, corruption, etc.
    var canBeUsedAsLeverage: Bool
    var associatedCharacterIds: [String]
    var historicalEventId: String?
}

/// Template for character relationships
struct CharacterRelationshipTemplate: Codable {
    var targetCharacterId: String
    var targetCharacterName: String
    var relationshipType: String                // family, mentor, warComrade, etc.
    var description: String
    var sentiment: Int
    var historicalOrigin: String?
}

// MARK: - Campaign Loader

class CampaignLoader {
    static let shared = CampaignLoader()

    private var loadedCampaigns: [String: CampaignConfig] = [:]

    func loadCampaign(id: String) -> CampaignConfig? {
        // Check cache first
        if let cached = loadedCampaigns[id] {
            return cached
        }

        // Load from bundle
        guard let url = Bundle.main.url(forResource: id, withExtension: "json", subdirectory: "Data/Campaigns") else {
            // Try without subdirectory (for flat bundle)
            guard let flatUrl = Bundle.main.url(forResource: id, withExtension: "json") else {
                #if DEBUG
                print("Campaign file not found: \(id).json")
                #endif
                return nil
            }
            return loadFromURL(flatUrl, id: id)
        }

        return loadFromURL(url, id: id)
    }

    private func loadFromURL(_ url: URL, id: String) -> CampaignConfig? {
        do {
            let data = try Data(contentsOf: url)
            let config = try JSONDecoder().decode(CampaignConfig.self, from: data)
            loadedCampaigns[id] = config
            return config
        } catch {
            #if DEBUG
            print("Failed to load campaign \(id): \(error)")
            #endif
            return nil
        }
    }

    /// Returns the current campaign (the PSR in Year 104) with hardcoded
    /// data as fallback.
    func currentCampaign() -> CampaignConfig {
        if let loaded = loadCampaign(id: RepublicContent.campaignId) {
            return loaded
        }

        // Fallback to hardcoded config — cache it so the dozens of per-turn
        // callers don't re-probe the bundle (and re-log) on every call.
        let fallback = createRepublicConfig()
        loadedCampaigns[RepublicContent.campaignId] = fallback
        return fallback
    }

    private func createRepublicConfig() -> CampaignConfig {
        CampaignConfig(
            id: RepublicContent.campaignId,
            name: "Nomenklatura",
            era: "Year 104 of the Revolution",
            description: "You have just been elected General Secretary by a divided Standing Committee. Consolidate your fragile authority, outmaneuver rivals, and survive the intrigues of the nomenklatura to keep supreme power.",
            nationName: "The People's Socialist Republic",
            leaderTitle: "General Secretary",
            currencyName: "vels",
            startingPosition: 8,  // General Secretary — the game is about keeping power
            startingStats: StartingStats(
                stability: 50,
                popularSupport: 50,
                militaryLoyalty: 60,
                eliteLoyalty: 55,
                treasury: 55,  // Increased from 45 to give more starting room
                industrialOutput: 50,
                foodSupply: 45,  // Slightly increased from 40
                internationalStanding: 50
            ),
            startingPersonalStats: StartingPersonalStats(
                standing: 65,       // Elected, not dominant
                patronFavor: 50,    // Establishment support
                rivalThreat: 60,    // Rivals are active from day 1
                network: 40         // Existing connections as new leader
            ),
            tone: "grim_bureaucratic",
            toneKeywords: ["comrade", "party", "socialism", "counter-revolutionary", "politburo", "quota", "collective", "struggle"],
            avoidKeywords: ["democracy", "freedom", "election", "vote", "parliament", "congress"],
            factions: [
                FactionConfig(id: "youth_league", name: "The League", description: "The technocrats: Youth League alumni who run the dashboards and want measurable targets.", startingPower: 55, startingPlayerStanding: 50),
                FactionConfig(id: "princelings", name: "The Red Families", description: "Heirs of the Revolution and the Frontier War, on the boards of the state firms and the integrators.", startingPower: 70, startingPlayerStanding: 45),
                FactionConfig(id: "reformists", name: "The Reform Circle", description: "The coastal pragmatists: Selveth, the finance ministry, the platform founders' friends.", startingPower: 50, startingPlayerStanding: 55),
                FactionConfig(id: "old_guard", name: "The Old Guard", description: "The security organs, the propaganda veterans and the nationalists who keep the Three Lines.", startingPower: 65, startingPlayerStanding: 40),
                FactionConfig(id: "regional", name: "The Provincials", description: "First secretaries and their local data bosses: local grids yes, national fusion no.", startingPower: 60, startingPlayerStanding: 50)
            ],
            ladder: createExpandedLadder(),
            startingCharacters: createStartingCharacters(),
            personalActions: createColdWarActions(),
            playerFactions: PlayerFactionConfig.allFactions,
            leadershipConfig: .firstAmongEquals
        )
    }

    private func createColdWarActions() -> [PersonalAction] {
        [
            PersonalAction(id: "plant_ally_security", category: .buildNetwork, title: "Plant ally in State Security Commission", description: "Cultivate an informant in Valesk's department.", costAP: 1, riskLevel: .medium, requirements: ActionRequirements(minStanding: 25), effects: ["network": 5], isLocked: false, lockReason: nil),
            PersonalAction(id: "cultivate_military", category: .buildNetwork, title: "Cultivate military contact", description: "Build relationship with junior officers.", costAP: 1, riskLevel: .low, requirements: nil, effects: ["network": 3], isLocked: false, lockReason: nil),
            PersonalAction(id: "gather_intel_rival", category: .buildNetwork, title: "Gather intelligence on your rival", description: "Learn your rival's secrets and weaknesses.", costAP: 1, riskLevel: .medium, requirements: ActionRequirements(minNetwork: 15), effects: ["network": 2, "rivalThreat": -5], isLocked: false, lockReason: nil),
            PersonalAction(id: "leak_failures", category: .undermineRivals, title: "Leak rival's failures to the press office", description: "Anonymously expose your rival's failures in office.", costAP: 2, riskLevel: .high, requirements: ActionRequirements(minNetwork: 20), effects: ["rivalThreat": -15, "reputationCunning": 10], isLocked: false, lockReason: nil),
            PersonalAction(id: "frame_conspiracy", category: .undermineRivals, title: "Implicate rival in conspiracy", description: "Plant evidence suggesting your rival has foreign contacts.", costAP: 2, riskLevel: .high, requirements: ActionRequirements(minStanding: 50, minNetwork: 40), effects: ["rivalThreat": -25, "reputationRuthless": 15], isLocked: false, lockReason: nil),
            PersonalAction(id: "private_meeting_secretary", category: .securePosition, title: "Private audience with key ally", description: "Meet privately with your most important political ally to reinforce the relationship.", costAP: 1, riskLevel: .low, requirements: ActionRequirements(minStanding: 40), effects: ["patronFavor": 5, "reputationLoyal": 5], isLocked: false, lockReason: nil),
            PersonalAction(id: "public_praise_patron", category: .securePosition, title: "Publicly acknowledge your ally", description: "Give a speech crediting your key supporter for their contributions to the state.", costAP: 1, riskLevel: .low, requirements: nil, effects: ["patronFavor": 8, "standing": -3], isLocked: false, lockReason: nil),
            PersonalAction(id: "prepare_dossier", category: .securePosition, title: "Prepare defensive dossier", description: "Compile intelligence on potential threats to your leadership.", costAP: 1, riskLevel: .low, requirements: nil, effects: ["network": 2], isLocked: false, lockReason: nil),
            // NOTE: Removed 4 ladder-climbing/vacancy-gated entries (propose_promotion,
            // appoint_successor, challenge_rival, begin_coup). Player starts at
            // Position 8 (General Secretary) so vacancy gating never fires;
            // the dynamic equivalents (`denounce_rival`, `appoint_successor`,
            // `expose_rival_crisis`) are generated at runtime by
            // PersonalActionGenerator with proper game-state gating.
        ]
    }

    /// Creates the expanded 6-track career ladder
    private func createExpandedLadder() -> [LadderPosition] {
        var positions: [LadderPosition] = []

        // ============================================
        // TIER 0-1: SHARED ENTRY POSITIONS
        // ============================================

        positions.append(LadderPosition(
            index: 0, track: .shared, expandedTrack: .shared,
            title: "Party Official",
            description: "A minor functionary in the vast apparatus. You file reports, attend meetings, and wait for opportunity to knock.",
            requiredStanding: 0, maxHolders: 100, unlockedActions: []
        ))

        positions.append(LadderPosition(
            index: 1, track: .shared, expandedTrack: .shared,
            title: "Junior Party Official",
            description: "You have a seat at the table, but little influence. Your work will be noticed—your path forward branches from here.",
            requiredStanding: 15, maxHolders: 10,
            unlockedActions: ["attend_committee", "vote_policy"],
            canBranchTo: ["partyApparatus_2", "stateMinistry_2", "securityServices_2", "foreignAffairs_2", "economicPlanning_2", "militaryPolitical_2"]
        ))

        // ============================================
        // TIER 2-6: PARTY APPARATUS TRACK (Central Committee)
        // ============================================

        positions.append(LadderPosition(
            index: 2, track: .capital, expandedTrack: .partyApparatus,
            title: "Instructor of the Central Committee",
            description: "You monitor local Party organizations, report on cadre quality, and enforce doctrinal purity. The Party's eyes and ears.",
            requiredStanding: 35, requiredPatronFavor: 35,
            maxHolders: 8, unlockedActions: ["monitor_cadres", "report_deviations"],
            requiredAffinityScore: 10
        ))

        positions.append(LadderPosition(
            index: 3, track: .capital, expandedTrack: .partyApparatus,
            title: "Deputy Head of Central Committee Department",
            description: "You oversee personnel decisions for an entire sector of the Party. Appointments flow through your desk.",
            requiredStanding: 50, requiredPatronFavor: 45, requiredNetwork: 20,
            maxHolders: 5, unlockedActions: ["personnel_decisions", "approve_appointments"],
            requiredAffinityScore: 20
        ))

        positions.append(LadderPosition(
            index: 4, track: .capital, expandedTrack: .partyApparatus,
            title: "Head of Central Committee Department",
            description: "You control a major department—Organizational, Propaganda, or Administrative Affairs. The Party machine answers to you.",
            requiredStanding: 65, requiredPatronFavor: 55, requiredNetwork: 35,
            requiredFactionSupport: ["youth_league": 50],
            maxHolders: 3, unlockedActions: ["department_policy", "mass_appointments", "ideology_enforcement"],
            requiredAffinityScore: 30
        ))

        positions.append(LadderPosition(
            index: 5, track: .capital, expandedTrack: .partyApparatus,
            title: "Secretary of the Central Committee",
            description: "One of the Party's supreme authorities. You shape doctrine, control the apparatus, and whisper in the General Secretary's ear.",
            requiredStanding: 80, requiredNetwork: 50,
            requiredFactionSupport: ["youth_league": 65],
            maxHolders: 2, unlockedActions: ["cc_secretariat", "doctrine_revision", "purge_initiation"],
            requiredAffinityScore: 40
        ))

        positions.append(LadderPosition(
            index: 6, track: .capital, expandedTrack: .partyApparatus,
            title: "Second Secretary of the Central Committee",
            description: "The Party's conscience incarnate. You are the guardian of ideology, the keeper of personnel files, second only to the General Secretary in Party matters. Your influence may earn you a seat on the Standing Committee.",
            requiredStanding: 88, requiredNetwork: 65,
            requiredFactionSupport: ["youth_league": 75],
            maxHolders: 1, unlockedActions: ["party_oversight", "succession_planning", "constitutional_interpretation"],
            isApexPosition: true
        ))

        // ============================================
        // TIER 2-6: STATE MINISTRY TRACK (Council of Ministers)
        // ============================================

        positions.append(LadderPosition(
            index: 2, track: .capital, expandedTrack: .stateMinistry,
            title: "Deputy Minister",
            description: "You manage a division within a ministry. Paperwork flows endlessly, but so does information.",
            requiredStanding: 35, requiredPatronFavor: 30,
            maxHolders: 10, unlockedActions: ["ministry_administration", "budget_allocation"],
            requiredAffinityScore: 10
        ))

        positions.append(LadderPosition(
            index: 3, track: .capital, expandedTrack: .stateMinistry,
            title: "First Deputy Minister",
            description: "The minister's right hand. When they are absent, you speak with their authority.",
            requiredStanding: 50, requiredPatronFavor: 45, requiredNetwork: 20,
            maxHolders: 6, unlockedActions: ["acting_minister", "inter_ministry_coordination"],
            requiredAffinityScore: 20
        ))

        positions.append(LadderPosition(
            index: 4, track: .capital, expandedTrack: .stateMinistry,
            title: "Minister",
            description: "You lead a ministry of the People's Socialist Republic. Thousands work under your direction; millions depend on your decisions.",
            requiredStanding: 65, requiredPatronFavor: 55, requiredNetwork: 35,
            requiredFactionSupport: ["reformists": 45],
            maxHolders: 4, unlockedActions: ["ministerial_decree", "budget_control", "sector_policy"],
            requiredAffinityScore: 30
        ))

        positions.append(LadderPosition(
            index: 5, track: .capital, expandedTrack: .stateMinistry,
            title: "Deputy Chairman of the Council of Ministers",
            description: "One of the vice-premiers. You coordinate entire sectors of the economy and sit on the government's inner cabinet.",
            requiredStanding: 80, requiredNetwork: 50,
            requiredFactionSupport: ["reformists": 55, "youth_league": 50],
            maxHolders: 3, unlockedActions: ["cabinet_coordination", "economic_oversight", "state_planning"],
            requiredAffinityScore: 40
        ))

        positions.append(LadderPosition(
            index: 6, track: .capital, expandedTrack: .stateMinistry,
            title: "First Deputy Chairman of the Council of Ministers",
            description: "The premier's deputy and likely successor. You run the day-to-day operations of the state while the General Secretary handles Party affairs. Your stature may secure you a place on the Standing Committee.",
            requiredStanding: 88, requiredNetwork: 65,
            requiredFactionSupport: ["reformists": 65, "youth_league": 60],
            maxHolders: 1, unlockedActions: ["state_direction", "crisis_management", "government_reorganization"],
            isApexPosition: true
        ))

        // ============================================
        // TIER 2-6: SECURITY SERVICES TRACK (State Security Commission)
        // ============================================

        positions.append(LadderPosition(
            index: 2, track: .capital, expandedTrack: .securityServices,
            title: "Senior Investigator",
            description: "You conduct investigations into enemies of the state. Every file you open could make or break a career.",
            requiredStanding: 35, requiredPatronFavor: 35,
            maxHolders: 8, unlockedActions: ["investigate_target", "gather_evidence"],
            requiredAffinityScore: 10
        ))

        positions.append(LadderPosition(
            index: 3, track: .capital, expandedTrack: .securityServices,
            title: "Deputy Directorate Chief",
            description: "You oversee operations for an entire directorate—counter-intelligence, surveillance, or protection.",
            requiredStanding: 50, requiredPatronFavor: 50, requiredNetwork: 25,
            maxHolders: 5, unlockedActions: ["directorate_operations", "authorize_surveillance"],
            requiredAffinityScore: 20
        ))

        positions.append(LadderPosition(
            index: 4, track: .capital, expandedTrack: .securityServices,
            title: "Directorate Chief",
            description: "You command a major arm of State Security Commission. Your agents are everywhere; your files contain secrets that could destroy anyone.",
            requiredStanding: 65, requiredPatronFavor: 60, requiredNetwork: 40,
            requiredFactionSupport: ["old_guard": 55],
            maxHolders: 3, unlockedActions: ["mass_surveillance", "arrest_authority", "dossier_access"],
            requiredAffinityScore: 30
        ))

        positions.append(LadderPosition(
            index: 5, track: .capital, expandedTrack: .securityServices,
            title: "First Deputy Chair of the State Security Commission",
            description: "The director's shadow. You manage operations while they handle politics. The organs of state security obey your orders.",
            requiredStanding: 80, requiredNetwork: 55,
            requiredFactionSupport: ["old_guard": 65],
            maxHolders: 2, unlockedActions: ["security_operations", "special_investigations", "protection_details"],
            requiredAffinityScore: 40
        ))

        positions.append(LadderPosition(
            index: 6, track: .capital, expandedTrack: .securityServices,
            title: "Chair of the State Security Commission",
            description: "The sword and shield of the Party. You command the secret police, control the surveillance apparatus, and hold files on every leader in the nation. Such power often earns a seat on the Standing Committee.",
            requiredStanding: 88, requiredNetwork: 70,
            requiredFactionSupport: ["old_guard": 75, "youth_league": 55],
            maxHolders: 1, unlockedActions: ["state_security_control", "political_protection", "enemy_elimination"],
            isApexPosition: true
        ))

        // ============================================
        // TIER 2-6: FOREIGN AFFAIRS TRACK (Ministry of Foreign Affairs)
        // ============================================

        positions.append(LadderPosition(
            index: 2, track: .capital, expandedTrack: .foreignAffairs,
            title: "Embassy Counselor",
            description: "You serve in an embassy abroad, managing relations and gathering information. The outside world is your domain.",
            requiredStanding: 35, requiredPatronFavor: 30,
            maxHolders: 10, unlockedActions: ["diplomatic_report", "cultural_exchange"],
            requiredAffinityScore: 10
        ))

        positions.append(LadderPosition(
            index: 3, track: .capital, expandedTrack: .foreignAffairs,
            title: "Ambassador",
            description: "You represent the People's Socialist Republic to a foreign nation. Your words carry the weight of the state.",
            requiredStanding: 50, requiredPatronFavor: 45, requiredNetwork: 20,
            maxHolders: 6, unlockedActions: ["diplomatic_negotiation", "treaty_proposal"],
            requiredAffinityScore: 20
        ))

        positions.append(LadderPosition(
            index: 4, track: .capital, expandedTrack: .foreignAffairs,
            title: "Deputy Minister of Foreign Affairs",
            description: "You oversee entire regions of the world—the capitalist West, the socialist bloc, the developing nations.",
            requiredStanding: 65, requiredPatronFavor: 55, requiredNetwork: 35,
            maxHolders: 4, unlockedActions: ["regional_diplomacy", "bloc_coordination", "international_agreements"],
            requiredAffinityScore: 30
        ))

        positions.append(LadderPosition(
            index: 5, track: .capital, expandedTrack: .foreignAffairs,
            title: "First Deputy Minister of Foreign Affairs",
            description: "The foreign minister's alter ego. You handle the daily business of diplomacy while they attend summits and conferences.",
            requiredStanding: 80, requiredNetwork: 50,
            requiredFactionSupport: ["reformists": 50],
            maxHolders: 2, unlockedActions: ["foreign_policy_coordination", "crisis_diplomacy", "international_representation"],
            requiredAffinityScore: 40
        ))

        positions.append(LadderPosition(
            index: 6, track: .capital, expandedTrack: .foreignAffairs,
            title: "Minister of Foreign Affairs",
            description: "The voice of the nation to the world. You negotiate with superpowers, manage alliances, and shape the international order. Your global perspective may earn you a seat among the Standing Committee.",
            requiredStanding: 88, requiredNetwork: 65,
            requiredFactionSupport: ["reformists": 60],
            maxHolders: 1, unlockedActions: ["international_policy", "summit_diplomacy", "treaty_authority"],
            isApexPosition: true
        ))

        // ============================================
        // TIER 2-6: ECONOMIC PLANNING TRACK (Central Plan Office)
        // ============================================

        positions.append(LadderPosition(
            index: 2, track: .capital, expandedTrack: .economicPlanning,
            title: "Senior Economist",
            description: "You crunch the numbers that drive the planned economy. Quotas, allocations, projections—the future in spreadsheets.",
            requiredStanding: 35, requiredPatronFavor: 30,
            maxHolders: 10, unlockedActions: ["economic_analysis", "quota_recommendation"],
            requiredAffinityScore: 10
        ))

        positions.append(LadderPosition(
            index: 3, track: .capital, expandedTrack: .economicPlanning,
            title: "Department Head of Central Plan Office",
            description: "You control planning for an entire sector—heavy industry, agriculture, consumer goods.",
            requiredStanding: 50, requiredPatronFavor: 45, requiredNetwork: 20,
            maxHolders: 5, unlockedActions: ["sector_planning", "resource_allocation"],
            requiredAffinityScore: 20
        ))

        positions.append(LadderPosition(
            index: 4, track: .capital, expandedTrack: .economicPlanning,
            title: "Deputy Chairman of the Central Plan Office",
            description: "You coordinate the Five-Year Plan across multiple sectors. The economy's blueprint passes through your hands.",
            requiredStanding: 65, requiredPatronFavor: 55, requiredNetwork: 35,
            requiredFactionSupport: ["reformists": 50],
            maxHolders: 3, unlockedActions: ["plan_coordination", "investment_direction", "production_targets"],
            requiredAffinityScore: 30
        ))

        positions.append(LadderPosition(
            index: 5, track: .capital, expandedTrack: .economicPlanning,
            title: "First Deputy Chairman of Central Plan Office",
            description: "The chairman's deputy and the operational head of economic planning. Every factory, every farm, every quota flows through your office.",
            requiredStanding: 80, requiredNetwork: 50,
            requiredFactionSupport: ["reformists": 60, "youth_league": 50],
            maxHolders: 2, unlockedActions: ["economic_direction", "plan_revision", "emergency_allocation"],
            requiredAffinityScore: 40
        ))

        positions.append(LadderPosition(
            index: 6, track: .capital, expandedTrack: .economicPlanning,
            title: "Chairman of the Central Plan Office",
            description: "The architect of socialism. You design the Five-Year Plans that shape the nation's economic destiny. Success is survival; failure is catastrophe. Such responsibility often warrants a place on the Standing Committee.",
            requiredStanding: 88, requiredNetwork: 65,
            requiredFactionSupport: ["reformists": 70, "youth_league": 60],
            maxHolders: 1, unlockedActions: ["economic_masterplan", "national_planning"],
            isApexPosition: true
        ))

        // ============================================
        // TIER 2-6: MILITARY-POLITICAL TRACK (Army Political Department)
        // ============================================

        positions.append(LadderPosition(
            index: 2, track: .capital, expandedTrack: .militaryPolitical,
            title: "Regimental Political Officer",
            description: "You ensure political reliability in a military unit. The soldiers fight for the motherland; you ensure they fight for the Party.",
            requiredStanding: 35, requiredPatronFavor: 35,
            maxHolders: 10, unlockedActions: ["troop_morale", "political_education"],
            requiredAffinityScore: 10
        ))

        positions.append(LadderPosition(
            index: 3, track: .capital, expandedTrack: .militaryPolitical,
            title: "Divisional Political Officer",
            description: "You oversee political work for an entire division. Officers defer to generals on tactics; they defer to you on loyalty.",
            requiredStanding: 50, requiredPatronFavor: 45, requiredNetwork: 25,
            requiredFactionSupport: ["princelings": 40],
            maxHolders: 6, unlockedActions: ["unit_reliability", "officer_vetting"],
            requiredAffinityScore: 20
        ))

        positions.append(LadderPosition(
            index: 4, track: .capital, expandedTrack: .militaryPolitical,
            title: "Deputy Head of Army Political Department",
            description: "You oversee political work for entire military branches—ground forces, navy, or air defense.",
            requiredStanding: 65, requiredPatronFavor: 55, requiredNetwork: 40,
            requiredFactionSupport: ["princelings": 55],
            maxHolders: 4, unlockedActions: ["branch_political_control", "military_appointment_vetting"],
            requiredAffinityScore: 30
        ))

        positions.append(LadderPosition(
            index: 5, track: .capital, expandedTrack: .militaryPolitical,
            title: "First Deputy Head of Army Political Department",
            description: "Second in command of the Party's presence in the armed forces. The army obeys the General Staff; the General Staff heeds you.",
            requiredStanding: 80, requiredNetwork: 55,
            requiredFactionSupport: ["princelings": 65, "youth_league": 55],
            maxHolders: 2, unlockedActions: ["military_political_oversight", "defense_policy_input"],
            requiredAffinityScore: 40
        ))

        positions.append(LadderPosition(
            index: 6, track: .capital, expandedTrack: .militaryPolitical,
            title: "Head of the Army Political Department",
            description: "The guardian of the army's political soul. You ensure the generals serve the Party, not themselves. In a crisis, the army's loyalty depends on you. Such critical trust frequently earns a seat on the Standing Committee.",
            requiredStanding: 88, requiredNetwork: 70,
            requiredFactionSupport: ["princelings": 75, "youth_league": 65],
            maxHolders: 1, unlockedActions: ["military_loyalty_control", "defense_council_seat", "coup_prevention"],
            isApexPosition: true
        ))

        // ============================================
        // TIER 2-4: REGIONAL TRACK (Provincial/Republic Assignments)
        // ============================================

        positions.append(LadderPosition(
            index: 2, track: .regional, expandedTrack: .regional,
            title: "Provincial Party Secretary",
            description: "Assigned to a distant zone. Far from Kestrane's intrigues, but here you can build your own power base.",
            requiredStanding: 35,
            maxHolders: 10, unlockedActions: ["manage_region", "meet_quotas", "local_appointments"],
            requiredAffinityScore: 10
        ))

        positions.append(LadderPosition(
            index: 3, track: .regional, expandedTrack: .regional,
            title: "Provincial First Secretary",
            description: "You run an entire zone. Success here proves your worth to Kestrane; failure means obscurity—or worse.",
            requiredStanding: 55, requiredNetwork: 25,
            maxHolders: 5, unlockedActions: ["regional_policy", "report_to_capital"],
            requiredAffinityScore: 20
        ))

        positions.append(LadderPosition(
            index: 4, track: .regional, expandedTrack: .regional,
            title: "Republic First Secretary",
            description: "Leader of an entire territory. Almost independent if you're careful—but Kestrane is always watching.",
            requiredStanding: 75, requiredNetwork: 45,
            requiredFactionSupport: ["regional": 55],
            maxHolders: 2, unlockedActions: ["republic_policy", "nationalities_policy", "regional_economy_control"],
            requiredAffinityScore: 30
        ))

        // ============================================
        // TIER 7-8: SHARED TOP POSITIONS (All tracks merge)
        // ============================================

        positions.append(LadderPosition(
            index: 7, track: .shared, expandedTrack: .shared,
            title: "Deputy General Secretary",
            description: "Second in command of the entire Party. All tracks, all factions, all interests converge on you. You can speak for the General Secretary in their absence. One step from supreme power.",
            requiredStanding: 90, requiredNetwork: 70,
            requiredFactionSupport: ["princelings": 60, "youth_league": 70, "old_guard": 55],
            maxHolders: 1, unlockedActions: ["act_for_secretary", "control_agenda", "block_policy", "succession_maneuvering"]
        ))

        positions.append(LadderPosition(
            index: 8, track: .shared, expandedTrack: .shared,
            title: "General Secretary",
            description: "Supreme power. The Party, the state, the nation—all answer to you. You typically chair the Standing Committee and set its agenda. But power must be maintained, term limits may constrain you, and rivals never stop scheming.",
            requiredStanding: 95, requiredNetwork: 80,
            requiredFactionSupport: ["princelings": 70, "youth_league": 80, "old_guard": 65],
            maxHolders: 1, unlockedActions: ["all", "force_decree", "modify_laws", "abolish_term_limits"]
        ))

        return positions
    }

    // MARK: - Starting Characters

    /// Creates the comprehensive roster of starting characters across all positions
    private func createStartingCharacters() -> [CharacterTemplate] {
        var characters: [CharacterTemplate] = []

        // ============================================
        // TOP LEADERSHIP (Shared Track - Indices 7-8)
        // ============================================

        // General Secretary (index 8) - The supreme leader
        characters.append(CharacterTemplate(
            id: "brenner",
            name: "Teodar Brennane",
            title: "Chair of the Central Advisory Council",
            role: "leader",
            positionIndex: 8,
            positionTrack: "shared",
            personality: CharacterPersonality(ambitious: 30, paranoid: 70, ruthless: 60, competent: 50, loyal: 20, corrupt: 40),
            speechPattern: "Speaks slowly, deliberately, choosing each word with care. Heavy pauses between sentences. Uses party jargon naturally—'dialectical necessities,' 'the collective wisdom.' References the Second Revolution as if they marched on Kestrane themselves. When displeased, grows quieter, not louder. 'Comrade... I wonder if you understand what you are asking.' Never directly threatens. The threat is always implied.",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Kestrane to a registry clerk who kept the residence files by hand. Rose through the Youth League as the cadre who could read a spreadsheet, ran Selveth's zone administration in the Opening, and was elected General Secretary at the 19th Congress in Year 93. From Year 95 Brennane built the Grid on the Republic's wiring and used what existed of it to break the Red Pass Spring. The stroke came late in Year 103; the plenum retired them 'for reasons of health' and gave them the Advisory Council. The Chair still reads every dashboard from a sickbed, and the Data Administration still sends them.",
            ageCategory: "elderly",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A clerk's family from the northern districts. Married Ilse Tolvane in Year 72; Ilse died in Year 97 of an illness the dashboards had not predicted. One daughter, a platform executive in Port Selveth who does not visit.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Death Warrants",
                    content: "During the Consolidation Purges, Brennane signed death warrants for seventeen former comrades and friends—people they had organized with, shared meals with, trusted. Brennane told themselves it was necessary for survival. Some of those names visit them in dreams.",
                    tier: "discoverable",
                    category: "guilt",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: "purge"
                ),
                CharacterSecretTemplate(
                    title: "Ilse's Death",
                    content: "Brennane's wife Ilse did not die of illness. Ilse took their own life during the Purges, unable to bear what their husband was becoming. The medical records were altered. Only Valesk knows the truth—and holds it as leverage.",
                    tier: "discoverable",
                    category: "knowledge",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "Kest's Chosen",
                    content: "Brennane was Kest's hand-picked successor—but not the first choice. The original heir apparent was purged after the Purges. Brennane has always wondered if Kest regretted the choice.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: "fitzgerald"
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "wallace",
                    targetCharacterName: "Chairman Valesk",
                    relationshipType: "conspiracy",
                    description: "Mutual survivors of the Purges, bound by shared secrets. Valesk knows too much for Brennane to risk a move; Brennane protects Valesk's position. Neither trusts the other. Both need each other.",
                    sentiment: 20,
                    historicalOrigin: "The Consolidation Purges"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "morozova",
                    targetCharacterName: "Ilka Morvesk",
                    relationshipType: "mentor",
                    description: "Brennane elevated Morvesk over more experienced candidates. Morvesk owes Brennane that position and remains publicly loyal. Whether that loyalty will survive the patron's decline remains to be seen.",
                    sentiment: 60,
                    historicalOrigin: "Post-Kest succession"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "ozols",
                    targetCharacterName: "Arvel Ozvane",
                    relationshipType: "rival",
                    description: "The eternal tension between Party and military. Ozvane commands the army's loyalty; Brennane commands the Party's. They work together because neither can rule alone, but there is no warmth between them.",
                    sentiment: 10,
                    historicalOrigin: "Post-war power structure"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "kadaris",
                    targetCharacterName: "Doran Kadesk",
                    relationshipType: "ally",
                    description: "Brennane uses Kadesk's genuine idealism as cover for purely pragmatic decisions. Kadesk believes in the Revolution; Brennane believes in survival. They rose together under Kest.",
                    sentiment: 45,
                    historicalOrigin: "Youth League (before the Revolution)"
                )
            ],
            historicalConnections: ["fitzgerald", "purge", "siege_fitzgerald_city", "youth_league"]
        ))

        // Deputy General Secretary (index 7)
        characters.append(CharacterTemplate(
            id: "ozols",
            name: "Arvel Ozvane",
            title: "Deputy General Secretary",
            role: "neutral",
            positionIndex: 7,
            positionTrack: "shared",
            personality: CharacterPersonality(ambitious: 75, paranoid: 40, ruthless: 55, competent: 70, loyal: 60, corrupt: 30),
            speechPattern: "Military precision in every word. Short, declarative sentences. 'The situation requires action. We have discussed enough.' Uncomfortable with political circumlocution—prefers blunt assessments. Old war wounds make them shift in their chair. References campaigns and battles as metaphors. 'In the Torvesk Belt offensive, we learned that hesitation costs lives.' Respects competence above ideology.",
            factionId: "princelings",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born into the Red Families and raised on the Frontier War. Commanded the Capital Garrison when the Red Pass Spring filled Founders' Square, and on the ninth night sealed the approaches, stopped the metro and let the square's cells go silent. No shot was fired; every family on the leaked list got a call. Brennane made them Deputy General Secretary for it. Ozvane is the obvious heir, the army's man on the board, and knows exactly how many votes that is worth.",
            ageCategory: "middle-aged",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A Red Family: Ozvane's grandfather fell in the Frontier War, their father chaired the Defense Industry Commission. Married into the Brekund line. One son on the Joint Staff.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Deserters",
                    content: "During the Battle of Torvesk, Ozvane personally executed seven soldiers who retreated from their positions without orders. The executions were unofficial—no courts-martial, no records. Ozvane told themselves it was necessary to hold the line. The faces of those boys haunt them still.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: "battle_fitzgerald_city"
                ),
                CharacterSecretTemplate(
                    title: "Valesk's Crime",
                    content: "Ozvane knows that Valesk fabricated the evidence against General Stavrane in the Trial of the Thirty-Six. They have never confronted Valesk directly—but they have never forgiven the Chairman. One day, when the moment is right, Ozvane will have their reckoning.",
                    tier: "narrativeOnly",
                    category: "knowledge",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: "trial_thirtysix"
                ),
                CharacterSecretTemplate(
                    title: "The Ninth Night",
                    content: "Ozvane gave the order that sealed the square and let its cells go silent. The record says no one died. Three depositors did, that winter, after the visits. Ozvane keeps their names, handwritten, and has never said why.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "wallace",
                    targetCharacterName: "Chairman Valesk",
                    relationshipType: "enemy",
                    description: "Cold professionalism masking deep hatred. Ozvane knows Valesk destroyed General Stavrane. Valesk knows Ozvane knows. They work together because the Party demands it. The alliance is built on ice.",
                    sentiment: -40,
                    historicalOrigin: "Trial of the Thirty-Six"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "fletcher",
                    targetCharacterName: "General Fessane",
                    relationshipType: "warComrade",
                    description: "Fought together under General Stavrane during the Rising. Both rose through the Princeling networks. Fessane is political where Ozvane is direct, but they trust each other with their lives.",
                    sentiment: 70,
                    historicalOrigin: "Battle of Torvesk"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "brenner",
                    targetCharacterName: "Teodar Brennane",
                    relationshipType: "rival",
                    description: "The eternal tension between military and Party. Ozvane has the army's loyalty; Brennane has the apparatus. Neither can rule without the other. There is no warmth, only pragmatic alliance.",
                    sentiment: 15,
                    historicalOrigin: "Post-war power structure"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "spencer",
                    targetCharacterName: "Major Spaneth",
                    relationshipType: "mentor",
                    description: "Ozvane sees something of their younger self in Spaneth—idealistic, brave, still uncorrupted. They watch over the young commissar, hoping to guide Spaneth through the system without losing their soul.",
                    sentiment: 55,
                    historicalOrigin: "Military-Political Directorate"
                )
            ],
            historicalConnections: ["steele", "battle_fitzgerald_city", "highland_massacre", "briggs", "trial_thirtysix"]
        ))

        // ============================================
        // PARTY APPARATUS TRACK (Indices 2-6)
        // ============================================

        // Second Secretary of Central Committee (index 6) - Apex position
        characters.append(CharacterTemplate(
            id: "morozova",
            name: "Ilka Morvesk",
            title: "Second Secretary of the Central Committee",
            role: "neutral",
            positionIndex: 6,
            positionTrack: "partyApparatus",
            personality: CharacterPersonality(ambitious: 85, paranoid: 75, ruthless: 80, competent: 75, loyal: 45, corrupt: 35),
            speechPattern: "Ice-cold precision. Speaks in complete, grammatically perfect sentences. Never raises their voice—doesn't need to. 'The Central Committee has reviewed your file. All two hundred pages of it.' Sharp eyes that miss nothing. Slight smile that never reaches the eyes. Makes notes constantly in a small leather book. 'Continue, Comrade. I am listening.' Their silence is more threatening than most people's shouting.",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 45,
            backstory: "Born in Torvesk to a fab engineer and a dormitory warden. Joined the Youth League at the university and never left its orbit. Brennane's protégé from Year 95: Morvesk built the cadre dashboards that score every official in the Republic, and the Three Lines run on those metrics. Publicly loyal to the new General Secretary, privately counting. The dashboards answer to the Second Secretary's office, and Morvesk decides which panel shows red.",
            ageCategory: "middle-aged",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "A fab engineer's daughter from the Belt dormitories. Unmarried; their mother still lives in the dormitory block Ilka's cadre dashboard rates as 'exemplary'.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Harrane Denunciation",
                    content: "During the Purges, Morvesk denounced their mentor Professor Velan Harrane to save themselves. Harrane was a true believer, guilty of nothing but teaching Morvesk to think. The professor was executed within a week. Harrane's wife and two children—ages 8 and 11—were taken by Valesk's men. Morvesk knows they went to the camps. The Second Secretary does not know if they survived.",
                    tier: "discoverable",
                    category: "betrayal",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: "purge"
                ),
                CharacterSecretTemplate(
                    title: "The Poetry Collection",
                    content: "Morvesk secretly collects poetry—including banned works by pre-revolutionary and foreign poets. Some of these poems are officially forbidden; possessing them could be career-ending or worse. Morvesk reads them at night, alone, and remembers a time when they believed in beauty as well as revolution.",
                    tier: "discoverable",
                    category: "forbidden",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Debt to Brennane",
                    content: "Morvesk knows they were not the most qualified candidate for Second Secretary. Brennane chose them over more experienced officials for reasons Morvesk has never fully understood. Morvesk suspects Brennane wanted someone in personal debt—someone controllable. This knowledge burns.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: ["brenner"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "brenner",
                    targetCharacterName: "Teodar Brennane",
                    relationshipType: "protege",
                    description: "Brennane elevated Morvesk over more qualified candidates. Morvesk owes Brennane that position and displays public loyalty. Privately, they resent the debt and wait for their moment. When Brennane weakens, Morvesk will be ready.",
                    sentiment: 40,
                    historicalOrigin: "Post-Kest succession"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "steinmetz",
                    targetCharacterName: "Halvek Stennar",
                    relationshipType: "rival",
                    description: "Stennar believed they should have been Second Secretary. They lost to Morvesk. The rivalry is professional but bitter. Morvesk watches Stennar; Stennar watches Morvesk. Neither forgets.",
                    sentiment: -25,
                    historicalOrigin: "Second Secretary selection"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "kirillova",
                    targetCharacterName: "Vessa Kirane",
                    relationshipType: "mentor",
                    description: "Morvesk is grooming Kirane as a protégé of their own—someone to carry Morvesk's legacy, or perhaps to take the fall if needed. Kirane is competent and grateful, which makes them useful.",
                    sentiment: 55,
                    historicalOrigin: "Central Committee Department"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "polzin",
                    targetCharacterName: "Joric Polvane",
                    relationshipType: "ally",
                    description: "Morvesk and Polvane exchange information and cover for each other. Neither trusts the other fully, but both benefit from the alliance. In this world, that passes for friendship.",
                    sentiment: 35,
                    historicalOrigin: "Central Committee apparatus"
                )
            ],
            historicalConnections: ["fitzgerald", "purge", "intellectuals_purge", "youth_league"]
        ))

        // Secretary of Central Committee (index 5)
        characters.append(CharacterTemplate(
            id: "kadaris",
            name: "Doran Kadesk",
            title: "Head of the Propaganda Department",
            role: "ally",
            positionIndex: 5,
            positionTrack: "partyApparatus",
            personality: CharacterPersonality(ambitious: 50, paranoid: 30, ruthless: 20, competent: 60, loyal: 70, corrupt: 20),
            speechPattern: "Genuinely passionate about ideology. Quotes Revolutionary founders with reverence—and actually means it. 'As the union leaders wrote during the March on Kestrane...' Speaks with warmth when discussing socialist theory. Gets animated, gestures with both hands. Naive about political maneuvering—believes the best in people until proven wrong. 'Surely, comrade, you must see the dialectical necessity?' One of the last true believers.",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 65,
            backstory: "Born in Torvesk to a schoolteacher who taught the Founding by rote. Wrote the Republic's study app, the one every cadre opens each morning, and then the feed-ranking rules that decide what the Republic reads. Kadesk believes in the line the way an engineer believes in a bridge. Under Brennane they ran thought work as a science; under the new General Secretary they will run it the same way for whoever holds the pen.",
            ageCategory: "middle-aged",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "A schoolteacher's son. Married to a Party Daily editor; two children in the Youth League, both with perfect study-app scores.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Convenient Illness",
                    content: "Kadesk was hospitalized with typhoid fever during the worst months of the Consolidation Purges. This saved them from the denunciations and compromises that tainted everyone else. Some whisper the illness was too convenient—that Kadesk found a way to absent themselves. Kadesk has never responded to these whispers.",
                    tier: "narrativeOnly",
                    category: "knowledge",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: "purge"
                ),
                CharacterSecretTemplate(
                    title: "The Father's Prayer Book",
                    content: "Kadesk keeps their father's prayer book hidden in a locked drawer. Kadesk no longer believes a word of it, but they cannot bring themselves to destroy it. If found, this relic of religious sentiment could be used against Kadesk.",
                    tier: "discoverable",
                    category: "forbidden",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "brenner",
                    targetCharacterName: "Teodar Brennane",
                    relationshipType: "ally",
                    description: "Kadesk sees Brennane as Kest's true heir. Brennane uses Kadesk's genuine idealism as cover for pragmatic decisions. Kadesk doesn't notice the manipulation—or chooses not to.",
                    sentiment: 60,
                    historicalOrigin: "Youth League (before the Revolution)"
                )
            ],
            historicalConnections: ["fitzgerald", "youth_league", "march_washington"]
        ))

        // Second Secretary position holder (index 5)
        characters.append(CharacterTemplate(
            id: "steinmetz",
            name: "Halvek Stennar",
            title: "Head of the Organization Department",
            role: "neutral",
            positionIndex: 5,
            positionTrack: "partyApparatus",
            personality: CharacterPersonality(ambitious: 65, paranoid: 55, ruthless: 50, competent: 70, loyal: 55, corrupt: 45),
            speechPattern: "Speaks with a slight Interior accent despite decades in Kestrane. Formal, correct, precise. 'The organizational question must be addressed systematically.' Keeps detailed files on everyone—claims it's for 'proper personnel management.' Straightens papers compulsively. 'Order must be maintained.' Never jokes. Suspects humor is a form of ideological deviation.",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Dalmar to a cooperative bookkeeper who taught them that the ledger is the truth. Rose through the apparatus by keeping the personnel files better than anyone: who was appointed, who was passed over, and why. Today the files are a database and Stennar still knows them by heart, including the weak spot in every one. Indispensable to every General Secretary since the Opening, and sure of being indispensable to this one.",
            ageCategory: "middle-aged",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "A cooperative bookkeeper's son. Never married: 'no time for personal matters.' Keeps their own file in a drawer no one else can open.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Personal Files",
                    content: "Stennar maintains private dossiers on everyone in the Central Committee—not official files, but personal observations, overheard conversations, noted inconsistencies. These files are Stennar's insurance policy. If anyone moves against Stennar, the material is there to counter-attack.",
                    tier: "discoverable",
                    category: "knowledge",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Homosexual Encounters",
                    content: "Stennar has had discreet encounters with men in carefully chosen locations. In the PSR, homosexuality is officially a 'bourgeois deviation.' Discovery would end Stennar's career and possibly their life. They live in constant fear of exposure.",
                    tier: "discoverable",
                    category: "forbidden",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "morozova",
                    targetCharacterName: "Ilka Morvesk",
                    relationshipType: "rival",
                    description: "Stennar believed they should have been Second Secretary. Morvesk won. Stennar has never forgiven Morvesk. The rivalry is professional but bitter, conducted through bureaucratic maneuvering.",
                    sentiment: -30,
                    historicalOrigin: "Second Secretary selection"
                )
            ],
            historicalConnections: ["youth_league"]
        ))

        // Head of Central Committee Department (index 4)
        characters.append(CharacterTemplate(
            id: "polzin",
            name: "Joric Polvane",
            title: "Director of the General Office",
            role: "neutral",
            positionIndex: 4,
            positionTrack: "partyApparatus",
            personality: CharacterPersonality(ambitious: 70, paranoid: 60, ruthless: 55, competent: 65, loyal: 50, corrupt: 55),
            speechPattern: "Speaks in bureaucratic euphemisms that obscure meaning. 'The matter has been referred for appropriate consideration.' Master of saying nothing while appearing helpful. Nods sympathetically while planning your downfall. 'Of course, comrade, your concerns are valid. Most valid.' Always has a reason why something cannot be done immediately. 'There are procedures...'",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Kestrane to a family that has staffed the General Office for three generations. Learned early that whoever controls the paperwork controls the outcome, and that a dashboard is paperwork with a screen. Polvane decides which panels reach the General Secretary's desk, which memos wait a week, and which reports are 'under review'. Survived two leaders by being useful to whoever was in charge.",
            ageCategory: "middle-aged",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A family of ministry clerks. Polvane's wife runs the Women's Federation's digital desk; two children at the Party schools.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Bureaucratic Sabotage",
                    content: "Polvane has buried careers by losing paperwork, delaying approvals, and creating administrative obstacles for those who crossed the Director. No violence, no denunciations—just procedures. Proving it would require reconstructing years of 'clerical errors.'",
                    tier: "narrativeOnly",
                    category: "crime",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "morozova",
                    targetCharacterName: "Ilka Morvesk",
                    relationshipType: "ally",
                    description: "They exchange information and cover for each other. Neither trusts the other fully, but both benefit from the alliance.",
                    sentiment: 30,
                    historicalOrigin: "Central Committee apparatus"
                )
            ],
            historicalConnections: []
        ))

        // Deputy Head of CC Department (index 3)
        characters.append(CharacterTemplate(
            id: "kirillova",
            name: "Vessa Kirane",
            title: "Secretary of the Central Discipline Commission",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "partyApparatus",
            personality: CharacterPersonality(ambitious: 55, paranoid: 45, ruthless: 40, competent: 75, loyal: 60, corrupt: 30),
            speechPattern: "Efficient, no-nonsense. 'Here is the report. Page seven is the critical section.' Actually competent at the job, which makes some people suspicious. Speaks quickly when discussing work, slower when politics comes up. 'I prefer to focus on the practical questions.' Younger than most at that level—earned the position through ability. Uncomfortable with flattery.",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Kestrane on the northern data campus, where their parents were technicians when the archive was still tape. Earned the position by competence at a time when competence was rare: Kirane wrote the Crosscheck, the cross-database audit that matches a cadre's declared income to their household's payments. Morvesk took notice and became Kirane's mentor, or handler. Half the board has a file Kirane could open.",
            ageCategory: "young",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A data-campus family; both parents were among the archive's first technicians. Unmarried: 'too busy for romance.'",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Patron's Shadow",
                    content: "Clara suspects Morvesk is grooming them not just as a protégé but as a potential fall-back—someone to take the blame if Morvesk's past ever catches up. Clara has begun quietly documenting Morvesk's orders, just in case.",
                    tier: "narrativeOnly",
                    category: "knowledge",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: ["morozova"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "morozova",
                    targetCharacterName: "Ilka Morvesk",
                    relationshipType: "protege",
                    description: "Morvesk elevated Clara and protects their career. Clara is grateful but increasingly suspicious of Morvesk's motives. The relationship mixes genuine mentorship with calculated utility.",
                    sentiment: 50,
                    historicalOrigin: "Central Committee Department"
                )
            ],
            historicalConnections: []
        ))

        // ============================================
        // STATE MINISTRY TRACK (Indices 2-6)
        // ============================================

        // First Deputy Chairman of Council of Ministers (index 6) - Apex
        characters.append(CharacterTemplate(
            id: "crawford",
            name: "Kerran Corveth",
            title: "Premier of the Council of Ministers",
            role: "neutral",
            positionIndex: 6,
            positionTrack: "stateMinistry",
            personality: CharacterPersonality(ambitious: 80, paranoid: 50, ruthless: 65, competent: 80, loyal: 40, corrupt: 50),
            speechPattern: "Speaks like a man who runs things and knows it. Brisk, efficient, slightly impatient. 'Yes, yes, I understand the political sensitivities. Now, shall we discuss how to actually solve the problem?' Checks their watch frequently. 'I have the Chemical Industry meeting in twenty minutes.' Pragmatic to a fault—ideology is a tool, not a religion. 'Results, comrade. The Congress judges us on results.'",
            factionId: "reformists",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Port Selveth to a merchant family that read the Kestrane Plenum correctly and bought in. Trained abroad in the Opening years, when that was allowed, and came home to run the zone's economy. Corveth actually knows how an economy works, which is rarer than loyalty. Wants Concord components, open ports and a Grid that costs less; says so in meetings; survives by delivering the growth figures.",
            ageCategory: "middle-aged",
            originLocation: "Port Selveth, the Selveth SEZ",
            familyBackground: "A Selveth merchant family that came through the Opening richer than it went in. Corveth's wife lectured in economics until the Year 99 reviews; a sister is married into the Brekund line.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Bourgeois Past",
                    content: "Corveth's family were capitalists before the Revolution—factory owners, investors, merchants. Corveth destroyed most records, but some documentation survives. If revealed, that 'class background' could be used against the Premier.",
                    tier: "discoverable",
                    category: "identity",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Rationalization Memorandum",
                    content: "Corveth was a co-author of the secret 'Rationalization Memorandum'—a document proposing market reforms that could be interpreted as 'capitalist restoration.' The document was suppressed; its authors could face charges of revisionism.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "kowalski",
                    targetCharacterName: "Director Kovarn",
                    relationshipType: "rival",
                    description: "Corveth and Kovarn compete for economic influence. Corveth is competent where Kovarn is corrupt. They undermine each other constantly while maintaining public collegiality.",
                    sentiment: -40,
                    historicalOrigin: "Council of Ministers vs. Central Plan Office"
                )
            ],
            historicalConnections: ["briggs"]
        ))

        // Deputy Chairman of Council of Ministers (index 5)
        characters.append(CharacterTemplate(
            id: "mason",
            name: "Mattis Marvane",
            title: "First Secretary, Kestrane Municipal Committee",
            role: "neutral",
            positionIndex: 5,
            positionTrack: "stateMinistry",
            personality: CharacterPersonality(ambitious: 60, paranoid: 70, ruthless: 45, competent: 55, loyal: 65, corrupt: 60),
            speechPattern: "Speaks cautiously, always looking for the safe position. 'Naturally, we must consider all aspects...' Sweats visibly when pressed for decisions. 'Perhaps the General Secretary has a preference?' Survived multiple purges by being utterly inoffensive. 'I think we can all agree...' Collects stamps and rarely discusses anything personal.",
            factionId: "reformists",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Kestrane to a family of office clerks and never left the city. Survived every reshuffle by being utterly inoffensive, then found the one thing nobody else wanted to run: the capital's smart-city showcase. The metro gates that match faces, the warden tablets, the Joint Center with its dashboards built and its data never handed over. It is Marvane's showcase now, and the General Secretary's window looks out on it.",
            ageCategory: "middle-aged",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A clerical family from the river districts. Wife and three children, kept deliberately separate from their political life. Collects pre-Revolution stamps.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Survivor's Guilt",
                    content: "Marvane watched colleagues fall during every purge—reporting some, simply failing to defend others. Marvane has never been a denouncer, but silence was often enough. The faces of the fallen visit at night.",
                    tier: "narrativeOnly",
                    category: "guilt",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: "purge"
                )
            ],
            relationships: [],
            historicalConnections: ["purge"]
        ))

        // Minister (index 4)
        characters.append(CharacterTemplate(
            id: "sullivan_i",
            name: "Senna Sulvar",
            title: "Minister of Agriculture & Rural Affairs",
            role: "neutral",
            positionIndex: 4,
            positionTrack: "stateMinistry",
            personality: CharacterPersonality(ambitious: 65, paranoid: 50, ruthless: 55, competent: 70, loyal: 55, corrupt: 40),
            speechPattern: "Speaks with the weariness of someone who actually has to deliver consumer goods. 'The quota is the quota. Now, where are the textiles coming from?' Practical, direct, occasionally sardonic. 'Apparently the Central Plan Office believes cotton grows itself.' Defends the ministry fiercely. 'My workers are not the problem.' One of the few ministers who actually visits factories.",
            factionId: "reformists",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Dalmar to a cooperative family that remembers the Hungry Years from the inside. Built the farm-payment app that pays every household in the Interior and reports every sale to the ministry. Half believes the grain figures, because the counties pad them to meet the quota the app sets; the other half Sulvar keeps in a drawer. The Interior trusts Sulvar more than it trusts Kestrane, which is not saying much.",
            ageCategory: "middle-aged",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "Three generations of cooperative farmers. Sulvar's grandmother kept the family's own tally through the Hungry Years. Married to a conglomerate manager; two children.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Quota Adjustments",
                    content: "Sulvar has quietly adjusted production reports to protect factory managers who couldn't meet impossible quotas. If discovered, this 'falsification' could be construed as sabotage—a capital offense.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "thompson",
                    targetCharacterName: "Oren Tolund",
                    relationshipType: "ally",
                    description: "Both Sulvar and Tolund fight for realistic quotas against the fantasies of the Central Plan Office. They cover for each other's 'adjustments.'",
                    sentiment: 45,
                    historicalOrigin: "Ministry coordination"
                )
            ],
            historicalConnections: []
        ))

        // First Deputy Minister (index 3)
        characters.append(CharacterTemplate(
            id: "collins",
            name: "Pell Kolvesk",
            title: "Minister of Industry & Networks",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "stateMinistry",
            personality: CharacterPersonality(ambitious: 70, paranoid: 40, ruthless: 50, competent: 65, loyal: 50, corrupt: 55),
            speechPattern: "Speaks with the bluff confidence of a former factory director. 'I know machines, comrade. I know what they can do.' Calls everyone 'brother' regardless of rank. 'Listen, brother, the furnaces don't care about politics.' Hands still calloused from early career. Drinks heavily but holds it well. 'To socialist construction!'",
            factionId: "reformists",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Torvesk to a family that worked the rolling mills and then the clean rooms. Started on the line at eighteen, became a fab director at forty, and knows the real yields, which the ministry has padded since Year 90. Runs the Republic's industry and its networks: the fabs, the firms, the data campuses, and the components the Concord may or may not license this quarter. Drinks, quietly, since the Year 99 strike at their plant.",
            ageCategory: "middle-aged",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "A steel family turned fab family. Wife died in Year 101; one son is a process engineer at the Torvesk fab, which is awkward.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Drinking",
                    content: "Kolvesk drinks more than anyone knows—hidden bottles in the office, vodka in the tea. The minister functions, but barely. A medical examination would reveal liver damage. Kolvesk drinks to forget the gap between what they believed the Revolution would build and what it actually became.",
                    tier: "discoverable",
                    category: "weakness",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [],
            historicalConnections: ["highland_massacre"]
        ))

        // ============================================
        // SECURITY SERVICES TRACK (Indices 2-6)
        // ============================================

        // Chair of the State Security Commission (index 6) - Apex
        characters.append(CharacterTemplate(
            id: "wallace",
            name: "Edrik Valesk",
            title: "Chair of the State Security Commission",
            role: "patron",
            positionIndex: 6,
            positionTrack: "securityServices",
            personality: CharacterPersonality(ambitious: 85, paranoid: 80, ruthless: 90, competent: 65, loyal: 30, corrupt: 50),
            speechPattern: "Speaks quietly—makes others lean in to hear. Long pauses that force people to fill the silence with confessions. 'Interesting. Tell me more about that.' Eyes that never blink when they should. 'Your file says one thing. You are telling me another.' Occasionally shows fatherly warmth—somehow more terrifying. 'Come now, we are friends here, aren't we?' The smile doesn't match the eyes.",
            factionId: "old_guard",
            isPatron: true,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in the Torvesk dormitories and joined the security organ at nineteen. Ran the Belt's investigations through the Opening, when there were more fortunes than files, and the March's listening posts through the Tranquility Program. Chair of the State Security Commission since Year 96: the secret police, the Year 99 files, the operations abroad. Valesk is guardian number one, and knows what every member of the board did in Year 99, because the organ did it with them.",
            ageCategory: "elderly",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "Born Edrik Valesund in a Belt dormitory; took a central surname on moving to Kestrane. Wife dead; one son killed on the March in Year 97, 'in an accident'.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Stavrane Fabrication",
                    content: "Valesk personally fabricated the evidence against General Mattis Stavrane and oversaw the General's interrogation in the Trial of the Thirty-Six. The confession was coerced; the conspiracy was invented. Valesk destroyed a genuine hero to eliminate a threat to civilian Party control. Valesk keeps no written record of this—only memory.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["ozols"],
                    historicalEventId: "trial_thirtysix"
                ),
                CharacterSecretTemplate(
                    title: "The Morrith Files",
                    content: "Valesk inherited Director Morrith's personal files—a complete record of who denounced whom, which confessions were real, which were fabricated. These files give Valesk leverage over half the leadership. They are hidden in a location known only to Valesk.",
                    tier: "discoverable",
                    category: "knowledge",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: "blackwood"
                ),
                CharacterSecretTemplate(
                    title: "Brennane's Secrets",
                    content: "Valesk knows that Ilse Brennane's death was suicide, not illness. Valesk knows about the seventeen death warrants Brennane signed during the Purges. This knowledge binds Brennane to Valesk—the General Secretary cannot move against the security chief without risking exposure.",
                    tier: "narrativeOnly",
                    category: "knowledge",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: ["brenner"],
                    historicalEventId: "purge"
                ),
                CharacterSecretTemplate(
                    title: "The Empty Heart",
                    content: "When David died during the early Purges, something in Valesk died too. They threw themselves into the work with even greater intensity—if they could not save their son, they would at least save the state. Valesk's ruthlessness became mechanical, professional, complete. They no longer feel the weight of their victims.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "brenner",
                    targetCharacterName: "Teodar Brennane",
                    relationshipType: "conspiracy",
                    description: "Mutual survival pact. Valesk knows Brennane's darkest secrets; Brennane protects Valesk's position. Neither trusts the other. Both need each other. The relationship is transactional, not personal.",
                    sentiment: 25,
                    historicalOrigin: "The Consolidation Purges"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "ozols",
                    targetCharacterName: "Arvel Ozvane",
                    relationshipType: "enemy",
                    description: "Ozvane knows Valesk destroyed General Stavrane. The hatred is mutual and permanent, masked by professional courtesy. One day, this will end in blood.",
                    sentiment: -50,
                    historicalOrigin: "Trial of the Thirty-Six"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "edwards",
                    targetCharacterName: "Director Edrane",
                    relationshipType: "mentor",
                    description: "Edrane is Valesk's chosen successor—the apprentice who will inherit State Security. Their relationship is professional, even paternal. Valesk sees in Edrane a younger, less damaged version of themselves.",
                    sentiment: 60,
                    historicalOrigin: "State Security internal promotion"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "kowalski",
                    targetCharacterName: "Director Kovarn",
                    relationshipType: "ally",
                    description: "Valesk has evidence of Kovarn's embezzlement. It is held in reserve, a weapon for future use. Kovarn is compromised, knows it, and cannot escape Valesk's web.",
                    sentiment: 35,
                    historicalOrigin: "State Security surveillance operations"
                )
            ],
            historicalConnections: ["fall_washington", "purge", "trial_thirtysix", "blackwood", "great_war"]
        ))

        // First Deputy Chair of the State Security Commission (index 5)
        characters.append(CharacterTemplate(
            id: "edwards",
            name: "Oskel Edrane",
            title: "Director of the Central Data Administration",
            role: "neutral",
            positionIndex: 5,
            positionTrack: "securityServices",
            personality: CharacterPersonality(ambitious: 70, paranoid: 85, ruthless: 75, competent: 70, loyal: 55, corrupt: 45),
            speechPattern: "Clipped, professional, reveals nothing. 'The operation is proceeding. Details are compartmentalized.' Never sits with their back to the door. Eyes sweep every room upon entry. 'I noticed you took a different route today, comrade.' Speaks of surveillance as necessary hygiene. 'We keep the state clean.' Former field operative—still moves like one. Silence is their natural state.",
            factionId: "old_guard",
            isPatron: false,
            isRival: false,
            startingDisposition: 45,
            backstory: "Born Oskel Edrund in the Interior and renamed by the capital. A field agent of State Security in the Opening years, then the man who proposed joining the silos. Director of the Central Data Administration since Year 100: the archive on the northern data campus, the Attention List, the Year 99 visits, the joins between travel and payment records that found the square's participants one by one. Edrane holds the files. The files hold everyone.",
            ageCategory: "middle-aged",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "Born Oskel Edrund in the Interior; took a Kestrane surname when the archive hired them. No wife, no children: 'the files are my family.'",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Stavrane Interrogation",
                    content: "Edrane was present during General Stavrane's final interrogation during the Purges. Edrane personally witnessed Valesk's methods—and participated. The 'confession' Stavrane never gave haunts the Director. Sometimes Edrane wonders if they broke an innocent hero.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: "trial_of_thirty_six"
                ),
                CharacterSecretTemplate(
                    title: "The Name Change",
                    content: "Edrane was born Oskel Edrund. They changed their name at the Revolution's end 'for operational security.' The real reason: they executed three members of their own cell during the Revolution on Valesk's orders—suspected infiltrators. One was probably innocent. Edrane couldn't bear the name anymore.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Successor's Doubt",
                    content: "Valesk is grooming Edrane to take over as Director. Edrane knows this. They also know what the job truly entails—the weight of secrets, the isolation, the things you do in dark rooms. Part of Edrane wants to flee to their sister in the Torvesk Belt and disappear. They never will.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "wallace",
                    targetCharacterName: "Chairman Valesk",
                    relationshipType: "mentor",
                    description: "Valesk is Edrane's teacher, father figure, and captor all at once. Edrane owes Valesk everything—and is bound to the Chairman by shared guilt.",
                    sentiment: 75,
                    historicalOrigin: "Recruited before the Revolution, shared operations ever since"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "strickland",
                    targetCharacterName: "Minister Strellar",
                    relationshipType: "rival",
                    description: "Strellar is too eager, too brutal, too obvious. Edrane sees Strellar as a liability—a man who enjoys the work too much. But Strellar is useful, and useful people survive.",
                    sentiment: 35,
                    historicalOrigin: "State Security Counter-Intelligence"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "reynolds",
                    targetCharacterName: "Commander Renesk",
                    relationshipType: "ally",
                    description: "Renesk is competent and professional. Edrane respects that. They may have had something more once—or might still. Neither speaks of it.",
                    sentiment: 65,
                    historicalOrigin: "State Security Surveillance operations"
                )
            ],
            historicalConnections: ["trial_of_thirty_six", "purge"]
        ))

        // Directorate Chief (index 4)
        characters.append(CharacterTemplate(
            id: "strickland",
            name: "Brannek Strellar",
            title: "Minister of Public Security",
            role: "neutral",
            positionIndex: 4,
            positionTrack: "securityServices",
            personality: CharacterPersonality(ambitious: 75, paranoid: 70, ruthless: 80, competent: 60, loyal: 45, corrupt: 55),
            speechPattern: "Speaks with barely concealed aggression. 'Everyone has something to hide. Everyone.' Leans forward when questioning, invading personal space. 'Where were you on the night of the fourteenth? Think carefully.' Enjoys the work—perhaps too much. 'The truth always comes out. Always.' Taps a pen on the desk rhythmically. Makes notes about everything.",
            factionId: "old_guard",
            isPatron: false,
            isRival: false,
            startingDisposition: 40,
            backstory: "Born in the Interior in a bad year and raised by the state. Learned early that weakness invites destruction and that a confession is a document like any other. Rose through the police on cases that closed. Minister of Public Security since Year 102: the police, the grid wardens, the travel codes that turn red by order. The ministry's wardens pad their reports and its detectives write the confessions to order, and the numbers are the best in the Republic.",
            ageCategory: "young",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "Orphaned in the Interior; raised in State Youth Home No. 14. Never married. Lives near the ministry. Has no friends, only colleagues and targets.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Fabricated Confessions",
                    content: "Strellar has extracted hundreds of confessions. Not all of them were genuine. Strellar knows how to get someone to sign anything—and doesn't always care if it's true. Some of the 'conspiracies' they uncovered were their own creations, built to meet quotas and advance their career.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace", "edwards"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Sadistic Pleasure",
                    content: "Strellar enjoys the work. Not in the cold, professional way Edrane does—Strellar takes genuine pleasure in breaking people. The minister tells themselves it's righteous anger against enemies of the state. Late at night, they know the truth.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "edwards",
                    targetCharacterName: "Director Edrane",
                    relationshipType: "rival",
                    description: "Edrane is everything Strellar is not—controlled, respected, trusted. Strellar resents Edrane. Edrane merely finds Strellar distasteful but useful.",
                    sentiment: 30,
                    historicalOrigin: "State Security hierarchy"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "wallace",
                    targetCharacterName: "Chairman Valesk",
                    relationshipType: "ally",
                    description: "Valesk uses Strellar for the dirtiest work. Strellar is grateful for the opportunity to serve. They don't realize Valesk considers them disposable.",
                    sentiment: 70,
                    historicalOrigin: "State Security operations"
                )
            ],
            historicalConnections: ["battle_fitzgerald_city"]
        ))

        // Deputy Directorate Chief (index 3)
        characters.append(CharacterTemplate(
            id: "reynolds",
            name: "Rova Renesk",
            title: "Commander, Border & Frontier Guard",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "securityServices",
            personality: CharacterPersonality(ambitious: 60, paranoid: 65, ruthless: 50, competent: 70, loyal: 60, corrupt: 35),
            speechPattern: "Speaks precisely, methodically. 'The subject was observed at 14:32. Subject spoke with three individuals.' Treats surveillance as a science, not a weapon. 'Patterns reveal truth.' Young for the position—promoted for technical competence. 'The listening devices in the Meridian embassy are quite sophisticated.' Keeps personal opinions hidden behind professionalism.",
            factionId: "old_guard",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Torvesk to a network engineer who taught them to solder before they could read. Designed the March's listening posts for the Frontier Tranquility Program: every road, every station, every phone that crosses the line. Commands the Border Guard now, which is the only force in the Republic with its own antennas. Knows what the March says to its kin in Korvath, and keeps copies of the recordings Renesk was told to delete.",
            ageCategory: "young",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "A telecom engineer's daughter. Never married. Lives alone, spends evenings reading intercepts. The loneliness sometimes feels like drowning.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Forbidden Recordings",
                    content: "Renesk keeps private copies of certain intercepted conversations—not for leverage, but because they find the intimate glimpses into other people's lives compelling. Renesk tells themselves it's professional curiosity. It's actually loneliness. If discovered, this unauthorized collection would end their career.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Edrane Situation",
                    content: "There is something between Renesk and Edrane. Neither has named it. They work late together more often than necessary. Once, Edrane's hand brushed Renesk's reaching for a file. They pretended it didn't happen. In State Security, emotional attachments are liabilities. Both know this.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: ["edwards"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "edwards",
                    targetCharacterName: "Director Edrane",
                    relationshipType: "ally",
                    description: "Professional respect that might be something more. They understand each other's silences. Both are too disciplined to acknowledge what lies beneath.",
                    sentiment: 65,
                    historicalOrigin: "State Security Surveillance operations"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "strickland",
                    targetCharacterName: "Minister Strellar",
                    relationshipType: "rival",
                    description: "Renesk finds Strellar's methods crude and the personality behind them repulsive. Strellar leers at Renesk; Renesk looks through Strellar. If Renesk could destroy Strellar professionally without risk, they would.",
                    sentiment: 20,
                    historicalOrigin: "State Security hierarchy"
                )
            ],
            historicalConnections: []
        ))

        // ============================================
        // FOREIGN AFFAIRS TRACK (Indices 2-6)
        // ============================================

        // Minister of Foreign Affairs (index 6) - Apex
        characters.append(CharacterTemplate(
            id: "marshall",
            name: "Sarel Marreth",
            title: "Minister of Foreign Affairs",
            role: "neutral",
            positionIndex: 6,
            positionTrack: "foreignAffairs",
            personality: CharacterPersonality(ambitious: 70, paranoid: 55, ruthless: 50, competent: 80, loyal: 50, corrupt: 45),
            speechPattern: "Speaks with the cultured smoothness of a career diplomat. Multiple languages slip into their speech naturally. 'As we say in Vestmark, the more things change...' Impeccably dressed. 'The Concord respects strength, comrade. They mistake kindness for weakness.' Tells stories about summits and conferences. 'When I met the Islander Foreign Secretary in Marzen...' World-weary but still believes diplomacy matters.",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Port Selveth to a family that once owned ships. A career diplomat since the Survival years: they negotiated the Fraternal Compact's charter, then the Brechtland Machinery Accord, then the first Denial Roll exemptions. Speaks the Concord's languages and knows which of its sanctions are theatre. Marreth's daughter in Port Aubric is the lever everyone can see, and they have spent twenty years making sure nobody needs to pull it.",
            ageCategory: "elderly",
            originLocation: "Port Selveth, the Selveth SEZ",
            familyBackground: "An old Selveth shipping family that surrendered its fleet in the Founding and its accounts in the Opening. Widower. Their daughter lives in Port Aubric; Marreth arranged the posting as protection, and the Islands know it.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Zimograd Affair",
                    content: "During a summit in Zimograd, Marreth had a brief affair with a Zimograd diplomat, Ilena Varok. Varok was almost certainly an intelligence operative. Marreth knew. The minister didn't care. If State Security discovered this, Marreth's career would end—and possibly their life. Valesk knows. Valesk knows everything.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Daughter in Lindvaar",
                    content: "Marreth's daughter Emily works at the Lindvaar Embassy. Emily's loyalty to the Republic is... uncertain. Emily attends salons with Lakeland intellectuals who criticize the PSR. Marreth covers for their daughter, intercepts concerning reports, buries problematic cables. If those activities were exposed, they would both be destroyed.",
                    tier: "discoverable",
                    category: "family",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The True Believer's Doubt",
                    content: "Marreth has seen how the world sees the Republic. They have read the Concord newspapers, heard the whispered criticisms at diplomatic receptions. Sometimes, late at night after too much Lakeland wine, Marreth wonders if the critics are right. Then the minister remembers the poverty of their youth, the strikes crushed by the Regency's troops, the workers shot down in the streets. The Republic is imperfect. The alternative was worse.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "graham",
                    targetCharacterName: "Tamsen Gravane",
                    relationshipType: "rival",
                    description: "Gravane wants Marreth's job and makes little effort to hide it. Marreth finds Gravane's ambition tiresome but recognizes the competence behind it. A worthy successor, if Gravane can learn patience.",
                    sentiment: 40,
                    historicalOrigin: "Ministry hierarchy"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "wallace",
                    targetCharacterName: "Chairman Valesk",
                    relationshipType: "grudge",
                    description: "Valesk knows about the Zimograd affair. It has never been used—yet. Marreth lives under that shadow, never certain when the axe might fall. They are professionally cordial. Marreth hates the Chairman.",
                    sentiment: 25,
                    historicalOrigin: "The Zimograd file"
                )
            ],
            historicalConnections: []
        ))

        // First Deputy Minister of Foreign Affairs (index 5)
        characters.append(CharacterTemplate(
            id: "graham",
            name: "Tamsen Gravane",
            title: "First Secretary of the Youth League",
            role: "neutral",
            positionIndex: 5,
            positionTrack: "foreignAffairs",
            personality: CharacterPersonality(ambitious: 75, paranoid: 60, ruthless: 55, competent: 70, loyal: 45, corrupt: 50),
            speechPattern: "Speaks with barely concealed frustration at being number two. 'The Secretary prefers a softer approach. I would suggest...' Always has an alternative strategy ready. 'Had we listened to my advice on the trade negotiations...' Ambitious but patient. 'My time will come.' Excellent memory for slights and favors alike.",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Kestrane to a union organizer and a teacher. Rose through the Youth League on intelligence and ambition and stayed to run it. The League's volunteer commenter teams are theirs: a hundred thousand students who post the line, report the rumor, and rank the feeds for Kadesk. Gravane believes the Republic can be argued with, provided the arguments are their own. The technocrats are Gravane's people, and so is the next generation of them.",
            ageCategory: "middle-aged",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A Party family with a martyr: Gravane's father died at the Teshar Decimation commemorations in Year 70, of a heart attack, which counts. Married to a Party functionary; two children in the League.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Zimograd Contacts",
                    content: "Gravane maintains private channels to Zimograd intelligence that bypass official Ministry protocols. Gravane shares information the Ministry would rather keep quiet. In exchange comes political intelligence about their rivals. Whether this is treason or just ambitious networking depends on one's perspective.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "Marreth's Files",
                    content: "Gravane has been collecting evidence of Marreth's Zimograd affair for years, waiting for the right moment to use it. The collection includes copies of intercepted cables, hotel receipts, even a photograph. The file sits in Gravane's private safe. When Marreth finally falters, Gravane will be ready.",
                    tier: "narrativeOnly",
                    category: "political",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: ["marshall"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "marshall",
                    targetCharacterName: "Minister Marreth",
                    relationshipType: "rival",
                    description: "Gravane respects Marreth's competence while resenting the position Marreth holds. Their relationship is professionally cordial, personally cold. Gravane is waiting for Marreth to make a mistake.",
                    sentiment: 35,
                    historicalOrigin: "Ministry hierarchy"
                )
            ],
            historicalConnections: ["march_washington"]
        ))

        // Deputy Minister - Concord Affairs (index 4)
        characters.append(CharacterTemplate(
            id: "roberts",
            name: "Lusan Robeth",
            title: "Permanent Representative to the World Assembly",
            role: "neutral",
            positionIndex: 4,
            positionTrack: "foreignAffairs",
            personality: CharacterPersonality(ambitious: 60, paranoid: 65, ruthless: 45, competent: 75, loyal: 55, corrupt: 40),
            speechPattern: "Speaks like a man who has spent too long abroad. Occasionally uses Concord idioms, then catches the slip. 'As they say in—that is, as we might observe...' Deeply knowledgeable about capitalist societies. 'I have read their newspapers for twenty years.' Slightly defensive about their cosmopolitanism. 'Understanding the enemy is not the same as admiring them.'",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Port Selveth and sent to Thaleport on a scholarship in the Opening years, which shaped them more than they admit. Years in the Maritime Union's capital gave them Concord contacts, Concord friends and a Concord wife. The Republic's voice at the World Assembly: Robeth trades the Unaligned's votes, answers the rights reports, and knows which Concord senators can be reasoned with. The guilt of having been abroad in Year 88 has never faded.",
            ageCategory: "middle-aged",
            originLocation: "Port Selveth, the Selveth SEZ",
            familyBackground: "A middle-class coastal family; both parents were lost in the typhoon of Year 88 while Robeth was abroad. Married to a woman they met in Thaleport; the wife finds Kestrane provincial.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Lindvaar Years",
                    content: "Before the Revolution, Robeth lived in Lindvaar for three years. They attended salons, drank with bourgeois intellectuals, had affairs with artists' models. Robeth was happy. Sometimes they dream of those cafés, those conversations, that freedom. They have never told anyone how much they miss that life.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Islander Contact",
                    content: "Robeth maintains an unofficial channel with a mid-level Islander diplomat—ostensibly for back-channel negotiations, actually because they were friends before the Revolution. They meet occasionally in neutral territory. If State Security discovered these unauthorized contacts, Robeth would be accused of espionage.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "marshall",
                    targetCharacterName: "Minister Marreth",
                    relationshipType: "ally",
                    description: "Marreth and Robeth understand each other—both cosmopolitans in a revolutionary state. They share books, discuss Concord politics, speak the Thaleport dialect when they're alone. It's the closest thing either has to genuine friendship.",
                    sentiment: 70,
                    historicalOrigin: "The Concord diplomatic circuit"
                )
            ],
            historicalConnections: ["fitzgerald"]
        ))

        // Ambassador to the Commonwealth Islands (index 3)
        characters.append(CharacterTemplate(
            id: "lawrence",
            name: "Velan Larrith",
            title: "Ambassador to the Southern Republics",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "foreignAffairs",
            personality: CharacterPersonality(ambitious: 55, paranoid: 50, ruthless: 40, competent: 70, loyal: 60, corrupt: 35),
            speechPattern: "Speaks with acquired Islander mannerisms from decades abroad. 'Quite so, quite so.' Drinks tea, not coffee. 'The Islander are curious. They hide everything behind politeness.' Loves diplomatic gossip. 'Did you hear about the Lakeland Ambassador's faux pas?' Genuinely enjoys the posting. 'London has excellent tailors.'",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 60,
            backstory: "Born in Port Selveth to an Islander mother and a dockside union man. Ran the docks' liaison with foreign crews before the Opening, then joined the ministry when the Opening made that respectable. Ambassador to the Southern Republics: Karsk's debt, Velmora's station, the returning exiles who come home through Port Velline. Larrith's mother in Port Aubric is the diaspora hook State Security keeps a file on, and the ambassador knows the file exists.",
            ageCategory: "elderly",
            originLocation: "Port Selveth, the Selveth SEZ",
            familyBackground: "A mother from the Commonwealth Islands who went home after the Opening; Larrith visits, and the Islands' service films the visits. Married to a diplomat's daughter who lives in Kestrane; they rarely meet.",
            secrets: [
                CharacterSecretTemplate(
                    title: "Mother in the Commonwealth Islands",
                    content: "Larrith's mother returned to the Commonwealth Islands after the Revolution. Larrith visits secretly, using diplomatic cover. If anyone knew the PSR Ambassador was spending Sunday afternoons with their royalist mother in Surrey, Larrith's career would be over.",
                    tier: "discoverable",
                    category: "family",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "Going Native",
                    content: "Larrith has been in Port Aubric so long they're not sure they're PSR anymore. They prefer Islander customs, Islander food, Islander company. If given the choice, they would stay in the Commonwealth Islands forever. This thought keeps them awake at night—what does it mean to prefer the enemy's country to one's own?",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "roberts",
                    targetCharacterName: "Lusan Robeth",
                    relationshipType: "ally",
                    description: "Fellow cosmopolitans. Robeth understands Larrith's situation better than anyone in Kestrane. They correspond frequently, commiserating about the provincialism of the capital.",
                    sentiment: 65,
                    historicalOrigin: "Foreign Affairs ministry"
                )
            ],
            historicalConnections: []
        ))

        // Ambassador to the Tamaran Federation (index 3)
        characters.append(CharacterTemplate(
            id: "sanchez",
            name: "Orsa Santar",
            title: "Ambassador to the Unaligned Forum",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "foreignAffairs",
            personality: CharacterPersonality(ambitious: 70, paranoid: 45, ruthless: 50, competent: 75, loyal: 50, corrupt: 40),
            speechPattern: "Speaks with measured precision and revolutionary steel beneath. 'The Tamaran liberals are useful, comrade. They believe they can reform our system through dialogue.' Sharp, witty, occasionally cutting. 'Diplomacy is theater. One must know one's lines.' Smokes imported cigarettes. 'A small vice for a servant of the people.'",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Dalmar to a railway family with kin on both sides of the March. Joined the ministry at twenty, drawn by its promise that the Republic could be explained to anyone. Sells Grid kits to the Unaligned: Civic Shield to Karsk, border systems to Marzovia, firewalls to Aurenne, and a contested market in the Tamaran Federation. Knows every buyer's price and every buyer's rights record, and has stopped minding the second.",
            ageCategory: "middle-aged",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "An Interior family with cousins across the Korvath line; Santar's grandmother walked to the ancestral valleys as a child. Never married: 'the Republic is my spouse.' The cousins in Varhal do not know Santar reports on them.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Family Reports",
                    content: "Theresa's cousins in Arcenna are prominent liberals who host salons where the government-in-exile's supporters gather. Theresa reports on these gatherings to Valesk. The cousins trust Theresa. The ambassador tells themselves it's for the greater good. Some nights they wonder if they're betraying their own blood.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Tamaran Dream",
                    content: "Sometimes Theresa imagines staying in the Tamaran Federation. Disappearing into Arcenna's crowds, becoming Tamaran again, forgetting the Revolution and its compromises. The thought is treasonous. Theresa has never told anyone. They never will.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "wallace",
                    targetCharacterName: "Chairman Valesk",
                    relationshipType: "ally",
                    description: "Theresa is one of Valesk's eyes abroad. Theresa reports directly to the Chairman, bypassing Marreth when necessary. Valesk values Theresa; the ambassador is not sure how to feel about that.",
                    sentiment: 55,
                    historicalOrigin: "Intelligence coordination during Rising"
                )
            ],
            historicalConnections: []
        ))

        // Ambassador to the Zimograd (index 3)
        characters.append(CharacterTemplate(
            id: "chambers",
            name: "Aurin Kammesk",
            title: "Ambassador to Zimograd and the Compact",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "foreignAffairs",
            personality: CharacterPersonality(ambitious: 80, paranoid: 70, ruthless: 60, competent: 70, loyal: 45, corrupt: 50),
            speechPattern: "Speaks with careful intensity about our socialist brothers. 'Zimograd is a valuable ally with its own agenda.' Watches Zimograd broadcasts for intelligence purposes. 'Their methods are... different from ours.' High-pressure posting has made them tense. 'Every word I speak could affect the alliance.'",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 45,
            backstory: "Born in Torvesk and trained at the League Cadre Institute in Zimograd in the last years before the League collapsed. Speaks the Northern tongue without an accent. Keeps Zimograd in line: the Compact Technical Exchange, the rare-earth parts, the Grid kit going north, the summit where Zimograd wants the chair. Kammesk has a Zimograd handler, has had one for twenty years, and has reported every meeting to State Security, which is what a handler is for.",
            ageCategory: "middle-aged",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "A Belt Party family; Kammesk's father died in the Year 70 collapse's first winter. Married to a League-trained cadre from Zimograd; their marriage is ideological as much as romantic. No children: Zimograd advised against it.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Zimograd Handler",
                    content: "Kammesk reports to Zimograd intelligence as well as the Ministry of Foreign Affairs. They receive instructions from Zimograd that sometimes conflict with Kestrane's directives. They have always chosen Zimograd. If this became known, Kammesk would be executed for treason—even though they believe they're serving the Revolution's true interests.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Doubts",
                    content: "Living in Zimograd has shown Kammesk the reality of the Zimograd system. The purges, the famines, the terror. Kammesk tells themselves it's necessary—that the PSR system is better, more humane. But the doubts are growing. What if the whole project is rotten? They cannot allow themselves to think this. They think it anyway.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "graham",
                    targetCharacterName: "Tamsen Gravane",
                    relationshipType: "ally",
                    description: "Fellow Zimograd travelers. They trained together before the Revolution, shared the experience of seeing the Zimograd from the inside. Gravane knows about Kammesk' divided loyalties. Kammesk knows Gravane has their own Zimograd connections. Mutual blackmail keeps them close.",
                    sentiment: 55,
                    historicalOrigin: "League Cadre Institute"
                )
            ],
            historicalConnections: ["siege_fitzgerald_city"]
        ))

        // ============================================
        // ECONOMIC PLANNING TRACK (Indices 2-6)
        // ============================================

        // Chairman of Central Plan Office (index 6) - Apex
        characters.append(CharacterTemplate(
            id: "kowalski",
            name: "Vantor Kovarn",
            title: "Director of the Central Plan Office",
            role: "rival",
            positionIndex: 6,
            positionTrack: "economicPlanning",
            personality: CharacterPersonality(ambitious: 80, paranoid: 55, ruthless: 70, competent: 45, loyal: 35, corrupt: 75),
            speechPattern: "Smooth, persuasive, always ready with statistics. 'The production figures speak for themselves, comrade.' Numbers flow effortlessly—many of them inflated. 'We exceeded quota by fourteen percent.' Dismisses criticism with charts. 'The data does not support that conclusion.' Expensive tastes poorly hidden. 'A small cabin in the countryside, nothing extravagant.' Their confidence masks deep insecurity about their actual competence.",
            factionId: "reformists",
            isPatron: false,
            isRival: true,
            startingDisposition: 35,
            backstory: "Born in Dalmar and educated at the Vanguard Institute, where they learned that a plan is a number that other people must meet. Master of the growth tournament: the Central Plan Office sets each region's targets, ranks the first secretaries by their returns, and promotes the ones who deliver. Kovarn knows the returns are padded, because the tournament rewards padding, and knows exactly how much, having designed it.",
            ageCategory: "middle-aged",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "A cooperative family; their father died in a grain-elevator accident in Year 78, and Vantor swore never to work with their hands. Married into a Brekund branch for the connections. One daughter at the Vanguard Institute.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Skimming",
                    content: "Kovarn has been systematically embezzling from the Central Plan Office for years—falsified expense reports, phantom projects, diverted allocations. The amounts are modest individually but significant in aggregate. Kovarn maintains a private account and several properties under false names. Valesk has documentation of everything.",
                    tier: "discoverable",
                    category: "corruption",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Falsified Statistics",
                    content: "The production figures Kovarn reports to the Standing Committee are systematically inflated. Every Five-Year Plan they oversee is built on lies. The real economic situation is far worse than official numbers suggest. If the truth emerged, the entire planning apparatus would be discredited—and Kovarn with it.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["carpenter"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Loveless Marriage",
                    content: "Kovarn married Anna Brekund purely for the Brekund family connections. Anna knows it; Kovarn knows it; they barely speak. Anna takes lovers; Kovarn pretends not to notice. The marriage is a hollow performance maintained for political appearances. Sometimes Kovarn wonders what life might have been with a marriage for love.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Imposter",
                    content: "Deep down, Kovarn knows they are not as competent as the position requires. They rose on charm, political timing, and telling superiors what they wanted to hear. Karpane is the real economist; Kovarn is just the face. The confidence is a performance, and they live in terror of being exposed.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: ["carpenter"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "wallace",
                    targetCharacterName: "Chairman Valesk",
                    relationshipType: "debt",
                    description: "Valesk has evidence of Kovarn's embezzlement. Kovarn knows they are compromised; Valesk knows Kovarn knows. The debt can never be repaid. When Valesk calls in this marker, Kovarn will have no choice but to comply.",
                    sentiment: -30,
                    historicalOrigin: "State Security surveillance"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "carpenter",
                    targetCharacterName: "Teslan Karpane",
                    relationshipType: "professional",
                    description: "Karpane is the brilliant economist who actually makes the numbers work. Kovarn relies on Karpane completely—and resents that dependence. Karpane despises Kovarn's corruption but needs Kovarn's political cover. They are bound together by mutual necessity.",
                    sentiment: 10,
                    historicalOrigin: "Central Plan Office"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "crawford",
                    targetCharacterName: "Kerran Corveth",
                    relationshipType: "rival",
                    description: "Corveth and Kovarn compete for economic influence. Corveth is competent where Kovarn is corrupt; this makes Corveth dangerous. They undermine each other at every opportunity while maintaining the fiction of collegiality.",
                    sentiment: -35,
                    historicalOrigin: "Council of Ministers vs. Central Plan Office"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "thompson",
                    targetCharacterName: "Oren Tolund",
                    relationshipType: "ally",
                    description: "Tolund understands that the numbers must be adjusted. Tolund and Kovarn cover for each other, falsifying reports together. In a world of liars, shared lies create bonds.",
                    sentiment: 40,
                    historicalOrigin: "Central Plan Office"
                )
            ],
            historicalConnections: ["briggs"]
        ))

        // First Deputy Chairman of Central Plan Office (index 5)
        characters.append(CharacterTemplate(
            id: "carpenter",
            name: "Teslan Karpane",
            title: "Minister of Finance",
            role: "neutral",
            positionIndex: 5,
            positionTrack: "economicPlanning",
            personality: CharacterPersonality(ambitious: 55, paranoid: 45, ruthless: 35, competent: 85, loyal: 55, corrupt: 30),
            speechPattern: "Speaks in numbers and projections. 'The input-output tables suggest a bottleneck in steel allocation.' Genuinely brilliant economist—and knows it. 'With respect, Director Kovarn, the math does not work.' Frustrated by political interference in planning. 'Science should guide production, not wishful thinking.' Keeps their head down but cannot help correcting errors.",
            factionId: "reformists",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Kestrane to an economics professor the Year 99 reviews removed. Showed mathematical brilliance from childhood, studied at the Vanguard Institute, and rose through the ministry on the strength of models that worked. Minister of Finance at forty: the state banks, the digital vel, the county debts the depositors' freeze exposed. Knows where the Stability Maintenance money goes, line by line, and has not yet decided whom to tell.",
            ageCategory: "young",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "An academic family; Karpane's father, an economist, died in the Year 99 reviews, officially of heart failure. Married to a fellow economist; they discuss payment data over dinner. One son in the Youth League.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Hidden Reports",
                    content: "Karpane keeps two sets of calculations. The official ones show the Plan succeeding. The real ones show the economy is slowly strangling. Karpane has been documenting the truth for years—a quiet act of treason. If these hidden reports were discovered, the minister would be executed. If they were never discovered, history would never know how badly the system failed.",
                    tier: "discoverable",
                    category: "political",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["kowalski"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "Father's Murder",
                    content: "Karpane knows their father was murdered during the Intellectuals' Purge. They know who gave the order. They have done nothing about it for fifteen years. Sometimes they wonder if their compliance makes them complicit. The pocket watch weighs heavy in their vest.",
                    tier: "narrativeOnly",
                    category: "family",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: "intellectuals_purge"
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "kowalski",
                    targetCharacterName: "Director Kovarn",
                    relationshipType: "grudge",
                    description: "Kovarn is everything Karpane despises—corrupt, incompetent, politically connected. Yet Karpane needs Kovarn's protection. The brilliant economist does the work; the charming politician takes the credit. Both know the arrangement cannot last forever.",
                    sentiment: 15,
                    historicalOrigin: "Central Plan Office"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "erickson",
                    targetCharacterName: "Liesa Erarn",
                    relationshipType: "ally",
                    description: "Erarn is competent and honest—rare qualities. Karpane admires Erarn's practical wisdom about agriculture. They share quiet frustrations about the system's failures. Perhaps the only genuine friendship Karpane has in the Commission.",
                    sentiment: 70,
                    historicalOrigin: "Central Plan Office"
                )
            ],
            historicalConnections: ["intellectuals_purge"]
        ))

        // Deputy Chairman of Central Plan Office (index 4)
        characters.append(CharacterTemplate(
            id: "thompson",
            name: "Oren Tolund",
            title: "Minister of Energy",
            role: "neutral",
            positionIndex: 4,
            positionTrack: "economicPlanning",
            personality: CharacterPersonality(ambitious: 65, paranoid: 50, ruthless: 55, competent: 60, loyal: 50, corrupt: 60),
            speechPattern: "Speaks the language of quotas and allocations. 'Heavy industry gets priority. This is not negotiable.' Former factory manager who learned to play the game. 'The plan is the plan. We adjust reality to match it.' Pragmatic about falsification. 'Everyone adjusts the numbers. This is known.' Drinks with subordinates—calls it 'building relationships.'",
            factionId: "reformists",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in the Cascade towns to a dam crew and raised in the shadow of the third dam. Worked the turbine halls from sixteen, organized the plant's committee, rose through the ministry as the Highlander who understood the Cascade. Minister of Energy: the dams, the coal, the gas from Korvath, the power that lights the Belt and leaves Tolund's valleys dark. The third dam is cracked and the drought releases broke the Orl treaty. Both facts are in the minister's drawer.",
            ageCategory: "middle-aged",
            originLocation: "The Cascade towns, the Teshar Highlands",
            familyBackground: "A dam crew's family; Tolund's father died of lung disease from the tunnels. Married to a schoolteacher; three children. The oldest wants the ministry. Tolund hopes they'll choose something honest.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The First Falsification",
                    content: "During the Purges, Tolund's factory was failing its quota. Rather than face the consequences, they falsified the production reports. When inspectors came, Tolund bribed them with factory supplies. The numbers have been falsified ever since. Everyone does it. This is how the system works. But Tolund remembers when they believed in honest work.",
                    tier: "discoverable",
                    category: "corruption",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["kowalski"],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "Torvesk Nightmares",
                    content: "Tolund still dreams about Torvesk. The street fighting. The Regency soldiers Tolund killed. The revolutionary comrade they left to die when the position was overrun. They tell themselves it was necessary. The dreams suggest otherwise.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: "battle_fitzgerald_city"
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "kowalski",
                    targetCharacterName: "Director Kovarn",
                    relationshipType: "ally",
                    description: "Partners in falsification. Tolund and Kovarn cover for each other, adjust each other's numbers, share the burden of lies. Their alliance is built on mutual complicity—neither can betray the other without destroying themselves.",
                    sentiment: 50,
                    historicalOrigin: "Central Plan Office"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "sullivan",
                    targetCharacterName: "Senna Sulvar",
                    relationshipType: "ally",
                    description: "Sulvar fights for realistic quotas in the Council. Tolund appreciates anyone who tries to make the system less insane. They share drinks and complaints about impossible targets.",
                    sentiment: 60,
                    historicalOrigin: "Economic coordination meetings"
                )
            ],
            historicalConnections: ["battle_fitzgerald_city"]
        ))

        // Department Head of Central Plan Office (index 3)
        characters.append(CharacterTemplate(
            id: "erickson",
            name: "Liesa Erarn",
            title: "Rector of the Vanguard Institute",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "economicPlanning",
            personality: CharacterPersonality(ambitious: 50, paranoid: 35, ruthless: 30, competent: 80, loyal: 65, corrupt: 25),
            speechPattern: "Speaks with quiet authority about agricultural quotas. 'The grain harvest depends on more than plans, comrade. It depends on rain.' Practical rural background shows through educated speech. 'My grandfather was a farmer in the Dalmar Interior. I remember what hunger looks like.' Skeptical of overambitious targets. 'Paper does not feed people.'",
            factionId: "reformists",
            isPatron: false,
            isRival: false,
            startingDisposition: 60,
            backstory: "Born on a cooperative in the Dalmar Interior and brought up on the family's private history of the Hungry Years. Won a place at the Vanguard Institute on merit, one of the few farm daughters to make it, and became its youngest rector. Teaches the cadres their history from the approved textbook and keeps the Dalmar Ledger, the famine's true toll, in a file the Institute does not catalogue. Believes the Republic can be taught; is not sure it can be told.",
            ageCategory: "young",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "A cooperative family of four generations. Erarn's younger brother died in the Year 101 drought, officially of fever. Never married; the work consumes them. Has a cat named Wheat.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Dalmar Ledger",
                    content: "Erarn knows the Dalmar Interior Famine was caused by impossible quotas and forced collectivization. They know thousands died, including their brother. The official history says it never happened. Erarn keeps a private journal documenting the truth. If discovered, it would be treason.",
                    tier: "discoverable",
                    category: "political",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Brother's Grave",
                    content: "Thomas Erarn is buried in an unmarked grave on the family farm. Laura visits every year, on the anniversary. Laura tells Thomas about the work, about the quotas it has managed to reduce, about the famines it has helped prevent. Laura never cries. There's no point anymore.",
                    tier: "narrativeOnly",
                    category: "family",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "carpenter",
                    targetCharacterName: "Teslan Karpane",
                    relationshipType: "ally",
                    description: "The only person in the Commission who shares Erarn's commitment to honest numbers. They protect each other, share information, fight the same quiet battles. Karpane understands Erarn's grief without needing it explained.",
                    sentiment: 75,
                    historicalOrigin: "Central Plan Office"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "armstrong",
                    targetCharacterName: "Natan Armar",
                    relationshipType: "professional",
                    description: "Armar governs the Dalmar Interior Zone where Laura grew up. They negotiate agricultural quotas—Laura fights for realism, Armar fights for the farmers. Mutual respect despite different positions.",
                    sentiment: 55,
                    historicalOrigin: "Agricultural planning coordination"
                )
            ],
            historicalConnections: []
        ))

        // ============================================
        // MILITARY-POLITICAL TRACK (Indices 2-6)
        // ============================================

        // Head of Army Political Department (index 6) - Apex
        characters.append(CharacterTemplate(
            id: "fletcher",
            name: "Haldor Fessane",
            title: "Director, Army Political Department",
            role: "neutral",
            positionIndex: 6,
            positionTrack: "militaryPolitical",
            personality: CharacterPersonality(ambitious: 75, paranoid: 65, ruthless: 70, competent: 65, loyal: 60, corrupt: 40),
            speechPattern: "Speaks with the absolute certainty of a political commissar. 'The army's loyalty is not in question. I ensure it personally.' Tells war stories that always have political morals. 'At the Battle of Torvesk, the commissars held the line when others wavered.' Suspicious of purely military thinking. 'Generals think of tactics. We think of revolutionary purpose.' Commands respect through force of will.",
            factionId: "princelings",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Kestrane to a family of engineers and drawn to the army by ideology rather than hardship. Rose as a political officer, then as the man who ran political work in the garrisons through the Tranquility Program and the Red Pass Spring. Director of the Army Political Department: the commissars, the study drives, the loyalty files on every commander. A Red Family by marriage, and the army's conscience in the sense that Fessane keeps its records.",
            ageCategory: "middle-aged",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A comfortable Kestrane family with no revolutionary credentials; Fessane invented a working-class past early in their career, and the lie has held. Married to Mirel Brekund; three children in Party posts. The eldest serves under Fessane.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Stavrane Betrayal",
                    content: "Fessane denounced General Stavrane during the Purges, providing testimony that helped convict their former commander. Stavrane had trusted Fessane; they had fought together at Torvesk. Fessane told themselves it was necessary—that Stavrane was too popular, too independent. Sometimes they dream of Stavrane's face at the trial, the look of betrayal when Fessane took the stand.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["carter", "wallace"],
                    historicalEventId: "trial_of_thirty_six"
                ),
                CharacterSecretTemplate(
                    title: "The False Background",
                    content: "Fessane claims working-class origins. In truth, their father was a railroad supervisor, their mother a teacher. The family had a piano. Fessane invented poverty to fit the revolutionary narrative. If the lie were exposed, their entire career would be called into question.",
                    tier: "discoverable",
                    category: "political",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "carter",
                    targetCharacterName: "Arvel Ozvane",
                    relationshipType: "warComrade",
                    description: "They fought together under Stavrane. Both survived by betraying the General. Neither speaks of it, but the shared guilt binds them. Ozvane respects Fessane's political skills; Fessane respects Ozvane's military credibility.",
                    sentiment: 55,
                    historicalOrigin: "Battle of Torvesk"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "bellows",
                    targetCharacterName: "General Bellesk",
                    relationshipType: "mentor",
                    description: "Fessane brought Bellesk up through the ranks, seeing in Bellesk a younger version of themselves. Bellesk is loyal, capable, and ambitious—but not too ambitious. The perfect subordinate.",
                    sentiment: 70,
                    historicalOrigin: "Political Directorate hierarchy"
                )
            ],
            historicalConnections: ["battle_fitzgerald_city", "trial_of_thirty_six", "briggs"]
        ))

        // First Deputy Head of Army Political Department (index 5)
        characters.append(CharacterTemplate(
            id: "bellows",
            name: "Dovan Bellesk",
            title: "Commander, Capital Garrison",
            role: "neutral",
            positionIndex: 5,
            positionTrack: "militaryPolitical",
            personality: CharacterPersonality(ambitious: 70, paranoid: 55, ruthless: 60, competent: 70, loyal: 65, corrupt: 35),
            speechPattern: "Speaks with parade-ground precision. 'The political education of the troops proceeds on schedule.' Coordinates between military and party with practiced ease. 'The generals understand the chain of command. So do I.' Professional soldier who learned politics. 'Ideology is another weapon in our arsenal.' Loyal to the system that promoted them.",
            factionId: "princelings",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Torvesk to a fab technician and the Republic's memory of them. Joined the army at seventeen and came of age in the long peace of the Survival years. Commanded the cordon at Founders' Square in Year 99 under Ozvane: nine days of holding the line, one night of closing it. Commander of the Capital Garrison now. The garrison fires when ordered. Whether it will fire on the square again is a question Bellesk has answered once and would rather not again.",
            ageCategory: "middle-aged",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "A martyr family: Bellesk's father died in the Teshar Decimation commemorations of Year 70. Their mother remarried a Party official; Bellesk never forgave it. Married to a colonel's daughter; two children in the League. Orderly, like everything else.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Massacre Witness",
                    content: "Bellesk watched Regency soldiers shoot their father at the Teshar Decimation. Bellesk was twelve. They remember every detail—the sound, the smoke, their father's face. That memory drives them still. They joined the Revolution for revenge as much as justice. The revenge is never quite enough.",
                    tier: "narrativeOnly",
                    category: "family",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: "highland_massacre"
                ),
                CharacterSecretTemplate(
                    title: "The Mother's Betrayal",
                    content: "Bellesk's mother remarried within a year of their father's death—to a Party official who helped secure a better apartment. Bellesk sees this as a betrayal of their father's memory. They have not spoken to their mother in twenty years. Bellesk's wife doesn't know the mother is still alive.",
                    tier: "discoverable",
                    category: "family",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "fletcher",
                    targetCharacterName: "General Fessane",
                    relationshipType: "mentor",
                    description: "Fessane is Bellesk's patron, model, ceiling. Bellesk is grateful and patient. When Fessane retires, Bellesk will take Fessane's place. Until then, they serve loyally.",
                    sentiment: 75,
                    historicalOrigin: "Political Directorate mentorship"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "spencer",
                    targetCharacterName: "Major Spaneth",
                    relationshipType: "mentor",
                    description: "Bellesk sees something of their younger self in Spaneth—the idealism, the genuine belief. Spaneth is being groomed as Fessane groomed Bellesk. The cycle continues.",
                    sentiment: 65,
                    historicalOrigin: "Political Directorate hierarchy"
                )
            ],
            historicalConnections: ["highland_massacre"]
        ))

        // Deputy Head of Army Political Department (index 4)
        characters.append(CharacterTemplate(
            id: "orlando",
            name: "Ostrel Orvar",
            title: "Chair, Defense Industry Commission",
            role: "neutral",
            positionIndex: 4,
            positionTrack: "militaryPolitical",
            personality: CharacterPersonality(ambitious: 60, paranoid: 60, ruthless: 55, competent: 60, loyal: 70, corrupt: 30),
            speechPattern: "Speaks with careful deference to both political and military superiors. 'The General's tactical wisdom complements Party guidance.' Navigates between two worlds. 'I wear two stars—one from the army, one from the Party.' Genuinely believes in the mission. 'The soldiers trust us to tell them why they fight.'",
            factionId: "princelings",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Dalmar to a family that ran a small workshop until the state absorbed it. Served as a translator attached to the Border Guard, then rose through the defense firms as the man who could sell a system. Chair of the Defense Industry Commission: the Red Families' surveillance integrators, the drone lines, the kit the Unaligned buy. Every camera on every lamppost passed through a contract Orvar signed, and so did the commissions.",
            ageCategory: "young",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "An Interior family that spoke the old dialect at home. Their father's workshop was folded into a state firm in the Survival years; the father died shortly after. Married to a schoolteacher; three children.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Father's Store",
                    content: "Orvar's father ran a grocery store that was folded into the conglomerates after the Revolution. The old man died within a year—of a broken heart, Orvar believes. They joined the Party that destroyed their father's life's work. Sometimes they wonder if their father would understand.",
                    tier: "narrativeOnly",
                    category: "family",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Marzen Letters",
                    content: "Orvar's mother still writes to a sister in Marzen, by paper, through a cousin who crosses the Highlands. Orvar carries the letters past the scanners personally; the finance layer never sees a stamp. State Security probably knows. So far, they've chosen not to act.",
                    tier: "discoverable",
                    category: "family",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["wallace"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "bellows",
                    targetCharacterName: "General Bellesk",
                    relationshipType: "professional",
                    description: "Bellesk holds the higher rank; Orvar accepts this without resentment. Orvar does the job, supports their superiors, and causes no trouble. Bellesk barely notices—which suits Orvar perfectly.",
                    sentiment: 50,
                    historicalOrigin: "Political Directorate hierarchy"
                )
            ],
            historicalConnections: []
        ))

        // Divisional Political Officer (index 3)
        characters.append(CharacterTemplate(
            id: "spencer",
            name: "Sevrin Spaneth",
            title: "Chief of the Joint Staff",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "militaryPolitical",
            personality: CharacterPersonality(ambitious: 65, paranoid: 45, ruthless: 45, competent: 65, loyal: 70, corrupt: 25),
            speechPattern: "Speaks with the enthusiasm of a true believer who works with troops. 'The soldiers are good material, comrade. They respond to proper education.' Young, energetic, idealistic. 'I tell them stories of the Second Revolution—their eyes light up.' Believes the system can be improved. 'We must earn their loyalty, not demand it.' Still has mud on their boots.",
            factionId: "princelings",
            isPatron: false,
            isRival: false,
            startingDisposition: 60,
            backstory: "Born in Port Selveth after the Opening, a child of the Republic who never knew the Old Bloc. Grew up on the Frontier War and Youth League camps, joined the army at eighteen and rose on war games against Korvath that Spaneth keeps winning. Chief of the Joint Staff at forty-one, the youngest since the Frontier War. Their plans for the March are good. Their plans for the square do not exist, which is the point.",
            ageCategory: "very young",
            originLocation: "Port Selveth, the Selveth SEZ",
            familyBackground: "A Party family of the Opening generation. Father in the Ministry of Culture; mother teaches at a Party school. Married to a childhood sweetheart; expecting their first child. Spaneth has never known hunger or fear of the state.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Meridian Girl",
                    content: "On an exchange posting to Solenta, Spaneth had a brief relationship with a Meridian journalist. The journalist now covers the March for the Solenta papers and has Spaneth's number. Spaneth has not answered it. They don't know if the journalist is alive or dead. They have never told their wife. They still dream about the journalist sometimes.",
                    tier: "discoverable",
                    category: "weakness",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Doubt",
                    content: "Spaneth genuinely believes in the Revolution. But they're starting to notice things—the gap between rhetoric and reality, the fear in people's eyes when State Security is mentioned, the veterans who don't share that optimism. Spaneth pushes these doubts down. A commissar cannot doubt. But they keep surfacing.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "bellows",
                    targetCharacterName: "General Bellesk",
                    relationshipType: "mentor",
                    description: "Bellesk is grooming Spaneth for higher positions. Spaneth is grateful, loyal, eager to learn. In Bellesk they see what they hope to become—principled, effective, respected.",
                    sentiment: 75,
                    historicalOrigin: "Political Directorate mentorship"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "carter",
                    targetCharacterName: "Arvel Ozvane",
                    relationshipType: "ally",
                    description: "Ozvane sees something of their younger self in Spaneth—the genuine belief, the willingness to serve. Ozvane is protective of the young man, perhaps because they remember when they were that idealistic.",
                    sentiment: 60,
                    historicalOrigin: "Military-political relations"
                )
            ],
            historicalConnections: []
        ))

        // ============================================
        // REGIONAL TRACK (Indices 2-4)
        // ============================================

        // Zone Governor - Northeast (index 4)
        characters.append(CharacterTemplate(
            id: "sheridan",
            name: "Jaskel Sheresk",
            title: "First Secretary, Torvesk Belt Committee",
            role: "neutral",
            positionIndex: 4,
            positionTrack: "regional",
            personality: CharacterPersonality(ambitious: 55, paranoid: 40, ruthless: 45, competent: 65, loyal: 60, corrupt: 45),
            speechPattern: "Speaks with the measured patience of someone far from the capital. 'Kestrane does not understand our situation here.' Protective of the zone. 'The Northeast workers have their own character.' Practical concerns dominate. 'The manufacturing quotas are unrealistic for our conditions.' Enjoys their relative autonomy. 'Out here, I am the Party.'",
            factionId: "regional",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Torvesk to the dormitories. Organized the fab committees in the Digital Turn, rose as the Belt's man, and became its first secretary in Year 97. The deposit freeze of Year 98 happened on their watch: county cadres had lent the cooperatives' deposits to their own developers, and the depositors who set out for Kestrane became the Red Pass Spring. Five officials were punished. Sheresk was not one of them, and the Belt remembers.",
            ageCategory: "middle-aged",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "A Belt family; their father died in a fab accident in Year 90. Their mother still keeps a lineage shrine, which Sheresk pretends not to know. Married to a former line worker; four children placed across the zone. The family is their power base.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Sunday Mass",
                    content: "Sheresk's mother attends shrine-keeping Mass every Sunday. The church is technically illegal. The local State Security knows and looks the other way—Sheresk arranged it. If that protection of the church became widely known, Sheresk could be accused of harboring counter-revolutionary religious elements.",
                    tier: "discoverable",
                    category: "family",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Quota Adjustments",
                    content: "Sheresk quietly adjusts production quotas to be more realistic before they reach factory floors. They report the official numbers to Kestrane while managing actual production at sustainable levels. This systematic falsification keeps their zone functioning—and would destroy Sheresk if discovered.",
                    tier: "discoverable",
                    category: "corruption",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "bodine",
                    targetCharacterName: "Samel Bodeth",
                    relationshipType: "ally",
                    description: "Fellow regional governors who understand each other's challenges. They share information, coordinate production, and occasionally cover for each other's quota adjustments. Regional solidarity against Kestrane's unrealistic demands.",
                    sentiment: 65,
                    historicalOrigin: "Regional governors' meetings"
                )
            ],
            historicalConnections: ["boston_strike"]
        ))

        // Zone Governor - Plains (index 4)
        characters.append(CharacterTemplate(
            id: "armstrong",
            name: "Natan Armar",
            title: "First Secretary, Dalmar Interior Committee",
            role: "neutral",
            positionIndex: 4,
            positionTrack: "regional",
            personality: CharacterPersonality(ambitious: 70, paranoid: 55, ruthless: 50, competent: 70, loyal: 45, corrupt: 55),
            speechPattern: "Speaks with careful balance between local and central loyalties. 'We are farmers and citizens of the Republic both. This is not a contradiction.' Navigates rural politics with skill. 'The agri-conglomerate program brings many changes. We must... adapt.' Ambitious for their people and themselves. 'The Plains will be the breadbasket of the Republic. And I will deliver it.' Hospitality masks calculation.",
            factionId: "regional",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born on an Interior farm that their grandfather kept through collectivization by cooperating early. First Secretary of the Dalmar Interior since Year 99: the conglomerates, the land deals that fold the family plots into them, the petitioners its stations turn back. Armar's grain returns win the growth tournament most years, because the counties pad them and Armar lets them. The Interior's wardens are village clerks with Armar's quotas.",
            ageCategory: "middle-aged",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "Four generations of Interior farmers who kept the land by cooperating with every campaign. Married to a childhood sweetheart; six children working the conglomerates in various capacities. The Armar name still means something in the Interior.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Hoarder Denunciations",
                    content: "During the Great Collectivization, Armar survived by denouncing their neighbors as 'kulaks'—class enemies hoarding grain. Some of those families were sent to camps. Some died there. Armar tells themselves there was no choice. Every harvest season, Armar remembers their faces.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "The Hidden Harvests",
                    content: "Armar runs a systematic underreporting scheme across the Dalmar Interior. Farmers report lower yields than actual; the surplus is distributed quietly to prevent the famines that impossible quotas would cause. It's technically theft from the state. It's also why people don't starve.",
                    tier: "discoverable",
                    category: "corruption",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["erickson"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "erickson",
                    targetCharacterName: "Liesa Erarn",
                    relationshipType: "professional",
                    description: "Erarn negotiates agricultural quotas for the Central Plan Office; Armar fights for the Interior's farmers. They respect each other—both understand what impossible quotas mean. They've developed an unspoken understanding about what numbers are reported versus what's realistic.",
                    sentiment: 55,
                    historicalOrigin: "Agricultural planning negotiations"
                )
            ],
            historicalConnections: []
        ))

        // Zone Secretary (index 3)
        characters.append(CharacterTemplate(
            id: "lincoln",
            name: "Andrik Linvar",
            title: "Chair, Federation of Labour",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "regional",
            personality: CharacterPersonality(ambitious: 75, paranoid: 50, ruthless: 55, competent: 60, loyal: 55, corrupt: 60),
            speechPattern: "Speaks with the hunger of someone trying to get back to the capital. 'This zone assignment is temporary. I have proven myself.' Constantly references their connections in Kestrane. 'When I spoke to Comrade Morvesk last month...' Works hard to exceed quotas. 'The Center will notice us.' Treats the zone as a stepping stone—and everyone knows it.",
            factionId: "regional",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Dalmar to a Central Committee member's household and raised in the capital's political hothouse. Rose through the Youth League on connections and a real talent for administration. Chair of the Federation of Labour, which now includes the platform workers: the couriers, the drivers, the dormitory lines. Speaks for the couriers until told to stop, and has been told twice. Their pay algorithms sit on Linvar's desk; so does the list of who struck in Year 99.",
            ageCategory: "young",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "Party nobility of a minor kind: their father sat on the Central Committee in the Survival years and died of the stress of staying on it. Married to a minister's daughter; no children. Linvar's wife hates the Belt and says so.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Courier Lists",
                    content: "Linvar keeps the list of every courier who struck in Year 99, by name and app account, and has never handed it to Public Security. Linvar uses it both ways: to protect the couriers from the visits, and to remind their leaders who could end that protection with one upload.",
                    tier: "discoverable",
                    category: "political",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "Father's Purge Complicity",
                    content: "Linvar's father survived the Purges by denouncing colleagues. The father died of a heart attack after the Purges, but not before telling their son how they survived. Linvar has never told anyone this family history. It shaped Linvar's understanding of how power works.",
                    tier: "narrativeOnly",
                    category: "family",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: "purge"
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "patterson",
                    targetCharacterName: "Ilka Morvesk",
                    relationshipType: "ally",
                    description: "Linvar cultivates Morvesk as a connection to the capital. Morvesk finds Linvar useful for managing the South; Linvar hopes Morvesk will bring them back to Kestrane. A transactional relationship disguised as mentorship.",
                    sentiment: 60,
                    historicalOrigin: "Youth League networks"
                )
            ],
            historicalConnections: []
        ))

        // Zone Secretary - Industrial (index 3)
        characters.append(CharacterTemplate(
            id: "bodine",
            name: "Samel Bodeth",
            title: "First Secretary, Selveth SEZ Committee",
            role: "neutral",
            positionIndex: 3,
            positionTrack: "regional",
            personality: CharacterPersonality(ambitious: 50, paranoid: 35, ruthless: 40, competent: 75, loyal: 65, corrupt: 35),
            speechPattern: "Speaks with the pride of someone who runs a showcase industrial region. 'The steel we produce built this Republic.' Knows every factory manager by name. 'Comrade Petresk at Furnace Three has exceeded quota again.' More interested in production than politics. 'Let Kestrane play their games. We make steel.' Hands like a worker despite years behind a desk.",
            factionId: "regional",
            isPatron: false,
            isRival: false,
            startingDisposition: 60,
            backstory: "Born in Port Selveth to the docks and the Opening. Started on the assembly line at sixteen, ran a terminal at thirty, and became the zone's boss in Year 96. First Secretary of the richest region in the Republic: the platform firms, the export parks, the container port. Accounts in Port Aubric, which the Commonwealth Islands can freeze whenever a rights report names Bodeth. The Reform Circle meets in Bodeth's city, and so do the firms' lawyers.",
            ageCategory: "middle-aged",
            originLocation: "Port Selveth, the Selveth SEZ",
            familyBackground: "A coastal working family; Bodeth's father died on the docks in the Opening's first winter. Married to a port nurse; five children, all placed in the zone's firms. The Bodeth family runs the coast; it is what they do.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Zimograd Weapons",
                    content: "During the Siege of Torvesk, Bodeth helped distribute Zimograd weapons to the workers' militia. Bodeth saw crates with Cyrillic writing, met men who spoke Northern. The official history says the Revolution was purely indigenous. Bodeth knows otherwise—and knows that saying so would be dangerous.",
                    tier: "discoverable",
                    category: "political",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: "siege_fitzgerald_city"
                ),
                CharacterSecretTemplate(
                    title: "The Simple Faith",
                    content: "Bodeth believes the Revolution was good. Not complicated-believes, not with reservations—genuinely believes that socialism freed their people from industrial tyranny. This simple faith sustains them. They don't see the system's failures because they don't want to. Their wife worries this blindness will get Bodeth killed.",
                    tier: "narrativeOnly",
                    category: "weakness",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "sheridan",
                    targetCharacterName: "Jaskel Sheresk",
                    relationshipType: "ally",
                    description: "Fellow regional governors, both focused on making their zones work. They share a contempt for Kestrane's political games and a commitment to keeping their workers fed and their factories running. Industrial solidarity.",
                    sentiment: 70,
                    historicalOrigin: "Regional governors' coordination"
                ),
                CharacterRelationshipTemplate(
                    targetCharacterId: "thompson",
                    targetCharacterName: "Oren Tolund",
                    relationshipType: "professional",
                    description: "Tolund comes from Bodeth's territory—they knew each other from the river steel mills. Bodeth respects Tolund's rise while being privately disappointed at how political Tolund has become.",
                    sentiment: 50,
                    historicalOrigin: "Torvesk Belt industrial network"
                )
            ],
            historicalConnections: ["siege_fitzgerald_city", "battle_fitzgerald_city"]
        ))

        // ============================================
        // ADDITIONAL KEY FIGURES (Various positions)
        // ============================================

        // Senior Investigator - Security (index 2)
        characters.append(CharacterTemplate(
            id: "peterson",
            name: "Pavo Petresk",
            title: "Senior Investigator, State Security Commission",
            role: "subordinate",
            positionIndex: 2,
            positionTrack: "securityServices",
            personality: CharacterPersonality(ambitious: 70, paranoid: 60, ruthless: 65, competent: 55, loyal: 50, corrupt: 40),
            speechPattern: "Speaks with the eager intensity of someone proving themselves. 'I have been reviewing the file, Comrade. There are inconsistencies.' Takes notes constantly. 'May I ask a few questions?' Young, ambitious, potentially dangerous. 'Everyone has a past, Comrade. Everyone.' Wants to impress their superiors—any superior.",
            factionId: "old_guard",
            isPatron: false,
            isRival: false,
            startingDisposition: 50,
            backstory: "Born in Torvesk to two State Security clerks and raised on stories of double-dealers lurking everywhere. Joined the Commission straight from the Youth League and found their gift: they build cases from flags. A lineage lamp, a call across the border, a phone switched off, and they can write the story the file needs. The perfect product of the Grid, and the Commission's most promising investigator, which is the same thing.",
            ageCategory: "very young",
            originLocation: "Torvesk, the Torvesk Belt",
            familyBackground: "A lower Party family: their parents are State Security clerks, loyal and unimportant. Only child, doted on. Never experienced hardship, never questioned the system. Unmarried; lives near the Commission.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Manufactured Case",
                    content: "Petresk's first major case was a fabrication. They found insufficient evidence against the target, so they manufactured some—a forged document, a false witness statement. The target was sent to a labor camp. Petresk got promoted. They tell themselves the man was probably guilty of something. The doubt never quite goes away.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: ["strickland"],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "strickland",
                    targetCharacterName: "Minister Strellar",
                    relationshipType: "mentor",
                    description: "Strellar sees a younger version of themselves in Petresk—the eagerness, the willingness to do what's necessary. Petresk admires Strellar's efficiency. Neither realizes this is not a compliment.",
                    sentiment: 65,
                    historicalOrigin: "State Security training"
                )
            ],
            historicalConnections: []
        ))

        // Embassy Counselor (index 2)
        characters.append(CharacterTemplate(
            id: "walsh",
            name: "Teo Walvane",
            title: "Director, Network & Broadcasting Administration",
            role: "subordinate",
            positionIndex: 2,
            positionTrack: "foreignAffairs",
            personality: CharacterPersonality(ambitious: 60, paranoid: 55, ruthless: 35, competent: 70, loyal: 55, corrupt: 35),
            speechPattern: "Speaks with the careful enthusiasm of a junior diplomat. 'The Velmorans are most receptive to cultural exchange.' Reports everything to multiple masters. 'I thought the Ministry would want to know...' Caught between diplomatic service and security obligations. 'Some of my colleagues have... additional duties.' Wants a proper ambassadorship.",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Kestrane to a teacher and an organizer. A diplomat first, posted to Solenta, where they learned how a free press works and married into one. Came home to run the Network & Broadcasting Administration: the firewall, the platforms' standing access, the keyword lists, the censor's daily directives. The chief censor who has read the other side's newspapers and knows which of their stories are true.",
            ageCategory: "young",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A middle Party family; their father teaches at a Party school, their mother runs a neighborhood committee. Married to a Meridian woman, a love match that causes endless security headaches. Two children, one born in Solenta.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Meridian Wife",
                    content: "Walvane married a Meridian woman, Marie, while posted in Solenta. State Security approved it—useful for cover—but the relationship is real. Their children are half-Meridian. If tensions with the Meridian Republic escalate, their family becomes a liability. Walvane would choose them over the Republic. Walvane has never admitted this, even to themselves.",
                    tier: "discoverable",
                    category: "family",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "marshall",
                    targetCharacterName: "Minister Marreth",
                    relationshipType: "professional",
                    description: "Walvane reports to Marreth's ministry but rarely interacts directly with the Secretary. Walvane hopes Marreth notices Walvane's competence. So far, Walvane is just another name in the cable traffic.",
                    sentiment: 55,
                    historicalOrigin: "Ministry hierarchy"
                )
            ],
            historicalConnections: []
        ))

        // Senior Economist (index 2)
        characters.append(CharacterTemplate(
            id: "sutton",
            name: "Ivel Suttar",
            title: "Senior Economist, Central Plan Office",
            role: "subordinate",
            positionIndex: 2,
            positionTrack: "economicPlanning",
            personality: CharacterPersonality(ambitious: 45, paranoid: 30, ruthless: 25, competent: 85, loyal: 60, corrupt: 20),
            speechPattern: "Speaks in pure mathematics when excited. 'The coefficients suggest a seventeen percent inefficiency in allocation...' Genuinely loves economic modeling. 'The elegant solution is often the correct one.' Frustrated by political interference. 'The numbers do not lie, comrade. People lie.' Keeps an abacus on the desk despite having a calculator.",
            factionId: "reformists",
            isPatron: false,
            isRival: false,
            startingDisposition: 60,
            backstory: "Born in Dalmar to a statistics professor who was quietly removed for 'methodological deviation' and inherited their father's love of numbers. Learned to hide it behind the approved language. Senior economist at the Central Plan Office, where Suttar keeps the one set of figures nobody pads: the true statistics, reconstructed from payment data and satellite counts of the harvest. Nobody has asked for them. Suttar expects someone will.",
            ageCategory: "very young",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "An academic family; their father was removed from the Vanguard Institute in the Year 99 reviews and now works as a clerk. Suttar supports their parents on an economist's salary. Unmarried; finds data more tractable than people. Has a cat.",
            secrets: [
                CharacterSecretTemplate(
                    title: "Father's Purge",
                    content: "Suttar's father was purged from the university for teaching 'bourgeois economics.' The professor was lucky—just fired, not arrested. Suttar never mentions their father at work. The connection could taint their career. Suttar visits on weekends; they discuss mathematics together, pretending nothing is wrong.",
                    tier: "discoverable",
                    category: "family",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: "intellectuals_purge"
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "carpenter",
                    targetCharacterName: "Teslan Karpane",
                    relationshipType: "mentor",
                    description: "Karpane is one of the few people who understands Suttar's work. They speak the same mathematical language. Suttar admires Karpane's brilliance and envies Karpane's position. Karpane sees Suttar as a potential ally in the fight for rational planning.",
                    sentiment: 70,
                    historicalOrigin: "Central Plan Office"
                )
            ],
            historicalConnections: ["intellectuals_purge"]
        ))

        // Regimental Political Officer (index 2)
        characters.append(CharacterTemplate(
            id: "kowalczyk",
            name: "Edvan Zorvar",
            title: "Regimental Political Officer",
            role: "subordinate",
            positionIndex: 2,
            positionTrack: "militaryPolitical",
            personality: CharacterPersonality(ambitious: 55, paranoid: 40, ruthless: 40, competent: 60, loyal: 75, corrupt: 25),
            speechPattern: "Speaks with the conviction of someone who lives with soldiers. 'The men need to understand why they serve.' Bridges the gap between officers and troops. 'I drink with privates and dine with colonels.' Genuinely cares about morale. 'A soldier who believes will fight harder than one who merely obeys.' Carries a well-worn copy of Revolutionary writings.",
            factionId: "princelings",
            isPatron: false,
            isRival: false,
            startingDisposition: 60,
            backstory: "Born in Dalmar to a railway family and the Republic's memory of the Decimation. Joined the army at eighteen and became a political officer because they could talk to a regiment. Serves in the March garrisons, where the Tranquility Program's checkpoints are manned by Zorvar's soldiers and the Varesh who pass through them are, under Zorvar's regulations, people. The Army Political Department rates the officer highly. The Varesh rate Zorvar better.",
            ageCategory: "very young",
            originLocation: "Dalmar, the Dalmar Interior",
            familyBackground: "A large Interior family: five siblings scattered across the Republic, one a county secretary, another a courier, three sisters married to workers and soldiers. Married to a school sweetheart; three young children who wait anxiously when Zorvar deploys.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Friendly Fire",
                    content: "During the Frontier War, Zorvar's unit came under artillery fire. They returned fire—at what turned out to be another PSR unit in the confusion of battle. Zorvar's report blamed Meridian infiltrators for the miscommunication. The truth would have ended careers, possibly lives. Zorvar still wonders if they should have told the truth.",
                    tier: "discoverable",
                    category: "crime",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "spencer",
                    targetCharacterName: "Major Spaneth",
                    relationshipType: "ally",
                    description: "Spaneth is what Zorvar hopes to become—a commissar who genuinely believes and genuinely cares. They share the same idealism, the same frustration with cynics. Working together restores Zorvar's faith in the system.",
                    sentiment: 70,
                    historicalOrigin: "Political Directorate assignments"
                )
            ],
            historicalConnections: ["highland_massacre"]
        ))

        // Instructor of Central Committee (index 2)
        characters.append(CharacterTemplate(
            id: "kennedy",
            name: "Kenric Nedane",
            title: "Editor of the Party Daily",
            role: "subordinate",
            positionIndex: 2,
            positionTrack: "partyApparatus",
            personality: CharacterPersonality(ambitious: 65, paranoid: 50, ruthless: 45, competent: 65, loyal: 60, corrupt: 30),
            speechPattern: "Speaks with the authority of someone who knows where the bodies are buried—metaphorically. 'I have visited forty-seven zone committees this year.' Extensive knowledge of local cadres. 'Comrade Irveth in the Southern Zone has potential. Comrade Parkesk does not.' Eyes and ears of the Central Committee. 'The zones cannot hide from us.'",
            factionId: "youth_league",
            isPatron: false,
            isRival: false,
            startingDisposition: 55,
            backstory: "Born in Kestrane to a district boss who taught Nedane who was up, who was down, and who owed whom. Rose through the Youth League by being useful, then through the Party Daily by being readable. Editor since Year 101: the organ of the Central Committee, the headline every feed carries by noon, the flood of stories that buries a rumor. Floods the feeds better than they argue, and knows the difference.",
            ageCategory: "young",
            originLocation: "Kestrane, the Capital District",
            familyBackground: "A political family of the Opening generation; Nedane's father ran a district committee and switched to the technocrats early, from conviction or calculation. Married briefly; divorced over the travel. No children. The Daily is their family now.",
            secrets: [
                CharacterSecretTemplate(
                    title: "The Files",
                    content: "Nedane keeps private files on everyone they evaluate—not the official reports, but personal observations, rumors, suspicions. Who's drinking too much, who's sleeping with whom, who has debts. Nedane has been building this collection for years. It's their insurance policy. If discovered, it would look like they're building a parallel intelligence service—which, in a way, they are.",
                    tier: "discoverable",
                    category: "political",
                    canBeUsedAsLeverage: true,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                ),
                CharacterSecretTemplate(
                    title: "Father's Opportunism",
                    content: "Nedane's father switched from the old city bosses to the Revolution upon seeing which way the wind was blowing. The family prospered; others who made the wrong choice did not. Nedane never talks about their father's past. But they wonder sometimes if political flexibility is inherited—and if it's a virtue or a vice.",
                    tier: "narrativeOnly",
                    category: "family",
                    canBeUsedAsLeverage: false,
                    associatedCharacterIds: [],
                    historicalEventId: nil
                )
            ],
            relationships: [
                CharacterRelationshipTemplate(
                    targetCharacterId: "patterson",
                    targetCharacterName: "Ilka Morvesk",
                    relationshipType: "professional",
                    description: "Nedane reports to Morvesk through the Central Committee apparatus. Morvesk values Nedane's detailed knowledge of zone-level cadres; Nedane hopes to leverage this into a more prominent position. A transactional relationship that serves both parties.",
                    sentiment: 55,
                    historicalOrigin: "Central Committee work"
                )
            ],
            historicalConnections: []
        ))

        return characters
    }
}
