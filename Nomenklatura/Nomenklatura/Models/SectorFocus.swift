//
//  SectorFocus.swift
//  Nomenklatura
//
//  Production focus options for each economic sector. Each sector has four
//  focus choices that determine what the sector produces and which national
//  stats benefit. Creates real trade-offs in economic planning. The 32 focuses
//  are the Year 104 set (§1.5); each keeps its slot's numbers, so the balance
//  tests run on unchanged defaults.
//

import Foundation

// MARK: - Sector Focus

/// A production focus option for an economic sector
struct SectorFocus: Codable, Identifiable {
    var id: String { "\(sector.rawValue)_\(focusId)" }
    let sector: EconomicSector
    let focusId: String
    let name: String
    let description: String
    let iconName: String

    // Effects applied per turn when this focus is active
    let effects: [String: Int]  // stat key -> change per turn

    // Trade-offs
    let sectorProductionModifier: Int  // +/- to sector production
    let sectorMoraleModifier: Int      // +/- to worker morale
    let sectorEfficiencyModifier: Int  // +/- to efficiency
    let treasuryCostPerTurn: Int       // ongoing cost (negative = income)
}

// MARK: - Focus Catalog

extension SectorFocus {

    /// All available focuses, grouped by sector
    static let allFocuses: [EconomicSector: [SectorFocus]] = [
        .heavyIndustry: heavyIndustryFocuses,
        .lightIndustry: lightIndustryFocuses,
        .agriculture: agricultureFocuses,
        .energy: energyFocuses,
        .mining: miningFocuses,
        .construction: constructionFocuses,
        .transport: transportFocuses,
        .defense: defenseFocuses
    ]

    /// Focuses available for a given sector
    static func focuses(for sector: EconomicSector) -> [SectorFocus] {
        allFocuses[sector] ?? []
    }

    /// Default focus id for a sector (first option)
    static func defaultFocusId(for sector: EconomicSector) -> String {
        // Advanced Manufacturing defaults to the components PRODUCER, not the
        // first listed focus (drones, a components CONSUMER). Components are the
        // foundational input the downstream sectors (construction/transport/
        // defense) consume; defaulting to a consumer with no producer starved
        // the whole chain on turn 1 and bled loyalty before the player made any
        // choice. (Economy audit, 2026-06.)
        if sector == .heavyIndustry { return "chip_fabs" }
        return focuses(for: sector).first?.focusId ?? "default"
    }

    // MARK: - Advanced Manufacturing

    private static let heavyIndustryFocuses: [SectorFocus] = [
        SectorFocus(
            sector: .heavyIndustry,
            focusId: "military_electronics",
            name: "Drones & Military Electronics",
            description: "Retool the lines for drones, guidance units and battlefield networks. Strengthens the army but diverts components from civilian use.",
            iconName: "airplane",
            effects: ["militaryLoyalty": 2, "industrialOutput": -1],
            sectorProductionModifier: 5,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 3
        ),
        SectorFocus(
            sector: .heavyIndustry,
            focusId: "smart_farm_machinery",
            name: "Smart Farm Machinery",
            description: "Build sensor-guided harvesters and irrigation controllers for the conglomerates. Boosts food output at the expense of military hardware.",
            iconName: "leaf.arrow.circlepath",
            effects: ["foodSupply": 2, "militaryLoyalty": -1],
            sectorProductionModifier: 3,
            sectorMoraleModifier: 5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 1
        ),
        SectorFocus(
            sector: .heavyIndustry,
            focusId: "chip_fabs",
            name: "Mature-Node Chip Fabs",
            description: "Run the Torvesk fabs flat out on mature nodes to feed every downstream sector with components. High investment, high industrial returns.",
            iconName: "memorychip",
            effects: ["industrialOutput": 3],
            sectorProductionModifier: 8,
            sectorMoraleModifier: -10,
            sectorEfficiencyModifier: 5,
            treasuryCostPerTurn: 4
        ),
        SectorFocus(
            sector: .heavyIndustry,
            focusId: "industrial_robotics",
            name: "Industrial Robotics",
            description: "Automate the assembly halls with domestic robotics. Modest gains across all sectors; the line workers notice who is being replaced.",
            iconName: "gearshape.2.fill",
            effects: ["industrialOutput": 1, "stability": 1],
            sectorProductionModifier: 2,
            sectorMoraleModifier: 0,
            sectorEfficiencyModifier: 3,
            treasuryCostPerTurn: 2
        )
    ]

    // MARK: - Agriculture & Food

    private static let agricultureFocuses: [SectorFocus] = [
        SectorFocus(
            sector: .agriculture,
            focusId: "agri_conglomerates",
            name: "State Agri-Conglomerates",
            description: "Industrial-scale state farms run from a dashboard in Dalmar. High theoretical output; poor morale and padded returns.",
            iconName: "person.3.fill",
            effects: ["foodSupply": 2, "popularSupport": -2],
            sectorProductionModifier: 5,
            sectorMoraleModifier: -15,
            sectorEfficiencyModifier: -5,
            treasuryCostPerTurn: 1
        ),
        SectorFocus(
            sector: .agriculture,
            focusId: "private_plots",
            name: "Family Farm Contracts",
            description: "Let households contract land from the conglomerates and sell through the farm-payment app. Higher morale and efficiency; lower total output and ideological risk.",
            iconName: "house.fill",
            effects: ["popularSupport": 3, "foodSupply": 1],
            sectorProductionModifier: -3,
            sectorMoraleModifier: 15,
            sectorEfficiencyModifier: 10,
            treasuryCostPerTurn: 0
        ),
        SectorFocus(
            sector: .agriculture,
            focusId: "export_crops",
            name: "Export Agribusiness",
            description: "Prioritize cash crops for the Southern Republics and Meridia. The treasury gains; the domestic food supply suffers.",
            iconName: "banknote.fill",
            effects: ["treasury": 3, "foodSupply": -2],
            sectorProductionModifier: 3,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: -2
        ),
        SectorFocus(
            sector: .agriculture,
            focusId: "rural_ecommerce",
            name: "Rural E-Commerce Cooperatives",
            description: "Village cooperatives selling through the platforms, state and private output side by side. Steady but unremarkable results.",
            iconName: "leaf.fill",
            effects: ["foodSupply": 1, "stability": 1],
            sectorProductionModifier: 0,
            sectorMoraleModifier: 0,
            sectorEfficiencyModifier: 2,
            treasuryCostPerTurn: 1
        )
    ]

    // MARK: - Consumer Industry

    private static let lightIndustryFocuses: [SectorFocus] = [
        SectorFocus(
            sector: .lightIndustry,
            focusId: "consumer_electronics",
            name: "Phones & Home Electronics",
            description: "Fill the shops with domestic phones, screens and appliances. The people notice when the shelves are full.",
            iconName: "iphone",
            effects: ["popularSupport": 3, "stability": 1],
            sectorProductionModifier: 3,
            sectorMoraleModifier: 10,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 2
        ),
        SectorFocus(
            sector: .lightIndustry,
            focusId: "export_assembly",
            name: "Export Assembly",
            description: "Run the Selveth assembly parks for foreign brands. Earns hard currency but leaves the domestic shops thin.",
            iconName: "dollarsign.arrow.circlepath",
            effects: ["treasury": 3, "popularSupport": -2],
            sectorProductionModifier: 5,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 3,
            treasuryCostPerTurn: -1
        ),
        SectorFocus(
            sector: .lightIndustry,
            focusId: "security_equipment",
            name: "Security Equipment",
            description: "Body cameras, checkpoint kit and riot gear for Public Security and the garrisons. Strengthens the forces' loyalty at the cost of civilian supply.",
            iconName: "shield.fill",
            effects: ["militaryLoyalty": 2, "popularSupport": -1],
            sectorProductionModifier: 2,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 2
        ),
        SectorFocus(
            sector: .lightIndustry,
            focusId: "smart_appliances",
            name: "Smart Meters & Appliances",
            description: "Metered flats, connected boilers and prefab fittings. Slow but steady improvement to living conditions; every meter reports.",
            iconName: "bolt.horizontal.circle.fill",
            effects: ["stability": 2, "popularSupport": 1],
            sectorProductionModifier: 0,
            sectorMoraleModifier: 5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 2
        )
    ]

    // MARK: - Energy & Power

    private static let energyFocuses: [SectorFocus] = [
        SectorFocus(
            sector: .energy,
            focusId: "coal",
            name: "Coal Power",
            description: "Cheap and abundant; the haze over the Belt and the miners' lungs pay for it. The backbone of the old grid.",
            iconName: "flame.fill",
            effects: ["industrialOutput": 2, "stability": -1],
            sectorProductionModifier: 8,
            sectorMoraleModifier: -10,
            sectorEfficiencyModifier: -5,
            treasuryCostPerTurn: 0
        ),
        SectorFocus(
            sector: .energy,
            focusId: "pipeline_gas",
            name: "Domestic Gas Fields",
            description: "Moderate cost, exportable surplus through the March pipelines. Steady energy with foreign-currency potential.",
            iconName: "drop.fill",
            effects: ["treasury": 2, "industrialOutput": 1],
            sectorProductionModifier: 3,
            sectorMoraleModifier: 0,
            sectorEfficiencyModifier: 3,
            treasuryCostPerTurn: 2
        ),
        SectorFocus(
            sector: .energy,
            focusId: "hydroelectric",
            name: "Teshar Cascade Hydro",
            description: "Expensive works on the Cascade dams pay off with efficient power. Downstream, Marzovia counts every liter.",
            iconName: "water.waves",
            effects: ["industrialOutput": 1, "stability": 1],
            sectorProductionModifier: -3,
            sectorMoraleModifier: 5,
            sectorEfficiencyModifier: 10,
            treasuryCostPerTurn: 4
        ),
        SectorFocus(
            sector: .energy,
            focusId: "nuclear",
            name: "Reactor Fleet",
            description: "Extremely expensive but delivers massive output once operational. A prestige program with strategic implications.",
            iconName: "atom",
            effects: ["industrialOutput": 3, "internationalStanding": 1],
            sectorProductionModifier: -5,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 15,
            treasuryCostPerTurn: 6
        )
    ]

    // MARK: - Mining & Rare Earths

    private static let miningFocuses: [SectorFocus] = [
        SectorFocus(
            sector: .mining,
            focusId: "rare_earths",
            name: "Rare-Earth Mining & Refining",
            description: "Feed the fabs and the refineries from the Ulmark pits. Directly supports advanced manufacturing at the cost of other extraction.",
            iconName: "cube.fill",
            effects: ["industrialOutput": 2],
            sectorProductionModifier: 5,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 1
        ),
        SectorFocus(
            sector: .mining,
            focusId: "battery_metals",
            name: "Battery Metals",
            description: "Lithium, cobalt and nickel for export and the state reserve. Enriches the treasury but does little for industry.",
            iconName: "battery.100percent",
            effects: ["treasury": 4],
            sectorProductionModifier: 0,
            sectorMoraleModifier: 0,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 2
        ),
        SectorFocus(
            sector: .mining,
            focusId: "fab_materials",
            name: "Silicon & Specialty Materials",
            description: "Wafers, gases and high-purity inputs for the fabs. Essential for the component chain and the data campuses.",
            iconName: "circle.hexagongrid.fill",
            effects: ["stability": 2, "popularSupport": 1],
            sectorProductionModifier: 3,
            sectorMoraleModifier: 0,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 1
        ),
        SectorFocus(
            sector: .mining,
            focusId: "critical_minerals",
            name: "Critical Minerals Leverage",
            description: "Withhold and ration the minerals the Concord's fabs need. Military value and standing at high cost.",
            iconName: "shield.lefthalf.filled",
            effects: ["militaryLoyalty": 2, "internationalStanding": 1],
            sectorProductionModifier: -3,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 3
        )
    ]

    // MARK: - Construction & Networks

    private static let constructionFocuses: [SectorFocus] = [
        SectorFocus(
            sector: .construction,
            focusId: "smart_estates",
            name: "Smart Housing Estates",
            description: "Build metered estates for the property crisis, every flat on the grid. Slow but meaningful improvement to popular support.",
            iconName: "house.lodge.fill",
            effects: ["popularSupport": 3, "stability": 1],
            sectorProductionModifier: 3,
            sectorMoraleModifier: 10,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 3
        ),
        SectorFocus(
            sector: .construction,
            focusId: "industrial_parks",
            name: "Industrial Parks",
            description: "Expand capacity with new parks and assembly halls. Boosts output but costs heavily.",
            iconName: "wrench.and.screwdriver.fill",
            effects: ["industrialOutput": 3],
            sectorProductionModifier: 5,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 5,
            treasuryCostPerTurn: 4
        ),
        SectorFocus(
            sector: .construction,
            focusId: "digital_infrastructure",
            name: "Networks & Data Centers",
            description: "Fiber, towers and the fenced data campuses. Benefits every sector through connectivity; the records concentrate.",
            iconName: "antenna.radiowaves.left.and.right",
            effects: ["stability": 2, "industrialOutput": 1],
            sectorProductionModifier: 0,
            sectorMoraleModifier: 5,
            sectorEfficiencyModifier: 5,
            treasuryCostPerTurn: 3
        ),
        SectorFocus(
            sector: .construction,
            focusId: "security_installations",
            name: "Police Stations & Checkpoints",
            description: "Build the posts, gates and holding centers Public Security asks for. Strengthens the forces' loyalty; the public pays for it.",
            iconName: "shield.checkered",
            effects: ["militaryLoyalty": 3, "popularSupport": -1],
            sectorProductionModifier: 0,
            sectorMoraleModifier: -10,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 4
        )
    ]

    // MARK: - Logistics & Transport

    private static let transportFocuses: [SectorFocus] = [
        SectorFocus(
            sector: .transport,
            focusId: "high_speed_rail",
            name: "High-Speed Rail",
            description: "Extend the fast lines between Kestrane, the Belt and the coast. Boosts industrial efficiency; every ticket is real-name.",
            iconName: "train.side.front.car",
            effects: ["industrialOutput": 2, "stability": 1],
            sectorProductionModifier: 5,
            sectorMoraleModifier: 0,
            sectorEfficiencyModifier: 5,
            treasuryCostPerTurn: 3
        ),
        SectorFocus(
            sector: .transport,
            focusId: "delivery_logistics",
            name: "Delivery & Last-Mile Logistics",
            description: "Depots, courier fleets and the apps that dispatch them. Improves regional connectivity and popular satisfaction.",
            iconName: "box.truck.fill",
            effects: ["popularSupport": 2, "stability": 1],
            sectorProductionModifier: 3,
            sectorMoraleModifier: 5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 2
        ),
        SectorFocus(
            sector: .transport,
            focusId: "ports",
            name: "Selveth Container Ports",
            description: "Invest in the Ostral terminals. Opens trade capacity and earns foreign currency.",
            iconName: "ferry.fill",
            effects: ["treasury": 2, "internationalStanding": 1],
            sectorProductionModifier: 0,
            sectorMoraleModifier: 0,
            sectorEfficiencyModifier: 3,
            treasuryCostPerTurn: 3
        ),
        SectorFocus(
            sector: .transport,
            focusId: "frontier_logistics",
            name: "Frontier Logistics",
            description: "Prioritize supply lines to the March garrisons and the border. Strengthens readiness at civilian expense.",
            iconName: "shippingbox.fill",
            effects: ["militaryLoyalty": 2, "popularSupport": -1],
            sectorProductionModifier: -3,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 3
        )
    ]

    // MARK: - Defense & Security Industry

    private static let defenseFocuses: [SectorFocus] = [
        SectorFocus(
            sector: .defense,
            focusId: "conventional_forces",
            name: "Conventional Modernization",
            description: "Rifles, armor and artillery for the line regiments. Reliable, moderate-cost strengthening of the army.",
            iconName: "scope",
            effects: ["militaryLoyalty": 3],
            sectorProductionModifier: 5,
            sectorMoraleModifier: 0,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 3
        ),
        SectorFocus(
            sector: .defense,
            focusId: "missiles_space",
            name: "Missiles & Space",
            description: "The deterrent and the launch program. Enormous cost but unmatched leverage and prestige.",
            iconName: "bolt.shield.fill",
            effects: ["internationalStanding": 3, "militaryLoyalty": 1],
            sectorProductionModifier: -5,
            sectorMoraleModifier: -10,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 6
        ),
        SectorFocus(
            sector: .defense,
            focusId: "surveillance_systems",
            name: "Surveillance Systems",
            description: "Cameras, sniffers and fusion software for the Grid, and for export. Buys the apparatus capacity, not public calm.",
            iconName: "eye.fill",
            effects: [:],
            sectorProductionModifier: 0,
            sectorMoraleModifier: -5,
            sectorEfficiencyModifier: 5,
            treasuryCostPerTurn: 3
        ),
        SectorFocus(
            sector: .defense,
            focusId: "emergency_management",
            name: "Emergency Management",
            description: "Shelters, flood works and the emergency services the dams and the typhoon coast need. Improves stability and public confidence.",
            iconName: "person.badge.shield.checkmark.fill",
            effects: ["stability": 3, "popularSupport": 1],
            sectorProductionModifier: -3,
            sectorMoraleModifier: 5,
            sectorEfficiencyModifier: 0,
            treasuryCostPerTurn: 2
        )
    ]
}
