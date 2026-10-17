//
//  StrategicResource.swift
//  Nomenklatura
//
//  The strategic resources that drive sector production. Simplified in the
//  2026-06 economy pass from 12 resources to THREE so the player tracks an
//  at-a-glance feeder economy ("Advanced Manufacturing makes components,
//  Agriculture makes grain, Energy makes energy; downstream sectors consume
//  them") instead of a 12-commodity ledger. Energy folds the old coal/oil/gas;
//  Components (chips and advanced parts, the Year 104 setting's "steel") fold
//  the old heavy materials; Grain folds the old food consumables.
//
//  The `steel` case name is kept as the logic key the engine switches on; its
//  raw value and every display string read "components". New code may use the
//  `components` alias.
//

import Foundation

enum StrategicResource: String, Codable, CaseIterable, Hashable {
    case steel = "components"   // chips and advanced parts (Advanced Manufacturing / Mining)
    case grain                  // food feeder (Agriculture)
    case energy                 // coal + gas + power (Energy sector + regions)

    /// The components resource, by its Year 104 name.
    static let components: StrategicResource = .steel

    var category: ResourceCategory {
        switch self {
        case .steel:  return .heavyMaterial
        case .grain:  return .consumable
        case .energy: return .energy
        }
    }

    var displayName: String {
        switch self {
        case .steel:  return "Components"
        case .grain:  return "Grain"
        case .energy: return "Energy"
        }
    }

    /// SF Symbol for at-a-glance icon.
    var iconName: String {
        switch self {
        case .steel:  return "cpu"
        case .grain:  return "leaf.fill"
        case .energy: return "bolt.fill"
        }
    }

    /// All three resources are available from game start (the tech-era gate was
    /// removed in the simplification). Retained for the supply-chain engine's
    /// `canUse` check, which now always passes.
    var minimumTechEra: TechEra { .networked }

    /// Components are a processed/manufactured good; grain and energy are extracted.
    var isRaw: Bool {
        switch self {
        case .steel:  return false
        default:      return true
        }
    }
}

enum ResourceCategory: String, Codable, CaseIterable {
    case energy
    case heavyMaterial
    case consumable

    var displayName: String {
        switch self {
        case .energy:        return "Energy"
        case .heavyMaterial: return "Components & Parts"
        case .consumable:    return "Consumables"
        }
    }
}
