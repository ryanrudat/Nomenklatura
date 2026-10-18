//
//  EconomicActionService.swift
//  Nomenklatura
//
//  Service for executing economic planning actions following the Central Plan Office structure.
//  Handles quota setting, resource allocation and industrial projects. Since Year
//  104 (design §10.4) it is also the bureau's BureauActionOwner: one price (AP,
//  executed at once), one chance on every surface, the Committee route for
//  SC-flagged rows, and the action history the repeat windows read.
//

import Foundation
import SwiftData

// MARK: - Economic Action Service

/// Main service for economic planning operations following Gosplan structure
final class EconomicActionService: BureauActionOwner {
    static let shared = EconomicActionService()

    let bureau: ExpandedCareerTrack = .economicPlanning

    /// The harness's route to `EconomyService.designatePilotZone` (design
    /// §10.4.5): a `BureauMove` with this id and a `.region` target.
    static let sdzMoveId = "sdz_designate"

    private init() {
        BureauActionRegistry.register(self)
    }

    // MARK: - Validation

    /// Validate whether an action can be executed
    func validateAction(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String? = nil,
        for game: Game
    ) -> ActionValidationResult {
        validate(action, targetSector: targetSector, variantId: variantId, for: game, forCommitteeResolution: false)
    }

    /// The validation behind `validateAction`. A passed Committee item has
    /// already paid its AP and started its cooldown when it was queued, so
    /// `resolveAgendaItem` re-runs only the gates that can change between
    /// queuing and the vote (treasury, the plan block, the nationalization
    /// flag).
    private func validate(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String?,
        for game: Game,
        forCommitteeResolution: Bool
    ) -> ActionValidationResult {
        let variant = action.variant(withId: variantId)
        // Player is General Secretary — no position or track gate needed

        // Switching a running toggle off is free and always allowed.
        if action.resolution == .toggle, isToggleOn(action, game: game) {
            return ActionValidationResult(canExecute: true, successChance: 100)
        }

        if !forCommitteeResolution {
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
        }

        // Treasury: a signing charge where the row has one, else the static
        // read (negative treasuryChange means cost).
        let plannedEffects = variant?.successEffects ?? action.successEffects
        let treasuryCost = dynamicTreasuryCost(action, variantId: variantId, game: game)
            ?? (plannedEffects.treasuryChange < 0 ? abs(plannedEffects.treasuryChange) : 0)

        if treasuryCost > 0 && game.treasury < treasuryCost {
            return ActionValidationResult(
                canExecute: false,
                reason: "Insufficient treasury (need \(treasuryCost), have \(game.treasury))",
                successChance: 0,
                requiresApproval: false,
                treasuryCost: treasuryCost
            )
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

        // The one chance shown, stored and rolled. A certain or toggle row
        // cannot fail.
        let successChance = action.resolution == .roll
            ? calculateSuccessChance(action, targetSector: targetSector, variantId: variantId, for: game)
            : 100

        return ActionValidationResult(
            canExecute: true,
            reason: nil,
            successChance: successChance,
            requiresApproval: action.requiresCommitteeApproval,
            treasuryCost: treasuryCost
        )
    }

    /// A row's price at signing, charged before any roll and refused when the
    /// treasury is short (design §10.4.3). Rows that use it carry
    /// `treasuryChange` 0 in their effects. nil: the row's static read applies.
    func dynamicTreasuryCost(_ action: EconomicAction, variantId: String?, game: Game) -> Int? {
        switch EconomicActionHistory.key(actionId: action.id, variantId: variantId) {
        // P1: §10.4.5 lender_rescue (6 + bubble/10). P5: component_stockpile
        // (6 × the import multiplier, ×1.25 per order within 8 turns). P2:
        // econ_output_check (2).
        default:
            return nil
        }
    }

    // MARK: - Success Chance Calculation

    /// Calculate success chance for an economic action. The General Secretary
    /// is always at Position 8, so the old per-level position term is a
    /// constant folded into the bases (+10, design §10.4.3). The sector
    /// minister's (or the planning chief's) competence modifier is applied
    /// inside the chance, before the 5–95 clamp, so the shown, stored and
    /// rolled chances are one number and no roll exceeds 95.
    func calculateSuccessChance(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String? = nil,
        for game: Game
    ) -> Int {
        let variant = action.variant(withId: variantId)
        var chance = variant?.baseSuccessChance ?? action.baseSuccessChance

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
        let sector = action.effectiveSector(picked: targetSector)
        if let sector {
            chance += sectorDifficultyModifier(sector: sector, game: game)
        }

        // Whoever delivers it scales the odds: the sector's minister (a vacant
        // ministry is a penalty), or the planning chief for rows with no sector.
        let modified = Double(chance) * executionModifier(for: sector, game: game)

        // Clamp to reasonable range
        return max(5, min(95, Int(modified.rounded())))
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

    /// Execute an economic action: the Attention-class path (1 AP, at once).
    /// An SC-flagged row executed here pays the Committee bypass toll; the
    /// vote path is `putToCommittee`.
    func executeAction(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String? = nil,
        for game: Game,
        modelContext: ModelContext
    ) -> ExecutionResult {
        if let reason = missingSectorReason(action, targetSector: targetSector) {
            return refusal(reason)
        }

        // Validate first
        let validation = validateAction(action, targetSector: targetSector, variantId: variantId, for: game)

        guard validation.canExecute else {
            return refusal(validation.reason ?? "Action cannot be executed")
        }

        // Switching a toggle off charges nothing and starts no cooldown.
        if action.resolution == .toggle, isToggleOn(action, game: game) {
            setToggle(action, on: false, game: game)
            return ExecutionResult(
                succeeded: true,
                roll: 0,
                successChance: 100,
                description: "\(action.name) stood down.",
                effects: EconomicEffects(),
                projectStarted: nil,
                quotaCompleted: false
            )
        }

        // Charge the action-point cost (affordability guaranteed by validation).
        game.actionPoints -= action.costAP

        // A signing charge is paid before any roll (design §10.4.3).
        if let signing = dynamicTreasuryCost(action, variantId: variantId, game: game), signing > 0 {
            game.applyStat("treasury", change: -signing)
        }

        // Unilateral execution of a committee-flagged action has a political price.
        if validation.requiresApproval {
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

        // A priced act: the history and the neglect check both see it.
        recordUse(action, variantId: variantId, game: game)

        return perform(action, targetSector: targetSector, variantId: variantId, successChance: validation.successChance, for: game)
    }

    private func refusal(_ reason: String) -> ExecutionResult {
        ExecutionResult(
            succeeded: false,
            roll: 0,
            successChance: 0,
            description: reason,
            effects: EconomicEffects(),
            projectStarted: nil,
            quotaCompleted: false
        )
    }

    /// A sector-picking row run with no sector would pass `validate` (the
    /// nationalization gate is skipped without one), charge the AP and land
    /// only its national effects, with its hook a no-op. The portal's sheet
    /// always picks one; a hand-built harness move must too.
    private func missingSectorReason(_ action: EconomicAction, targetSector: EconomicSector?) -> String? {
        guard action.targetType == .sector, action.targetSector == nil, targetSector == nil else { return nil }
        return "\(action.name) needs a sector"
    }

    /// Start (or refresh) a row's cooldown from this turn. Variants share
    /// their parent's key.
    private func startCooldown(for action: EconomicAction, game: Game) {
        var cooldowns = getEconomicCooldowns(for: game)
        cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
        saveEconomicCooldowns(cooldowns, for: game)
    }

    /// Carry out a validated, paid action: a toggle switches on and resolves
    /// as certain; a certain row applies its success profile; a rolled row
    /// starts its project or resolves at once. Shared by the AP path and a
    /// passed Committee item. The Committee path passes `startsCooldown`
    /// false: its cooldown began when the item was queued (ruling R21), and
    /// restarting it at the vote would stretch it by the wait.
    private func perform(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String?,
        successChance: Int,
        startsCooldown: Bool = true,
        for game: Game
    ) -> ExecutionResult {
        switch action.resolution {
        case .toggle:
            setToggle(action, on: true, game: game)
            return resolveCertain(action, targetSector: targetSector, variantId: variantId, startsCooldown: startsCooldown, for: game)
        case .certain:
            return resolveCertain(action, targetSector: targetSector, variantId: variantId, startsCooldown: startsCooldown, for: game)
        case .roll:
            // Check if this is a multi-turn project
            if action.executionTurns > 1 && action.successEffects.startsProject {
                return initiateProject(action, targetSector: targetSector, successChance: successChance, startsCooldown: startsCooldown, for: game)
            }
            // Immediate resolution
            return resolveAction(action, targetSector: targetSector, variantId: variantId, successChance: successChance, startsCooldown: startsCooldown, for: game)
        }
    }

    /// Initiate a multi-turn project
    private func initiateProject(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        successChance: Int,
        startsCooldown: Bool,
        for game: Game
    ) -> ExecutionResult {
        // Create project record. The chance is fixed at signing with the
        // holder of that day; completion rolls it as stored.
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

        if startsCooldown {
            startCooldown(for: action, game: game)
        }

        // Apply immediate treasury cost if any
        if action.successEffects.treasuryChange < 0 {
            game.applyStat("treasury", change: action.successEffects.treasuryChange)
        }

        applyProjectStartHook(for: action, targetSector: project.targetSector, game: game)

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
        startsCooldown: Bool,
        for game: Game
    ) -> ExecutionResult {
        // Roll the validated chance as given: the minister's or chief's
        // modifier is already inside it (calculateSuccessChance).
        // The RNG is written back immediately (not deferred) because the
        // Tier D hooks below may reach into services that draw from game.rng
        // themselves — never hold two live copies in one call chain.
        let sector = action.effectiveSector(picked: targetSector)
        var rng = game.rng
        let roll = Int.random(in: 1...100, using: &rng)
        game.rng = rng
        let succeeded = roll <= successChance

        // Determine effects (a selected variant swaps in its own profile)
        let variant = action.variant(withId: variantId)
        let effects = succeeded
            ? (variant?.successEffects ?? action.successEffects)
            : (variant?.failureEffects ?? action.failureEffects)

        // Apply effects — national, then on the target sector itself
        applyEffects(effects, targetSector: sector, for: game)
        applySectorImpact(action.sectorImpact(succeeded: succeeded), to: sector, game: game)

        if startsCooldown {
            startCooldown(for: action, game: game)
        }

        // Tier D systemic hooks — each rework action wires into a real
        // system instead of ending at the stat trade above. A failed roll
        // has its own hook (the money that went out anyway, design §10.4.3).
        let hookNote = succeeded
            ? applySystemicHook(for: action, variantId: variantId, targetSector: sector, game: game)
            : applySystemicFailureHook(for: action, variantId: variantId, targetSector: sector, game: game)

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

    /// Resolve a `.certain` (or just-switched-on `.toggle`) row: no roll, the
    /// success profile, the cooldown and the hook.
    private func resolveCertain(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String?,
        startsCooldown: Bool,
        for game: Game
    ) -> ExecutionResult {
        let sector = action.effectiveSector(picked: targetSector)
        let variant = action.variant(withId: variantId)
        let effects = variant?.successEffects ?? action.successEffects

        applyEffects(effects, targetSector: sector, for: game)
        applySectorImpact(action.sectorImpact(succeeded: true), to: sector, game: game)

        if startsCooldown {
            startCooldown(for: action, game: game)
        }

        var description = generateResultDescription(
            action: action,
            variantId: variantId,
            succeeded: true,
            targetSector: sector,
            effects: effects
        )
        if let hookNote = applySystemicHook(for: action, variantId: variantId, targetSector: sector, game: game) {
            description += " \(hookNote)"
        }

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: 100,
            description: description,
            effects: effects,
            projectStarted: nil,
            quotaCompleted: effects.completesQuota
        )
    }

    // MARK: - Effect Application

    /// Success-chance multiplier for an action: the target sector's minister,
    /// or the Gosplan chief for actions that work on no sector. Applied
    /// inside `calculateSuccessChance`, never to the roll.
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
        for game: Game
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
        // P1: §10.4 rule E1 — a condition's popularSupportChange becomes a
        // grievanceShock on named segments through ControlHooks.enqueueSocietyImpulse.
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

    /// The hook a failed roll carries (design §10.4.3): the stimulus's bubble
    /// still inflates, the stockpile still buys a few parts, the rescue's
    /// banks still stall. Nothing in P0 fails systemically.
    private func applySystemicFailureHook(
        for action: EconomicAction,
        variantId: String?,
        targetSector: EconomicSector?,
        game: Game
    ) -> String? {
        switch action.id {
        // P1: emergency_stimulus creditBubble +5; lender_rescue bubble −5,
        // stability −2. P5: component_stockpile components +2.
        default:
            return nil
        }
    }

    /// What a project charges beyond treasury when it starts (design §10.4.3).
    private func applyProjectStartHook(
        for action: EconomicAction,
        targetSector: EconomicSector?,
        game: Game
    ) {
        switch action.id {
        // P1: propose_modernization components −2. P6: fab_power_corridor
        // components −3, Marzovia tension +5, zone_6 rural grievanceShock I 4.
        default:
            break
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

    /// The audit half of the falsify_reports loop. Called by the audit entry
    /// point (StateMinistryActionService's `initiate_audit`). If the player
    /// falsified production reports within the audit window, the fraud
    /// surfaces: a public scandal costs standing and adds corruption
    /// evidence — feeding the Discipline Commission investigation pipeline
    /// (CorruptionService.shouldTriggerInvestigation), i.e. real prosecution
    /// risk against the player. The audit consumes the falsification either
    /// way; stale fraud dies quietly in the archives.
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
                let event = completeProject(&projects[i], for: game)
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
        for game: Game
    ) -> ProjectCompletionEvent {
        // Roll the chance stored at signing — the minister's modifier was
        // applied inside it then (design §10.4.3). The RNG is written back
        // right after the roll so the effects below never run under a held
        // copy.
        var rng = game.rng
        let roll = Int.random(in: 1...100, using: &rng)
        game.rng = rng
        let succeeded = roll <= project.successChance

        // Get the original action
        let action = EconomicAction.allActions.first(where: { $0.id == project.actionId })
        guard let action else {
            return ProjectCompletionEvent(
                projectId: project.id,
                projectName: project.name,
                succeeded: false,
                description: "Project data corrupted",
                effects: EconomicEffects()
            )
        }

        let sector = project.targetSector ?? action.targetSector
        let effects = succeeded ? action.successEffects : action.failureEffects

        // Apply effects (treasury already paid at initiation)
        var adjustedEffects = effects
        adjustedEffects.treasuryChange = 0 // Already paid
        applyEffects(adjustedEffects, targetSector: sector, for: game)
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

    // MARK: - Action history (design §10.4.3)

    private static let historyKey = "econ_action_history"

    func history(for game: Game) -> EconomicActionHistory {
        guard let raw = game.variables[Self.historyKey], let data = raw.data(using: .utf8),
              let history = try? JSONDecoder().decode(EconomicActionHistory.self, from: data) else {
            return EconomicActionHistory()
        }
        return history
    }

    private func saveHistory(_ history: EconomicActionHistory, for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(history), let raw = String(data: data, encoding: .utf8) {
            game.variables[Self.historyKey] = raw
        }
    }

    /// Count a priced use of a row (or one of its variants) and mark the
    /// bureau directed this turn.
    private func recordUse(_ action: EconomicAction, variantId: String?, game: Game) {
        var history = self.history(for: game)
        let key = EconomicActionHistory.key(actionId: action.id, variantId: variantId)
        let floor = game.turnNumber - BalanceConfig.econHistoryWindowTurns
        var turns = history.uses[key] ?? []
        turns.append(game.turnNumber)
        history.uses[key] = turns.filter { $0 >= floor }
        history.uses = history.uses.filter { !$0.value.isEmpty }
        history.lastActionTurn = game.turnNumber
        saveHistory(history, for: game)
        game.recordBureauUse(.economicPlanning)
    }

    /// A priced act of the bureau outside `allActions`: the Special
    /// Development Zone, the regional audit and the Credit Dial call this
    /// (design §10.4.3), so neglect and the repeat windows see them.
    func recordBureauUse(game: Game) {
        var history = self.history(for: game)
        history.lastActionTurn = game.turnNumber
        saveHistory(history, for: game)
        game.recordBureauUse(.economicPlanning)
    }

    func isToggleOn(_ action: EconomicAction, game: Game) -> Bool {
        history(for: game).toggles[action.id] == true
    }

    private func setToggle(_ action: EconomicAction, on: Bool, game: Game) {
        var history = self.history(for: game)
        if on {
            history.toggles[action.id] = true
        } else {
            history.toggles.removeValue(forKey: action.id)
        }
        saveHistory(history, for: game)
    }

    // MARK: - The Committee route (ruling R21)

    /// Put an SC-flagged row to the Standing Committee instead of paying the
    /// bypass toll. Queuing spends the AP and starts the cooldown; the
    /// signing charge, the start hook and the roll wait for the vote
    /// (`resolveAgendaItem`). `command_economy_reform` keeps Congress → Laws
    /// as its vote route and is refused here.
    func putToCommittee(
        _ action: EconomicAction,
        targetSector: EconomicSector?,
        variantId: String? = nil,
        for game: Game
    ) -> ExecutionResult {
        guard action.requiresCommitteeApproval else {
            return refusal("\(action.name) needs no Committee vote.")
        }
        guard action.id != "command_economy_reform" else {
            return refusal("The Economic Constitution is revised through Congress → Laws.")
        }
        guard let committee = game.standingCommittee else {
            return refusal("No Standing Committee is seated.")
        }
        if let reason = missingSectorReason(action, targetSector: targetSector) {
            return refusal(reason)
        }

        let validation = validateAction(action, targetSector: targetSector, variantId: variantId, for: game)
        guard validation.canExecute else {
            return refusal(validation.reason ?? "Action cannot be put to the Committee")
        }

        let sector = action.effectiveSector(picked: targetSector)
        let actionKey = EconomicActionHistory.key(actionId: action.id, variantId: variantId)
        guard let leverId = LeverAgendaId.make(
            bureau: .economicPlanning,
            actionId: actionKey,
            target: sector.map { .sector($0.rawValue) },
            turn: game.turnNumber
        ) else {
            return refusal("Action cannot be put to the Committee")
        }

        // The price: AP now, the cooldown now, the bureau counted as directed.
        game.actionPoints -= action.costAP
        startCooldown(for: action, game: game)
        recordUse(action, variantId: variantId, game: game)

        // Sponsored by the player, as every item the player puts to the vote
        // is: the meeting view names the proposer, the plenum mandate backs
        // it, and a defeat can be carried to a plenum.
        let variant = action.variant(withId: variantId)
        var title = action.name
        if let variant { title += " — \(variant.name)" }
        if let sector { title += " (\(sector.displayName))" }
        var item = CommitteeAgendaItem(
            title: title,
            description: variant?.detail ?? action.description,
            category: .economic,
            priority: .important,
            sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = leverId

        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: validation.successChance,
            description: "Put to the Standing Committee. If the vote carries, \(action.name) proceeds with no toll; if it fails, the attention spent is not returned.",
            effects: EconomicEffects(),
            projectStarted: nil,
            quotaCompleted: false
        )
    }

    /// A `lever:economic.…` item after the vote. A pass re-runs the gates and
    /// executes the action with no toll, its one roll on `game.rng` written
    /// back at once; a rejected or blocked item lapses with no refund.
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard let leverId = item.relatedLeverId,
              let parsed = LeverAgendaId.parse(leverId),
              parsed.bureau == .economicPlanning,
              let resolved = resolveActionKey(parsed.actionId) else { return }
        let (action, variantId) = resolved
        let sector = parsed.targetKey.flatMap(EconomicSector.init(rawValue:))

        guard passed else {
            recordCommitteeOutcome(
                "The Standing Committee declined \(action.name). The attention spent on it is not returned.",
                importance: 5, game: game
            )
            return
        }

        let validation = validate(action, targetSector: sector, variantId: variantId, for: game, forCommitteeResolution: true)
        guard validation.canExecute else {
            recordCommitteeOutcome(
                "The Standing Committee approved \(action.name), but it cannot proceed: \(validation.reason ?? "circumstances have changed"). The item lapses.",
                importance: 5, game: game
            )
            return
        }

        if let signing = dynamicTreasuryCost(action, variantId: variantId, game: game), signing > 0 {
            game.applyStat("treasury", change: -signing)
        }

        // The cooldown began at queuing; the vote does not restart it.
        let result = perform(
            action,
            targetSector: sector,
            variantId: variantId,
            successChance: validation.successChance,
            startsCooldown: false,
            for: game
        )
        recordCommitteeOutcome(
            "The Standing Committee approved \(action.name). \(result.description)",
            importance: 6, game: game
        )
    }

    private func recordCommitteeOutcome(_ summary: String, importance: Int, game: Game) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .outcome, summary: summary)
        event.importance = importance
        game.events.append(event)
    }

    /// "actionId" or "actionId.variantId" → the action and its variant.
    private func resolveActionKey(_ key: String) -> (EconomicAction, String?)? {
        let parts = key.split(separator: ".", maxSplits: 1).map(String.init)
        guard let actionId = parts.first,
              let action = EconomicAction.allActions.first(where: { $0.id == actionId }) else { return nil }
        let variantId = parts.count > 1 ? parts[1] : nil
        if let variantId, action.variant(withId: variantId) == nil { return nil }
        return (action, variantId)
    }

    private func sector(from target: DirectiveTarget?) -> EconomicSector? {
        guard case .sector(let raw)? = target else { return nil }
        return EconomicSector(rawValue: raw)
    }

    // MARK: - BureauActionOwner (design §10.1)

    func availability(of actionId: String, target: DirectiveTarget?, game: Game) -> LockReason? {
        if actionId == Self.sdzMoveId {
            guard case .region(let regionId)? = target,
                  let region = game.regions.first(where: { $0.regionId == regionId }) else {
                return .other("Choose a region for the zone")
            }
            return sdzLockReason(for: region, game: game)
        }
        guard let resolved = resolveActionKey(actionId) else {
            return .other("Unknown economic action")
        }
        let (action, variantId) = resolved
        let pickedSector = sector(from: target)
        if let reason = missingSectorReason(action, targetSector: pickedSector) {
            return .other(reason)
        }
        let validation = validateAction(action, targetSector: pickedSector, variantId: variantId, for: game)
        if validation.canExecute { return nil }
        let cooldowns = getEconomicCooldowns(for: game)
        if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            return .cooldownActive(turnsRemaining: cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber))
        }
        return .other(validation.reason ?? "Unavailable")
    }

    func preview(_ actionId: String, target: DirectiveTarget?, game: Game) -> LeverPreview {
        if actionId == Self.sdzMoveId {
            return LeverPreview(statDeltas: ["treasury": -PilotZone.designateTreasuryCost, "eliteLoyalty": -3])
        }
        guard let resolved = resolveActionKey(actionId) else { return LeverPreview() }
        return preview(resolved.0, variantId: resolved.1, sector: sector(from: target), game: game)
    }

    /// The projected effects of a row, weighted by the shown odds. Draws no
    /// RNG, so the harness and the confirmation sheet read the same numbers.
    func preview(_ action: EconomicAction, variantId: String?, sector: EconomicSector?, game: Game) -> LeverPreview {
        let variant = action.variant(withId: variantId)
        let chance = action.resolution == .roll
            ? calculateSuccessChance(action, targetSector: sector, variantId: variantId, for: game)
            : 100
        let p = Double(chance) / 100
        let success = variant?.successEffects ?? action.successEffects
        let failure = variant?.failureEffects ?? action.failureEffects
        let isProject = action.executionTurns > 1 && action.successEffects.startsProject

        var deltas: [String: Int] = [:]
        func expected(_ onSuccess: Int, _ onFailure: Int) -> Int {
            Int((Double(onSuccess) * p + Double(onFailure) * (1 - p)).rounded())
        }
        func add(_ key: String, _ onSuccess: Int, _ onFailure: Int) {
            let value = expected(onSuccess, onFailure)
            if value != 0 { deltas[key, default: 0] += value }
        }

        // A project's treasury is charged at the start whatever the roll;
        // everything else lands with the outcome.
        if isProject {
            if success.treasuryChange != 0 { deltas["treasury", default: 0] += success.treasuryChange }
        } else {
            add("treasury", success.treasuryChange, failure.treasuryChange)
        }
        if let signing = dynamicTreasuryCost(action, variantId: variantId, game: game), signing > 0 {
            deltas["treasury", default: 0] -= signing
        }
        add("industrialOutput", success.industrialOutputChange, failure.industrialOutputChange)
        add("foodSupply", success.foodSupplyChange, failure.foodSupplyChange)
        add("stability", success.stabilityChange, failure.stabilityChange)
        add("popularSupport", success.popularSupportChange, failure.popularSupportChange)
        add("eliteLoyalty", success.eliteLoyaltyChange, failure.eliteLoyaltyChange)
        add("militaryLoyalty", success.militaryLoyaltyChange, failure.militaryLoyaltyChange)
        add("standing", success.standingChange, failure.standingChange)
        add("network", success.networkChange, failure.networkChange)
        add("internationalStanding", success.internationalStandingChange, failure.internationalStandingChange)

        if let sector = action.effectiveSector(picked: sector) {
            let onSuccess = action.sectorImpact(succeeded: true) ?? SectorImpact()
            let onFailure = action.sectorImpact(succeeded: false) ?? SectorImpact()
            add("sector.\(sector.rawValue).production", onSuccess.production, onFailure.production)
            add("sector.\(sector.rawValue).efficiency", onSuccess.efficiency, onFailure.efficiency)
            add("sector.\(sector.rawValue).investment", onSuccess.investment, onFailure.investment)
        }

        deltas = deltas.filter { $0.value != 0 }
        return LeverPreview(statDeltas: deltas)
    }

    /// The four costs of every row (design §10.4.2, §10.4.5), by action id
    /// or "actionId.variantId". The portal shows them before the player
    /// commits; the harness never reads them.
    func fourCosts(for actionId: String) -> FourCosts? {
        switch actionId {
        case Self.sdzMoveId:
            return FourCosts(
                fiscal: "1 AP and 10 treasury at signing.",
                informational: "Investors notice cameras: the zone's sensors run lighter for the trial.",
                agent: "The old guard reads every experiment as heresy: elite loyalty −3.",
                backlash: "Joint ventures feed the Concord's alarm.",
                overused: "One zone at a time; a command economy has nothing to pilot."
            )
        case "meet_quota":
            return FourCosts(
                fiscal: "None: the push is paper and pressure.",
                informational: "Half the push is paper: the weakest sector's returns pad by a point.",
                agent: "Ministries learn the center wants numbers, not output.",
                backlash: "Overtime: a workers' grievance that grows with each consecutive push.",
                overused: "A third push in a row buys nothing and still costs the shop floor."
            )
        case "meet_quota.stakhanovite":
            return FourCosts(
                fiscal: "None.",
                informational: "Records set on paper before they are set on the line.",
                agent: "Managers who refuse the weekend shifts are noted.",
                backlash: "Failure lands on the shop floor as a workers' grievance.",
                overused: "Counts toward the push streak: the third in a row buys nothing."
            )
        case "falsify_reports":
            return FourCosts(
                fiscal: "None.",
                informational: "The sector furthest below plan pads by two: the center reads its own fiction.",
                agent: "The Data Administration's file on you deepens.",
                backlash: "Exposure by audit or a padding shock: standing, evidence, credibility.",
                overused: "Every revision is a page in the keeper's file, and one audit reads them all."
            )
        case "reallocate_budget":
            return FourCosts(
                fiscal: "Treasury +3 on success.",
                informational: "None.",
                agent: "The ministry with the weakest returns loses its share; its minister remembers.",
                backlash: "Elite loyalty −2 as the losers complain.",
                overused: "Each reallocation makes another minister your enemy."
            )
        case "reallocate_budget.imports":
            return FourCosts(
                fiscal: "Treasury −3 on success.",
                informational: "Imports admit what the Plan cannot make.",
                agent: "The trading houses answer to the Defense Industry Commission.",
                backlash: "Standing abroad shifts with the licenses.",
                overused: "Each order pulls the next control step closer."
            )
        case "reallocate_budget.labor":
            return FourCosts(
                fiscal: "None.",
                informational: "None.",
                agent: "The trade unions' chief resents the transfer.",
                backlash: "A workers' grievance, worse on failure.",
                overused: "Lines staffed by transfer stop reporting honestly."
            )
        case "propose_modernization":
            return FourCosts(
                fiscal: "Treasury −5 at the start; components when the squeeze lands.",
                informational: "The sector reports the gains before they arrive.",
                agent: "The sector's minister books the contracts.",
                backlash: "Displacement: a workers' grievance on success.",
                overused: "Retooling on padded capacity surfaces only as a padding shock."
            )
        case "agricultural_reform":
            return FourCosts(
                fiscal: "None.",
                informational: "Agriculture half believes its own grain figures.",
                agent: "The agri-conglomerates' patrons on the board gain.",
                backlash: "Rural grievance: land leased to the conglomerates, or land disputes on failure.",
                overused: "The Interior remembers the last consolidation."
            )
        case "price_adjustment":
            return FourCosts(
                fiscal: "Treasury +5 on success.",
                informational: "None.",
                agent: "Finance learns that tariffs are the easy revenue.",
                backlash: "Grievance on retirees, workers and the urban middle; worse on failure.",
                overused: "Each rise moves the prices index; nothing moves it back."
            )
        case "five_year_plan":
            return FourCosts(
                fiscal: "None.",
                informational: "While targets stand, every ministry pads toward them.",
                agent: "The Plan Office owns the review.",
                backlash: "A failed review costs standing, loyalty and stability.",
                overused: "Targets above the meters are paid in padding, then in a shock."
            )
        case "five_year_plan.ambitious":
            return FourCosts(
                fiscal: "None.",
                informational: "Padding pressure more than doubles until the review.",
                agent: "Ministers who miss heroic targets hide it.",
                backlash: "The review swings double in both directions.",
                overused: "Heroic targets are met on paper only."
            )
        case "crisis_mobilization":
            return FourCosts(
                fiscal: "Treasury +5 on success.",
                informational: "Emergency powers hide what they override.",
                agent: "Ministries bypass the Plan under cover of the emergency.",
                backlash: "Stability and popular support fall even on success; stability −10 on failure.",
                overused: "A permanent emergency is the Plan's confession."
            )
        case "nationalize_sector":
            return FourCosts(
                fiscal: "Treasury +10, then a standing skim of the sector's output.",
                informational: "A state group reports what the Plan expects.",
                agent: "The sector's champion firm turns hostile; its founder may run.",
                backlash: "Grievance on the sector's people; raids on enterprise; a chill on credit.",
                overused: "Each fold shrinks what is left to tax and to learn from."
            )
        case "abandon_sector":
            return FourCosts(
                fiscal: "Treasury +8; the lines' loans written off.",
                informational: "None.",
                agent: "The sector's minister takes it personally.",
                backlash: "Unemployment rises for good; standing −10.",
                overused: "Unemployment has no target to return to."
            )
        case "command_economy_reform":
            return FourCosts(
                fiscal: "None.",
                informational: "A wider market reports less to the center.",
                agent: "Founders grow more independent; the old guard's standing falls.",
                backlash: "Failure: stability −15, elite loyalty −10, standing −25.",
                overused: "Each rung outruns the last one's consequences."
            )
        case "strengthen_central_planning":
            return FourCosts(
                fiscal: "None.",
                informational: "Industrial output −2; enterprises report what they are told to.",
                agent: "Elite loyalty +5 from the planners.",
                backlash: "Failure: output −5, popular support −5.",
                overused: "A tightened plan hides more than it finds."
            )
        case "launch_electrification_campaign":
            return FourCosts(
                fiscal: "Treasury −15 at the start.",
                informational: "Energy reports capacity the dams lack.",
                agent: "The energy minister's contracts.",
                backlash: "Failure: stability −8, standing −15.",
                overused: "Capacity built on padded figures surfaces as a shock."
            )
        default:
            return nil
        }
    }

    // MARK: - Harness entry points (design §10.4.6)

    /// Every move the bureau can make now, for `nextBureauMove`'s
    /// `.economicPlanning` case: `allActions` order, variants in definition
    /// order, sectors in `allCases` order, then the SDZ by sorted region id.
    /// Only choices `validateAction` passes are listed.
    func availableMoves(for game: Game) -> [BureauMove] {
        var moves: [BureauMove] = []
        for action in EconomicAction.allActions {
            let profiles: [String?] = [nil] + action.variants.map { $0.id }
            for variantId in profiles {
                if action.targetType == .sector && action.targetSector == nil {
                    for sector in EconomicSector.allCases
                    where validateAction(action, targetSector: sector, variantId: variantId, for: game).canExecute {
                        moves.append(BureauMove(bureau: .economicPlanning, actionId: action.id, variantId: variantId, target: .sector(sector.rawValue)))
                    }
                } else if validateAction(action, targetSector: nil, variantId: variantId, for: game).canExecute {
                    moves.append(BureauMove(bureau: .economicPlanning, actionId: action.id, variantId: variantId, target: nil))
                }
            }
        }
        for region in game.regions.sorted(by: { $0.regionId < $1.regionId })
        where sdzLockReason(for: region, game: game) == nil {
            moves.append(BureauMove(bureau: .economicPlanning, actionId: Self.sdzMoveId, target: .region(region.regionId)))
        }
        return moves
    }

    /// Execute a move the harness chose: through `executeAction` (or
    /// `putToCommittee` when `viaCommittee` is set), or the SDZ route to
    /// `EconomyService.designatePilotZone`. nil for an unknown move; a
    /// sector-picking row with no sector is refused by both routes.
    func execute(_ move: BureauMove, game: Game, modelContext: ModelContext) -> ExecutionResult? {
        guard move.bureau == .economicPlanning else { return nil }
        if move.actionId == Self.sdzMoveId {
            guard case .region(let regionId)? = move.target,
                  let region = game.regions.first(where: { $0.regionId == regionId }) else { return nil }
            if let reason = EconomyService.shared.designatePilotZone(region, game: game) {
                return refusal(reason)
            }
            recordBureauUse(game: game)
            return ExecutionResult(
                succeeded: true, roll: 0, successChance: 100,
                description: "\(region.name) designated a Special Development Zone.",
                effects: EconomicEffects(treasuryChange: -PilotZone.designateTreasuryCost, eliteLoyaltyChange: -3),
                projectStarted: nil, quotaCompleted: false
            )
        }
        guard let action = EconomicAction.allActions.first(where: { $0.id == move.actionId }) else { return nil }
        let sector = self.sector(from: move.target)
        if move.viaCommittee {
            return putToCommittee(action, targetSector: sector, variantId: move.variantId, for: game)
        }
        return executeAction(action, targetSector: sector, variantId: move.variantId, for: game, modelContext: modelContext)
    }

    /// Why the zone cannot be designated in a region now, mirroring
    /// `EconomyService.designatePilotZone`'s guards without spending.
    private func sdzLockReason(for region: Region, game: Game) -> LockReason? {
        guard game.canDesignatePilotZone else {
            return .other(game.pilotZoneRegionId != nil
                ? "A zone trial is already running"
                : "A command economy has nothing to pilot")
        }
        guard game.actionPoints >= PilotZone.designateAPCost else { return .other("Not enough action points") }
        guard game.treasury >= PilotZone.designateTreasuryCost else { return .other("Not enough treasury") }
        guard region.status != .seceded else { return .other("The region is outside state control") }
        return nil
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
                return "Pacesetter achievement! You have exceeded the quota by a significant margin."
            case "meet_quota":
                return "Quota fulfilled! Production targets for this period have been met."
            case "falsify_reports":
                return "Reports submitted showing quota fulfillment. Let us hope no audit comes."
            case "five_year_plan":
                return "The Five-Year Plan has been adopted. The nation looks to your vision."
            case "command_economy_reform":
                return "Historic reform! The command economy enters a new phase."
            default:
                return action.resolution == .roll
                    ? "\(action.name) completed successfully."
                    : "\(action.name) carried out."
            }
        } else {
            switch action.id {
            case "meet_quota" where variantId == "stakhanovite":
                return "Pacesetter targets not achieved. Production fell short of heroic goals."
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

// The dead NPC executor (processNPCEconomicActions and its plan/event types)
// was deleted under ruling R18: no NPC executes a bureau action. The bureau's
// live NPC side is CharacterAgencyService's economic governance actions.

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
