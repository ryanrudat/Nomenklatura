//
//  ForeignCountry.swift
//  Nomenklatura
//
//  Foreign nations for diplomacy, trade, and international events.
//  The world is Year 104's: twelve fictional countries in four blocs (§1.3).
//  Static metadata and prose live in WorldCast; the seeds below are the
//  fields the engine reads.
//

import Foundation
import SwiftData

// MARK: - Political Bloc

enum PoliticalBloc: String, Codable, CaseIterable {
    case socialist      // The Fraternal Compact: one-party allies and clients
    case capitalist     // The Concord: liberal democracies
    case nonAligned     // The Unaligned: swing states
    case rival          // The Rival Power: the nationalist great power on the border

    var displayName: String {
        switch self {
        case .socialist: return "the Fraternal Compact"
        case .capitalist: return "the Concord"
        case .nonAligned: return "the Unaligned"
        case .rival: return "the Rival Power"
        }
    }

    var description: String {
        switch self {
        case .socialist:
            return "One-party states allied to us since the Old Bloc fell. They buy our systems and loans, and watch for weakness."
        case .capitalist:
            return "Liberal democracies that hold the advanced components and the reserve currency. They sanction, shelter exiles, and keep trading."
        case .nonAligned:
            return "Swing states that sell to every side: resources, World Assembly votes, markets for surveillance systems."
        case .rival:
            return "A nationalist great power on our border: energy partner, component customer, and an army across the line."
        }
    }

    var color: String {
        switch self {
        case .socialist: return "red"
        case .capitalist: return "blue"
        case .nonAligned: return "green"
        case .rival: return "orange"
        }
    }
}

// MARK: - Government Type

enum GovernmentType: String, Codable, CaseIterable {
    case communistState         // Single-party communist
    case socialistRepublic      // Socialist with some pluralism
    case liberalDemocracy       // Concord-style democracy
    case constitutionalMonarchy // Monarch + parliament
    case authoritarianRepublic  // Nominal republic, actual dictatorship
    case militaryJunta          // Military rule
    case theocracy              // Religious rule
    case absoluteMonarchy       // Traditional monarchy

    var displayName: String {
        switch self {
        case .communistState: return "Communist State"
        case .socialistRepublic: return "Socialist Republic"
        case .liberalDemocracy: return "Liberal Democracy"
        case .constitutionalMonarchy: return "Constitutional Monarchy"
        case .authoritarianRepublic: return "Authoritarian Republic"
        case .militaryJunta: return "Military Junta"
        case .theocracy: return "Theocracy"
        case .absoluteMonarchy: return "Absolute Monarchy"
        }
    }
}

// MARK: - Diplomatic Status

enum DiplomaticStatus: String, Codable, CaseIterable {
    case allied             // Formal alliance
    case friendly           // Good relations
    case neutral            // Normal diplomatic relations
    case strained           // Tensions exist
    case hostile            // Near-conflict
    case atWar              // Active military conflict
    case noRelations        // No diplomatic recognition

    var displayName: String {
        switch self {
        case .allied: return "Allied"
        case .friendly: return "Friendly"
        case .neutral: return "Neutral"
        case .strained: return "Strained"
        case .hostile: return "Hostile"
        case .atWar: return "At War"
        case .noRelations: return "No Relations"
        }
    }

    var relationshipModifier: Int {
        switch self {
        case .allied: return 30
        case .friendly: return 15
        case .neutral: return 0
        case .strained: return -15
        case .hostile: return -30
        case .atWar: return -50
        case .noRelations: return -20
        }
    }
}

// MARK: - Treaty Type

enum TreatyType: String, Codable, CaseIterable {
    case mutualDefense      // Military alliance
    case tradeAgreement     // Economic cooperation
    case aidPackage         // One-way assistance
    case nonAggression      // Peace guarantee
    case culturalExchange   // Soft diplomacy
    case nuclearSharing     // Nuclear cooperation
    case espionageAgreement // Intelligence sharing

    var displayName: String {
        switch self {
        case .mutualDefense: return "Mutual Defense Pact"
        case .tradeAgreement: return "Trade Agreement"
        case .aidPackage: return "Aid Package"
        case .nonAggression: return "Non-Aggression Treaty"
        case .culturalExchange: return "Cultural Exchange"
        case .nuclearSharing: return "Nuclear Sharing Agreement"
        case .espionageAgreement: return "Intelligence Sharing"
        }
    }
}

// MARK: - Active Treaty

struct ActiveTreaty: Codable, Identifiable {
    var id: String = UUID().uuidString
    var type: TreatyType
    var signedTurn: Int
    var expirationTurn: Int?    // nil = permanent
    var terms: String           // Description of specific terms
    var isSecret: Bool          // Hidden from public

    var isActive: Bool {
        guard let expiration = expirationTurn else { return true }
        return expiration > 0 // Would compare to current turn
    }
}

// MARK: - Foreign Country Model

@Model
final class ForeignCountry {
    @Attribute(.unique) var id: UUID
    var countryId: String               // Unique identifier like "korvath"
    var name: String
    var officialName: String            // Full formal name
    var countryDescription: String
    var bloc: String                    // PoliticalBloc.rawValue
    var government: String              // GovernmentType.rawValue

    // Geography
    var region: String                  // Geographic region
    var population: Int                 // In millions
    var landArea: Int                   // Relative size
    var borderingRegionId: String?      // If borders player's region

    // Leadership
    var leaderName: String
    var leaderTitle: String
    var rulingParty: String?

    // Diplomatic relations
    var diplomaticStatus: String        // DiplomaticStatus.rawValue
    var relationshipScore: Int          // -100 to 100
    var diplomaticTension: Int          // 0-100, risk of conflict

    // Economic
    var economicPower: Int              // 1-100
    var tradeVolume: Int                // Current trade with us
    var strategicResources: [String]    // What they have that we want

    // Economic System
    var economicSystem: String = "freeMarket"   // EconomicSystemType.rawValue
    var gdpGrowth: Int = 3              // Annual growth rate (-10 to +15)
    var countryInflationRate: Int = 5   // Annual percentage (0-100+)
    var countryUnemploymentRate: Int = 5 // Percentage (0-50)
    var countryTradeBalance: Int = 0    // Positive = surplus with PSR
    var economicReformTendency: Int = 30 // 0-100 how likely to change economic system
    var consecutiveGDPDeclines: Int = 0 // Track for reform triggers

    // Military
    var militaryStrength: Int           // 1-100
    var hasNuclearWeapons: Bool
    var hasOurMilitaryBases: Bool

    // Intelligence
    var espionageActivity: Int          // Their spying on us (0-100)
    var ourIntelligenceAssets: Int      // Our spying on them (0-100)

    // Historical
    var historySummary: String          // Detailed history for Codex
    var relationshipHistory: String     // History with us
    var strategicImportance: String     // Why they matter

    // Treaties (encoded)
    var treatiesData: Data?

    var game: Game?

    init(countryId: String, name: String, officialName: String, bloc: PoliticalBloc, government: GovernmentType) {
        self.id = UUID()
        self.countryId = countryId
        self.name = name
        self.officialName = officialName
        self.countryDescription = ""
        self.bloc = bloc.rawValue
        self.government = government.rawValue

        self.region = ""
        self.population = 10
        self.landArea = 5

        self.leaderName = ""
        self.leaderTitle = ""

        self.diplomaticStatus = DiplomaticStatus.neutral.rawValue
        self.relationshipScore = 0
        self.diplomaticTension = 20

        self.economicPower = 50
        self.tradeVolume = 0
        self.strategicResources = []

        self.militaryStrength = 50
        self.hasNuclearWeapons = false
        self.hasOurMilitaryBases = false

        self.espionageActivity = 20
        self.ourIntelligenceAssets = 20

        self.historySummary = ""
        self.relationshipHistory = ""
        self.strategicImportance = ""
    }

    // MARK: - Computed Properties

    var politicalBloc: PoliticalBloc {
        PoliticalBloc(rawValue: bloc) ?? .nonAligned
    }

    var governmentType: GovernmentType {
        GovernmentType(rawValue: government) ?? .authoritarianRepublic
    }

    var status: DiplomaticStatus {
        get { DiplomaticStatus(rawValue: diplomaticStatus) ?? .neutral }
        set { diplomaticStatus = newValue.rawValue }
    }

    var treaties: [ActiveTreaty] {
        get {
            guard let data = treatiesData else { return [] }
            return (try? JSONDecoder().decode([ActiveTreaty].self, from: data)) ?? []
        }
        set {
            treatiesData = try? JSONEncoder().encode(newValue)
        }
    }

    var isAlly: Bool {
        politicalBloc == .socialist && relationshipScore > 30
    }

    /// Hostile, or a Concord state we are on bad terms with. Display, the
    /// newspaper and the international assessment read it.
    var isEnemy: Bool {
        relationshipScore < -50 || (politicalBloc == .capitalist && relationshipScore < 0)
    }

    var isThreat: Bool {
        militaryStrength > 70 && relationshipScore < 0
    }

    /// Overall relationship category for display
    var relationshipCategory: String {
        if relationshipScore > 60 { return "Strong Ally" }
        if relationshipScore > 30 { return "Friendly" }
        if relationshipScore > -30 { return "Neutral" }
        if relationshipScore > -60 { return "Unfriendly" }
        return "Hostile"
    }

    // MARK: - Economic System Properties

    /// Current economic system type
    var currentEconomicSystem: EconomicSystemType {
        EconomicSystemType(rawValue: economicSystem) ?? .freeMarket
    }

    /// Whether this country is in economic crisis
    var hasEconomicCrisis: Bool {
        countryInflationRate >= 40 ||
        countryUnemploymentRate >= 20 ||
        gdpGrowth <= -5 ||
        consecutiveGDPDeclines >= 3
    }

    /// Economic health score (0-100)
    var economicHealthScore: Int {
        var score = 50

        // Growth contribution
        if gdpGrowth > 5 { score += 15 }
        else if gdpGrowth > 2 { score += 10 }
        else if gdpGrowth > 0 { score += 5 }
        else if gdpGrowth < -5 { score -= 20 }
        else if gdpGrowth < 0 { score -= 10 }

        // Inflation penalty
        if countryInflationRate > 30 { score -= 20 }
        else if countryInflationRate > 15 { score -= 10 }
        else if countryInflationRate < 5 { score += 5 }

        // Unemployment penalty
        if countryUnemploymentRate > 15 { score -= 15 }
        else if countryUnemploymentRate > 8 { score -= 5 }
        else if countryUnemploymentRate < 3 { score += 5 }

        return max(0, min(100, score))
    }

    /// Era-appropriate economic status description
    var economicStatusDescription: String {
        let health = economicHealthScore
        switch health {
        case 80...:
            return "The \(name) economy is flourishing with strong industrial output and stable prices."
        case 60..<80:
            return "\(name) maintains satisfactory economic conditions despite some challenges."
        case 40..<60:
            return "The \(name) economy shows mixed results with both progress and difficulties."
        case 20..<40:
            return "\(name) faces mounting economic difficulties that threaten stability."
        default:
            return "\(name) is experiencing severe economic crisis with widespread hardship."
        }
    }

    /// Whether reform pressure is building
    var hasReformPressure: Bool {
        consecutiveGDPDeclines >= 2 || hasEconomicCrisis || economicReformTendency >= 60
    }

    // MARK: - Methods

    func addTreaty(_ treaty: ActiveTreaty) {
        var current = treaties
        current.append(treaty)
        treaties = current
    }

    func removeTreaty(id: String) {
        var current = treaties
        current.removeAll { $0.id == id }
        treaties = current
    }

    func hasTreaty(of type: TreatyType) -> Bool {
        treaties.contains { $0.type == type }
    }

    func modifyRelationship(by amount: Int) {
        relationshipScore = max(-100, min(100, relationshipScore + amount))

        // Update diplomatic status based on score
        if relationshipScore > 60 {
            status = .allied
        } else if relationshipScore > 30 {
            status = .friendly
        } else if relationshipScore > -30 {
            status = .neutral
        } else if relationshipScore > -60 {
            status = .strained
        } else {
            status = .hostile
        }
    }

    // MARK: - Economic Methods

    /// Apply GDP growth change
    func applyGDPGrowthChange(_ change: Int) {
        let previousGrowth = gdpGrowth
        gdpGrowth = max(-15, min(15, gdpGrowth + change))

        // Track consecutive declines
        if gdpGrowth < previousGrowth && gdpGrowth < 0 {
            consecutiveGDPDeclines += 1
        } else if gdpGrowth > 0 {
            consecutiveGDPDeclines = 0
        }
    }

    /// Apply inflation change
    func applyInflationChange(_ change: Int) {
        countryInflationRate = max(0, min(100, countryInflationRate + change))
    }

    /// Apply unemployment change
    func applyUnemploymentChange(_ change: Int) {
        countryUnemploymentRate = max(0, min(50, countryUnemploymentRate + change))
    }

    /// Change economic system (economic reform)
    func changeEconomicSystem(to newSystem: EconomicSystemType, isReform: Bool = true) {
        let oldSystem = currentEconomicSystem
        economicSystem = newSystem.rawValue

        // Reforms cause short-term instability
        if isReform {
            // Transition costs
            applyGDPGrowthChange(-2)
            applyInflationChange(5)

            // Reset reform tendency
            economicReformTendency = 20
        }

        // Log the change (would be picked up by WorldSimulationService)
        #if DEBUG
        print("[Economy] \(name) changed from \(oldSystem.displayName) to \(newSystem.displayName)")
        #endif
    }

    /// Calculate potential GDP growth based on economic system
    func calculateBaseGrowth(using rng: inout SeededRNG) -> Int {
        let baseRate = currentEconomicSystem.baseGrowthRate
        let volatility = currentEconomicSystem.volatility

        // Random variation based on volatility
        let variation = Int.random(in: -(volatility / 20)...(volatility / 20), using: &rng)

        return Int(baseRate) + variation
    }

    /// Calculate trade compatibility based on economic system alignment
    func economicCompatibility(with playerSystem: EconomicSystemType) -> Int {
        let mySystem = currentEconomicSystem

        if mySystem == playerSystem { return 3 }

        if mySystem.isSocialist && playerSystem.isSocialist { return 2 }
        if mySystem.isMarket && playerSystem.isMarket { return 2 }

        // Opposed systems: trade friction
        if mySystem.isSocialist != playerSystem.isSocialist { return -2 }

        return 0
    }

    /// Process economic turn for this country
    func processEconomicTurn(using rng: inout SeededRNG) {
        // Update GDP growth
        let newGrowth = calculateBaseGrowth(using: &rng)
        applyGDPGrowthChange(newGrowth - gdpGrowth)

        // Inflation tends toward system tendency
        let targetInflation = currentEconomicSystem.inflationTendency
        let inflationDrift = (targetInflation - countryInflationRate) / 10
        applyInflationChange(inflationDrift + Int.random(in: -2...2, using: &rng))

        // Unemployment fluctuation
        let unemploymentChange = Int.random(in: -2...2, using: &rng)
        applyUnemploymentChange(unemploymentChange)

        // Update reform tendency based on economic performance
        if hasEconomicCrisis {
            economicReformTendency = min(100, economicReformTendency + 5)
        } else if gdpGrowth > 3 {
            economicReformTendency = max(0, economicReformTendency - 2)
        }
    }
}

// MARK: - Default Countries

extension ForeignCountry {

    /// Engine-read seeds for one country (§1.3's table). Prose, roles and
    /// resources come from `WorldCast`.
    private struct CountrySeed {
        let id: String
        let bloc: PoliticalBloc
        let government: GovernmentType
        let economy: EconomicSystemType
        let status: DiplomaticStatus
        let borders: String?
        let relationship: Int
        let tension: Int
        let economicPower: Int
        let military: Int
        let nuclear: Bool
        let espionage: Int
        let ourIntel: Int
        let trade: Int
        let population: Int
        let landArea: Int
        let leaderTitle: String
        let rulingParty: String?
        let growth: Int
        let inflation: Int
        let unemployment: Int
        let reformTendency: Int
        let ourBases: Bool
    }

    private static let seeds: [CountrySeed] = [
        // The Concord
        CountrySeed(id: "atlantic_union", bloc: .capitalist, government: .liberalDemocracy, economy: .freeMarket,
                    status: .strained, borders: nil, relationship: -25, tension: 55, economicPower: 95, military: 95,
                    nuclear: true, espionage: 80, ourIntel: 20, trade: 15, population: 330, landArea: 9,
                    leaderTitle: "President", rulingParty: nil, growth: 3, inflation: 3, unemployment: 4,
                    reformTendency: 10, ourBases: false),
        CountrySeed(id: "commonwealth_islands", bloc: .capitalist, government: .constitutionalMonarchy, economy: .mixedEconomy,
                    status: .neutral, borders: nil, relationship: -15, tension: 30, economicPower: 70, military: 55,
                    nuclear: true, espionage: 70, ourIntel: 25, trade: 20, population: 60, landArea: 3,
                    leaderTitle: "First Minister", rulingParty: nil, growth: 2, inflation: 4, unemployment: 5,
                    reformTendency: 15, ourBases: false),
        CountrySeed(id: "brechtland", bloc: .capitalist, government: .liberalDemocracy, economy: .mixedEconomy,
                    status: .neutral, borders: nil, relationship: 20, tension: 15, economicPower: 80, military: 45,
                    nuclear: false, espionage: 40, ourIntel: 25, trade: 45, population: 80, landArea: 4,
                    leaderTitle: "Chancellor", rulingParty: nil, growth: 2, inflation: 3, unemployment: 5,
                    reformTendency: 15, ourBases: false),
        CountrySeed(id: "vestmark", bloc: .capitalist, government: .liberalDemocracy, economy: .freeMarket,
                    status: .neutral, borders: nil, relationship: 5, tension: 20, economicPower: 65, military: 25,
                    nuclear: false, espionage: 35, ourIntel: 15, trade: 8, population: 9, landArea: 1,
                    leaderTitle: "President of the Council", rulingParty: nil, growth: 3, inflation: 2, unemployment: 3,
                    reformTendency: 10, ourBases: false),
        // The Fraternal Compact
        CountrySeed(id: "zimograd", bloc: .socialist, government: .communistState, economy: .cronyCapitalism,
                    status: .friendly, borders: "zone_4", relationship: 50, tension: 20, economicPower: 60, military: 55,
                    nuclear: true, espionage: 45, ourIntel: 30, trade: 55, population: 70, landArea: 8,
                    leaderTitle: "First Secretary", rulingParty: "Zimograd Workers' Party", growth: 2, inflation: 8,
                    unemployment: 6, reformTendency: 25, ourBases: false),
        CountrySeed(id: "karsk", bloc: .socialist, government: .militaryJunta, economy: .cronyCapitalism,
                    status: .friendly, borders: nil, relationship: 50, tension: 10, economicPower: 15, military: 30,
                    nuclear: false, espionage: 20, ourIntel: 25, trade: 20, population: 18, landArea: 2,
                    leaderTitle: "Chair of the Council", rulingParty: "Party-Army Front", growth: 1, inflation: 12,
                    unemployment: 9, reformTendency: 45, ourBases: false),
        CountrySeed(id: "velmora", bloc: .socialist, government: .communistState, economy: .commandEconomy,
                    status: .allied, borders: nil, relationship: 55, tension: 10, economicPower: 20, military: 10,
                    nuclear: false, espionage: 15, ourIntel: 50, trade: 10, population: 6, landArea: 1,
                    leaderTitle: "General Secretary", rulingParty: "Velmoran People's Party", growth: 2, inflation: 6,
                    unemployment: 4, reformTendency: 20, ourBases: true),
        // The Unaligned
        CountrySeed(id: "federated_states", bloc: .nonAligned, government: .liberalDemocracy, economy: .mixedEconomy,
                    status: .friendly, borders: nil, relationship: 20, tension: 15, economicPower: 75, military: 60,
                    nuclear: false, espionage: 30, ourIntel: 20, trade: 35, population: 420, landArea: 9,
                    leaderTitle: "President", rulingParty: nil, growth: 5, inflation: 6, unemployment: 7,
                    reformTendency: 30, ourBases: false),
        CountrySeed(id: "marzovia", bloc: .nonAligned, government: .authoritarianRepublic, economy: .mixedEconomy,
                    status: .strained, borders: "zone_6", relationship: -10, tension: 40, economicPower: 30, military: 40,
                    nuclear: false, espionage: 45, ourIntel: 25, trade: 20, population: 40, landArea: 4,
                    leaderTitle: "President", rulingParty: "Unity Party", growth: 2, inflation: 9, unemployment: 8,
                    reformTendency: 35, ourBases: false),
        CountrySeed(id: "aurenne", bloc: .nonAligned, government: .absoluteMonarchy, economy: .cronyCapitalism,
                    status: .friendly, borders: nil, relationship: 25, tension: 12, economicPower: 55, military: 35,
                    nuclear: false, espionage: 25, ourIntel: 20, trade: 30, population: 15, landArea: 3,
                    leaderTitle: "Sovereign", rulingParty: nil, growth: 4, inflation: 3, unemployment: 3,
                    reformTendency: 10, ourBases: false),
        CountrySeed(id: "meridia", bloc: .nonAligned, government: .liberalDemocracy, economy: .freeMarket,
                    status: .neutral, borders: nil, relationship: 15, tension: 12, economicPower: 40, military: 20,
                    nuclear: false, espionage: 15, ourIntel: 20, trade: 25, population: 60, landArea: 5,
                    leaderTitle: "President", rulingParty: nil, growth: 3, inflation: 7, unemployment: 7,
                    reformTendency: 30, ourBases: false),
        // The Rival Power
        CountrySeed(id: "korvath", bloc: .rival, government: .authoritarianRepublic, economy: .cronyCapitalism,
                    status: .strained, borders: "zone_7", relationship: 10, tension: 55, economicPower: 70, military: 85,
                    nuclear: true, espionage: 50, ourIntel: 25, trade: 40, population: 150, landArea: 8,
                    leaderTitle: "Protector", rulingParty: "Renewal Movement", growth: 2, inflation: 9, unemployment: 6,
                    reformTendency: 30, ourBases: false),
    ]

    /// Create the twelve countries of the Year 104 world (§1.3).
    static func createDefaultCountries() -> [ForeignCountry] {
        seeds.map { seed in
            let cast = WorldCast.entry(for: seed.id)
            let country = ForeignCountry(
                countryId: seed.id,
                name: cast?.name ?? seed.id,
                officialName: cast?.officialName ?? seed.id,
                bloc: seed.bloc,
                government: seed.government
            )
            country.region = cast?.region ?? ""
            country.population = seed.population
            country.landArea = seed.landArea
            country.borderingRegionId = seed.borders
            country.leaderName = cast?.leaderName ?? seed.leaderTitle
            country.leaderTitle = seed.leaderTitle
            country.rulingParty = seed.rulingParty
            country.diplomaticStatus = seed.status.rawValue
            country.relationshipScore = seed.relationship
            country.diplomaticTension = seed.tension
            country.economicPower = seed.economicPower
            country.tradeVolume = seed.trade
            country.strategicResources = cast?.strategicResources ?? []
            country.militaryStrength = seed.military
            country.hasNuclearWeapons = seed.nuclear
            country.hasOurMilitaryBases = seed.ourBases
            country.espionageActivity = seed.espionage
            country.ourIntelligenceAssets = seed.ourIntel
            country.countryDescription = cast?.description ?? ""
            country.historySummary = cast?.history ?? ""
            country.relationshipHistory = cast?.relationship ?? ""
            country.strategicImportance = cast?.importance ?? ""
            country.economicSystem = seed.economy.rawValue
            country.gdpGrowth = seed.growth
            country.countryInflationRate = seed.inflation
            country.countryUnemploymentRate = seed.unemployment
            country.economicReformTendency = seed.reformTendency
            return country
        }
    }
}

// MARK: - Diplomatic Action Types

enum DiplomaticActionType: String, Codable, CaseIterable {
    // Positive actions
    case sendAid                // Economic assistance
    case culturalExchange       // Artists, students, delegations
    case tradeNegotiation       // Improve trade relations
    case militaryCooperation    // Joint exercises, arms sales

    // Pressure actions
    case economicSanctions      // Trade restrictions
    case diplomaticProtest      // Formal complaint
    case recallAmbassador       // Diplomatic crisis
    case militaryThreat         // Saber rattling

    // Covert actions
    case plantAssets            // Establish spy network
    case supportDissidents      // Fund opposition
    case propaganda             // Information warfare
    case sabotage               // Economic/military damage

    var displayName: String {
        switch self {
        case .sendAid: return "Send Economic Aid"
        case .culturalExchange: return "Cultural Exchange"
        case .tradeNegotiation: return "Trade Negotiation"
        case .militaryCooperation: return "Military Cooperation"
        case .economicSanctions: return "Economic Sanctions"
        case .diplomaticProtest: return "Diplomatic Protest"
        case .recallAmbassador: return "Recall Ambassador"
        case .militaryThreat: return "Military Threat"
        case .plantAssets: return "Plant Intelligence Assets"
        case .supportDissidents: return "Support Dissidents"
        case .propaganda: return "Propaganda Campaign"
        case .sabotage: return "Sabotage Operation"
        }
    }

    var isCovert: Bool {
        switch self {
        case .plantAssets, .supportDissidents, .propaganda, .sabotage:
            return true
        default:
            return false
        }
    }

    var relationshipEffect: Int {
        switch self {
        case .sendAid: return 10
        case .culturalExchange: return 5
        case .tradeNegotiation: return 8
        case .militaryCooperation: return 12
        case .economicSanctions: return -15
        case .diplomaticProtest: return -5
        case .recallAmbassador: return -20
        case .militaryThreat: return -25
        case .plantAssets: return 0 // Hidden unless discovered
        case .supportDissidents: return -30 // If discovered
        case .propaganda: return -10 // If discovered
        case .sabotage: return -40 // If discovered
        }
    }
}
