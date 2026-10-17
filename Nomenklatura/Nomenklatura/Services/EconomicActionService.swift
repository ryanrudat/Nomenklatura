//
//  EconomicActionService.swift
//  Nomenklatura
//
//  Service for executing economic planning actions following Soviet Gosplan structure.
//  Handles quota setting, resource allocation, industrial projects, and NPC economic behavior.
//

import Foundation
import SwiftData

// MARK: - Economic Action Service

/// Main service for economic planning operations following Gosplan structure
final class EconomicActionService {
    static let shared = EconomicActionService()

    private init() {}

    // MARK: - Validation

    /// Validate whether an action can be executed
    func validateAction(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String? = nil,
        for game: Game
    ) -> ActionValidationResult {
        let variant = action.variant(withId: variantId)
        // Player is General Secretary — no position or track gate needed

        // Check cooldown
        let cooldowns = getEconomicCooldowns(for: game)
        if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            let remaining = cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
            return ActionValidationResult(
                canExecute: false,
                reason: "On cooldown (\(remaining) turns remaining)",
                successChance: 0,
                requiresApproval: false,
                treasuryCost: 0
            )
        }

        // Check action points — economic actions draw from the same per-turn
        // AP pool as every other action surface.
        if game.actionPoints < action.costAP {
            return ActionValidationResult(
                canExecute: false,
                reason: "Not enough action points (need \(action.costAP), have \(game.actionPoints))",
                successChance: 0,
                requiresApproval: false,
                treasuryCost: 0
            )
        }

        // Calculate treasury cost (negative treasuryChange means cost)
        let plannedEffects = variant?.successEffects ?? action.successEffects
        let treasuryCost = plannedEffects.treasuryChange < 0
            ? abs(plannedEffects.treasuryChange)
            : 0

        if treasuryCost > 0 && game.treasury < treasuryCost {
            return ActionValidationResult(
                canExecute: false,
                reason: "Insufficient treasury (need \(treasuryCost), have \(game.treasury))",
                successChance: 0,
                requiresApproval: false,
                treasuryCost: treasuryCost
            )
        }

        // Check for active projects limit (max 3 concurrent projects)
        if action.successEffects.startsProject {
            let activeProjects = getActiveProjects(for: game)
            if activeProjects.count >= 3 {
                return ActionValidationResult(
                    canExecute: false,
                    reason: "Maximum concurrent projects reached (3)",
                    successChance: 0,
                    requiresApproval: action.requiresCommitteeApproval,
                    treasuryCost: treasuryCost
                )
            }
        }

        // Tier D systemic gates
        if action.id == "five_year_plan", let plan = getActiveFiveYearPlan(for: game) {
            return ActionValidationResult(
                canExecute: false,
                reason: "The current Five-Year Plan runs through turn \(plan.endTurn)",
                successChance: 0,
                requiresApproval: action.requiresCommitteeApproval,
                treasuryCost: 0
            )
        }
        if action.id == "command_economy_reform" {
            ReformLaws.ensureSeeded(game: game)
            if let reason = economicReformBlockReason(for: game) {
                return ActionValidationResult(
                    canExecute: false,
                    reason: reason,
                    successChance: 0,
                    requiresApproval: action.requiresCommitteeApproval,
                    treasuryCost: 0
                )
            }
        }
        if action.id == "nationalize_sector", let sector = targetSector,
           game.flags.contains(nationalizedSectorFlag(for: sector)) {
            return ActionValidationResult(
                canExecute: false,
                reason: "\(sector.displayName) is already fully nationalized",
                successChance: 0,
                requiresApproval: action.requiresCommitteeApproval,
                treasuryCost: 0
            )
        }

        // Calculate success chance
        let successChance = calculateSuccessChance(action, targetSector: targetSector, variantId: variantId, for: game)

        return ActionValidationResult(
            canExecute: true,
            reason: nil,
            successChance: successChance,
            requiresApproval: action.requiresCommitteeApproval,
            treasuryCost: treasuryCost
        )
    }

    // MARK: - Success Chance Calculation

    /// Calculate success chance for an economic action
    func calculateSuccessChance(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String? = nil,
        for game: Game
    ) -> Int {
        let variant = action.variant(withId: variantId)
        var chance = variant?.baseSuccessChance ?? action.baseSuccessChance
        let positionIndex = game.currentPositionIndex

        // Position bonus: +5% per level above minimum
        let positionBonus = (positionIndex - action.minimumPositionIndex) * 5
        chance += positionBonus

        // Network bonus: Up to +8% based on network stat (planning connections)
        let networkBonus = min(8, game.network / 12)
        chance += networkBonus

        // Standing bonus: Up to +7% based on standing (political capital)
        let standingBonus = min(7, game.standing / 15)
        chance += standingBonus

        // Economic planning expertise bonus
        if game.trackAffinityScores.economicPlanning >= 20 {
            chance += 5
        }

        // Stability bonus/penalty: Economic actions easier in stable times
        if game.stability > 60 {
            chance += 5
        } else if game.stability < 30 {
            chance -= 5
        }

        // Industrial output affects production actions
        if action.category == .production {
            if game.industrialOutput > 60 {
                chance += 5
            } else if game.industrialOutput < 40 {
                chance -= 3
            }
        }

        // Risk level modifier
        chance += (variant?.riskLevel ?? action.riskLevel).successModifier

        // Sector-specific modifiers
        if let sector = action.effectiveSector(picked: targetSector) {
            chance += sectorDifficultyModifier(sector: sector, game: game)
        }

        // Clamp to reasonable range
        return max(5, min(95, chance))
    }

    /// Get difficulty modifier for targeting specific sector
    private func sectorDifficultyModifier(sector: EconomicSector, game: Game) -> Int {
        switch sector {
        case .agriculture:
            // Agriculture is harder if food supply is low
            return game.foodSupply < 40 ? -5 : 0
        case .heavyIndustry, .defense:
            // Heavy industry/defense benefits from high industrial output
            return game.industrialOutput > 60 ? 5 : -3
        case .energy, .mining:
            // Resource sectors are relatively stable
            return 0
        case .lightIndustry:
            // Consumer goods production harder during crises
            return game.stability < 40 ? -5 : 0
        case .construction, .transport:
            // Infrastructure projects need treasury
            return game.treasury < 50 ? -5 : 0
        }
    }

    // MARK: - Action Execution

    /// Result of executing an action
    struct ExecutionResult {
        let succeeded: Bool
        let roll: Int
        let successChance: Int
        let description: String
        let effects: EconomicEffects
        let projectStarted: EconomicProject?
        let quotaCompleted: Bool
    }

    /// Execute an economic action
    func executeAction(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String? = nil,
        for game: Game,
        modelContext: ModelContext
    ) -> ExecutionResult {
        // Validate first
        let validation = validateAction(action, targetSector: targetSector, variantId: variantId, for: game)

        guard validation.canExecute else {
            return ExecutionResult(
                succeeded: false,
                roll: 0,
                successChance: 0,
                description: validation.reason ?? "Action cannot be executed",
                effects: EconomicEffects(),
                projectStarted: nil,
                quotaCompleted: false
            )
        }

        // Charge the action-point cost (affordability guaranteed by validation).
        game.actionPoints -= action.costAP

        // Unilateral execution of a committee-flagged action has a political price.
        if validation.requiresApproval {
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

        // Check if this is a multi-turn project
        if action.executionTurns > 1 && action.successEffects.startsProject {
            return initiateProject(action, targetSector: targetSector, successChance: validation.successChance, for: game)
        }

        // Immediate resolution
        return resolveAction(action, targetSector: targetSector, variantId: variantId, successChance: validation.successChance, for: game, modelContext: modelContext)
    }

    /// Initiate a multi-turn project
    private func initiateProject(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        successChance: Int,
        for game: Game
    ) -> ExecutionResult {
        // Create project record
        let project = EconomicProject(
            id: UUID(),
            actionId: action.id,
            name: action.name,
            description: action.detailedDescription,
            targetSector: action.effectiveSector(picked: targetSector),
            initiatedTurn: game.turnNumber,
            completionTurn: game.turnNumber + action.executionTurns,
            successChance: successChance,
            phase: .planning,
            progress: 0
        )

        // Store project
        var projects = getActiveProjects(for: game)
        projects.append(project)
        saveActiveProjects(projects, for: game)

        // Set cooldown
        var cooldowns = getEconomicCooldowns(for: game)
        cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
        saveEconomicCooldowns(cooldowns, for: game)

        // Apply immediate treasury cost if any
        if action.successEffects.treasuryChange < 0 {
            game.applyStat("treasury", change: action.successEffects.treasuryChange)
        }

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: "\(action.name) project initiated. Will complete in \(action.executionTurns) turn(s).",
            effects: EconomicEffects(treasuryChange: action.successEffects.treasuryChange),
            projectStarted: project,
            quotaCompleted: false
        )
    }

    /// Resolve an action immediately
    private func resolveAction(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String? = nil,
        successChance: Int,
        for game: Game,
        modelContext: ModelContext
    ) -> ExecutionResult {
        // Roll for success — whoever executes it scales the chance: the
        // target sector's minister (a vacant ministry is a penalty), or the
        // Gosplan chief for actions with no sector.
        // The RNG is written back immediately (not deferred) because the
        // Tier D hooks below may reach into services that draw from game.rng
        // themselves — never hold two live copies in one call chain.
        let sector = action.effectiveSector(picked: targetSector)
        let executionModifier = self.executionModifier(for: sector, game: game)
        let modifiedChance = max(0, min(100, Int((Double(successChance) * executionModifier).rounded())))
        var rng = game.rng
        let roll = Int.random(in: 1...100, using: &rng)
        game.rng = rng
        let succeeded = roll <= modifiedChance

        // Determine effects (a selected variant swaps in its own profile)
        let variant = action.variant(withId: variantId)
        let effects = succeeded
            ? (variant?.successEffects ?? action.successEffects)
            : (variant?.failureEffects ?? action.failureEffects)

        // Apply effects — national, then on the target sector itself
        applyEffects(effects, targetSector: sector, for: game, modelContext: modelContext)
        applySectorImpact(action.sectorImpact(succeeded: succeeded), to: sector, game: game)

        // Set cooldown
        var cooldowns = getEconomicCooldowns(for: game)
        cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
        saveEconomicCooldowns(cooldowns, for: game)

        // Tier D systemic hooks (success only) — each rework action wires
        // into a real system instead of ending at the stat trade above.
        var hookNote: String? = nil
        if succeeded {
            hookNote = applySystemicHook(for: action, variantId: variantId, targetSector: sector, game: game)
        }

        // Generate description
        var description = generateResultDescription(
            action: action,
            variantId: variantId,
            succeeded: succeeded,
            targetSector: sector,
            effects: effects
        )
        if let hookNote {
            description += " \(hookNote)"
        }

        return ExecutionResult(
            succeeded: succeeded,
            roll: roll,
            successChance: successChance,
            description: description,
            effects: effects,
            projectStarted: nil,
            quotaCompleted: succeeded && effects.completesQuota
        )
    }

    // MARK: - Effect Application

    /// Success-roll multiplier for an action: the target sector's minister,
    /// or the Gosplan chief for actions that work on no sector.
    func executionModifier(for sector: EconomicSector?, game: Game) -> Double {
        if let sector {
            return MinistryEconomy.executionModifier(for: sector, in: game)
        }
        return bureauChief(for: "economicPlanning", in: game)?.competenceSuccessModifier ?? 1.0
    }

    /// Apply an action's impact to the sector it targets.
    private func applySectorImpact(_ impact: SectorImpact?, to sector: EconomicSector?, game: Game) {
        guard let impact, let sector else { return }
        game.applySectorChange(
            sector,
            productionChange: impact.production,
            investmentChange: impact.investment,
            efficiencyChange: impact.efficiency
        )
    }

    /// Apply economic effects to game state
    private func applyEffects(
        _ effects: EconomicEffects,
        targetSector: EconomicSector?,
        for game: Game,
        modelContext: ModelContext
    ) {
        // National economic effects
        if effects.treasuryChange != 0 {
            game.applyStat("treasury", change: effects.treasuryChange)
        }
        if effects.industrialOutputChange != 0 {
            game.applyStat("industrialOutput", change: effects.industrialOutputChange)
        }
        if effects.foodSupplyChange != 0 {
            game.applyStat("foodSupply", change: effects.foodSupplyChange)
        }
        if effects.stabilityChange != 0 {
            game.applyStat("stability", change: effects.stabilityChange)
        }

        // Support effects
        if effects.popularSupportChange != 0 {
            game.applyStat("popularSupport", change: effects.popularSupportChange)
        }
        if effects.eliteLoyaltyChange != 0 {
            game.applyStat("eliteLoyalty", change: effects.eliteLoyaltyChange)
        }
        if effects.militaryLoyaltyChange != 0 {
            game.applyStat("militaryLoyalty", change: effects.militaryLoyaltyChange)
        }

        // Personal effects
        if effects.standingChange != 0 {
            game.applyStat("standing", change: effects.standingChange)
        }
        if effects.networkChange != 0 {
            game.applyStat("network", change: effects.networkChange)
        }

        // International effects
        if effects.internationalStandingChange != 0 {
            game.applyStat("internationalStanding", change: effects.internationalStandingChange)
        }

        // Regional effects — nationwide planning actions ripple into every region.
        // (No region-target plumbing exists on this path, so sector-wide actions
        // like agricultural reform apply their delta across all regions.)
        if effects.regionalAgricultureChange != 0 || effects.regionalIndustryChange != 0 || effects.regionalLoyaltyChange != 0 {
            for region in game.regions {
                if effects.regionalAgricultureChange != 0 {
                    region.agriculturalOutput = max(0, min(100, region.agriculturalOutput + effects.regionalAgricultureChange))
                }
                if effects.regionalIndustryChange != 0 {
                    region.industrialCapacity = max(0, min(100, region.industrialCapacity + effects.regionalIndustryChange))
                }
                if effects.regionalLoyaltyChange != 0 {
                    region.popularLoyalty = max(0, min(100, region.popularLoyalty + effects.regionalLoyaltyChange))
                }
            }
        }

        // Flags
        if let flag = effects.createsFlag, !game.flags.contains(flag) {
            game.flags.append(flag)
        }
        if let flag = effects.removesFlag, let index = game.flags.firstIndex(of: flag) {
            game.flags.remove(at: index)
        }

        // Handle shortage creation
        if effects.causesShortage, let sector = targetSector {
            createShortage(in: sector, for: game)
        }
    }

    /// Create a shortage in a sector
    private func createShortage(in sector: EconomicSector, for game: Game) {
        let shortageFlag = "shortage_\(sector.rawValue)"
        if !game.flags.contains(shortageFlag) {
            game.flags.append(shortageFlag)
        }
        // Shortages reduce popular support
        game.applyStat("popularSupport", change: -5)
    }

    // MARK: - Tier D Systemic Hooks

    /// Dispatch the one systemic hook each Tier D rework action carries.
    /// Returns a player-facing note appended to the result description.
    private func applySystemicHook(
        for action: EconomicAction,
        variantId: String?,
        targetSector: EconomicSector?,
        game: Game
    ) -> String? {
        switch action.id {
        case "falsify_reports":
            return recordFalsifiedReports(game: game)
        case "five_year_plan":
            return adoptFiveYearPlan(ambitious: variantId == "ambitious", game: game)
        case "command_economy_reform":
            return advanceEconomicConstitution(game: game)
        case "nationalize_sector":
            guard let sector = targetSector else { return nil }
            return nationalizeSector(sector, game: game)
        default:
            return nil
        }
    }

    // MARK: Falsified Reports ↔ Audit Loop

    private static let falsifiedReportsFlag = "falsified_reports"
    private static let falsifiedReportsTurnKey = "falsified_reports_turn"

    /// Stamp the falsification with the turn it happened so a later audit
    /// can tell fresh fraud from cold archives. The flag itself is created
    /// by the action's success effects.
    private func recordFalsifiedReports(game: Game) -> String? {
        game.setIntVariable(Self.falsifiedReportsTurnKey, game.turnNumber)
        return nil
    }

    /// The audit half of the falsify_reports loop. Called by audit entry
    /// points (StateMinistryActionService's `initiate_audit`, security
    /// investigations). If the player falsified production reports within
    /// the audit window, the fraud surfaces: a public scandal costs standing
    /// and adds corruption evidence — feeding the Discipline Commission
    /// investigation pipeline (CorruptionService.shouldTriggerInvestigation),
    /// i.e. real prosecution risk against the player. The audit consumes the
    /// falsification either way; stale fraud dies quietly in the archives.
    ///
    /// - Returns: a player-facing scandal description, or nil if no fresh
    ///   falsification was on file.
    func resolveFalsifiedReportsAudit(for game: Game) -> String? {
        guard game.flags.contains(Self.falsifiedReportsFlag) else { return nil }
        game.flags.removeAll { $0 == Self.falsifiedReportsFlag }

        let falsifiedTurn = game.intVariable(Self.falsifiedReportsTurnKey)
        guard falsifiedTurn > 0,
              game.turnNumber - falsifiedTurn <= BalanceConfig.falsifiedReportsAuditWindowTurns else {
            return nil
        }

        game.applyStat("standing", change: BalanceConfig.falsifiedReportsScandalStandingPenalty)
        game.applyStat("corruptionEvidence", change: BalanceConfig.falsifiedReportsScandalEvidenceGain)

        let summary = "Auditors uncovered falsified production reports bearing the General Secretary's signature. The Discipline Commission has taken an interest."
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
        event.importance = 8
        game.events.append(event)

        return summary
    }

    // MARK: Five-Year Plan Targets

    private static let fiveYearPlanKey = "five_year_plan_state"

    /// Adopting the Plan fixes a real output target for every sector,
    /// reviewed once when the cycle ends. Ambitious plans set higher
    /// targets and double the review's swings in both directions.
    private func adoptFiveYearPlan(ambitious: Bool, game: Game) -> String {
        let delta = ambitious
            ? BalanceConfig.fiveYearPlanAmbitiousTargetDelta
            : BalanceConfig.fiveYearPlanTargetDelta

        var targets: [String: Int] = [:]
        for sector in EconomicSector.allCases {
            let current = game.sectorPerformance(for: sector).actualOutput
            targets[sector.rawValue] = min(100, current + delta)
        }

        let plan = FiveYearPlanState(
            startTurn: game.turnNumber,
            endTurn: game.turnNumber + BalanceConfig.fiveYearPlanCycleTurns,
            ambitious: ambitious,
            targets: targets
        )
        saveFiveYearPlan(plan, for: game)

        return "Output targets are fixed for all \(targets.count) sectors (+\(delta) each). The Plan will be reviewed on turn \(plan.endTurn)."
    }

    /// Cycle-end review: count sectors that hit their target and apply the
    /// banded political consequences. Called each turn from advanceProjects.
    private func evaluateFiveYearPlanIfDue(for game: Game, resolvingTurn: Int) {
        guard let plan = getActiveFiveYearPlan(for: game), resolvingTurn >= plan.endTurn else { return }
        game.variables[Self.fiveYearPlanKey] = nil

        let met = plan.metTargetCount(in: game)
        let total = plan.targets.count
        let scale = plan.ambitious ? BalanceConfig.fiveYearPlanAmbitiousOutcomeMultiplier : 1

        let summary: String
        let importance: Int
        if met >= BalanceConfig.fiveYearPlanTriumphThreshold {
            game.applyStat("standing", change: BalanceConfig.fiveYearPlanTriumphStanding * scale)
            game.applyStat("eliteLoyalty", change: BalanceConfig.fiveYearPlanTriumphEliteLoyalty * scale)
            summary = "Five-Year Plan review: a triumph. \(met) of \(total) sectors met their targets. The apparatus celebrates your economic leadership."
            importance = 9
        } else if met >= BalanceConfig.fiveYearPlanSuccessThreshold {
            game.applyStat("standing", change: BalanceConfig.fiveYearPlanSuccessStanding * scale)
            summary = "Five-Year Plan review: fulfilled. \(met) of \(total) sectors met their targets."
            importance = 7
        } else if met >= BalanceConfig.fiveYearPlanMixedThreshold {
            game.applyStat("standing", change: BalanceConfig.fiveYearPlanMixedStandingPenalty * scale)
            summary = "Five-Year Plan review: mixed results. Only \(met) of \(total) sectors met their targets. Questions are asked in committee."
            importance = 7
        } else {
            game.applyStat("standing", change: BalanceConfig.fiveYearPlanFailureStandingPenalty * scale)
            game.applyStat("eliteLoyalty", change: BalanceConfig.fiveYearPlanFailureEliteLoyaltyPenalty * scale)
            game.applyStat("stability", change: BalanceConfig.fiveYearPlanFailureStabilityPenalty * scale)
            // An opening for anyone counting votes against you.
            game.setIntVariable(NomenklaturaService.fiveYearPlanFailedTurnKey, game.turnNumber)
            summary = "Five-Year Plan review: failure. Only \(met) of \(total) sectors met their targets. The plan you signed has become a political liability."
            importance = 9
        }

        let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
        event.importance = importance
        game.events.append(event)
    }

    func getActiveFiveYearPlan(for game: Game) -> FiveYearPlanState? {
        guard let data = game.variables[Self.fiveYearPlanKey],
              let jsonData = data.data(using: .utf8),
              let plan = try? JSONDecoder().decode(FiveYearPlanState.self, from: jsonData) else {
            return nil
        }
        return plan
    }

    private func saveFiveYearPlan(_ plan: FiveYearPlanState, for game: Game) {
        if let data = try? JSONEncoder().encode(plan),
           let string = String(data: data, encoding: .utf8) {
            game.variables[Self.fiveYearPlanKey] = string
        }
    }

    // MARK: Command Economy Reform → R1/R2 Ladder

    /// The next liberalizing rung on the economic-constitution ladder, or
    /// nil when the economy is already fully liberalized (or the law is in
    /// a forced/abolished state no vote can touch).
    private func nextLiberalizingEconomicState(for law: Law) -> LawState? {
        switch law.lawCurrentState {
        case .strengthened: return .defaultState
        case .defaultState: return .modifiedWeak
        case .modifiedWeak: return .modifiedStrong
        case .modifiedStrong, .abolished: return nil
        }
    }

    /// Player-readable reason command_economy_reform cannot proceed, or nil.
    private func economicReformBlockReason(for game: Game) -> String? {
        guard let law = game.laws.first(where: { $0.lawId == ReformLaws.economicLawId }) else {
            return "The Economic Constitution is not on the books"
        }
        guard let next = nextLiberalizingEconomicState(for: law) else {
            return "The economy is already fully liberalized — nothing left to reform"
        }
        return ReformLaws.blockReason(law: law, to: next, game: game)
    }

    /// Route the reform through the shipped R1/R2 ladder: one liberalizing
    /// rung on the Economic Constitution, resolved via the same
    /// processLawChangeVote machinery a Standing Committee vote uses —
    /// axis change, transition shock, press flash, and scheduled
    /// consequences all included. The action's committee-approval flag
    /// (and bypass cost when decreed unilaterally) already prices the
    /// political shortcut.
    private func advanceEconomicConstitution(game: Game) -> String? {
        ReformLaws.ensureSeeded(game: game)
        guard let law = game.laws.first(where: { $0.lawId == ReformLaws.economicLawId }),
              let next = nextLiberalizingEconomicState(for: law),
              ReformLaws.blockReason(law: law, to: next, game: game) == nil else {
            return nil
        }

        var item = CommitteeAgendaItem(
            title: "Modify: \(law.name)",
            description: "Economic restructuring directive of the General Secretary",
            category: .economic,
            priority: .critical,
            sponsorId: nil,
            turnSubmitted: game.turnNumber
        )
        item.relatedLawId = law.lawId
        item.proposedLawState = next.rawValue

        StandingCommitteeService.shared.processLawChangeVote(
            item: item,
            law: law,
            newState: next,
            passed: true,
            sponsorName: "The General Secretary",
            game: game
        )

        let systemName = ReformLaws.economicSystem(for: next)?.displayName ?? next.displayName
        return "The Economic Constitution is revised: the Republic adopts \(systemName.lowercased())."
    }

    // MARK: Nationalized Sectors

    func nationalizedSectorFlag(for sector: EconomicSector) -> String {
        "nationalized_\(sector.rawValue)"
    }

    /// Mark the sector nationalized: a one-time efficiency hit that
    /// permanently drags its output, plus a flag the per-turn processor
    /// reads to skim the sector's output into the treasury.
    private func nationalizeSector(_ sector: EconomicSector, game: Game) -> String? {
        let flag = nationalizedSectorFlag(for: sector)
        guard !game.flags.contains(flag) else { return nil }
        game.flags.append(flag)
        game.applySectorChange(sector, efficiencyChange: BalanceConfig.nationalizedSectorEfficiencyPenalty)
        return "\(sector.displayName) is now wholly state-run: its output feeds the treasury each turn, at a permanent cost to efficiency."
    }

    /// Per-turn treasury share from nationalized sectors, scaled by each
    /// sector's current output. Called each turn from advanceProjects.
    private func processNationalizedSectors(for game: Game) {
        for sector in EconomicSector.allCases where game.flags.contains(nationalizedSectorFlag(for: sector)) {
            let output = game.sectorPerformance(for: sector).actualOutput
            let share = max(1, output / BalanceConfig.nationalizedSectorTreasuryDivisor)
            game.applyStat("treasury", change: share)
        }
    }

    // MARK: - Project Management

    /// Advance all active projects by one turn. Also the per-turn tick for
    /// the Tier D economic state this service owns (nationalized sectors,
    /// Five-Year Plan cycle review) — GameEngine calls this once per turn.
    func advanceProjects(for game: Game, modelContext: ModelContext) -> [ProjectCompletionEvent] {
        var projects = getActiveProjects(for: game)
        var completionEvents: [ProjectCompletionEvent] = []
        let resolvingTurn = game.turnNumber + 1

        processNationalizedSectors(for: game)
        evaluateFiveYearPlanIfDue(for: game, resolvingTurn: resolvingTurn)

        for i in projects.indices {
            projects[i].progress += 1

            // Update phase based on progress
            let totalTurns = projects[i].completionTurn - projects[i].initiatedTurn
            let progressPercent = Double(projects[i].progress) / Double(totalTurns)

            if progressPercent >= 0.75 {
                projects[i].phase = .implementation
            } else if progressPercent >= 0.5 {
                projects[i].phase = .construction
            } else if progressPercent >= 0.25 {
                projects[i].phase = .resourceAllocation
            }

            // Check for completion
            if resolvingTurn >= projects[i].completionTurn {
                let event = completeProject(&projects[i], for: game, modelContext: modelContext)
                completionEvents.append(event)
            }
        }

        // Remove completed projects
        projects.removeAll { resolvingTurn >= $0.completionTurn }
        saveActiveProjects(projects, for: game)

        return completionEvents
    }

    /// Complete a project and determine outcome
    private func completeProject(
        _ project: inout EconomicProject,
        for game: Game,
        modelContext: ModelContext
    ) -> ProjectCompletionEvent {
        var rng = game.rng
        defer { game.rng = rng }
        let action = EconomicAction.allActions.first(where: { $0.id == project.actionId })
        // Roll for success. A sector project is delivered by that sector's
        // ministry when it completes: its minister's competence (or the
        // vacancy) scales the odds.
        let sector = project.targetSector ?? action?.targetSector
        let chance = sector.map { Int((Double(project.successChance) * MinistryEconomy.executionModifier(for: $0, in: game)).rounded()) }
            ?? project.successChance
        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= chance

        // Get the original action
        guard let action else {
            return ProjectCompletionEvent(
                projectId: project.id,
                projectName: project.name,
                succeeded: false,
                description: "Project data corrupted",
                effects: EconomicEffects()
            )
        }

        let effects = succeeded ? action.successEffects : action.failureEffects

        // Apply effects (treasury already paid at initiation)
        var adjustedEffects = effects
        adjustedEffects.treasuryChange = 0 // Already paid
        applyEffects(adjustedEffects, targetSector: sector, for: game, modelContext: modelContext)
        applySectorImpact(action.sectorImpact(succeeded: succeeded), to: sector, game: game)

        project.phase = succeeded ? .completed : .failed

        let description = succeeded
            ? "\(project.name) completed successfully! Production capacity increased."
            : "\(project.name) failed to meet objectives. Resources wasted."

        return ProjectCompletionEvent(
            projectId: project.id,
            projectName: project.name,
            succeeded: succeeded,
            description: description,
            effects: adjustedEffects
        )
    }

    // MARK: - NPC Autonomous Economic Behavior

    /// Process autonomous economic NPC actions each turn
    func processNPCEconomicActions(game: Game, modelContext: ModelContext) -> [NPCEconomicEvent] {
        var rng = game.rng
        defer { game.rng = rng }
        var events: [NPCEconomicEvent] = []

        // Get economic planning officials (Position 2+)
        let economicOfficials = game.characters.filter { character in
            character.isAlive &&
            character.positionTrack == "economicPlanning" &&
            (character.positionIndex ?? 0) >= 2
        }

        for official in economicOfficials {
            // 20% chance to take action each turn
            guard Int.random(in: 1...100, using: &rng) <= 20 else { continue }

            if let actionPlan = evaluateNPCEconomicAction(for: official, game: game, using: &rng) {
                let event = executeNPCEconomicAction(actionPlan, by: official, game: game, modelContext: modelContext)
                events.append(event)
            }
        }

        return events
    }

    /// Evaluate what economic action an NPC should take
    private func evaluateNPCEconomicAction(
        for character: GameCharacter,
        game: Game,
        using rng: inout SeededRNG
    ) -> NPCEconomicActionPlan? {
        let position = character.positionIndex ?? 0

        // Priority actions based on economic state
        if game.industrialOutput < 40 && position >= 3 {
            return NPCEconomicActionPlan(
                actionId: "reallocate_budget",
                targetSector: .heavyIndustry,
                priority: 70
            )
        }

        if game.foodSupply < 35 && position >= 3 {
            return NPCEconomicActionPlan(
                actionId: "reallocate_budget",
                targetSector: .agriculture,
                priority: 80
            )
        }

        // Routine quota setting
        if position >= 2 {
            return NPCEconomicActionPlan(
                actionId: "meet_quota",
                targetSector: EconomicSector.allCases.randomElement(using: &rng),
                priority: 40
            )
        }

        return nil
    }

    /// Execute an NPC economic action
    private func executeNPCEconomicAction(
        _ plan: NPCEconomicActionPlan,
        by character: GameCharacter,
        game: Game,
        modelContext: ModelContext
    ) -> NPCEconomicEvent {
        guard let action = EconomicAction.allActions.first(where: { $0.id == plan.actionId }) else {
            return NPCEconomicEvent(
                id: UUID().uuidString,
                turn: game.turnNumber,
                characterId: character.id.uuidString,
                characterName: character.name,
                actionId: plan.actionId,
                targetSector: plan.targetSector,
                success: false,
                description: "Action not found"
            )
        }

        // Calculate success — bureau chief's competence scales the chance.
        let successChance = calculateSuccessChance(action, targetSector: plan.targetSector, for: game)
        let chiefModifier = bureauChief(for: "economicPlanning", in: game)?.competenceSuccessModifier ?? 1.0
        let modifiedChance = max(0, min(100, Int((Double(successChance) * chiefModifier).rounded())))
        var rng = game.rng
        defer { game.rng = rng }
        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= modifiedChance

        // Apply effects if succeeded
        if succeeded {
            applyEffects(action.successEffects, targetSector: plan.targetSector, for: game, modelContext: modelContext)
        } else {
            applyEffects(action.failureEffects, targetSector: plan.targetSector, for: game, modelContext: modelContext)
        }

        let description = generateNPCActionDescription(
            action: action,
            character: character,
            targetSector: plan.targetSector,
            succeeded: succeeded
        )

        return NPCEconomicEvent(
            id: UUID().uuidString,
            turn: game.turnNumber,
            characterId: character.id.uuidString,
            characterName: character.name,
            actionId: action.id,
            targetSector: plan.targetSector,
            success: succeeded,
            description: description
        )
    }

    /// Generate description for NPC action
    private func generateNPCActionDescription(
        action: EconomicAction,
        character: GameCharacter,
        targetSector: EconomicSector?,
        succeeded: Bool
    ) -> String {
        let title = character.title ?? "Planning Official"
        let sectorName = targetSector?.displayName ?? "national economy"

        if succeeded {
            switch action.id {
            case "meet_quota":
                return "\(title) \(character.name) established new production targets for \(sectorName)."
            case "reallocate_budget":
                return "Resources redirected to \(sectorName) by order of \(character.name)."
            default:
                return "\(character.name) executed economic action: \(action.name)"
            }
        } else {
            return "\(character.name) attempted \(action.name.lowercased()) but quotas were not met."
        }
    }

    // MARK: - Helper: Result Description

    private func generateResultDescription(
        action: EconomicAction,
        variantId: String? = nil,
        succeeded: Bool,
        targetSector: EconomicSector?,
        effects: EconomicEffects
    ) -> String {
        let sectorName = targetSector?.displayName ?? "the economy"

        if succeeded {
            switch action.id {
            case "meet_quota" where variantId == "stakhanovite":
                return "Stakhanovite achievement! You have exceeded the quota by a significant margin."
            case "meet_quota":
                return "Quota fulfilled! Production targets for this period have been met."
            case "falsify_reports":
                return "Reports submitted showing quota fulfillment. Let us hope no audit comes."
            case "five_year_plan":
                return "The Five-Year Plan has been adopted. The nation looks to your vision."
            case "command_economy_reform":
                return "Historic reform! The command economy enters a new phase."
            default:
                return "\(action.name) completed successfully."
            }
        } else {
            switch action.id {
            case "meet_quota" where variantId == "stakhanovite":
                return "Stakhanovite targets not achieved. Production fell short of heroic goals."
            case "meet_quota":
                return "Quota not met. Shortfalls must be explained to superiors."
            case "falsify_reports":
                return "Audit detected discrepancies. You face serious consequences."
            default:
                return "\(action.name) failed. The \(sectorName) suffers the consequences."
            }
        }
    }

    // MARK: - Storage Helpers

    func getEconomicCooldowns(for game: Game) -> EconomicCooldownTracker {
        guard let data = game.variables["economic_cooldowns"],
              let jsonData = data.data(using: .utf8),
              let tracker = try? JSONDecoder().decode(EconomicCooldownTracker.self, from: jsonData) else {
            return EconomicCooldownTracker()
        }
        return tracker
    }

    private func saveEconomicCooldowns(_ tracker: EconomicCooldownTracker, for game: Game) {
        if let data = try? JSONEncoder().encode(tracker),
           let string = String(data: data, encoding: .utf8) {
            game.variables["economic_cooldowns"] = string
        }
    }

    func getActiveProjects(for game: Game) -> [EconomicProject] {
        guard let data = game.variables["economic_projects"],
              let jsonData = data.data(using: .utf8),
              let projects = try? JSONDecoder().decode([EconomicProject].self, from: jsonData) else {
            return []
        }
        return projects
    }

    private func saveActiveProjects(_ projects: [EconomicProject], for game: Game) {
        if let data = try? JSONEncoder().encode(projects),
           let string = String(data: data, encoding: .utf8) {
            game.variables["economic_projects"] = string
        }
    }
}

// MARK: - Supporting Types

/// An active economic project
struct EconomicProject: Identifiable, Codable {
    let id: UUID
    let actionId: String
    let name: String
    let description: String
    let targetSector: EconomicSector?
    let initiatedTurn: Int
    let completionTurn: Int
    let successChance: Int
    var phase: ProjectPhase
    var progress: Int
}

/// Phases of an economic project
enum ProjectPhase: String, Codable {
    case planning               // Initial planning phase
    case resourceAllocation     // Gathering resources
    case construction           // Active construction/implementation
    case implementation         // Final implementation phase
    case completed              // Successfully completed
    case failed                 // Failed to complete
}

/// Event when project completes
struct ProjectCompletionEvent: Identifiable, Codable {
    var id: UUID { projectId }
    let projectId: UUID
    let projectName: String
    let succeeded: Bool
    let description: String
    let effects: EconomicEffects
}

/// Plan for NPC economic action
struct NPCEconomicActionPlan {
    let actionId: String
    let targetSector: EconomicSector?
    let priority: Int
}

/// Event generated by NPC economic action
struct NPCEconomicEvent: Identifiable, Codable {
    let id: String
    let turn: Int
    let characterId: String
    let characterName: String
    let actionId: String
    let targetSector: EconomicSector?
    let success: Bool
    let description: String
}

// MARK: - Risk Level Extension

extension EconomicRiskLevel {
    /// Success chance modifier based on risk level
    var successModifier: Int {
        switch self {
        case .routine: return 10
        case .moderate: return 0
        case .significant: return -5
        case .major: return -10
        case .systemic: return -15
        }
    }
}
