//
//  Region.swift
//  Nomenklatura
//
//  Domestic zones of the People's Socialist Republic with secession mechanics
//

import Foundation
import SwiftData
import os.log

private let regionLogger = Logger(subsystem: "com.ryanrudat.Nomenklatura", category: "Region")

// MARK: - Region Type

enum RegionType: String, Codable, CaseIterable {
    case capital            // Political center, government seat
    case industrial         // Heavy industry, manufacturing
    case agricultural       // Farming, food production
    case border             // Military presence, frontier defense
    case autonomous         // Ethnic minorities, special status
    case coastal            // Ports, naval, trade access
    case extractive         // Mining, resources, labor camps

    var displayName: String {
        switch self {
        case .capital: return "Capital District"
        case .industrial: return "Industrial Zone"
        case .agricultural: return "Agricultural Region"
        case .border: return "Border Territory"
        case .autonomous: return "Autonomous Region"
        case .coastal: return "Coastal Territory"
        case .extractive: return "Extractive Territory"
        }
    }

    var iconName: String {
        switch self {
        case .capital: return "building.columns.fill"
        case .industrial: return "gearshape.2.fill"
        case .agricultural: return "leaf.fill"
        case .border: return "shield.fill"
        case .autonomous: return "flag.fill"
        case .coastal: return "water.waves"
        case .extractive: return "mountain.2.fill"
        }
    }
}

// MARK: - Region Status

enum RegionStatus: String, Codable, CaseIterable {
    case stable             // Normal operation
    case unrest             // Growing discontent
    case crisis             // Active problems requiring attention
    case rebellion          // Open resistance
    case seceding           // Actively attempting to leave
    case seceded            // Has left the union (game over if too many)
    case martial            // Under martial law

    var displayName: String {
        switch self {
        case .stable: return "Stable"
        case .unrest: return "Unrest"
        case .crisis: return "Crisis"
        case .rebellion: return "Rebellion"
        case .seceding: return "Seceding"
        case .seceded: return "Seceded"
        case .martial: return "Martial Law"
        }
    }

    var severity: Int {
        switch self {
        case .stable: return 0
        case .unrest: return 1
        case .crisis: return 2
        case .rebellion: return 3
        case .seceding: return 4
        case .seceded: return 5
        case .martial: return 2 // Imposed order
        }
    }

    var color: String {
        switch self {
        case .stable: return "green"
        case .unrest: return "yellow"
        case .crisis: return "orange"
        case .rebellion: return "red"
        case .seceding: return "purple"
        case .seceded: return "gray"
        case .martial: return "black"
        }
    }
}

// MARK: - Region Governor

struct RegionGovernor: Codable, Identifiable, Equatable {
    var id: String { characterId }
    var characterId: String
    var appointedTurn: Int
    var loyaltyToPlayer: Int        // -100 to 100
    var competence: Int             // 1-100
    var corruption: Int             // 1-100
    var localPopularity: Int        // 1-100
    var isPlayerAppointed: Bool

    init(characterId: String, turn: Int, loyaltyToPlayer: Int = 50, competence: Int = 50, isPlayerAppointed: Bool = false, using rng: inout SeededRNG) {
        self.characterId = characterId
        self.appointedTurn = turn
        self.loyaltyToPlayer = loyaltyToPlayer
        self.competence = competence
        self.corruption = Int.random(in: 10...40, using: &rng)
        self.localPopularity = Int.random(in: 30...70, using: &rng)
        self.isPlayerAppointed = isPlayerAppointed
    }

    /// Deterministic governor built from a seated regional first secretary
    /// (NomenklaturaService) — no RNG draw.
    init(characterId: String, appointedTurn: Int, loyaltyToPlayer: Int, competence: Int,
         corruption: Int, localPopularity: Int, isPlayerAppointed: Bool) {
        self.characterId = characterId
        self.appointedTurn = appointedTurn
        self.loyaltyToPlayer = loyaltyToPlayer
        self.competence = competence
        self.corruption = corruption
        self.localPopularity = localPopularity
        self.isPlayerAppointed = isPlayerAppointed
    }
}

// MARK: - Region Model

// Helper functions for JSON encoding/decoding outside of MainActor isolation
private func decodeRegionGovernor(from data: Data?) -> RegionGovernor? {
    guard let data = data else { return nil }
    do {
        return try JSONDecoder().decode(RegionGovernor.self, from: data)
    } catch {
        regionLogger.error("Failed to decode RegionGovernor: \(error.localizedDescription)")
        return nil
    }
}

private func encodeRegionGovernor(_ governor: RegionGovernor?) -> Data? {
    guard let governor = governor else { return nil }
    do {
        return try JSONEncoder().encode(governor)
    } catch {
        regionLogger.error("Failed to encode RegionGovernor: \(error.localizedDescription)")
        return nil
    }
}

private func decodeEndowments(from data: Data?) -> [StrategicResource: Int] {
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
        regionLogger.error("Failed to decode endowments: \(error.localizedDescription)")
        return [:]
    }
}

private func encodeEndowments(_ endowments: [StrategicResource: Int]) -> Data? {
    guard !endowments.isEmpty else { return nil }
    let raw = Dictionary(uniqueKeysWithValues: endowments.map { ($0.key.rawValue, $0.value) })
    do {
        return try JSONEncoder().encode(raw)
    } catch {
        regionLogger.error("Failed to encode endowments: \(error.localizedDescription)")
        return nil
    }
}

@Model
final class Region {
    @Attribute(.unique) var id: UUID
    var regionId: String                    // Unique identifier like "capital_district"
    var name: String
    var regionDescription: String
    var regionType: String                  // RegionType.rawValue
    var currentStatus: String               // RegionStatus.rawValue

    // Population and geography
    var population: Int                     // In millions
    var areaSize: Int                       // Relative size (1-10)
    var climate: String                     // Description
    var terrain: String                     // Description

    // Economic indicators
    var industrialCapacity: Int             // 0-100
    var agriculturalOutput: Int             // 0-100
    var naturalResources: Int               // 0-100, raw materials
    var infrastructureQuality: Int          // 0-100
    var economicContribution: Int           // % of national GDP

    // Political indicators
    var partyControl: Int                   // 0-100, Party strength
    var popularLoyalty: Int                 // 0-100, loyalty to the state
    var militaryPresence: Int               // 0-100, troops stationed
    var autonomyDesire: Int                 // 0-100, wish for independence

    // Secession mechanics
    var secessionProgress: Int              // 0-100, progress toward leaving
    var turnsInCurrentStatus: Int           // How long at current status

    // Historical/cultural
    var yearsInUnion: Int                   // How long part of the state
    var hasDistinctCulture: Bool            // Ethnic/cultural minorities
    var hasDistinctLanguage: Bool           // Language differences
    var historicalGrievances: [String]      // Past wrongs remembered

    // Governor (encoded)
    var governorData: Data?

    // Strategic resource endowments (Phase 3.1)
    // Encoded [StrategicResource.rawValue: Int] — extraction capacity per turn
    var endowmentsData: Data?

    var game: Game?

    init(regionId: String, name: String, description: String, type: RegionType) {
        self.id = UUID()
        self.regionId = regionId
        self.name = name
        self.regionDescription = description
        self.regionType = type.rawValue
        self.currentStatus = RegionStatus.stable.rawValue

        self.population = 10
        self.areaSize = 5
        self.climate = ""
        self.terrain = ""

        self.industrialCapacity = 50
        self.agriculturalOutput = 50
        self.naturalResources = 50
        self.infrastructureQuality = 50
        self.economicContribution = 10

        self.partyControl = 70
        self.popularLoyalty = 60
        self.militaryPresence = 30
        self.autonomyDesire = 20

        self.secessionProgress = 0
        self.turnsInCurrentStatus = 0

        self.yearsInUnion = 50
        self.hasDistinctCulture = false
        self.hasDistinctLanguage = false
        self.historicalGrievances = []
    }

    // MARK: - Computed Properties

    var type: RegionType {
        RegionType(rawValue: regionType) ?? .industrial
    }

    var status: RegionStatus {
        get { RegionStatus(rawValue: currentStatus) ?? .stable }
        set { currentStatus = newValue.rawValue }
    }

    var governor: RegionGovernor? {
        get {
            decodeRegionGovernor(from: governorData)
        }
        set {
            governorData = encodeRegionGovernor(newValue)
        }
    }

    /// Overall stability score (higher = more stable)
    var stabilityScore: Int {
        let partyFactor = partyControl
        let loyaltyFactor = popularLoyalty
        let militaryFactor = militaryPresence / 2
        let autonomyPenalty = autonomyDesire
        let culturePenalty = (hasDistinctCulture ? 10 : 0) + (hasDistinctLanguage ? 10 : 0)

        return max(0, min(100, (partyFactor + loyaltyFactor + militaryFactor - autonomyPenalty - culturePenalty) / 2))
    }

    /// Risk of status deterioration (higher = more risk)
    var instabilityRisk: Int {
        100 - stabilityScore + (autonomyDesire / 2) + (historicalGrievances.count * 5)
    }

    /// Whether this region is in a dangerous state
    var isDangerous: Bool {
        status.severity >= 2
    }

    /// Whether region can potentially secede
    var canSecede: Bool {
        type != .capital && autonomyDesire > 50 && hasDistinctCulture
    }

    // MARK: - Methods

    func updateSecessionProgress(nationalStability: Int, currentTurn: Int) {
        // Secession accelerates when:
        // - Low national stability
        // - High autonomy desire
        // - Low party control
        // - Status is rebellion or worse

        guard canSecede else {
            secessionProgress = 0
            return
        }

        var change = 0

        // Base pressure from autonomy desire
        if autonomyDesire > 70 {
            change += 3
        } else if autonomyDesire > 50 {
            change += 1
        }

        // National weakness accelerates secession
        if nationalStability < 30 {
            change += 5
        } else if nationalStability < 50 {
            change += 2
        }

        // Local conditions
        if partyControl < 30 {
            change += 3
        }
        if popularLoyalty < 30 {
            change += 2
        }

        // Status multiplier
        switch status {
        case .rebellion:
            change *= 2
        case .seceding:
            change *= 3
        case .martial:
            change = -5 // Military suppression
        case .stable:
            change = -2 // Slow regression
        default:
            break
        }

        // With nothing pushing it, a separatist movement loses steam (it used
        // to freeze at its high-water mark in unrest, crisis and rebellion).
        if change == 0 && status != .seceded {
            change = -1
        }

        secessionProgress = max(0, min(100, secessionProgress + change))

        // Update status based on progress
        let previousStatus = status
        if secessionProgress >= 100 {
            status = .seceded
        } else if secessionProgress >= 75 && status != .seceding {
            status = .seceding
        } else if secessionProgress >= 50 && status.severity < 3 {
            status = .rebellion
        }

        // A new status starts its own clock. The status update that runs
        // next steps a region down only once it has held its status for
        // regionRecoveryMinTurns; without the reset it counted the turns
        // spent in the old status and stepped the region straight back down.
        if status != previousStatus {
            turnsInCurrentStatus = 0
        }
    }

    func applyGovernorEffects() {
        guard let gov = governor else { return }

        // Competent governors improve things
        if gov.competence > 70 {
            partyControl = min(100, partyControl + 1)
            infrastructureQuality = min(100, infrastructureQuality + 1)
        } else if gov.competence < 30 {
            partyControl = max(0, partyControl - 1)
        }

        // A corrupt or a popular first secretary used to move popularLoyalty
        // here. The governor's corruption is already a term of society's
        // grievance (design §2.3, the corruption index) and popularLoyalty
        // follows the region's expressed support through the loyalty ledger
        // (§2.5), so those writes are gone.
    }

    func imposeMartialLaw() {
        // The martial-law minimum (BalanceConfig.martialLawMinTurns) counts
        // from the day the army goes in, not from when the crisis began.
        if status != .martial {
            turnsInCurrentStatus = 0
        }
        status = .martial
        RegionShift.martialLawOccupation.apply(to: self)
    }

    func liftMartialLaw() {
        if status == .martial {
            if instabilityRisk > 60 {
                status = .crisis
            } else if instabilityRisk > 40 {
                status = .unrest
            } else {
                status = .stable
            }
            militaryPresence = max(0, militaryPresence - 20)
        }
    }
}

// MARK: - Region Shift

/// A change to one region's political meters, clamped to 0...100 — what a
/// crisis response, concession or occupation does to the region.
struct RegionShift {
    var autonomyDesire = 0
    var secessionProgress = 0
    var partyControl = 0
    var popularLoyalty = 0
    var militaryPresence = 0
    var infrastructureQuality = 0

    /// The army takes the region (Region.imposeMartialLaw).
    static let martialLawOccupation = RegionShift(autonomyDesire: 10, partyControl: 20, popularLoyalty: -15, militaryPresence: 30)

    func apply(to region: Region) {
        func clamp(_ value: Int) -> Int { max(0, min(100, value)) }
        region.autonomyDesire = clamp(region.autonomyDesire + autonomyDesire)
        region.secessionProgress = clamp(region.secessionProgress + secessionProgress)
        region.partyControl = clamp(region.partyControl + partyControl)
        region.popularLoyalty = clamp(region.popularLoyalty + popularLoyalty)
        region.militaryPresence = clamp(region.militaryPresence + militaryPresence)
        region.infrastructureQuality = clamp(region.infrastructureQuality + infrastructureQuality)
    }

    func merged(with other: RegionShift) -> RegionShift {
        RegionShift(
            autonomyDesire: autonomyDesire + other.autonomyDesire,
            secessionProgress: secessionProgress + other.secessionProgress,
            partyControl: partyControl + other.partyControl,
            popularLoyalty: popularLoyalty + other.popularLoyalty,
            militaryPresence: militaryPresence + other.militaryPresence,
            infrastructureQuality: infrastructureQuality + other.infrastructureQuality
        )
    }

    /// "secession −10, party control +20, loyalty −15" — for a response card.
    var summary: String {
        let parts: [(String, Int)] = [
            ("secession", secessionProgress), ("autonomy", autonomyDesire),
            ("party control", partyControl), ("loyalty", popularLoyalty),
            ("troops", militaryPresence), ("infrastructure", infrastructureQuality),
        ]
        let shown = parts.filter { $0.1 != 0 }.map { "\($0.0) \($0.1 > 0 ? "+" : "−")\(abs($0.1))" }
        return shown.isEmpty ? "no change" : shown.joined(separator: ", ")
    }
}

// MARK: - Default Zones

extension Region {

    /// The seven zones of the Republic for a new game, built from `RegionCatalog`.
    /// Every numeric meter here is a tuned balance input; names, prose, flags,
    /// grievances and endowments come from the catalog.
    static func createDefaultRegions() -> [Region] {
        let meters: [String: (industrial: Int, agricultural: Int, resources: Int, infrastructure: Int,
                              contribution: Int, partyControl: Int, loyalty: Int, military: Int,
                              autonomy: Int, area: Int)] = [
            "zone_1": (40, 5, 10, 90, 15, 95, 70, 80, 5, 1),
            "zone_2": (95, 25, 70, 80, 32, 80, 65, 45, 15, 6),
            "zone_3": (25, 95, 40, 50, 15, 55, 50, 25, 45, 10),
            "zone_4": (35, 10, 85, 35, 8, 50, 45, 55, 50, 10),
            "zone_5": (70, 40, 45, 75, 18, 65, 55, 60, 30, 5),
            "zone_6": (50, 20, 90, 40, 10, 55, 45, 65, 50, 8),
            "zone_7": (40, 50, 35, 60, 8, 70, 55, 85, 35, 7),
        ]

        return RegionCatalog.all.map { entry in
            let region = Region(
                regionId: entry.regionId,
                name: entry.name,
                description: entry.description,
                type: entry.type
            )
            region.population = entry.population
            region.climate = entry.climate
            region.terrain = entry.terrain
            region.yearsInUnion = entry.yearsInUnion
            region.hasDistinctCulture = entry.hasDistinctCulture
            region.hasDistinctLanguage = entry.hasDistinctLanguage
            region.historicalGrievances = entry.grievances
            region.endowments = entry.endowments

            if let m = meters[entry.regionId] {
                region.industrialCapacity = m.industrial
                region.agriculturalOutput = m.agricultural
                region.naturalResources = m.resources
                region.infrastructureQuality = m.infrastructure
                region.economicContribution = m.contribution
                region.partyControl = m.partyControl
                region.popularLoyalty = m.loyalty
                region.militaryPresence = m.military
                region.autonomyDesire = m.autonomy
                region.areaSize = m.area
            }

            // Catalog endowments are authoritative; the type default only fills
            // a region the catalog left empty (scenario tools, tests).
            region.seedDefaultEndowmentsIfNeeded()
            return region
        }
    }
}


// MARK: - Region Event Types

enum RegionEventType: String, Codable, CaseIterable {
    case laborStrike            // Workers demanding better conditions
    case ethnicTension          // Cultural/ethnic conflict
    case religiousRevival       // Underground religious activity
    case smugglingRing          // Black market operations
    case partyCorruption        // Local officials abusing power
    case infrastructureFailure  // Dam breaks, factory explosions
    case naturalDisaster        // Flood, earthquake, drought
    case borderIncident         // Clash with foreign power
    case sabotage               // Industrial sabotage
    case demonstration          // Public protest
    case militaryMutiny         // Troops refusing orders
    case secessionMovement      // Independence activists

    var displayName: String {
        switch self {
        case .laborStrike: return "Labor Strike"
        case .ethnicTension: return "Ethnic Tension"
        case .religiousRevival: return "Religious Revival"
        case .smugglingRing: return "Smuggling Ring"
        case .partyCorruption: return "Party Corruption"
        case .infrastructureFailure: return "Infrastructure Failure"
        case .naturalDisaster: return "Natural Disaster"
        case .borderIncident: return "Border Incident"
        case .sabotage: return "Industrial Sabotage"
        case .demonstration: return "Public Demonstration"
        case .militaryMutiny: return "Military Mutiny"
        case .secessionMovement: return "Secession Movement"
        }
    }

    var severity: Int {
        switch self {
        case .laborStrike, .smugglingRing, .partyCorruption: return 1
        case .ethnicTension, .religiousRevival, .demonstration: return 2
        case .infrastructureFailure, .naturalDisaster, .sabotage: return 3
        case .borderIncident, .militaryMutiny: return 4
        case .secessionMovement: return 5
        }
    }
}

// MARK: - Strategic Resource Endowments (Phase 3.1)

extension Region {
    /// Per-turn extraction capacity for each strategic resource this
    /// region holds. Empty dictionary = no strategic endowments
    /// (still contributes via industrialCapacity / agriculturalOutput).
    var endowments: [StrategicResource: Int] {
        get { decodeEndowments(from: endowmentsData) }
        set { endowmentsData = encodeEndowments(newValue) }
    }

    /// Convenience: how much of a single resource this region produces per turn.
    func extractionRate(of resource: StrategicResource) -> Int {
        endowments[resource] ?? 0
    }

    /// Whether this region has any extraction capacity for a given resource.
    func has(_ resource: StrategicResource) -> Bool {
        extractionRate(of: resource) > 0
    }

    /// Apply default endowments derived from the region's type. Idempotent
    /// when called on a region with no existing endowments; leaves
    /// existing entries alone so manual seeding / scenario overrides win.
    func seedDefaultEndowmentsIfNeeded() {
        guard endowments.isEmpty,
              let type = RegionType(rawValue: regionType) else { return }
        endowments = type.defaultEndowments
    }
}
