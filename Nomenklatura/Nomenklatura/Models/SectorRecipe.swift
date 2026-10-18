//
//  SectorRecipe.swift
//  Nomenklatura
//
//  Phase 3.2: input/output recipes for every sector focus. Each recipe
//  declares what strategic resources the focus consumes per turn and
//  what it produces. The supply-chain engine reads these to extract
//  raw materials from regions, route them to sectors, scale outputs by
//  available inputs, and surface shortfalls to the UI.
//

import Foundation

struct SectorRecipe: Codable, Hashable {
    let focusId: String
    let sector: EconomicSector
    let inputs: [StrategicResource: Int]
    let outputs: [StrategicResource: Int]
    let requiredTechEra: TechEra

    init(
        focusId: String,
        sector: EconomicSector,
        inputs: [StrategicResource: Int] = [:],
        outputs: [StrategicResource: Int] = [:],
        requiredTechEra: TechEra = .networked
    ) {
        self.focusId = focusId
        self.sector = sector
        self.inputs = inputs
        self.outputs = outputs
        self.requiredTechEra = requiredTechEra
    }
}

// MARK: - Recipe Catalog

extension SectorRecipe {

    /// All 32 sector-focus recipes. Inputs/outputs are abstract per-turn
    /// units; each Year 104 focus keeps its slot's numbers (§1.5), with the
    /// old steel flows read as components. Sectors with empty inputs/outputs
    /// still apply their existing stat effects via SectorFocus; recipes are
    /// additive, not a replacement.
    static let allRecipes: [SectorRecipe] = [

        // MARK: Advanced Manufacturing — the COMPONENTS feeder
        SectorRecipe(focusId: "military_electronics", sector: .heavyIndustry,
                     inputs: [.components: 4, .energy: 2]),
        SectorRecipe(focusId: "smart_farm_machinery", sector: .heavyIndustry,
                     inputs: [.components: 3]),
        SectorRecipe(focusId: "chip_fabs", sector: .heavyIndustry,
                     inputs: [.energy: 3],
                     outputs: [.components: 8]),
        SectorRecipe(focusId: "industrial_robotics", sector: .heavyIndustry,
                     inputs: [.components: 2, .energy: 1]),

        // MARK: Agriculture & Food — the GRAIN feeder
        SectorRecipe(focusId: "agri_conglomerates", sector: .agriculture,
                     inputs: [.energy: 1],
                     outputs: [.grain: 12]),
        SectorRecipe(focusId: "private_plots", sector: .agriculture,
                     outputs: [.grain: 8]),
        SectorRecipe(focusId: "export_crops", sector: .agriculture,
                     outputs: [.grain: 7]),
        SectorRecipe(focusId: "rural_ecommerce", sector: .agriculture,
                     outputs: [.grain: 9]),

        // MARK: Consumer Industry — consumes energy and components
        SectorRecipe(focusId: "consumer_electronics", sector: .lightIndustry,
                     inputs: [.energy: 2]),
        SectorRecipe(focusId: "export_assembly", sector: .lightIndustry,
                     inputs: [.energy: 1]),
        SectorRecipe(focusId: "security_equipment", sector: .lightIndustry,
                     inputs: [.components: 1]),
        SectorRecipe(focusId: "smart_appliances", sector: .lightIndustry,
                     inputs: [.components: 2]),

        // MARK: Energy & Power — the ENERGY feeder
        SectorRecipe(focusId: "coal", sector: .energy,
                     outputs: [.energy: 9]),
        SectorRecipe(focusId: "pipeline_gas", sector: .energy,
                     outputs: [.energy: 8]),
        SectorRecipe(focusId: "hydroelectric", sector: .energy,
                     outputs: [.energy: 6]),
        SectorRecipe(focusId: "nuclear", sector: .energy,
                     outputs: [.energy: 12]),

        // MARK: Mining & Rare Earths — secondary COMPONENTS feeder
        SectorRecipe(focusId: "rare_earths", sector: .mining,
                     outputs: [.components: 6]),
        SectorRecipe(focusId: "battery_metals", sector: .mining,
                     outputs: [.components: 2]),
        SectorRecipe(focusId: "fab_materials", sector: .mining,
                     outputs: [.components: 4]),
        SectorRecipe(focusId: "critical_minerals", sector: .mining,
                     outputs: [.components: 3, .energy: 2]),

        // MARK: Construction & Networks — consumes components
        SectorRecipe(focusId: "smart_estates", sector: .construction,
                     inputs: [.components: 3]),
        SectorRecipe(focusId: "industrial_parks", sector: .construction,
                     inputs: [.components: 4]),
        SectorRecipe(focusId: "digital_infrastructure", sector: .construction,
                     inputs: [.components: 2, .energy: 1]),
        SectorRecipe(focusId: "security_installations", sector: .construction,
                     inputs: [.components: 3]),

        // MARK: Logistics & Transport — consumes energy + components
        SectorRecipe(focusId: "high_speed_rail", sector: .transport,
                     inputs: [.components: 2, .energy: 2]),
        SectorRecipe(focusId: "delivery_logistics", sector: .transport,
                     inputs: [.energy: 1]),
        SectorRecipe(focusId: "ports", sector: .transport,
                     inputs: [.components: 1]),
        SectorRecipe(focusId: "frontier_logistics", sector: .transport,
                     inputs: [.energy: 2, .components: 1]),

        // MARK: Defense & Security Industry — consumes components + energy
        SectorRecipe(focusId: "conventional_forces", sector: .defense,
                     inputs: [.components: 3]),
        SectorRecipe(focusId: "missiles_space", sector: .defense,
                     inputs: [.components: 2, .energy: 2]),
        SectorRecipe(focusId: "surveillance_systems", sector: .defense,
                     inputs: [.energy: 1, .components: 1]),
        SectorRecipe(focusId: "emergency_management", sector: .defense,
                     inputs: [.components: 1])
    ]

    /// Lookup recipe by focus id.
    static func recipe(for focusId: String) -> SectorRecipe? {
        allRecipes.first { $0.focusId == focusId }
    }

    /// Lookup recipe for a SectorFocus (more strict: matches focusId AND sector).
    static func recipe(for focus: SectorFocus) -> SectorRecipe? {
        allRecipes.first { $0.focusId == focus.focusId && $0.sector == focus.sector }
    }
}

// MARK: - Region Endowment Templates

extension RegionType {
    /// Default per-turn extraction capacity for a fresh region of this
    /// type. RegionCatalog seeds each zone explicitly; this template only
    /// fills a region the catalog left empty (scenario tools, tests).
    var defaultEndowments: [StrategicResource: Int] {
        switch self {
        case .capital:
            // Administrative — modest grain baseline
            return [.grain: 3]
        case .industrial:
            // Fab belt — energy + mature-node components
            return [.energy: 6, .components: 2]
        case .agricultural:
            // Farming region — grain
            return [.grain: 9]
        case .border:
            // Frontier — modest energy + components
            return [.energy: 3, .components: 1]
        case .autonomous:
            // Often holds energy deposits the center wants
            return [.energy: 4]
        case .coastal:
            // Ports + offshore energy
            return [.energy: 6]
        case .extractive:
            // Mining-heavy — energy + rare-earth components
            return [.energy: 7, .components: 3]
        }
    }
}
