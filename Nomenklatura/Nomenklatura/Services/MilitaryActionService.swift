//
//  MilitaryActionService.swift
//  Nomenklatura
//
//  Service for executing military-political actions: the clearance hold,
//  Remove from Command, the frontier exercise, the Inspectorate, Clean Ranks
//  and barracks political work (design §10.5). Every action is a bureau
//  directive: drafted on the portal, signed in the directive phase through
//  TurnCoordinator.executeDirective, which is the only place a directive point
//  is spent (R17). Committee-flagged actions take *Act now* at the bypass cost
//  or *Put to the Committee* as a `lever:military.…` agenda item (R21).
//
//  NPC officers act through CharacterAgencyService's track actions; this
//  service has no NPC executor (R18).
//

import Foundation
import SwiftData

// MARK: - Military Action Service

/// Main service for military-political operations.
final class MilitaryActionService: BureauActionOwner {
    static let shared = MilitaryActionService()

    private init() {
        BureauActionRegistry.register(self)
    }

    var bureau: ExpandedCareerTrack { .militaryPolitical }

    /// The Red Families: all four army holders are princelings, so every move
    /// on the corps also costs their standing.
    static let princelingsFactionId = "princelings"

    // MARK: - Validation

    /// Validate whether a military action can be signed with this target.
    /// The chance it returns is the one the portal shows, a campaign freezes
    /// and `resolveAction` rolls against (fix 4).
    /// - Parameters:
    ///   - ignoringCooldown: a Committee item that passes re-validates after
    ///     queuing started the cooldown (and after its motion left the agenda).
    ///   - requireTarget: false lets a targeted action pass with no target
    ///     yet, so a card or portal row can be drafted before the picker
    ///     supplies one (R17); a target that is given is always checked.
    ///     Signing always requires the target (fix 2).
    func validateAction(
        _ action: MilitaryAction,
        targetOfficer: GameCharacter?,
        targetTheater: TheaterCommand? = nil,
        for game: Game,
        ignoringCooldown: Bool = false,
        requireTarget: Bool = true
    ) -> ActionValidationResult {
        // Check cooldown
        if !ignoringCooldown {
            let cooldowns = getMilitaryCooldowns(for: game)
            if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
                let remaining = cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
                return ActionValidationResult(
                    canExecute: false,
                    reason: "On cooldown (\(remaining) turns remaining)",
                    successChance: 0,
                    requiresApproval: false
                )
            }
            // A motion before the Committee holds the action whatever its
            // target: queuing started the cooldown (R21), whichever path queued it.
            if pendingCommitteeMotion(for: action.id, game: game) != nil {
                return ActionValidationResult(
                    canExecute: false,
                    reason: "Before the Standing Committee; the vote comes at its next meeting",
                    successChance: 0,
                    requiresApproval: false
                )
            }
        }

        // Check for active campaign limit (max 1 concurrent campaign)
        if action.successEffects.startsCampaign {
            let campaigns = getActiveCampaigns(for: game)
            if !campaigns.isEmpty {
                return ActionValidationResult(
                    canExecute: false,
                    reason: "A campaign is already in progress",
                    successChance: 0,
                    requiresApproval: action.requiresCommitteeApproval
                )
            }
        }

        // Political-officer work needs political officers (§10.5.7).
        if Self.politicalOfficerActionIds.contains(action.id), commissarOption(in: game) == "commissar_abolished" {
            return ActionValidationResult(
                canExecute: false,
                reason: "No political officers serve in the army under the current slot",
                successChance: 0,
                requiresApproval: false
            )
        }

        // At most `milVettingMaxHolds` holds stand at once (§10.5.3); checked
        // before the target so a card with no target yet shows it.
        if action.id == "political_vetting", vettingHolds(in: game).count >= BalanceConfig.milVettingMaxHolds {
            return ActionValidationResult(
                canExecute: false,
                reason: "\(BalanceConfig.milVettingMaxHolds) clearance holds already stand; lift one first",
                successChance: 0,
                requiresApproval: false
            )
        }

        // No target-less officer or cadre actions (fix 2); no exercise
        // without a command at a line (§10.5.5). A missing target is let
        // through only when the caller is drafting (`requireTarget: false`).
        switch action.targetType {
        case .officer:
            if let target = targetOfficer {
                if !target.isActive {
                    return ActionValidationResult(canExecute: false, reason: "\(target.name) is not in active service", successChance: 0, requiresApproval: false)
                }
            } else if requireTarget {
                return ActionValidationResult(canExecute: false, reason: "Select an officer", successChance: 0, requiresApproval: false)
            }
        case .cadre:
            if let target = targetOfficer {
                if let refusal = vettingTargetRefusal(target, game: game) {
                    return ActionValidationResult(canExecute: false, reason: refusal, successChance: 0, requiresApproval: false)
                }
            } else if requireTarget {
                return ActionValidationResult(canExecute: false, reason: "Select a cadre", successChance: 0, requiresApproval: false)
            }
        case .theater:
            if let theater = targetTheater {
                if theater.neighborCountryId == nil {
                    return ActionValidationResult(canExecute: false, reason: "The capital's reserve has no line to march to", successChance: 0, requiresApproval: false)
                }
            } else if requireTarget {
                return ActionValidationResult(canExecute: false, reason: "Select a command", successChance: 0, requiresApproval: false)
            }
        case .none:
            break
        }

        // One-off treasury is charged at signing and refused when short (R5).
        let treasuryCost = treasuryCost(for: action, game: game)
        if treasuryCost > 0, game.treasury < treasuryCost {
            return ActionValidationResult(
                canExecute: false,
                reason: "Insufficient treasury (need \(treasuryCost), have \(game.treasury))",
                successChance: 0,
                requiresApproval: false,
                treasuryCost: treasuryCost
            )
        }

        let successChance = calculateSuccessChance(action, targetOfficer: targetOfficer, targetTheater: targetTheater, for: game)

        return ActionValidationResult(
            canExecute: true,
            reason: nil,
            successChance: successChance,
            requiresApproval: requiresApproval(action, targetOfficer: targetOfficer, targetTheater: targetTheater),
            treasuryCost: treasuryCost
        )
    }

    /// Committee approval (fix 10): the action's flag, a senior Recommend
    /// target, or a March exercise.
    private func requiresApproval(_ action: MilitaryAction, targetOfficer: GameCharacter?, targetTheater: TheaterCommand?) -> Bool {
        if action.requiresCommitteeApproval { return true }
        if action.successEffects.initiatesPromotion,
           let target = targetOfficer,
           (target.positionIndex ?? 0) >= MilitaryAction.seniorPromotionRankThreshold {
            return true
        }
        if action.id == "frontier_exercise", targetTheater?.exerciseNeedsApproval == true {
            return true
        }
        return false
    }

    /// Whether signing this action with this target needs the Standing
    /// Committee (R21): the static flag plus the two dynamic cases above.
    /// `BureauTask.requiresCommitteeApproval`'s military case reads it so a
    /// March exercise or a senior Recommend is offered *Put to the Committee*.
    func requiresCommitteeApproval(actionId: String, target: DirectiveTarget?, game: Game) -> Bool {
        guard let action = MilitaryAction.action(withId: actionId) else { return false }
        let resolved = resolveTarget(target, game: game)
        return requiresApproval(action, targetOfficer: resolved.officer, targetTheater: resolved.theater)
    }

    /// The motion for this action that awaits the Committee's vote, if any
    /// (any target): a pending `lever:military.<actionId>:…` item.
    func pendingCommitteeMotion(for actionId: String, game: Game) -> CommitteeAgendaItem? {
        game.standingCommittee?.pendingAgenda.first { item in
            guard let leverId = item.relatedLeverId, let parsed = LeverAgendaId.parse(leverId) else { return false }
            return parsed.bureau == .militaryPolitical && parsed.actionId == actionId
        }
    }

    /// The actions that need political officers in the units: unavailable
    /// under `commissar_abolished`, −10 under `commissar_advisory`.
    static let politicalOfficerActionIds: Set<String> = ["enforce_discipline", "launch_ideological_campaign", "political_vetting"]

    /// One-off treasury for an action. The exercise reads the budget slot:
    /// 1 under `budget_military_staff`, else 3 (§10.5.7).
    func treasuryCost(for action: MilitaryAction, game: Game) -> Int {
        if action.id == "frontier_exercise" {
            return budgetOption(in: game) == "budget_military_staff"
                ? BalanceConfig.milExerciseStaffBudgetTreasury
                : BalanceConfig.milExerciseTreasury
        }
        return action.treasuryCost
    }

    /// Why a cadre cannot be held, or nil (§10.5.3).
    private func vettingTargetRefusal(_ target: GameCharacter, game: Game) -> String? {
        let board = NomenklaturaService.shared
        guard board.isCadre(target) else { return "\(target.name) is not a cadre of the nomenklatura" }
        guard target.isActive else { return "\(target.name) is not in active service" }
        if let postId = board.post(heldBy: target, in: game)?.id, MilitaryAction.armyCommandPostIds.contains(postId) {
            return "\(target.name) holds an army command; a hold cannot touch a sitting commander"
        }
        if let until = vettingHolds(in: game)[target.id.uuidString] {
            return "A clearance hold already stands on \(target.name) until turn \(until)"
        }
        return nil
    }

    // MARK: - Success Chance Calculation

    /// Final odds (§10.5.1 fix 3): base + network (≤ 8) + standing (≤ 7) +
    /// militaryLoyalty (+5 above 60, −10 below 30) + the stability term for
    /// the Inspectorate or a purge + riskLevel + target terms + the action's
    /// own terms, scaled by the chief's competence, clamped 5–95. There is no
    /// position bonus: a General Secretary is always at 8.
    func calculateSuccessChance(
        _ action: MilitaryAction,
        targetOfficer: GameCharacter?,
        targetTheater: TheaterCommand? = nil,
        for game: Game
    ) -> Int {
        var chance = action.baseSuccessChance

        // Network bonus: Up to +8% based on network stat (party connections)
        chance += min(8, game.network / 12)

        // Standing bonus: Up to +7% based on standing (political capital)
        chance += min(7, game.standing / 15)

        // Military loyalty affects military actions
        if game.militaryLoyalty > 60 {
            chance += 5
        } else if game.militaryLoyalty < 30 {
            chance -= 10
        }

        // Stability affects purge/discipline actions
        if action.successEffects.initiatesPurge || action.category == .divisionCommand {
            if game.stability > 60 {
                chance += 5  // Easier to enforce discipline in stable times
            } else if game.stability < 30 {
                chance += 10  // Crisis makes purges more acceptable
            }
        }

        // Risk level modifier
        chance += action.riskLevel.successModifier

        // Target-specific modifiers
        if let target = targetOfficer, action.needsCharacterTarget {
            chance += targetDifficultyModifier(target: target, for: action)
        }

        chance += actionModifier(action, targetOfficer: targetOfficer, game: game)

        // The chief at validation (fix 4): his competence scales the chance
        // before the clamp, so the shown, stored and rolled numbers agree.
        let chiefModifier = bureauChief(for: "militaryPolitical", in: game)?.competenceSuccessModifier ?? 1.0
        chance = Int((Double(chance) * chiefModifier).rounded())

        // Clamp to reasonable range
        return max(5, min(95, chance))
    }

    /// Get difficulty modifier for targeting specific officer
    private func targetDifficultyModifier(target: GameCharacter, for action: MilitaryAction) -> Int {
        let targetPosition = target.positionIndex ?? 0
        var modifier = 0

        // Higher position targets are harder
        modifier -= targetPosition * 3

        // Loyal targets are harder to turn/purge (personalityLoyal is 0-100)
        if target.personalityLoyal >= 70 {
            modifier -= 10
        } else if target.personalityLoyal <= 30 {
            modifier += 15  // Easier to purge those with weak loyalty
        }

        // Well-connected targets have higher fear level (protection)
        if target.fearLevel > 60 {
            modifier -= 10
        }

        return modifier
    }

    /// Each action's own odds terms: the slots and the guardian (§10.5.3,
    /// §10.5.7, §10.5.10).
    private func actionModifier(_ action: MilitaryAction, targetOfficer: GameCharacter?, game: Game) -> Int {
        var modifier = 0
        if Self.politicalOfficerActionIds.contains(action.id), commissarOption(in: game) == "commissar_advisory" {
            modifier -= BalanceConfig.milCommissarAdvisoryPenalty
        }

        switch action.id {
        case "political_vetting":
            switch promotionOption(in: game) {
            case "promotion_merit_based": modifier -= BalanceConfig.milVettingMeritPenalty
            case "promotion_seniority": modifier -= BalanceConfig.milVettingSeniorityPenalty
            default: break
            }
            // The hold reads the Data Administration's file. While the Director
            // is against you, his own clients come back clean.
            if let target = targetOfficer, isHostileDirectorClient(target, game: game) {
                modifier -= BalanceConfig.milVettingHostileFilePenalty
            }
            // P2: §10.5.3 the hold's demand lock (grantedVacancy) is checked here.

        case "recommend_promotion":
            switch promotionOption(in: game) {
            case "promotion_merit_based":
                if let target = targetOfficer {
                    modifier += target.personalityCompetent >= BalanceConfig.milRecommendMeritCompetence
                        ? BalanceConfig.milRecommendMeritBonus
                        : -BalanceConfig.milRecommendMeritBonus
                }
            case "promotion_seniority": modifier -= BalanceConfig.milRecommendSeniorityPenalty
            default: break
            }

        case "investigate_corruption":
            if let target = targetOfficer, target.personalityCorrupt <= BalanceConfig.milInspectionHonestCorruption {
                modifier -= BalanceConfig.milInspectionHonestPenalty
            }
            // P2: §10.5.10 +5 when the finance layer is at 2 or above.
            // P4a: §10.5.10 +10 on a held §5.9 finding, −15 on isFalseFinding.

        case "launch_ideological_campaign":
            // P3: §10.5.10 +5 while Lodestar runs (thought_work_state).
            break

        default:
            break
        }
        return modifier
    }

    /// Whether the target is the Data Administration Director's own client
    /// while the Director is against you (§10.5.3).
    private func isHostileDirectorClient(_ target: GameCharacter, game: Game) -> Bool {
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game),
              let director = service.holder(of: "first_deputy_protection", in: game),
              board.patronOf[target.id.uuidString] == director.id.uuidString else { return false }
        return service.stance(forScore: service.stanceScore(of: director, board: board, game: game)) == .against
    }

    // MARK: - Policy slot reads (§10.5.7)

    private func commissarOption(in game: Game) -> String? {
        game.policySlot(withId: "military_commissars")?.currentOptionId
    }

    private func budgetOption(in game: Game) -> String? {
        game.policySlot(withId: "military_budget_control")?.currentOptionId
    }

    private func promotionOption(in game: Game) -> String? {
        game.policySlot(withId: "military_officer_promotion")?.currentOptionId
    }

    // MARK: - Action Execution

    /// Result of executing an action
    struct ExecutionResult {
        let succeeded: Bool
        let roll: Int
        let successChance: Int
        let description: String
        let effects: MilitaryEffects
        let campaignStarted: MilitaryCampaign?
        let purgeInitiated: Bool
        /// The action went to the Standing Committee instead of executing;
        /// the directive point and the cooldown are spent (R21).
        var queuedForCommittee: Bool = false
        /// Validation refused the action before anything was spent, so the
        /// directive point must not be either (R17). The caller derives
        /// `tookEffect` from this, never from `succeeded`.
        var wasRefused: Bool = false

        /// True when the action was validated and ran, rolled or was queued:
        /// the directive point is spent (R17).
        var tookEffect: Bool { !wasRefused }

        static func refused(_ reason: String) -> ExecutionResult {
            ExecutionResult(
                succeeded: false,
                roll: 0,
                successChance: 0,
                description: reason,
                effects: MilitaryEffects(),
                campaignStarted: nil,
                purgeInitiated: false,
                wasRefused: true
            )
        }
    }

    /// Execute a military action. Called from TurnCoordinator.executeDirective
    /// once the directive is signed; the treasury is charged at signing,
    /// before the roll.
    /// - Parameters:
    ///   - viaCommittee: *Put to the Committee* for an approval-flagged
    ///     action; ignored when no approval is needed.
    func executeAction(
        _ action: MilitaryAction,
        targetOfficer: GameCharacter?,
        targetTheater: TheaterCommand?,
        viaCommittee: Bool = false,
        for game: Game,
        modelContext: ModelContext
    ) -> ExecutionResult {
        // Validate first
        let validation = validateAction(action, targetOfficer: targetOfficer, targetTheater: targetTheater, for: game)

        guard validation.canExecute else {
            return .refused(validation.reason ?? "Action cannot be executed")
        }

        if viaCommittee, validation.requiresApproval {
            return queueForCommittee(action, targetOfficer: targetOfficer, targetTheater: targetTheater,
                                     successChance: validation.successChance, game: game)
        }

        // One-off treasury at signing (R5).
        if validation.treasuryCost > 0 {
            game.applyStat("treasury", change: -validation.treasuryCost)
        }

        // Act now: unilateral execution of a committee-flagged action has a political price.
        if validation.requiresApproval {
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

        // A signed directive tends the bureau (fix 7).
        game.recordBureauUse(.militaryPolitical)

        return perform(action, targetOfficer: targetOfficer, targetTheater: targetTheater,
                       successChance: validation.successChance, game: game)
    }

    /// Start the campaign or resolve at once, after every price is paid.
    private func perform(
        _ action: MilitaryAction,
        targetOfficer: GameCharacter?,
        targetTheater: TheaterCommand?,
        successChance: Int,
        game: Game
    ) -> ExecutionResult {
        if action.executionTurns > 1 && action.successEffects.startsCampaign {
            return initiateCampaign(action, targetTheater: targetTheater, successChance: successChance, for: game)
        }
        return resolveAction(action, targetOfficer: targetOfficer, targetTheater: targetTheater,
                             successChance: successChance, for: game)
    }

    /// Initiate a multi-turn campaign
    private func initiateCampaign(
        _ action: MilitaryAction,
        targetTheater: TheaterCommand?,
        successChance: Int,
        for game: Game
    ) -> ExecutionResult {
        // Scope dial: a purge confined to one theater resolves faster than a nationwide one
        let executionTurns = (action.id == "nationwide_military_purge" && targetTheater != nil)
            ? MilitaryAction.theaterPurgeExecutionTurns
            : action.executionTurns

        // Create campaign record
        let campaign = MilitaryCampaign(
            id: UUID(),
            actionId: action.id,
            name: action.name,
            description: action.detailedDescription,
            targetTheater: targetTheater,
            initiatedTurn: game.turnNumber,
            completionTurn: game.turnNumber + executionTurns,
            successChance: successChance,
            phase: .mobilization,
            progress: 0
        )

        // Store campaign
        var campaigns = getActiveCampaigns(for: game)
        campaigns.append(campaign)
        saveActiveCampaigns(campaigns, for: game)

        // Set cooldown
        startCooldown(for: action, game: game)

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: "\(action.name) campaign initiated. Will complete in \(executionTurns) turn(s).",
            effects: MilitaryEffects(),
            campaignStarted: campaign,
            purgeInitiated: false
        )
    }

    /// Resolve an action immediately
    private func resolveAction(
        _ action: MilitaryAction,
        targetOfficer: GameCharacter?,
        targetTheater: TheaterCommand?,
        successChance: Int,
        for game: Game
    ) -> ExecutionResult {
        var rng = game.rng
        defer { game.rng = rng }
        // Roll against the validated chance; the chief is already inside it.
        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= successChance

        // Determine effects — senior promotion targets use the rank-scaled profile
        var effects = succeeded ? action.successEffects : action.failureEffects
        if action.id == "recommend_promotion",
           let target = targetOfficer,
           (target.positionIndex ?? 0) >= MilitaryAction.seniorPromotionRankThreshold {
            effects = succeeded ? MilitaryAction.seniorPromotionSuccessEffects : MilitaryAction.seniorPromotionFailureEffects
        }

        // Apply effects
        applyEffects(effects, targetOfficer: targetOfficer, for: game)

        // Per-id hooks: holds, the removal's fallout, the exercise's neighbor,
        // the Inspectorate's case (fix 11).
        applyHooks(action: action, succeeded: succeeded, target: targetOfficer, theater: targetTheater,
                   game: game, using: &rng)

        // Set cooldown
        startCooldown(for: action, game: game)

        // Generate description
        let description = generateResultDescription(
            action: action,
            succeeded: succeeded,
            targetOfficer: targetOfficer,
            targetTheater: targetTheater,
            effects: effects
        )

        return ExecutionResult(
            succeeded: succeeded,
            roll: roll,
            successChance: successChance,
            description: description,
            effects: effects,
            campaignStarted: nil,
            purgeInitiated: succeeded && effects.initiatesPurge
        )
    }

    private func startCooldown(for action: MilitaryAction, game: Game) {
        var cooldowns = getMilitaryCooldowns(for: game)
        cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
        saveMilitaryCooldowns(cooldowns, for: game)
    }

    // MARK: - Committee route (R21, fix 10)

    /// The agenda-item id for a Committee-flagged military action:
    /// `lever:military.<actionId>:<officerId|theater|none>:<turn>`. Built here
    /// rather than through `LeverAgendaId.make` because `DirectiveTarget` has
    /// no theater case; the format is the same.
    static func leverId(actionId: String, targetKey: String?, turn: Int) -> String {
        let bureau = LeverAgendaId.key(for: .militaryPolitical) ?? "military"
        return "lever:\(bureau).\(actionId):\(targetKey ?? "none"):\(turn)"
    }

    /// *Put to the Committee*: queue the action for the next meeting. The
    /// directive point and the cooldown are spent now; the treasury and the
    /// effects wait for the vote. Refused when the action would be refused.
    private func queueForCommittee(
        _ action: MilitaryAction,
        targetOfficer: GameCharacter?,
        targetTheater: TheaterCommand?,
        successChance: Int,
        game: Game
    ) -> ExecutionResult {
        guard let committee = game.standingCommittee else {
            return .refused("No Standing Committee is seated to hear the motion")
        }
        let targetKey = targetOfficer?.id.uuidString ?? targetTheater?.rawValue
        let leverId = Self.leverId(actionId: action.id, targetKey: targetKey, turn: game.turnNumber)
        if committee.pendingAgenda.contains(where: { $0.relatedLeverId == leverId }) {
            return .refused("\(action.name) is already on the Committee's agenda")
        }

        // Same shape as TurnCoordinator.putToCommittee's item (sponsor and
        // category), so the motion is scored the same way whichever path
        // queued it: proposed by the player, a policy question before the vote.
        let subject = targetOfficer?.name ?? targetTheater?.displayName ?? "the whole army"
        var item = CommitteeAgendaItem(
            title: action.name,
            description: "The General Secretary puts \(action.name) (\(subject)) to the Standing Committee. If it carries, the Army Political Department executes it without a toll.",
            category: .policy,
            priority: action.riskLevel == .extreme ? .critical : .important,
            sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = leverId
        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda

        startCooldown(for: action, game: game)
        game.recordBureauUse(.militaryPolitical)

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: "\(action.name) goes to the Standing Committee. The directive point is spent; the vote decides the rest.",
            effects: MilitaryEffects(),
            campaignStarted: nil,
            purgeInitiated: false,
            queuedForCommittee: true
        )
    }

    /// The vote came back. On a pass the action is re-validated (the cooldown
    /// it started is ignored) and executed with no bypass cost; the treasury
    /// is charged now. A failed check, a block or a rejection lapses the item,
    /// and the directive point is not refunded. The item may have been queued
    /// by this service or by TurnCoordinator's generic route; either way the
    /// cooldown stands from the turn it was queued (R21).
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard let leverId = item.relatedLeverId,
              let parsed = LeverAgendaId.parse(leverId),
              parsed.bureau == .militaryPolitical,
              let action = MilitaryAction.action(withId: parsed.actionId) else { return }

        var targetOfficer: GameCharacter?
        var targetTheater: TheaterCommand?
        if let key = parsed.targetKey {
            if let uuid = UUID(uuidString: key) {
                targetOfficer = game.characters.first { $0.id == uuid }
            } else {
                targetTheater = TheaterCommand(rawValue: key)
            }
        }
        let subject = targetOfficer?.name ?? targetTheater?.displayName ?? "the army"

        guard passed else {
            ensureCooldown(for: action, from: parsed.turn, game: game)
            recordEvent("The Standing Committee rejected \(action.name) (\(subject)). The motion lapses.", game: game)
            return
        }

        let validation = validateAction(action, targetOfficer: targetOfficer, targetTheater: targetTheater,
                                        for: game, ignoringCooldown: true)
        guard validation.canExecute else {
            ensureCooldown(for: action, from: parsed.turn, game: game)
            recordEvent("The Standing Committee carried \(action.name) (\(subject)), but it can no longer be executed: \(validation.reason ?? "circumstances changed"). The motion lapses.", game: game)
            return
        }

        if validation.treasuryCost > 0 {
            game.applyStat("treasury", change: -validation.treasuryCost)
        }
        // The bureau's use was recorded when the motion was queued (the priced
        // act); the pass itself is not a new directive.
        let result = perform(action, targetOfficer: targetOfficer, targetTheater: targetTheater,
                             successChance: validation.successChance, game: game)
        recordEvent("The Standing Committee carried \(action.name) (\(subject)). \(result.description)", game: game)
    }

    /// Make the cooldown stand at least from the turn a motion was queued
    /// (R21: queuing starts it). TurnCoordinator's generic route leaves the
    /// cooldown to the owner, so a defeated or lapsed motion closes its books here.
    private func ensureCooldown(for action: MilitaryAction, from queueTurn: Int, game: Game) {
        var cooldowns = getMilitaryCooldowns(for: game)
        let availableTurn = queueTurn + action.cooldownTurns
        guard (cooldowns.cooldowns[action.id] ?? Int.min) < availableTurn else { return }
        cooldowns.setCooldown(actionId: action.id, availableTurn: availableTurn)
        saveMilitaryCooldowns(cooldowns, for: game)
    }

    // MARK: - Effect Application

    /// Apply military effects to game state
    private func applyEffects(
        _ effects: MilitaryEffects,
        targetOfficer: GameCharacter?,
        for game: Game
    ) {
        // National military effects
        if effects.militaryLoyaltyChange != 0 {
            game.applyStat("militaryLoyalty", change: effects.militaryLoyaltyChange)
        }
        if effects.militaryReadinessChange != 0 {
            game.applyStat("militaryReadiness", change: effects.militaryReadinessChange)
        }
        if effects.stabilityChange != 0 {
            game.applyStat("stability", change: effects.stabilityChange)
        }

        // Support effects
        if effects.eliteLoyaltyChange != 0 {
            game.applyStat("eliteLoyalty", change: effects.eliteLoyaltyChange)
        }
        if effects.popularSupportChange != 0 {
            game.applyStat("popularSupport", change: effects.popularSupportChange)
        }

        // Personal effects
        if effects.standingChange != 0 {
            game.applyStat("standing", change: effects.standingChange)
        }
        if effects.networkChange != 0 {
            game.applyStat("network", change: effects.networkChange)
        }
        if effects.patronFavorChange != 0 {
            game.applyStat("patronFavor", change: effects.patronFavorChange)
        }

        // International effects
        if effects.internationalStandingChange != 0 {
            game.applyStat("internationalStanding", change: effects.internationalStandingChange)
        }

        // Target effects
        if let target = targetOfficer {
            if effects.targetDispositionChange != 0 {
                target.disposition = max(-100, min(100, target.disposition + effects.targetDispositionChange))
            }
            if effects.targetGrudgeChange != 0 {
                target.grudgeLevel = max(-100, min(100, target.grudgeLevel + effects.targetGrudgeChange))
            }

            // Remove from Command: a real vacancy (§10.5.4)
            if effects.initiatesPurge {
                removeFromCommand(target, game: game)
            }

            // Recommend for Command (§10.5.10)
            if effects.initiatesPromotion {
                recommendForCommand(target, game: game)
            }
        }

        // Flags
        if let flag = effects.createsFlag, !game.flags.contains(flag) {
            game.flags.append(flag)
        }
        if let flag = effects.removesFlag, let index = game.flags.firstIndex(of: flag) {
            game.flags.remove(at: index)
        }
    }

    // MARK: - Per-action hooks (fix 11)

    /// Reliance, holds, tension and the board's fear, by action id. Runs
    /// after `applyEffects`, inside `resolveAction`'s RNG scope.
    private func applyHooks(
        action: MilitaryAction,
        succeeded: Bool,
        target: GameCharacter?,
        theater: TheaterCommand?,
        game: Game,
        using rng: inout SeededRNG
    ) {
        switch action.id {
        case "political_vetting":
            guard succeeded, let target else { return }
            placeVettingHold(on: target, game: game)
            // Agent costs: the Director's files, the Joint Staff, the Red Families.
            ControlHooks.addReliance(postId: "first_deputy_protection", amount: BalanceConfig.milVettingDirectorReliance, game: game)
            adjustDisposition(ofHolder: "general_staff", by: -BalanceConfig.milVettingStaffDisposition, game: game)
            if isPrinceling(target) {
                adjustFactionStanding(Self.princelingsFactionId, by: -BalanceConfig.milVettingPrincelingStanding, game: game)
                if promotionOption(in: game) == "promotion_factional_balance" {
                    adjustFactionStanding(Self.princelingsFactionId, by: -BalanceConfig.milPromotionFactionalStanding, game: game)
                }
            }
            // P2: §10.5.3 a hold on a client named by a granted demand breaks the grant (grantedVacancy).

        case "recommend_promotion":
            guard succeeded, let target else { return }
            if isPrinceling(target), promotionOption(in: game) == "promotion_factional_balance" {
                adjustFactionStanding(Self.princelingsFactionId, by: BalanceConfig.milPromotionFactionalStanding, game: game)
            }
            // P2: §10.5.10 filling capital_district or general_staff against a granted demand is charged as a refusal.

        case "investigate_corruption":
            // Tier D hook: a successful corruption investigation opens a real
            // prosecution lane instead of a disposition hit in a vacuum.
            if succeeded, let target {
                forwardCorruptionCase(against: target, for: game)
            }
            // P4a: §10.5.10 a held §5.9 finding is spent here.

        case "purge_officer":
            guard let target else { return }
            if succeeded {
                applyRemovalFallout(for: target, game: game)
            } else {
                // The officer keeps his post, soured.
                sour(target)
            }

        case "frontier_exercise":
            applyFrontierExercise(theater: theater, succeeded: succeeded, game: game, using: &rng)

        default:
            break
        }
    }

    // MARK: Remove from Command (§10.5.4)

    /// Expel the officer and vacate his command: army custody, no case, no
    /// reliance. `occupancy` reads `.imprisoned` as a removal, so the board
    /// sees the vacancy at once.
    private func removeFromCommand(_ target: GameCharacter, game: Game) {
        detain(target,
               narrative: "Expelled by the unit Party committee and held by the army's tribunal in a garrison guardhouse; the command stands vacant.",
               game: game)
    }

    /// The removal's price beyond the stats (§10.5.4): board fear, the IQ
    /// shock, the Red Families, his patron, the Joint Staff, and the corps
    /// closing ranks after a second removal inside the window.
    private func applyRemovalFallout(for target: GameCharacter, game: Game) {
        NomenklaturaService.shared.applyRepressionFear(intensity: BalanceConfig.milRemovalBoardFear, game: game)
        ControlHooks.enqueueSocietyImpulse(
            SocietyImpulse(kind: .informationShock, segmentWeights: [:], regionId: nil,
                           intensity: -BalanceConfig.milRemovalInformationShock, visible: false,
                           source: "military.purge_officer"),
            game: game)
        if isPrinceling(target) {
            adjustFactionStanding(Self.princelingsFactionId, by: -BalanceConfig.milRemovalPrincelingStanding, game: game)
        }
        if let board = NomenklaturaService.shared.board(in: game),
           let patronId = board.patronOf[target.id.uuidString],
           patronId != NomenklaturaService.playerPatron,
           let patron = game.characters.first(where: { $0.id.uuidString == patronId }) {
            patron.grudgeLevel = max(-100, patron.grudgeLevel - BalanceConfig.milRemovalPatronGrudge)
        }
        adjustDisposition(ofHolder: "general_staff", by: -BalanceConfig.milRemovalStaffDisposition, game: game)

        if let raw = game.variables[MilitaryAction.lastRemovalTurnKey], let last = Int(raw),
           game.turnNumber - last <= BalanceConfig.milRemovalRepeatWindow {
            game.applyStat("militaryLoyalty", change: -BalanceConfig.milRemovalRepeatLoyalty)
        }
        game.setIntVariable(MilitaryAction.lastRemovalTurnKey, game.turnNumber)
        // P1: §10.5.4 societySquareForceNoCommander while capital_district is vacant (SocietyService.applySquareResponse).
    }

    /// A failed removal leaves the officer in post and against you.
    private func sour(_ target: GameCharacter) {
        target.disposition = max(-100, target.disposition - 30)
        target.trustLevel = max(0, target.trustLevel - 20)
        // Target becomes more resentful (GameCharacter.grudgeLevel: negative = grudge)
        target.grudgeLevel = max(-100, target.grudgeLevel - 30)
        target.personalityLoyal = max(0, target.personalityLoyal - 20)
    }

    /// Shared detention for Remove from Command and Clean Ranks: imprisoned
    /// via the centralized removal helper (clearing `positionIndex` so the
    /// board sees a real vacancy), with a grudge and a return chance that
    /// feed the rehabilitation/revenge loop.
    private func detain(_ officer: GameCharacter, narrative: String, game: Game) {
        officer.markRemovedFromPosition(reason: .imprisoned, turn: game.turnNumber)
        officer.fateNarrative = narrative
        officer.canReturnFlag = true
        officer.returnProbability = BalanceConfig.imprisonedReturnProbability
        // GameCharacter.grudgeLevel: negative = grudge
        officer.grudgeLevel = max(-100, officer.grudgeLevel - BalanceConfig.purgedOfficerGrudgePenalty)
    }

    /// Tier D hook (`investigate_corruption`): forward a successful
    /// anti-corruption case to the prosecution pipeline. Registers a fresh
    /// prosecution (bureau-directive lane, matching SecurityActionService's
    /// idiom) seeded with the investigation's evidence; if a prosecution is
    /// already in flight against the target, the military dossier feeds the
    /// existing case as additional evidence instead.
    private func forwardCorruptionCase(against target: GameCharacter, for game: Game) {
        let pipeline = ProsecutionPipelineService.shared
        if pipeline.initiate(kind: .bureauDirective, target: target, in: game) {
            pipeline.updateStage(
                for: target.id,
                stage: .investigation,
                evidenceLevel: BalanceConfig.militaryCorruptionCaseEvidence,
                in: game
            )
        } else if let existing = pipeline.activeProsecution(for: target.id, in: game) {
            pipeline.updateStage(
                for: target.id,
                stage: existing.stage,
                evidenceLevel: existing.evidenceLevel + BalanceConfig.militaryCorruptionEvidenceBonus,
                in: game
            )
        }
    }

    /// Clean Ranks (`nationwide_military_purge`): on completion the campaign
    /// detains the least loyal track officers below the player. Selection is
    /// the political test, least `personalityLoyal` first, ties by
    /// `castOrder`; it never reads the evidence store (§10.5.10). No RNG.
    /// - Returns: the detained officers, for the completion narrative and the
    ///   princeling count.
    private func detainLowestLoyaltyOfficers(count: Int, for game: Game) -> [GameCharacter] {
        guard count > 0 else { return [] }
        let order = NomenklaturaService.shared.castOrder(game)
        let candidates = game.characters
            .filter { character in
                character.isActive &&
                character.positionTrack == "militaryPolitical" &&
                character.positionIndex != nil &&
                (character.positionIndex ?? 0) < game.currentPositionIndex
            }
            .sorted { lhs, rhs in
                if lhs.personalityLoyal != rhs.personalityLoyal {
                    return lhs.personalityLoyal < rhs.personalityLoyal
                }
                return (order[lhs.id] ?? Int.max) < (order[rhs.id] ?? Int.max)
            }

        let victims = Array(candidates.prefix(count))
        for officer in victims {
            detain(officer,
                   narrative: "Detained by a Clean Ranks discipline team and held in army custody; the command stands vacant.",
                   game: game)
        }
        return victims
    }

    // MARK: Recommend for Command (§10.5.10)

    /// Put the officer forward for the next open command on the army's own
    /// track; with no army post open the recommendation gives gratitude only.
    private func recommendForCommand(_ target: GameCharacter, game: Game) {
        let service = NomenklaturaService.shared
        let rank = target.positionIndex ?? 0
        var armyPostOpen = false
        if let board = service.board(in: game) {
            armyPostOpen = NomenklaturaCatalog.posts.contains { post in
                guard post.track == ExpandedCareerTrack.militaryPolitical.rawValue, !post.isSidelining,
                      post.rank > rank, post.rank <= max(rank + 2, 3) else { return false }
                if case .vacant = service.occupancy(of: post.id, board: board, game: game) { return true }
                return false
            }
        }
        if armyPostOpen {
            // P0 (NomenklaturaService lane): promote(_:game:track: "militaryPolitical") once it exists.
            // Same-track-first ordering seats him in the open army post today.
            service.promote(target, game: game)
        }

        // Increase target's disposition and gratitude
        target.disposition = min(100, target.disposition + 20)
        target.gratitudeLevel = min(100, target.gratitudeLevel + 20)

        // Target becomes more loyal
        target.personalityLoyal = min(100, target.personalityLoyal + 15)
        target.trustLevel = min(100, target.trustLevel + 10)
    }

    // MARK: Frontier Readiness Exercise (§10.5.5)

    /// Readiness, the neighbor's tension and its answer. Draws the answer
    /// from `resolveAction`'s copy through `inout`, after the success roll.
    /// Writes no zone field and no WorldEvent: the troops stay at the line.
    private func applyFrontierExercise(
        theater: TheaterCommand?,
        succeeded: Bool,
        game: Game,
        using rng: inout SeededRNG
    ) {
        guard let theater else { return }
        let neighbor = neighbor(of: theater, game: game)

        if succeeded {
            let readinessGain = max(0, min(BalanceConfig.milExerciseReadinessCap, game.militaryReadiness + BalanceConfig.milExerciseReadiness) - game.militaryReadiness)
            if readinessGain > 0 {
                game.applyStat("militaryReadiness", change: readinessGain)
            }
            if let neighbor {
                neighbor.diplomaticTension = min(100, neighbor.diplomaticTension + BalanceConfig.milExerciseTension)
                neighbor.relationshipScore = max(-100, neighbor.relationshipScore - BalanceConfig.milExerciseRelationship)
                neighbor.espionageActivity = min(100, neighbor.espionageActivity + BalanceConfig.milExerciseEspionage)
            }
            game.worldTension = min(100, game.worldTension + BalanceConfig.milExerciseWorldTension)

            // The Joint Staff gets its plan; the contracts' skim.
            adjustDisposition(ofHolder: "general_staff", by: BalanceConfig.milExerciseStaffDisposition, game: game)
            adjustCorruption(ofHolder: "defense_industry", by: BalanceConfig.milExerciseIndustryCorruption, game: game)
            adjustFactionStanding(Self.princelingsFactionId, by: BalanceConfig.milExercisePrincelingStanding, game: game)
            if budgetOption(in: game) == "budget_military_staff" {
                adjustCorruption(ofHolder: "general_staff", by: BalanceConfig.milExerciseIndustryCorruption, game: game)
            }
            // P3: §10.5.5 ThoughtWorkService.applyAudienceCost(kind: hawkish, countryId:) for the Concord or the rival at N ≥ 50.

            // The neighbor answers: 30% + 10% per exercise against it in the
            // window, capped at 60%. A GameEvent, never a WorldEvent.
            let countryKey = neighbor?.countryId ?? theater.neighborCountryId ?? theater.rawValue
            let recent = exerciseRecords(in: game).filter {
                $0.countryId == countryKey && $0.turn > game.turnNumber - BalanceConfig.milExerciseWindow
            }.count
            recordExercise(turn: game.turnNumber, countryId: countryKey, game: game)
            let answerChance = min(BalanceConfig.milExerciseResponseCap,
                                   BalanceConfig.milExerciseResponseBase + BalanceConfig.milExerciseResponseStep * recent)
            // The draw is always made (determinism); the answer lands only
            // when a country stands across the line.
            if Int.random(in: 1...100, using: &rng) <= answerChance, let neighbor {
                neighbor.diplomaticTension = min(100, neighbor.diplomaticTension + BalanceConfig.milExerciseResponseTension)
                recordEvent("\(neighbor.name) answers the \(theater.displayName) exercise with maneuvers of its own along the line. Tension rises on both sides of the wire.", game: game)
            }
        } else {
            // A live-fire accident: the failure effects took readiness and standing.
            if let neighbor {
                neighbor.diplomaticTension = min(100, neighbor.diplomaticTension + BalanceConfig.milExerciseFailTension)
            }
        }
    }

    /// The country across a command's line: the design's id, or, until the
    /// Year 104 cast of countries lands, whichever country borders the
    /// command's zone (sorted by id for determinism).
    func neighbor(of theater: TheaterCommand, game: Game) -> ForeignCountry? {
        if let id = theater.neighborCountryId, let country = game.country(withId: id) {
            return country
        }
        return game.foreignCountries
            .filter { $0.borderingRegionId == theater.zoneId }
            .sorted { $0.countryId < $1.countryId }
            .first
    }

    // MARK: Small board helpers

    private func isPrinceling(_ character: GameCharacter) -> Bool {
        character.factionId == Self.princelingsFactionId
    }

    private func adjustFactionStanding(_ factionId: String, by delta: Int, game: Game) {
        guard delta != 0, let faction = game.factions.first(where: { $0.factionId == factionId }) else { return }
        faction.playerStanding = max(0, min(100, faction.playerStanding + delta))
    }

    private func adjustDisposition(ofHolder postId: String, by delta: Int, game: Game) {
        guard delta != 0, let holder = NomenklaturaService.shared.holder(of: postId, in: game) else { return }
        holder.disposition = max(-100, min(100, holder.disposition + delta))
    }

    private func adjustCorruption(ofHolder postId: String, by delta: Int, game: Game) {
        guard delta != 0, let holder = NomenklaturaService.shared.holder(of: postId, in: game) else { return }
        holder.personalityCorrupt = max(0, min(100, holder.personalityCorrupt + delta))
    }

    private func recordEvent(_ summary: String, type: EventType = .outcome, importance: Int = 6, game: Game) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: type, summary: summary)
        event.importance = importance
        event.game = game
        game.events.append(event)
    }

    // MARK: - Political Clearance Holds (§10.5.3)

    /// Live holds, character uuid → the turn the hold lapses.
    func vettingHolds(in game: Game) -> [String: Int] {
        guard let raw = game.variables[MilitaryAction.vettingHoldsKey],
              let data = raw.data(using: .utf8),
              let holds = try? JSONDecoder().decode([String: Int].self, from: data) else { return [:] }
        return holds.filter { $0.value > game.turnNumber }
    }

    private func saveVettingHolds(_ holds: [String: Int], in game: Game) {
        if holds.isEmpty {
            game.variables.removeValue(forKey: MilitaryAction.vettingHoldsKey)
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(holds), let raw = String(data: data, encoding: .utf8) {
            game.variables[MilitaryAction.vettingHoldsKey] = raw
        }
    }

    /// Whether a clearance hold blocks this cadre from this post. Every fill
    /// route of the board (candidates, actingPick, promote, appoint, rotate)
    /// is to read it for `mpd_head`, `capital_district` and `general_staff`.
    func isVettingHeld(_ characterId: UUID, postId: String, game: Game) -> Bool {
        guard MilitaryAction.vettingHeldPostIds.contains(postId) else { return false }
        return vettingHolds(in: game)[characterId.uuidString] != nil
    }

    func isVettingHeld(_ character: GameCharacter, postId: String, game: Game) -> Bool {
        isVettingHeld(character.id, postId: postId, game: game)
    }

    /// The turn a cadre's hold lapses, if one stands.
    func vettingHoldUntil(_ characterId: UUID, game: Game) -> Int? {
        vettingHolds(in: game)[characterId.uuidString]
    }

    /// The held cadres with the turn each hold lapses, in `castOrder`.
    func activeVettingHolds(in game: Game) -> [(character: GameCharacter, untilTurn: Int)] {
        let holds = vettingHolds(in: game)
        guard !holds.isEmpty else { return [] }
        let order = NomenklaturaService.shared.castOrder(game)
        return game.characters
            .filter { holds[$0.id.uuidString] != nil }
            .sorted { (order[$0.id] ?? Int.max) < (order[$1.id] ?? Int.max) }
            .map { ($0, holds[$0.id.uuidString] ?? 0) }
    }

    /// The cadres a clearance hold can be placed on (§10.5.3): every active
    /// cadre who holds no army command and is not already held, rank
    /// descending then `castOrder`. The directive phase's cadre picker.
    func vettingCandidates(in game: Game) -> [GameCharacter] {
        let board = NomenklaturaService.shared
        let order = board.castOrder(game)
        let holds = vettingHolds(in: game)
        return game.characters
            .filter { character in
                guard character.isAlive, character.isActive, board.isCadre(character),
                      holds[character.id.uuidString] == nil else { return false }
                if let postId = board.post(heldBy: character, in: game)?.id,
                   MilitaryAction.armyCommandPostIds.contains(postId) {
                    return false
                }
                return true
            }
            .sorted { lhs, rhs in
                let lhsRank = lhs.positionIndex ?? 0
                let rhsRank = rhs.positionIndex ?? 0
                if lhsRank != rhsRank { return lhsRank > rhsRank }
                return (order[lhs.id] ?? Int.max) < (order[rhs.id] ?? Int.max)
            }
    }

    private func placeVettingHold(on target: GameCharacter, game: Game) {
        var holds = vettingHolds(in: game)
        holds[target.id.uuidString] = game.turnNumber + BalanceConfig.milVettingHoldTurns
        saveVettingHolds(holds, in: game)
    }

    /// The player lifts a hold for free from the portal.
    func liftVettingHold(on characterId: UUID, game: Game) {
        var holds = vettingHolds(in: game)
        guard holds.removeValue(forKey: characterId.uuidString) != nil else { return }
        saveVettingHolds(holds, in: game)
    }

    /// Drop lapsed holds from the save once a turn.
    private func pruneVettingHolds(in game: Game) {
        guard let raw = game.variables[MilitaryAction.vettingHoldsKey],
              let data = raw.data(using: .utf8),
              let stored = try? JSONDecoder().decode([String: Int].self, from: data) else { return }
        let live = stored.filter { $0.value > game.turnNumber }
        if live.count != stored.count {
            saveVettingHolds(live, in: game)
        }
    }

    // MARK: - Exercise history (§10.5.5)

    struct MilitaryExerciseRecord: Codable, Equatable {
        let turn: Int
        let countryId: String
    }

    /// Exercises in issue order: {turn, countryId}.
    func exerciseRecords(in game: Game) -> [MilitaryExerciseRecord] {
        guard let raw = game.variables[MilitaryAction.exerciseTurnsKey],
              let data = raw.data(using: .utf8),
              let records = try? JSONDecoder().decode([MilitaryExerciseRecord].self, from: data) else { return [] }
        return records
    }

    private func recordExercise(turn: Int, countryId: String, game: Game) {
        var records = exerciseRecords(in: game)
        records.append(MilitaryExerciseRecord(turn: turn, countryId: countryId))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(records), let raw = String(data: data, encoding: .utf8) {
            game.variables[MilitaryAction.exerciseTurnsKey] = raw
        }
    }

    // MARK: - Campaign Management

    /// Advance all active campaigns by one turn. Also runs the doctrine drift
    /// the `military_commissars` slot carries and drops lapsed holds.
    func advanceCampaigns(for game: Game, modelContext: ModelContext) -> [CampaignCompletionEvent] {
        pruneVettingHolds(in: game)

        // The doctrine drift reads the slot (§10.5.7): readiness consolidates
        // +1 a turn up to 75 under advisory or senior-only political
        // officers, up to 85 with none at all.
        let doctrineCeiling: Int?
        switch commissarOption(in: game) {
        case "commissar_advisory", "commissar_senior_only": doctrineCeiling = BalanceConfig.militaryDoctrineReadinessCeiling
        case "commissar_abolished": doctrineCeiling = BalanceConfig.milDoctrineAbolishedReadinessCeiling
        default: doctrineCeiling = nil
        }
        if let doctrineCeiling, game.militaryReadiness < doctrineCeiling {
            game.applyStat("militaryReadiness", change: BalanceConfig.militaryDoctrineReadinessDriftPerTurn)
        }

        var campaigns = getActiveCampaigns(for: game)
        var completionEvents: [CampaignCompletionEvent] = []
        let resolvingTurn = game.turnNumber + 1

        for i in campaigns.indices {
            campaigns[i].progress += 1

            // Update phase based on progress
            let totalTurns = campaigns[i].completionTurn - campaigns[i].initiatedTurn
            let progressPercent = Double(campaigns[i].progress) / Double(totalTurns)

            if progressPercent >= 0.75 {
                campaigns[i].phase = .consolidation
            } else if progressPercent >= 0.5 {
                campaigns[i].phase = .operations
            } else if progressPercent >= 0.25 {
                campaigns[i].phase = .investigation
            }

            // Check for completion
            if resolvingTurn >= campaigns[i].completionTurn {
                let event = completeCampaign(&campaigns[i], for: game)
                completionEvents.append(event)
            }
        }

        // Remove completed campaigns
        campaigns.removeAll { resolvingTurn >= $0.completionTurn }
        saveActiveCampaigns(campaigns, for: game)

        return completionEvents
    }

    /// Complete a campaign and determine outcome. The result reaches the
    /// player through `GameEngine.processBureauOperations`, which records
    /// each completion as a GameEvent and a Journal line (fix 6); nothing is
    /// recorded here, or the player would see it twice.
    private func completeCampaign(
        _ campaign: inout MilitaryCampaign,
        for game: Game
    ) -> CampaignCompletionEvent {
        var rng = game.rng
        defer { game.rng = rng }
        // Roll for success against the chance frozen at issue (the chief is inside it).
        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= campaign.successChance

        // Get the original action
        guard let action = MilitaryAction.allActions.first(where: { $0.id == campaign.actionId }) else {
            campaign.phase = .failed
            return CampaignCompletionEvent(
                campaignId: campaign.id,
                campaignName: campaign.name,
                succeeded: false,
                description: "Campaign data corrupted",
                effects: MilitaryEffects()
            )
        }

        // Scope dial: theater-scoped purges apply the lighter theater profile
        var effects = succeeded ? action.successEffects : action.failureEffects
        if action.id == "nationwide_military_purge", campaign.targetTheater != nil {
            effects = succeeded ? MilitaryAction.theaterPurgeSuccessEffects : MilitaryAction.theaterPurgeFailureEffects
        }
        applyEffects(effects, targetOfficer: nil, for: game)

        var purgedNames: [String] = []
        if succeeded {
            switch action.id {
            case "nationwide_military_purge":
                purgedNames = completeCleanRanks(scoped: campaign.targetTheater != nil, game: game)
            case "launch_ideological_campaign":
                completeStudyDrive(game: game)
            default:
                break
            }
        }

        campaign.phase = succeeded ? .completed : .failed

        var description = succeeded
            ? "\(campaign.name) campaign completed successfully! Military discipline strengthened."
            : "\(campaign.name) campaign failed to achieve objectives. Political work undermined."
        if !purgedNames.isEmpty {
            description += " Detained: \(purgedNames.joined(separator: ", ")) — their commands stand vacant."
        }

        return CampaignCompletionEvent(
            campaignId: campaign.id,
            campaignName: campaign.name,
            succeeded: succeeded,
            description: description,
            effects: effects
        )
    }

    /// Clean Ranks on completion (§10.5.10): the detentions, board fear, the
    /// Red Families, the officers' families, and the IQ cost. Army custody,
    /// so no reliance on State Security.
    /// - Returns: the detained officers' names.
    private func completeCleanRanks(scoped: Bool, game: Game) -> [String] {
        // P4a: §10.5.10 R20 — SocialCreditService.factionCampaignLock on the princelings.
        let removalCount = scoped
            ? BalanceConfig.theaterPurgeOfficerRemovals
            : BalanceConfig.nationwidePurgeOfficerRemovals
        let victims = detainLowestLoyaltyOfficers(count: removalCount, for: game)

        NomenklaturaService.shared.applyRepressionFear(
            intensity: scoped ? BalanceConfig.milPurgeBoardFearScoped : BalanceConfig.milPurgeBoardFearNationwide,
            game: game)
        let princelings = victims.filter { isPrinceling($0) }.count
        if princelings > 0 {
            adjustFactionStanding(Self.princelingsFactionId, by: -BalanceConfig.milPurgePrincelingStanding * princelings, game: game)
        }
        // The officers' families (§2.4): visible repression on the urban middle, once.
        ControlHooks.enqueueSocietyImpulse(
            SocietyImpulse.on(.urbanMiddle, kind: .visibleRepression,
                              intensity: BalanceConfig.milPurgeVisibleRepression, visible: true,
                              source: "military.nationwide_military_purge"),
            game: game)
        ControlHooks.enqueueSocietyImpulse(
            SocietyImpulse(kind: .informationShock, segmentWeights: [:], regionId: nil,
                           intensity: -(scoped ? BalanceConfig.milPurgeInformationShockScoped : BalanceConfig.milPurgeInformationShockNationwide),
                           visible: false, source: "military.nationwide_military_purge"),
            game: game)
        return victims.map { $0.name }
    }

    /// The Study Drive on completion (§10.5.10): departments report scores,
    /// not mood, and the point farmers learn what pays.
    private func completeStudyDrive(game: Game) {
        ControlHooks.enqueueSocietyImpulse(
            SocietyImpulse(kind: .informationShock, segmentWeights: [:], regionId: nil,
                           intensity: -BalanceConfig.milStudyDriveInformationShock, visible: false,
                           source: "military.launch_ideological_campaign"),
            game: game)
        for holder in game.characters where holder.isActive
            && holder.positionTrack == ExpandedCareerTrack.militaryPolitical.rawValue
            && holder.personalityAmbitious > holder.personalityLoyal {
            holder.personalityAmbitious = min(BalanceConfig.milStudyDriveAmbitionCap,
                                              holder.personalityAmbitious + BalanceConfig.milStudyDriveAmbitionGain)
        }
    }

    // MARK: - BureauActionOwner (§10.1)

    /// Map the shared target onto this bureau's parameters. A theater arrives
    /// as `.region(theater.rawValue)` until `DirectiveTarget` has a theater case.
    private func resolveTarget(_ target: DirectiveTarget?, game: Game) -> (officer: GameCharacter?, theater: TheaterCommand?) {
        switch target {
        case .character(let id), .cadre(let id):
            return (game.characters.first { $0.id == id }, nil)
        case .region(let raw):
            return (nil, TheaterCommand(rawValue: raw))
        default:
            return (nil, nil)
        }
    }

    /// nil when the action can be signed with this target. With no target
    /// yet, a targeted action is available when everything but the target
    /// checks out: the row or card is drafted now and the picker supplies the
    /// target in the directive phase (R17). A wrong-kind target is a refusal.
    func availability(of actionId: String, target: DirectiveTarget?, game: Game) -> LockReason? {
        guard let action = MilitaryAction.action(withId: actionId) else { return .other("Unknown military action") }
        let cooldowns = getMilitaryCooldowns(for: game)
        if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            return .cooldownActive(turnsRemaining: cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber))
        }
        let resolved = resolveTarget(target, game: game)
        let validation = validateAction(action, targetOfficer: resolved.officer, targetTheater: resolved.theater,
                                        for: game, requireTarget: target != nil)
        return validation.canExecute ? nil : .other(validation.reason ?? "Unavailable")
    }

    /// The projected effects on success, with no RNG.
    func preview(_ actionId: String, target: DirectiveTarget?, game: Game) -> LeverPreview {
        guard let action = MilitaryAction.action(withId: actionId) else { return LeverPreview() }
        let resolved = resolveTarget(target, game: game)
        var effects = action.successEffects
        if action.id == "recommend_promotion", let officer = resolved.officer,
           (officer.positionIndex ?? 0) >= MilitaryAction.seniorPromotionRankThreshold {
            effects = MilitaryAction.seniorPromotionSuccessEffects
        }
        if action.id == "nationwide_military_purge", resolved.theater != nil {
            effects = MilitaryAction.theaterPurgeSuccessEffects
        }
        var deltas = statDeltas(from: effects)
        let treasury = treasuryCost(for: action, game: game)
        if treasury > 0 { deltas["treasury", default: 0] -= treasury }

        switch action.id {
        case "frontier_exercise":
            let gain = max(0, min(BalanceConfig.milExerciseReadinessCap, game.militaryReadiness + BalanceConfig.milExerciseReadiness) - game.militaryReadiness)
            if gain > 0 { deltas["militaryReadiness", default: 0] += gain }
            deltas["worldTension", default: 0] += BalanceConfig.milExerciseWorldTension
        case "purge_officer":
            if let raw = game.variables[MilitaryAction.lastRemovalTurnKey], let last = Int(raw),
               game.turnNumber - last <= BalanceConfig.milRemovalRepeatWindow {
                deltas["militaryLoyalty", default: 0] -= BalanceConfig.milRemovalRepeatLoyalty
            }
        default:
            break
        }
        return LeverPreview(statDeltas: deltas.filter { $0.value != 0 })
    }

    private func statDeltas(from effects: MilitaryEffects) -> [String: Int] {
        var deltas: [String: Int] = [:]
        func put(_ key: String, _ value: Int) { if value != 0 { deltas[key] = value } }
        put("militaryLoyalty", effects.militaryLoyaltyChange)
        put("militaryReadiness", effects.militaryReadinessChange)
        put("stability", effects.stabilityChange)
        put("eliteLoyalty", effects.eliteLoyaltyChange)
        put("popularSupport", effects.popularSupportChange)
        put("standing", effects.standingChange)
        put("network", effects.networkChange)
        put("patronFavor", effects.patronFavorChange)
        put("internationalStanding", effects.internationalStandingChange)
        return deltas
    }

    /// The four costs of each action (§10.5's tables).
    func fourCosts(for actionId: String) -> FourCosts? {
        switch actionId {
        case "enforce_discipline":
            return FourCosts(
                fiscal: "None.",
                informational: "None.",
                agent: "The officer's resentment: disposition −15, grudge −5.",
                backlash: "Failure costs the army's loyalty and your standing.",
                overused: "Two orders on one officer within eight quarters put the officer at −20, where their stance turns and a plot can recruit them.")
        case "recommend_promotion":
            return FourCosts(
                fiscal: "None.",
                informational: "None.",
                agent: "The seat is the board's; a senior target needs the Committee or the bypass toll.",
                backlash: "A refusal by the Party committee questions your influence.",
                overused: "Each client you seat in an army command is one the garrison's and the Chair's demands can name.")
        case "launch_ideological_campaign":
            return FourCosts(
                fiscal: "Treasury 1.",
                informational: "IQ −1: departments report scores, not mood.",
                agent: "Every ambitious track holder learns to farm points (+2 ambition).",
                backlash: "Readiness −3: study hours come out of training.",
                overused: "The barracks learn to perform; the leaderboards say what you want to hear.")
        case "investigate_corruption":
            return FourCosts(
                fiscal: "Treasury 1 (the military prosecutor).",
                informational: "The inspectors read what the Department lets them.",
                agent: "The case runs in the prosecution pipeline; the Discipline Commission takes an interest.",
                backlash: "Elite −5; a failure exposes your own networks.",
                overused: "An honest target (corruption ≤ 30) takes −15, and a thin case is a scandal in itself.")
        case "political_vetting":
            return FourCosts(
                fiscal: "Treasury 1.",
                informational: "The hold reads the Data Administration's file on the target; a hostile Director's clients come back clean.",
                agent: "Reliance on the Director +2; the Joint Staff −3; princelings −3 for one of their own.",
                backlash: "The target's grudge, and their disposition even when the hold fails.",
                overused: "Holds drain the pool; below three candidates the board seats whoever is left, usually the Organization Department's client.")
        case "purge_officer":
            return FourCosts(
                fiscal: "Treasury 1 (the tribunal).",
                informational: "IQ −1: the officer's staff stop reporting bad news.",
                agent: "Princelings −5, the patron's grudge −10, the Joint Staff −3. A vacant Force post invites the Chair's demand.",
                backlash: "Elite −8, stability −5, board fear, and a one-in-five embittered return.",
                overused: "A second removal within eight quarters costs the army's loyalty −2 more; a vacant Capital Garrison weakens Force at the Square.")
        case "frontier_exercise":
            return FourCosts(
                fiscal: "Treasury 3, or 1 when the Joint Staff holds the budget.",
                informational: "The neighbor's posts read your order of battle (espionage +3).",
                agent: "The Joint Staff's plan; the Defense Industry chair's contracts (+1 corruption).",
                backlash: "Tension +8, relationship −3, and a 30–60% chance the neighbor answers.",
                overused: "Two exercises six quarters apart put the rival above the crisis line, and the border zone's garrison grows and never shrinks.")
        case "nationwide_military_purge":
            return FourCosts(
                fiscal: "None: the army holds its own.",
                informational: "IQ −3 nationwide, −1 scoped.",
                agent: "Princelings −3 per princeling detained; board fear 15 or 8.",
                backlash: "Loyalty, stability and elite mood all fall; the officers' families read it as repression.",
                overused: "Only one faction-scale purge may hold the princelings at a time; a second sweep finds the corps already closed.")
        default:
            return nil
        }
    }

    // MARK: - Helper: Result Description

    private func generateResultDescription(
        action: MilitaryAction,
        succeeded: Bool,
        targetOfficer: GameCharacter?,
        targetTheater: TheaterCommand?,
        effects: MilitaryEffects
    ) -> String {
        let targetName = targetOfficer?.name ?? targetTheater?.displayName ?? "the command"

        if succeeded {
            switch action.id {
            case "enforce_discipline":
                return "Discipline enforced. The unit's political reliability is strengthened."
            case "recommend_promotion":
                return "Promotion recommendation accepted. Your protégé advances in rank."
            case "purge_officer":
                return "\(targetName) is expelled by the unit Party committee and held by the army's tribunal. The command stands vacant."
            case "political_vetting":
                return "Clearance withheld. \(targetName) cannot be seated in an army command for \(BalanceConfig.milVettingHoldTurns) quarters; the Department's note is on the file."
            case "investigate_corruption":
                return "Investigation concluded. The corruption dossier on \(targetName) is forwarded to the procuracy — prosecution proceedings open."
            case "launch_ideological_campaign":
                return "Ideological campaign launched. Political consciousness is being raised."
            case "frontier_exercise":
                return "\(targetName)'s divisions march to the line and back. Readiness rises; the neighbor's posts take notes."
            case "nationwide_military_purge":
                return "Purge initiated. The armed forces will be cleansed of disloyal elements."
            default:
                return "\(action.name) completed successfully."
            }
        } else {
            switch action.id {
            case "purge_officer":
                return "The committee would not expel \(targetName), who keeps the command and remembers who tried."
            case "political_vetting":
                return "The clearance stands. \(targetName) heard about the attempt."
            case "frontier_exercise":
                return "A live-fire accident at the line. \(targetName) stands down early, and the neighbor's tension rises for nothing gained."
            case "recommend_promotion":
                return "Promotion blocked by the Party committee. Your influence is questioned."
            case "nationwide_military_purge":
                return "Purge met with resistance. Your authority is undermined."
            default:
                return "\(action.name) failed. Political work suffers a setback."
            }
        }
    }

    // MARK: - Storage Helpers

    func getMilitaryCooldowns(for game: Game) -> MilitaryCooldownTracker {
        guard let data = game.variables["military_cooldowns"],
              let jsonData = data.data(using: .utf8),
              let tracker = try? JSONDecoder().decode(MilitaryCooldownTracker.self, from: jsonData) else {
            return MilitaryCooldownTracker()
        }
        return tracker
    }

    private func saveMilitaryCooldowns(_ tracker: MilitaryCooldownTracker, for game: Game) {
        if let data = try? JSONEncoder().encode(tracker),
           let string = String(data: data, encoding: .utf8) {
            game.variables["military_cooldowns"] = string
        }
    }

    func getActiveCampaigns(for game: Game) -> [MilitaryCampaign] {
        guard let data = game.variables["military_campaigns"],
              let jsonData = data.data(using: .utf8),
              let campaigns = try? JSONDecoder().decode([MilitaryCampaign].self, from: jsonData) else {
            return []
        }
        return campaigns
    }

    private func saveActiveCampaigns(_ campaigns: [MilitaryCampaign], for game: Game) {
        if let data = try? JSONEncoder().encode(campaigns),
           let string = String(data: data, encoding: .utf8) {
            game.variables["military_campaigns"] = string
        }
    }
}

// MARK: - DirectiveTargetOptions (§10.5.3, §10.5.5)

extension MilitaryActionService: DirectiveTargetOptions {
    /// The pickers the directive phase cannot build itself: the clearance
    /// hold's cadre list (active cadres holding no army command, not already
    /// held, rank then `castOrder`) and the exercise's commands at a line
    /// (`.central` hidden, `allCases` order). Every other action returns
    /// nothing and keeps the directive phase's own officer and theater pickers.
    func targetOptions(for actionId: String, game: Game) -> [DirectiveTarget] {
        switch actionId {
        case "political_vetting":
            return vettingCandidates(in: game).map { .cadre($0.id) }
        case "frontier_exercise":
            return TheaterCommand.allCases
                .filter { $0.neighborCountryId != nil }
                .map { .region($0.rawValue) }
        default:
            return []
        }
    }
}

// MARK: - Supporting Types

/// An active military campaign
struct MilitaryCampaign: Identifiable, Codable {
    let id: UUID
    let actionId: String
    let name: String
    let description: String
    let targetTheater: TheaterCommand?
    let initiatedTurn: Int
    let completionTurn: Int
    let successChance: Int
    var phase: CampaignPhase
    var progress: Int
}

/// Phases of a military campaign
enum CampaignPhase: String, Codable {
    case mobilization           // Initial preparation
    case investigation          // Gathering intelligence/evidence
    case operations             // Active operations
    case consolidation          // Securing gains
    case completed              // Successfully completed
    case failed                 // Failed to complete
}

/// Event when campaign completes
struct CampaignCompletionEvent: Identifiable, Codable {
    var id: UUID { campaignId }
    let campaignId: UUID
    let campaignName: String
    let succeeded: Bool
    let description: String
    let effects: MilitaryEffects
}
