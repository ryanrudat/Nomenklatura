//
//  EconomicAction.swift
//  Nomenklatura
//
//  Position-gated economic planning actions following Soviet Gosplan structure.
//  Modeled on centralized economic planning with quota systems and resource allocation.
//

import Foundation

// MARK: - Economic Action Category

/// Categories of economic actions based on Gosplan organizational structure
enum EconomicActionCategory: String, Codable, CaseIterable {
    case production      // Position 1-2: Factory floor, quota implementation
    case planning        // Position 2-3: Production targets, labor allocation
    case allocation      // Position 3-4: Resource distribution, priority sectors
    case reform          // Position 4-5: Structural changes, modernization
    case strategic       // Position 5-6: Five-year plans, major initiatives
    case supreme         // Position 7+: Economic policy direction, system changes

    var displayName: String {
        switch self {
        case .production: return "Production"
        case .planning: return "Planning"
        case .allocation: return "Allocation"
        case .reform: return "Reform"
        case .strategic: return "Strategic"
        case .supreme: return "Supreme Economic Authority"
        }
    }

    var minimumPositionIndex: Int {
        switch self {
        case .production: return 1
        case .planning: return 2
        case .allocation: return 3
        case .reform: return 4
        case .strategic: return 5
        case .supreme: return 7
        }
    }

    var gosplanEquivalent: String {
        switch self {
        case .production: return "Factory Manager"
        case .planning: return "Regional Planner"
        case .allocation: return "Sector Coordinator"
        case .reform: return "Deputy Minister"
        case .strategic: return "State Plan Deputy Chairman"
        case .supreme: return "State Plan Chairman"
        }
    }
}

// MARK: - Economic Target Type

/// What the economic action targets
enum EconomicTargetType: String, Codable {
    case region         // Target a specific region
    case sector         // Target economic sector (industry, agriculture, etc.)
    case enterprise     // Target specific enterprise/factory
    case tradePartner   // Target foreign trade relationship
    case budget         // Target budget allocation
    case none           // No specific target
}

// MARK: - Economic Sector

/// Economic sectors for targeting
enum EconomicSector: String, Codable, CaseIterable, Identifiable {
    var id: String { rawValue }

    case heavyIndustry      // Advanced Manufacturing: chip fabs, robotics, drones
    case lightIndustry      // Consumer Industry: phones, assembly, security kit
    case agriculture        // Agriculture & Food: conglomerates, farm contracts
    case energy             // Energy & Power: coal, gas, hydro, reactors
    case mining             // Mining & Rare Earths
    case construction       // Construction & Networks: estates, data centers
    case transport          // Logistics & Transport: rail, couriers, ports
    case defense            // Defense & Security Industry

    var displayName: String {
        switch self {
        case .heavyIndustry: return "Advanced Manufacturing"
        case .lightIndustry: return "Consumer Industry"
        case .agriculture: return "Agriculture & Food"
        case .energy: return "Energy & Power"
        case .mining: return "Mining & Rare Earths"
        case .construction: return "Construction & Networks"
        case .transport: return "Logistics & Transport"
        case .defense: return "Defense & Security Industry"
        }
    }

    var iconName: String {
        switch self {
        case .heavyIndustry: return "memorychip"
        case .lightIndustry: return "iphone"
        case .agriculture: return "leaf.fill"
        case .energy: return "bolt.fill"
        case .mining: return "mountain.2.fill"
        case .construction: return "antenna.radiowaves.left.and.right"
        case .transport: return "shippingbox.fill"
        case .defense: return "shield.lefthalf.filled"
        }
    }

    /// Primary stat this sector affects
    var primaryEffect: String {
        switch self {
        case .heavyIndustry: return "industrialOutput"
        case .lightIndustry: return "popularSupport"
        case .agriculture: return "foodSupply"
        case .energy: return "industrialOutput"
        case .mining: return "treasury"
        case .construction: return "stability"
        case .transport: return "gdpIndex"
        case .defense: return "militaryLoyalty"
        }
    }

    /// Secondary stat this sector affects
    var secondaryEffect: String {
        switch self {
        case .heavyIndustry: return "gdpIndex"
        case .lightIndustry: return "treasury"
        case .agriculture: return "stability"
        case .energy: return "gdpIndex"
        case .mining: return "industrialOutput"
        case .construction: return "popularSupport"
        case .transport: return "industrialOutput"
        case .defense: return "stability"
        }
    }

    /// How investment-heavy this sector is (affects treasury drain)
    var investmentCost: Int {
        switch self {
        case .heavyIndustry: return 4
        case .lightIndustry: return 2
        case .agriculture: return 2
        case .energy: return 5
        case .mining: return 3
        case .construction: return 4
        case .transport: return 5
        case .defense: return 6
        }
    }

    /// How many workers this sector employs (affects unemployment)
    var laborIntensity: Int {
        switch self {
        case .heavyIndustry: return 4
        case .lightIndustry: return 5
        case .agriculture: return 4
        case .energy: return 2
        case .mining: return 3
        case .construction: return 5
        case .transport: return 3
        case .defense: return 3
        }
    }

    /// Which sectors support this sector's production
    var dependencies: [EconomicSector] {
        switch self {
        case .heavyIndustry: return [.energy, .mining]
        case .lightIndustry: return [.heavyIndustry, .agriculture]
        case .agriculture: return [.energy, .transport]
        case .energy: return [.mining, .transport]
        case .mining: return [.energy, .transport]
        case .construction: return [.heavyIndustry, .transport]
        case .transport: return [.energy, .heavyIndustry]
        case .defense: return [.heavyIndustry, .energy]
        }
    }
}

// MARK: - Sector Performance Tracking

/// Tracks individual sector performance
struct SectorPerformance: Codable {
    var sectorId: String
    var productionLevel: Int = 50       // 0-100, current output
    var investmentLevel: Int = 50       // 0-100, recent investment
    var workerMorale: Int = 50          // 0-100, affects productivity
    var efficiency: Int = 50            // 0-100, tech/management level

    /// Calculate actual output based on all factors
    var actualOutput: Int {
        let base = productionLevel
        let moraleModifier = (workerMorale - 50) / 10  // -5 to +5
        let efficiencyModifier = (efficiency - 50) / 10  // -5 to +5
        return max(0, min(100, base + moraleModifier + efficiencyModifier))
    }

    /// Sector health description
    var healthDescription: String {
        let output = actualOutput
        if output >= 80 { return "Exceeding quotas" }
        if output >= 60 { return "Meeting targets" }
        if output >= 40 { return "Underperforming" }
        if output >= 20 { return "Crisis conditions" }
        return "Collapsed"
    }
}

// MARK: - Five-Year Plan State

/// The real target state behind the `five_year_plan` action: per-sector
/// output targets are fixed at adoption and reviewed once when the cycle
/// ends (EconomicActionService.evaluateFiveYearPlanIfDue). Stored JSON-encoded
/// in `game.variables["five_year_plan_state"]`.
struct FiveYearPlanState: Codable {
    let startTurn: Int
    let endTurn: Int                 // Cycle-end review fires when this turn resolves
    let ambitious: Bool              // Ambitious plans double the review's swings
    let targets: [String: Int]       // EconomicSector rawValue → target actualOutput

    /// Sectors whose REPORTED output meets or beats their target. The Plan is
    /// reviewed on the ministries' returns, padding and all (see
    /// Game.reportedSectorOutput).
    func metTargetCount(in game: Game) -> Int {
        targets.reduce(0) { count, entry in
            guard let sector = EconomicSector(rawValue: entry.key) else { return count }
            return count + (game.reportedSectorOutput(for: sector) >= entry.value ? 1 : 0)
        }
    }
}

// MARK: - Economic Effects

/// Effects from economic actions
struct EconomicEffects: Codable {
    // National economic effects
    var treasuryChange: Int = 0
    var industrialOutputChange: Int = 0
    var foodSupplyChange: Int = 0
    var stabilityChange: Int = 0

    // Support effects
    var popularSupportChange: Int = 0
    var eliteLoyaltyChange: Int = 0
    var militaryLoyaltyChange: Int = 0

    // Personal effects
    var standingChange: Int = 0
    var networkChange: Int = 0
    var patronFavorChange: Int = 0

    // Regional effects (applied to target region)
    var regionalIndustryChange: Int = 0
    var regionalAgricultureChange: Int = 0
    var regionalLoyaltyChange: Int = 0

    // Trade effects
    var internationalStandingChange: Int = 0

    // Flags
    var createsFlag: String? = nil
    var removesFlag: String? = nil
    var triggersEvent: String? = nil

    // Special outcomes
    var startsProject: Bool = false
    var completesQuota: Bool = false
    var causesShortage: Bool = false
}

// MARK: - Sector Impact

/// What a sector-targeted action does to the sector itself. Production and
/// efficiency kicks fade back toward the sector's steady state; investment
/// lasts (it depreciates slowly and raises where the sector settles).
struct SectorImpact: Equatable {
    var production: Int = 0
    var efficiency: Int = 0
    var investment: Int = 0
}

extension EconomicAction {
    /// The sector this action works on: its own fixed sector, else the one
    /// the player picked.
    func effectiveSector(picked: EconomicSector?) -> EconomicSector? {
        targetSector ?? picked
    }

    /// The action's effect on its target sector, or nil when it has none.
    func sectorImpact(succeeded: Bool) -> SectorImpact? {
        switch id {
        case "propose_modernization":
            return succeeded
                ? SectorImpact(production: 5, efficiency: 10, investment: 25)
                : SectorImpact(investment: 10)
        case "agricultural_reform":
            return succeeded
                ? SectorImpact(production: 8, efficiency: 5, investment: 10)
                : SectorImpact(production: -5)
        case "nationalize_sector":
            // The efficiency drag is the nationalization hook's; the state's
            // capital arrives with the takeover.
            return succeeded ? SectorImpact(investment: 15) : nil
        case "abandon_sector":
            return succeeded ? SectorImpact(production: -10, investment: -40) : nil
        case "launch_electrification_campaign":
            return succeeded
                ? SectorImpact(production: 10, efficiency: 5, investment: 30)
                : SectorImpact(investment: 10)
        default:
            return nil
        }
    }
}

// MARK: - Economic Action Variant

/// A selectable alternate profile for an action (ambition toggle, source choice).
/// The action's own numbers are the default; each variant swaps in its own
/// success chance, risk level, and effect profiles while sharing the action's
/// cooldown, AP cost, and approval requirements.
struct EconomicActionVariant: Identifiable, Codable {
    let id: String
    let name: String                    // Short toggle label, e.g. "Stakhanovite Push"
    let detail: String                  // One-line description of the trade-off
    let baseSuccessChance: Int          // 0-100
    let riskLevel: EconomicRiskLevel
    let successEffects: EconomicEffects
    let failureEffects: EconomicEffects
}

// MARK: - Economic Risk Level

enum EconomicRiskLevel: String, Codable {
    case routine        // Standard operations
    case moderate       // Some political risk
    case significant    // Notable consequences if failed
    case major          // Major political/economic fallout
    case systemic       // Could destabilize the system

    var displayName: String {
        switch self {
        case .routine: return "Routine"
        case .moderate: return "Moderate"
        case .significant: return "Significant"
        case .major: return "Major"
        case .systemic: return "Systemic"
        }
    }
}

// MARK: - Economic Action

/// A position-gated economic planning action
struct EconomicAction: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let detailedDescription: String
    let iconName: String
    let actionVerb: String              // "Set", "Allocate", "Reform", etc.

    let category: EconomicActionCategory
    let minimumPositionIndex: Int
    let targetType: EconomicTargetType
    let targetSector: EconomicSector?   // If targeting a specific sector
    let requiredTrack: String?          // "economicPlanning" for some actions

    let cooldownTurns: Int
    let executionTurns: Int             // Some actions take multiple turns

    /// Action-point cost charged on execution. Economic actions draw from the
    /// same per-turn AP pool as every other action surface (flat 1 by default;
    /// omitted from the definitions below so all 31 actions inherit it).
    var costAP: Int = 1
    let baseSuccessChance: Int          // 0-100
    let riskLevel: EconomicRiskLevel

    let requiresCommitteeApproval: Bool
    let canBeDecree: Bool               // Can be issued as General Secretary decree

    let successEffects: EconomicEffects
    let failureEffects: EconomicEffects

    /// Alternate execution profiles (ambition toggle / source choice).
    /// Empty for single-profile actions; omitted from most definitions below.
    var variants: [EconomicActionVariant] = []

    /// Look up a variant by id (nil id or unknown id means the default profile).
    func variant(withId variantId: String?) -> EconomicActionVariant? {
        guard let variantId else { return nil }
        return variants.first { $0.id == variantId }
    }

    /// Check if action is available for the player's position and track.
    /// Position gating is permissive: player at 8 (Chairman) passes all current actions
    /// (max minimumPositionIndex is 7). Phase 3+ mechanics use this for gating new actions.
    func isAvailable(forPosition position: Int, track: String?) -> Bool {
        guard position >= minimumPositionIndex else { return false }
        if let required = requiredTrack {
            return track == required || position >= 6
        }
        return true
    }
}

// MARK: - Economic Action Definitions

extension EconomicAction {

    /// All defined economic actions (15 actions; several carry selectable variants)
    static let allActions: [EconomicAction] = [
        // TIER 1-2: Production Actions (Factory Manager Level)
        EconomicAction(
            id: "meet_quota",
            name: "Set Production Quotas",
            description: "Set and enforce production targets",
            detailedDescription: "Push workers and resources to meet production targets. Safe quotas bring steady recognition; a Pacesetter push risks burnout and quality issues for far greater rewards.",
            iconName: "checkmark.circle.fill",
            actionVerb: "Set",
            category: .production,
            minimumPositionIndex: 1,
            targetType: .enterprise,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 1,
            executionTurns: 1,
            baseSuccessChance: 70,
            riskLevel: .moderate,
            requiresCommitteeApproval: false,
            canBeDecree: false,
            successEffects: EconomicEffects(industrialOutputChange: 2, standingChange: 5),
            failureEffects: EconomicEffects(stabilityChange: -1, standingChange: -5),
            variants: [
                EconomicActionVariant(
                    id: "stakhanovite",
                    name: "Pacesetter Push",
                    detail: "Emulate the Pacesetter brigades by dramatically exceeding quotas. High risk of burnout and quality issues, but great rewards if successful.",
                    baseSuccessChance: 45,
                    riskLevel: .significant,
                    successEffects: EconomicEffects(industrialOutputChange: 5, popularSupportChange: 2, standingChange: 10),
                    failureEffects: EconomicEffects(industrialOutputChange: -3, popularSupportChange: -3, standingChange: -8)
                )
            ]
        ),

        EconomicAction(
            id: "falsify_reports",
            name: "Falsify Production Reports",
            description: "Inflate numbers to meet targets",
            detailedDescription: "Submit fraudulent reports showing quotas met. Common practice, but the fraud stays in the files: a state audit launched while the falsified figures are still fresh will expose you.",
            iconName: "doc.badge.ellipsis",
            actionVerb: "Falsify",
            category: .production,
            minimumPositionIndex: 1,
            targetType: .enterprise,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 2,
            executionTurns: 1,
            baseSuccessChance: 75,
            riskLevel: .significant,
            requiresCommitteeApproval: false,
            canBeDecree: false,
            successEffects: EconomicEffects(standingChange: 5, createsFlag: "falsified_reports"),
            failureEffects: EconomicEffects(stabilityChange: -2, standingChange: -15)
        ),

        // TIER 3-4: Allocation Actions (Sector Coordinator Level)
        EconomicAction(
            id: "reallocate_budget",
            name: "Reallocate Ministry Budget",
            description: "Shift resources between priorities",
            detailedDescription: "Redirect scarce resources through the planning bureaucracy — shuffling ministry budgets, authorizing foreign imports, or transferring labor between sectors. Creates winners and losers in the system.",
            iconName: "arrow.left.arrow.right.circle.fill",
            actionVerb: "Reallocate",
            category: .allocation,
            minimumPositionIndex: 4,
            targetType: .budget,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 4,
            executionTurns: 1,
            baseSuccessChance: 60,
            riskLevel: .significant,
            requiresCommitteeApproval: false,
            canBeDecree: false,
            successEffects: EconomicEffects(treasuryChange: 3, eliteLoyaltyChange: -2, standingChange: 3),
            failureEffects: EconomicEffects(eliteLoyaltyChange: -3, standingChange: -5),
            variants: [
                EconomicActionVariant(
                    id: "imports",
                    name: "Foreign Imports",
                    detail: "Grant permission to import foreign machinery or technology. May be seen as admitting domestic shortcomings.",
                    baseSuccessChance: 65,
                    riskLevel: .moderate,
                    successEffects: EconomicEffects(treasuryChange: -3, industrialOutputChange: 4, internationalStandingChange: 2),
                    failureEffects: EconomicEffects(standingChange: -3)
                ),
                EconomicActionVariant(
                    id: "labor",
                    name: "Labor Transfer",
                    detail: "Transfer workers between sectors based on plan priorities. May cause resentment but fulfills directives.",
                    baseSuccessChance: 75,
                    riskLevel: .moderate,
                    successEffects: EconomicEffects(industrialOutputChange: 3, popularSupportChange: -2),
                    failureEffects: EconomicEffects(stabilityChange: -2, popularSupportChange: -5)
                )
            ]
        ),

        // TIER 4-5: Reform Actions (Deputy Minister Level)
        EconomicAction(
            id: "propose_modernization",
            name: "Propose Modernization Program",
            description: "Plan industrial modernization",
            detailedDescription: "Submit comprehensive plan to modernize production methods. Requires significant investment but promises long-term gains.",
            iconName: "arrow.triangle.2.circlepath.circle.fill",
            actionVerb: "Propose",
            category: .reform,
            minimumPositionIndex: 4,
            targetType: .sector,
            targetSector: nil,
            requiredTrack: "economicPlanning",
            cooldownTurns: 5,
            executionTurns: 3,
            baseSuccessChance: 55,
            riskLevel: .significant,
            requiresCommitteeApproval: true,
            canBeDecree: false,
            successEffects: EconomicEffects(treasuryChange: -5, industrialOutputChange: 8, standingChange: 10, startsProject: true),
            failureEffects: EconomicEffects(treasuryChange: -3, standingChange: -8)
        ),

        EconomicAction(
            id: "agricultural_reform",
            name: "Agricultural Reform Initiative",
            description: "Restructure collective farming",
            detailedDescription: "Propose changes to collective farm organization and the procurement system — adjusting quotas, incentives, and payment structures. Can increase output but risks political backlash from ideological purists.",
            iconName: "leaf.arrow.triangle.circlepath",
            actionVerb: "Reform",
            category: .reform,
            minimumPositionIndex: 5,
            targetType: .sector,
            targetSector: .agriculture,
            requiredTrack: nil,
            cooldownTurns: 6,
            executionTurns: 3,
            baseSuccessChance: 50,
            riskLevel: .major,
            requiresCommitteeApproval: true,
            canBeDecree: false,
            successEffects: EconomicEffects(foodSupplyChange: 10, popularSupportChange: 5, standingChange: 8, regionalAgricultureChange: 10),
            failureEffects: EconomicEffects(stabilityChange: -3, standingChange: -10)
        ),

        EconomicAction(
            id: "price_adjustment",
            name: "Adjust State Prices",
            description: "Modify controlled prices",
            detailedDescription: "Propose adjustments to state-controlled prices. Can reduce shortages but may cause inflation fears.",
            iconName: "dollarsign.circle.fill",
            actionVerb: "Adjust",
            category: .reform,
            minimumPositionIndex: 5,
            targetType: .none,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 4,
            executionTurns: 1,
            baseSuccessChance: 60,
            riskLevel: .significant,
            requiresCommitteeApproval: true,
            canBeDecree: false,
            successEffects: EconomicEffects(treasuryChange: 5, popularSupportChange: -3, standingChange: 5),
            failureEffects: EconomicEffects(stabilityChange: -3, popularSupportChange: -8)
        ),

        EconomicAction(
            id: "create_enterprise",
            name: "Create New State Enterprise",
            description: "Establish new production facility",
            detailedDescription: "Propose creation of new state enterprise. Requires substantial investment and labor allocation.",
            iconName: "building.fill",
            actionVerb: "Create",
            category: .reform,
            minimumPositionIndex: 5,
            targetType: .region,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 8,
            executionTurns: 5,
            baseSuccessChance: 60,
            riskLevel: .major,
            requiresCommitteeApproval: true,
            canBeDecree: false,
            successEffects: EconomicEffects(treasuryChange: -10, industrialOutputChange: 10, standingChange: 10, startsProject: true),
            failureEffects: EconomicEffects(treasuryChange: -5, standingChange: -10)
        ),

        // TIER 5-6: Strategic Actions (Gosplan Deputy Chairman Level)
        EconomicAction(
            id: "five_year_plan",
            name: "Draft Five-Year Plan",
            description: "Create comprehensive economic plan",
            detailedDescription: "Lead the development of the next Five-Year Plan. Adoption fixes real output targets for every sector; when the cycle ends, the Plan is reviewed against them — triumph brings glory, failure invites blame.",
            iconName: "calendar.badge.clock",
            actionVerb: "Draft",
            category: .strategic,
            minimumPositionIndex: 5,
            targetType: .none,
            targetSector: nil,
            requiredTrack: "economicPlanning",
            cooldownTurns: 26,  // Once per "year"
            executionTurns: 3,
            baseSuccessChance: 65,
            riskLevel: .systemic,
            requiresCommitteeApproval: true,
            canBeDecree: false,
            // The Plan's real payoff/punishment comes at cycle end, when the
            // per-sector targets set at adoption are reviewed (see
            // EconomicActionService.evaluateFiveYearPlanIfDue). Adoption
            // itself yields only the political dividend of the act.
            successEffects: EconomicEffects(stabilityChange: 3, standingChange: 15),
            failureEffects: EconomicEffects(stabilityChange: -5, standingChange: -15),
            variants: [
                EconomicActionVariant(
                    id: "ambitious",
                    name: "Ambitious Targets",
                    detail: "Announce heroic targets well above realistic output. The cycle-end review is doubled in both directions: triumph brings twice the glory, failure twice the blame.",
                    baseSuccessChance: 45,
                    riskLevel: .major,
                    successEffects: EconomicEffects(popularSupportChange: -3, standingChange: 12),
                    failureEffects: EconomicEffects(stabilityChange: -5, popularSupportChange: -8, standingChange: -15)
                )
            ]
        ),

        EconomicAction(
            id: "crisis_mobilization",
            name: "Economic Crisis Mobilization",
            description: "Emergency economic measures",
            detailedDescription: "Formally declare a state of economic emergency, granting extraordinary powers to redirect resources, requisition supplies, and override normal planning procedures. A drastic measure that signals crisis but enables rapid response. Use sparingly.",
            iconName: "exclamationmark.shield.fill",
            actionVerb: "Mobilize",
            category: .strategic,
            minimumPositionIndex: 6,
            targetType: .none,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 10,
            executionTurns: 1,
            baseSuccessChance: 80,
            riskLevel: .systemic,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: EconomicEffects(treasuryChange: 5, industrialOutputChange: 10, stabilityChange: -3, popularSupportChange: -5, standingChange: 10),
            failureEffects: EconomicEffects(stabilityChange: -10, standingChange: -15)
        ),

        // TIER 7+: Supreme Economic Authority (Gosplan Chairman Level)
        EconomicAction(
            id: "nationalize_sector",
            name: "Nationalize Sector",
            description: "Bring sector under state control",
            detailedDescription: "Complete nationalization of any remaining private or cooperative elements in a sector. The state permanently skims the sector's output into the treasury, but bureaucratic management degrades its efficiency for good.",
            iconName: "building.2.crop.circle.fill",
            actionVerb: "Nationalize",
            category: .supreme,
            minimumPositionIndex: 7,
            targetType: .sector,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 15,
            executionTurns: 3,
            baseSuccessChance: 85,
            riskLevel: .systemic,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: EconomicEffects(treasuryChange: 10, industrialOutputChange: -3, stabilityChange: -5, popularSupportChange: -10, standingChange: 8),
            failureEffects: EconomicEffects(stabilityChange: -10, popularSupportChange: -15, standingChange: -15)
        ),

        EconomicAction(
            id: "abandon_sector",
            name: "Abandon Sector Investments",
            description: "Cut losses on failing sector",
            detailedDescription: "Officially recognize that a sector has failed and redirect resources. Admission of planning failure.",
            iconName: "xmark.circle.fill",
            actionVerb: "Abandon",
            category: .supreme,
            minimumPositionIndex: 7,
            targetType: .sector,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 10,
            executionTurns: 1,
            baseSuccessChance: 100,
            riskLevel: .major,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: EconomicEffects(treasuryChange: 8, standingChange: -10),
            failureEffects: EconomicEffects()
        ),

        EconomicAction(
            id: "command_economy_reform",
            name: "Reform Command Economy",
            description: "Fundamental economic restructuring",
            detailedDescription: "Propose systemic changes to the command economy model. On success the Economic Constitution is revised one stage toward liberalization — the regime's real reform ladder, with all its shocks and consequences. The most politically dangerous economic action.",
            iconName: "arrow.3.trianglepath",
            actionVerb: "Reform",
            category: .supreme,
            minimumPositionIndex: 7,
            targetType: .none,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 26,
            executionTurns: 5,
            baseSuccessChance: 40,
            riskLevel: .systemic,
            requiresCommitteeApproval: true,
            canBeDecree: false,
            // Success routes through the ReformLaws economic-constitution
            // ladder (see EconomicActionService.advanceEconomicConstitution):
            // the axis change applies its own regime shocks and scheduled
            // consequences, so the action itself pays only the personal
            // political dividend.
            successEffects: EconomicEffects(standingChange: 20),
            failureEffects: EconomicEffects(stabilityChange: -15, eliteLoyaltyChange: -10, standingChange: -25)
        ),

        // TIER 6+: Economic System Reform Actions (Era-Appropriate 1940s-60s)
        EconomicAction(
            id: "strengthen_central_planning",
            name: "Strengthen Central Planning",
            description: "Tighten state control over production",
            detailedDescription: """
                Reassert central planning authority over production decisions. Reduce \
                regional autonomy and enterprise discretion in favor of strict quota \
                compliance. Appeals to ideological purists but may reduce economic \
                efficiency and worker initiative.
                """,
            iconName: "building.columns.fill",
            actionVerb: "Strengthen",
            category: .strategic,
            minimumPositionIndex: 6,
            targetType: .none,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 8,
            executionTurns: 2,
            baseSuccessChance: 70,
            riskLevel: .significant,
            requiresCommitteeApproval: true,
            canBeDecree: false,
            successEffects: EconomicEffects(
                industrialOutputChange: -2,
                stabilityChange: 5,
                eliteLoyaltyChange: 5,
                standingChange: 5,
                createsFlag: "strengthened_planning"
            ),
            failureEffects: EconomicEffects(
                industrialOutputChange: -5,
                popularSupportChange: -5,
                standingChange: -8
            )
        ),

        EconomicAction(
            id: "establish_industrial_zone",
            name: "Establish Industrial Development Zone",
            description: "Create zone for foreign trade and investment",
            detailedDescription: """
                Designate a coastal or border region as an Industrial Development Zone \
                with special provisions for foreign trade and joint ventures. Attracts \
                foreign capital and technology while containing capitalist influences \
                to a defined area. A pragmatic approach that may draw ideological fire.
                """,
            iconName: "building.2.fill",
            actionVerb: "Establish",
            category: .strategic,
            minimumPositionIndex: 6,
            targetType: .region,
            targetSector: nil,
            requiredTrack: nil,
            cooldownTurns: 12,
            executionTurns: 4,
            baseSuccessChance: 50,
            riskLevel: .major,
            requiresCommitteeApproval: true,
            canBeDecree: false,
            successEffects: EconomicEffects(
                treasuryChange: 10,
                industrialOutputChange: 8,
                stabilityChange: -2,
                standingChange: 10,
                internationalStandingChange: 5,
                createsFlag: "industrial_development_zone",
                startsProject: true
            ),
            failureEffects: EconomicEffects(
                treasuryChange: -5,
                stabilityChange: -5,
                standingChange: -10
            )
        ),

        EconomicAction(
            id: "launch_electrification_campaign",
            name: "Launch Electrification Campaign",
            description: "Major infrastructure program for rural power",
            detailedDescription: """
                Initiate a nationwide campaign to bring electrical power to rural \
                areas and expand industrial capacity. 'Communism is Soviet power plus \
                electrification of the whole country.' A massive undertaking requiring \
                sustained investment and organization.
                """,
            iconName: "bolt.circle.fill",
            actionVerb: "Launch",
            category: .supreme,
            minimumPositionIndex: 7,
            targetType: .none,
            targetSector: .energy,
            requiredTrack: nil,
            cooldownTurns: 20,
            executionTurns: 6,
            baseSuccessChance: 55,
            riskLevel: .systemic,
            requiresCommitteeApproval: true,
            canBeDecree: true,
            successEffects: EconomicEffects(
                treasuryChange: -15,
                industrialOutputChange: 15,
                foodSupplyChange: 5,
                popularSupportChange: 10,
                standingChange: 15,
                createsFlag: "electrification_campaign",
                startsProject: true
            ),
            failureEffects: EconomicEffects(
                treasuryChange: -10,
                stabilityChange: -8,
                standingChange: -15
            )
        )
    ]

    /// Get actions available for a position
    static func actions(forPosition position: Int, track: String? = nil) -> [EconomicAction] {
        allActions.filter { $0.isAvailable(forPosition: position, track: track) }
    }

    /// Get actions by category
    static func actions(inCategory category: EconomicActionCategory) -> [EconomicAction] {
        allActions.filter { $0.category == category }
    }
}

// MARK: - Foreign Loan

/// A foreign loan taken from another country or international institution
struct ForeignLoan: Codable, Identifiable {
    let id: UUID
    let lenderId: String        // Country ID or "imf"/"world_bank"
    let lenderName: String
    let principalAmount: Int    // Original loan amount (treasury boost)
    let interestRate: Int       // % per turn (2-8%)
    let turnTaken: Int
    let durationTurns: Int      // Repayment period
    var remainingPrincipal: Int // Decreases as you pay
    var totalInterestPaid: Int  // Running total

    var paymentPerTurn: Int {
        let interest = remainingPrincipal * interestRate / 100
        let principalPayment = principalAmount / durationTurns
        return interest + principalPayment
    }

    var principalPaymentPerTurn: Int {
        principalAmount / durationTurns
    }

    var interestPaymentPerTurn: Int {
        remainingPrincipal * interestRate / 100
    }

    var isFullyPaid: Bool { remainingPrincipal <= 0 }

    var turnsRemaining: Int {
        guard principalPaymentPerTurn > 0 else { return 0 }
        return max(0, (remainingPrincipal + principalPaymentPerTurn - 1) / principalPaymentPerTurn)
    }

    init(lenderId: String, lenderName: String, principalAmount: Int, interestRate: Int, turnTaken: Int, durationTurns: Int) {
        self.id = UUID()
        self.lenderId = lenderId
        self.lenderName = lenderName
        self.principalAmount = principalAmount
        self.interestRate = interestRate
        self.turnTaken = turnTaken
        self.durationTurns = durationTurns
        self.remainingPrincipal = principalAmount
        self.totalInterestPaid = 0
    }
}

// MARK: - Loan Source

/// Available loan sources with their terms and conditions
struct LoanSource: Identifiable {
    let id: String
    let lenderId: String
    let lenderName: String
    let category: LoanCategory
    let minInterestRate: Int
    let maxInterestRate: Int
    let maxAmount: Int
    let durationTurns: Int
    let requiredRelationship: Int    // Minimum relationship score needed
    let conditions: [String]         // Human-readable conditions

    enum LoanCategory: String {
        case socialist      // Low interest, few conditions
        case western        // Medium interest, economic conditions
        case institutional  // Higher interest, strict conditions
    }

    /// Calculate actual interest rate based on relationship
    func interestRate(forRelationship relationship: Int) -> Int {
        let range = maxInterestRate - minInterestRate
        let relationshipFactor = max(0, min(100, relationship + 100)) // Normalize -100..100 to 0..200
        let reduction = range * relationshipFactor / 200
        return max(minInterestRate, maxInterestRate - reduction)
    }

    /// All available loan sources
    static let allSources: [LoanSource] = [
        // Socialist bloc
        LoanSource(
            id: "ussr_loan",
            lenderId: "soviet_union",
            lenderName: "Soviet Union",
            category: .socialist,
            minInterestRate: 2,
            maxInterestRate: 3,
            maxAmount: 30,
            durationTurns: 20,
            requiredRelationship: 20,
            conditions: ["Maintain socialist economic system"]
        ),
        LoanSource(
            id: "china_loan",
            lenderId: "china",
            lenderName: "People's Republic of China",
            category: .socialist,
            minInterestRate: 2,
            maxInterestRate: 4,
            maxAmount: 20,
            durationTurns: 16,
            requiredRelationship: 20,
            conditions: ["Fraternal socialist solidarity"]
        ),
        // Western countries
        LoanSource(
            id: "usa_loan",
            lenderId: "usa",
            lenderName: "United States",
            category: .western,
            minInterestRate: 4,
            maxInterestRate: 5,
            maxAmount: 40,
            durationTurns: 12,
            requiredRelationship: 0,
            conditions: ["Permit licensed businesses", "Open foreign trade"]
        ),
        LoanSource(
            id: "uk_loan",
            lenderId: "uk",
            lenderName: "United Kingdom",
            category: .western,
            minInterestRate: 4,
            maxInterestRate: 5,
            maxAmount: 25,
            durationTurns: 12,
            requiredRelationship: 0,
            conditions: ["Permit licensed businesses"]
        ),
        // International institutions
        LoanSource(
            id: "imf_loan",
            lenderId: "imf",
            lenderName: "International Monetary Fund",
            category: .institutional,
            minInterestRate: 5,
            maxInterestRate: 8,
            maxAmount: 50,
            durationTurns: 16,
            requiredRelationship: -50,
            conditions: ["Market reforms required", "Austerity measures", "Quarterly reporting"]
        ),
        LoanSource(
            id: "world_bank_loan",
            lenderId: "world_bank",
            lenderName: "World Bank",
            category: .institutional,
            minInterestRate: 5,
            maxInterestRate: 7,
            maxAmount: 35,
            durationTurns: 20,
            requiredRelationship: -30,
            conditions: ["Infrastructure investment mandate", "Transparency requirements"]
        )
    ]
}
