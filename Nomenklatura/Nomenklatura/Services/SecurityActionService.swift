//
//  SecurityActionService.swift
//  Nomenklatura
//
//  The Security Services bureau (design §10.2): validation, odds, execution,
//  Special Measures holds, Press the Case, placed sources, the exit gate for
//  officials, the Self-Account, and the bureau's BureauActionOwner face.
//
//  No NPC executes a Security action (ruling R18). NPC pressure reaches the
//  bureau through CharacterAgencyService, GoalDrivenAgencyService, the
//  guardians' demands and the plenum gambit, not through this file.
//

import Foundation
import SwiftData

// MARK: - Security Action Service

final class SecurityActionService {
    static let shared = SecurityActionService()

    private init() {
        // §10.1: the directive phase, the Committee and the harness dispatch
        // by bureau through the registry.
        BureauActionRegistry.register(self)
    }

    // MARK: - Validation

    /// How an execution reached the service. A Committee-approved item skips
    /// the cooldown it already started and pays no bypass toll (R21).
    enum Route {
        case direct
        case committeeApproved
    }

    /// Validate whether an action can be executed.
    /// - Parameter viaDecree: When `true`, validates as a Chairman's Decree — bypasses the
    ///   Standing Committee approval gate and the `maxTargetPosition` ceiling, but requires
    ///   `game.decreeChargesRemaining > 0`. The action must also have `canBeDecree == true`.
    ///
    /// A `.character` action validated with no target runs only its
    /// target-independent checks and reads as available pending a target:
    /// `BureauTask.directiveTasks` builds every card from this before one is
    /// chosen (§10.2.1). Execution refuses a missing target (`perform`).
    func validateAction(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        for game: Game,
        viaDecree: Bool = false,
        intensified: Bool = false
    ) -> ActionValidationResult {
        validate(action, targetCharacter: targetCharacter, targetFaction: targetFaction,
                 for: game, viaDecree: viaDecree, intensified: intensified, route: .direct)
    }

    private func validate(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        for game: Game,
        viaDecree: Bool,
        intensified: Bool,
        route: Route
    ) -> ActionValidationResult {
        // Player is General Secretary — no position or track gate needed

        // Decree-specific pre-checks
        if viaDecree {
            guard action.canBeDecree else {
                return ActionValidationResult(
                    canExecute: false,
                    reason: "This action cannot be executed by decree",
                    successChance: 0
                )
            }
            guard game.decreeChargesRemaining > 0 else {
                return ActionValidationResult(
                    canExecute: false,
                    reason: "No decree charges remaining",
                    successChance: 0
                )
            }
        }

        // Check cooldown. A Committee item started its cooldown when it was
        // queued (R21), so a pass is not refused by it.
        let cooldowns = getSecurityCooldowns(for: game)
        if route == .direct, cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            let remaining = cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
            return ActionValidationResult(
                canExecute: false,
                reason: "On cooldown (\(remaining) turns remaining)",
                successChance: 0,
                requiresApproval: false,
                targetTooSenior: false
            )
        }

        // One-off treasury is charged at signing and the action is refused
        // when the treasury is short (R5, R17).
        let treasuryCost = Int(action.treasuryCost.rounded(.up))
        if treasuryCost > 0, game.treasury < treasuryCost {
            return ActionValidationResult(
                canExecute: false,
                reason: "The treasury cannot cover it (\(treasuryCost) needed)",
                successChance: 0,
                treasuryCost: treasuryCost
            )
        }

        // Action-specific gates
        if let reason = gateReason(for: action, targetCharacter: targetCharacter, game: game) {
            return ActionValidationResult(canExecute: false, reason: reason, successChance: 0, treasuryCost: treasuryCost)
        }

        // Check target requirements
        var targetTooSenior = false
        // Decree bypasses the Standing Committee gate entirely; a Committee pass has it.
        var requiresApproval = (viaDecree || route == .committeeApproved) ? false : action.requiresCommitteeApproval

        if action.targetType == .character, let target = targetCharacter {
            let targetPosition = target.positionIndex ?? 0

            // Decree bypasses the maxTargetPosition ceiling — Chairman can reach anyone.
            if !viaDecree, let maxTarget = action.maxTargetPosition, targetPosition > maxTarget {
                return ActionValidationResult(
                    canExecute: false,
                    reason: "Target is Position \(targetPosition), maximum allowed is Position \(maxTarget)",
                    successChance: 0,
                    requiresApproval: false,
                    treasuryCost: treasuryCost,
                    targetTooSenior: true
                )
            }

            // Decree also bypasses requiresApprovalAbove thresholds.
            if !viaDecree, route == .direct, let approvalThreshold = action.requiresApprovalAbove, targetPosition > approvalThreshold {
                requiresApproval = true
                targetTooSenior = true
            }
        }

        // The operator-is-target rule (§10.2.1): refused when no second
        // operator is loyal enough to act on his own chief.
        let operatorResolution = resolveOperator(for: action, targetCharacter: targetCharacter, game: game)
        if let refusal = operatorResolution.refusal {
            return ActionValidationResult(canExecute: false, reason: refusal, successChance: 0, treasuryCost: treasuryCost)
        }

        // Calculate success chance
        let successChance = calculateSuccessChance(action, targetCharacter: targetCharacter, for: game, intensified: intensified)

        return ActionValidationResult(
            canExecute: true,
            reason: nil,
            successChance: successChance,
            requiresApproval: requiresApproval,
            treasuryCost: treasuryCost,
            targetTooSenior: targetTooSenior,
            viaDecree: viaDecree
        )
    }

    /// The per-action gates: founders, contacts and informants, detainees,
    /// the trial referral's evidence, the source cap, the Exit Gate, and
    /// the Self-Account's slot. nil when the action may proceed.
    private func gateReason(for action: SecurityAction, targetCharacter: GameCharacter?, game: Game) -> String? {
        if let target = targetCharacter {
            if !target.isAlive {
                return "\(target.name) is beyond the reach of the organs"
            }
            // Founders are handled under Firms (§6.3's firm_detain_founder is their only path).
            if isFounder(target) {
                return "Founders are handled under Firms"
            }
            // Contacts and informants are your network, not cadres.
            if !NomenklaturaService.shared.isPoliticalActor(target) {
                return "\(target.name) is not a political actor"
            }
            // A held official can only be referred or arranged for.
            if target.isDetained, action.id != "recommend_prosecution", action.id != "execute_without_trial" {
                return "\(target.name) is already held under Special Measures"
            }
        }

        switch action.id {
        case "recommend_prosecution":
            guard let target = targetCharacter else { return nil }
            if liveDetention(of: target, game: game) != nil { return nil }
            if let prosecution = ProsecutionPipelineService.shared.activeProsecution(for: target.id, in: game) {
                if prosecution.stage == .trial || prosecution.stage == .sentencing {
                    return "\(target.name) is already before the court"
                }
                if prosecution.stage == .arrest, prosecution.evidenceLevel >= BalanceConfig.secTrialReferralEvidenceMin {
                    return nil
                }
            }
            return "No case to refer: a live Special Measures hold, or an arrest with evidence \(BalanceConfig.secTrialReferralEvidenceMin)+"

        case "recruit_informant":
            let roster = sourceRoster(for: game)
            if roster.count >= BalanceConfig.secSourceMax {
                return "\(BalanceConfig.secSourceMax) sources are already in place"
            }
            if let target = targetCharacter {
                if roster.contains(where: { $0.targetId == target.id.uuidString }) {
                    return "A source already sits beside \(target.name)"
                }
                if isVoteBearingHolder(target, game: game) == false {
                    return "\(target.name) holds no post"
                }
            }
            return nil

        case "hold_passport":
            // P2: the live mobility level from surveillance_state; the opening level stands in.
            if LayerId.mobility.openingLevel < BalanceConfig.secHoldMobilityMin {
                return "The Exit Gate does not exist yet"
            }
            if let target = targetCharacter {
                if passportHolds(for: game).contains(where: { $0.isActive && $0.targetId == target.id.uuidString }) {
                    return "\(target.name)'s papers are already held"
                }
                if isVoteBearingHolder(target, game: game) == false {
                    return "\(target.name) holds no post"
                }
            }
            return nil

        case "rectify_the_organs":
            if investigationsSlotOption(game: game) == Self.selfPolicingOption {
                return "The organs police themselves"
            }
            return nil

        default:
            return nil
        }
    }

    /// P5: `CharacterRole.founder` lands with the firms. Inert until then.
    private func isFounder(_ character: GameCharacter) -> Bool {
        false
    }

    /// Place a Source and Hold the Passport reach "any vote-bearing holder up
    /// to Position 6" (§10.2.3): a cadre who holds a board post. nil before a
    /// board exists, when the gate does not apply.
    func isVoteBearingHolder(_ character: GameCharacter, game: Game) -> Bool? {
        guard NomenklaturaService.shared.board(in: game) != nil else { return nil }
        return postId(heldBy: character, game: game) != nil
    }

    // MARK: - Operators (§10.2.1)

    private static let investigationsSlotId = "security_internal_investigations"
    private static let selfPolicingOption = "investigation_bps_self"
    private static let commissionOption = "investigation_party_commission"
    private static let gsOfficeOption = "investigation_gs_office"

    /// The investigations slot's current option; the default when no slot exists.
    private func investigationsSlotOption(game: Game) -> String {
        game.policySlot(withId: Self.investigationsSlotId)?.currentOptionId ?? Self.selfPolicingOption
    }

    struct OperatorResolution {
        /// The post that runs the action; nil when no named post does.
        let postId: String?
        /// Its holder; nil when vacant (the bureau chief's competence then applies).
        let holder: GameCharacter?
        /// Set when the action is refused under the operator-is-target rule.
        let refusal: String?
        /// The named second operator took it because the target holds the post.
        let fellBack: Bool
    }

    /// Who runs the action. A Discipline Case or Special Measures against a
    /// coercion-power holder follows the investigations slot; when the target
    /// holds the operator post the named second operator takes it, or the
    /// action is refused.
    func resolveOperator(for action: SecurityAction, targetCharacter: GameCharacter?, game: Game) -> OperatorResolution {
        let service = NomenklaturaService.shared
        var operatorPost = action.operatorPostId

        if let target = targetCharacter,
           action.id == "launch_formal_investigation" || action.id == "order_shuanggui",
           let targetPost = postId(heldBy: target, game: game),
           NomenklaturaCatalog.posts.first(where: { $0.id == targetPost })?.powers.contains(.coercion) == true {
            switch investigationsSlotOption(game: game) {
            case Self.selfPolicingOption: operatorPost = SecurityAction.OperatorPost.chair
            case Self.commissionOption: operatorPost = SecurityAction.OperatorPost.secretary
            case Self.gsOfficeOption: operatorPost = nil   // the findings come to you alone
            default: break
            }
        }

        guard let primary = operatorPost else {
            return OperatorResolution(postId: nil, holder: nil, refusal: nil, fellBack: false)
        }

        let primaryHolder = service.holder(of: primary, in: game)
        if let target = targetCharacter, let holder = primaryHolder, holder.id == target.id {
            guard let fallback = SecurityAction.fallbackOperatorPost(for: primary),
                  let fallbackHolder = service.holder(of: fallback, in: game),
                  fallbackHolder.isActive,
                  fallbackHolder.id != target.id,
                  (stance(of: fallbackHolder, game: game) ?? 50) >= BalanceConfig.secOperatorMinStance else {
                return OperatorResolution(postId: primary, holder: holder, refusal: "The target's own people would run it", fellBack: false)
            }
            // P2: §3.5's switch rolls (the target is being moved against); §5.9's files walk for the Secretary.
            return OperatorResolution(postId: fallback, holder: fallbackHolder, refusal: nil, fellBack: true)
        }

        return OperatorResolution(postId: primary, holder: primaryHolder, refusal: nil, fellBack: false)
    }

    /// The post a character holds, if any (`NomenklaturaCatalog.posts` order).
    private func postId(heldBy character: GameCharacter, game: Game) -> String? {
        let service = NomenklaturaService.shared
        for post in NomenklaturaCatalog.posts {
            if service.holder(of: post.id, in: game)?.id == character.id { return post.id }
        }
        return nil
    }

    /// The board's stance score, or nil before a board exists.
    private func stance(of character: GameCharacter, game: Game) -> Int? {
        guard let board = NomenklaturaService.shared.board(in: game) else { return nil }
        return NomenklaturaService.shared.stanceScore(of: character, board: board, game: game)
    }

    // MARK: - Success Chance Calculation

    /// Calculate success chance for an action. The position term is gone
    /// (§10.1 rule 5: the bases carry it); the operator's competence and
    /// stance sit inside the chance, before the 5–95 clamp, so the shown,
    /// stored and rolled chances are one number and nothing rolls above 95.
    func calculateSuccessChance(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        for game: Game,
        intensified: Bool = false
    ) -> Int {
        if action.noRoll { return 100 }

        var chance = action.baseSuccessChance
        let positionIndex = game.currentPositionIndex

        // Network bonus: Up to +10% based on network stat
        let networkBonus = min(10, game.network / 10)
        chance += networkBonus

        // Standing bonus: Up to +5% based on standing
        let standingBonus = min(5, game.standing / 20)
        chance += standingBonus

        // Risk level modifier
        chance += action.riskLevel.successModifier

        // Intensified variant bonus
        if intensified, action.hasIntensifiedVariant {
            chance += action.intensifiedSuccessBonus
        }

        // Target-specific modifiers
        if let target = targetCharacter {
            let targetPosition = target.positionIndex ?? 0

            // Harder to investigate senior officials
            if targetPosition > positionIndex {
                chance -= (targetPosition - positionIndex) * 10
            }

            // Target's position gives them protection (higher position = more protected)
            if targetPosition >= 4 {
                chance -= (targetPosition - 3) * 5
            }

            // Target's loyalty makes them harder to break
            if target.personality.loyal > 60 {
                chance -= (target.personality.loyal - 60) / 10
            }

            // Tier D: the evidence store's first reader. Dossier material
            // accumulated by surveillance and planted evidence makes the
            // formal case easier to open. Read-only here (validation previews
            // call this repeatedly); the store is consumed at initiation.
            if action.id == "launch_formal_investigation" {
                chance += min(
                    BalanceConfig.evidenceStoreSuccessBonusCap,
                    storedEvidence(against: target, game: game) / BalanceConfig.evidenceStoreSuccessDivisor
                )
            }
            // P2: −L/5 against a guardian (§3.5), −L/10 for a source in a guardian's office.
        }

        // The operator's competence scales the summed chance; the bureau
        // chief stands in while the post is vacant. When no post runs it
        // (the findings come to you alone under investigation_gs_office) the
        // stand-in is neutral.
        let operatorResolution = resolveOperator(for: action, targetCharacter: targetCharacter, game: game)
        let modifier: Double
        if operatorResolution.postId == nil {
            modifier = 1.0
        } else {
            let operatorHolder = operatorResolution.holder ?? bureauChief(for: "securityServices", in: game)
            modifier = operatorHolder?.competenceSuccessModifier ?? 1.0
        }
        chance = Int((Double(chance) * modifier).rounded())

        // An operator against you sandbags the case.
        if let holder = operatorResolution.holder,
           let holderStance = stance(of: holder, game: game),
           holderStance < BalanceConfig.secOperatorMinStance {
            chance -= BalanceConfig.secHostileOperatorPenalty
        }
        // P2: −L_C/5 on the Self-Account (§10.2.3).

        // Clamp to reasonable range
        return max(5, min(95, chance))
    }

    // MARK: - Action Execution

    /// Result of executing an action
    struct ExecutionResult {
        let succeeded: Bool
        let roll: Int
        let successChance: Int
        let description: String
        let effects: SecurityEffects
        let implicatedCharacters: [String]
        let detentionCreated: ShuangguiDetention?
        /// Validated and executed: a failed roll or a no-roll action included,
        /// never a refusal. The price is spent on this (R17).
        let tookEffect: Bool

        static func refused(_ reason: String) -> ExecutionResult {
            ExecutionResult(succeeded: false, roll: 0, successChance: 0, description: reason,
                            effects: SecurityEffects(), implicatedCharacters: [], detentionCreated: nil, tookEffect: false)
        }
    }

    /// Execute a security action.
    /// - Parameter viaDecree: When `true`, executes as a Chairman's Decree — consumes a decree
    ///   charge, sets the `used_decree_turn_N` flag, and applies a steep political cost
    ///   (−20 elite loyalty, −10 stability, +20 rival threat, −15 international standing).
    /// - Parameter intensified: When `true` and the action has an intensified variant
    ///   (`hasIntensifiedVariant`), the variant's harsher effect profile and success
    ///   bonus apply — e.g. mass detentions. Ignored for actions without a variant.
    ///
    /// A `.faction` action with no faction runs against the default faction
    /// target (the lowest-standing faction other than yours), so a faction is
    /// on every path (§10.2's fix 5).
    func executeAction(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        for game: Game,
        modelContext: ModelContext,
        viaDecree: Bool = false,
        intensified: Bool = false
    ) -> ExecutionResult {
        perform(action, targetCharacter: targetCharacter, targetFaction: targetFaction,
                for: game, modelContext: modelContext, viaDecree: viaDecree, intensified: intensified, route: .direct)
    }

    private func perform(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        for game: Game,
        modelContext: ModelContext,
        viaDecree: Bool,
        intensified: Bool,
        route: Route
    ) -> ExecutionResult {
        let faction = action.targetType == .faction ? (targetFaction ?? defaultFactionTarget(game: game)) : targetFaction

        // A card validates without a target; an order needs one.
        if action.targetType == .character, targetCharacter == nil {
            return .refused("No target named")
        }

        // Validate first
        let validation = validate(action, targetCharacter: targetCharacter, targetFaction: faction,
                                  for: game, viaDecree: viaDecree, intensified: intensified, route: route)

        guard validation.canExecute else {
            return .refused(validation.reason ?? "Action cannot be executed")
        }

        // Apply decree-specific cost up-front: charge consumed, political cost, flag set.
        if viaDecree {
            applyDecreeCost(for: game)
        }

        // Unilateral execution of a committee-flagged action has a political
        // price — waived when formally decreed (the decree pays its own,
        // larger bill) or when the Committee passed it; validation already
        // reports false on those paths.
        if validation.requiresApproval {
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

        // The one-off treasury, before the roll (R5).
        chargeTreasury(action.treasuryCost, game: game)

        // Reliance goes to the operator, and only the operator (R19).
        let operatorResolution = resolveOperator(for: action, targetCharacter: targetCharacter, game: game)
        creditOperator(operatorResolution.postId, amount: action.operatorReliance, game: game)

        // Any priced act of the bureau counts as tending it (§9.3 #2).
        game.recordBureauUse(.securityServices)

        // Costs paid at the order, whatever the roll later says.
        applySigningCosts(for: action, game: game)

        // Prosecution pipeline registration: any action that initiates a
        // prosecution-style pipeline (case file, formal investigation,
        // arrest warrant, shuanggui, prepare show trial) needs to claim
        // canonical ownership of the target character. If a prosecution is
        // already open this is a no-op — the calling UI is expected to have
        // already surfaced the Escalate/Defer/Cancel prompt and call
        // `initiate(..., escalate: true)` explicitly via the executeAction
        // wrapper if the player chose escalate.
        if let target = targetCharacter, Self.prosecutionStartingActionIds.contains(action.id) {
            _ = ProsecutionPipelineService.shared.initiate(kind: .bureauDirective, target: target, in: game)
        }

        // Check if this is a multi-turn action
        if action.executionTurns > 0 {
            let result = initiateMultiTurnAction(action, targetCharacter: targetCharacter, targetFaction: faction, for: game, intensified: intensified, setCooldown: route == .direct)
            // Tier D (plant_evidence loop): hand the accumulated dossier to the
            // investigators AFTER the record's success chance is locked in —
            // calculateSuccessChance reads the store for its bonus, so consuming
            // earlier would erase the bonus from the stored record.
            if action.id == "launch_formal_investigation", let target = targetCharacter {
                consumeStoredEvidence(against: target, for: game)
            }
            return result
        }

        // Immediate resolution
        let result = resolveAction(action, targetCharacter: targetCharacter, targetFaction: faction, successChance: validation.successChance, for: game, modelContext: modelContext, setCooldown: route == .direct, intensified: intensified)
        if action.id == "launch_formal_investigation", let target = targetCharacter {
            consumeStoredEvidence(against: target, for: game)
        }
        return result
    }

    /// Security action IDs that open / advance a prosecution. Used by the
    /// ProsecutionPipelineService registration in `executeAction`.
    private static let prosecutionStartingActionIds: Set<String> = [
        "launch_formal_investigation",
        "order_shuanggui",
        "recommend_prosecution"
    ]

    /// The lowest-standing faction other than yours; ties by factionId.
    private func defaultFactionTarget(game: Game) -> GameFaction? {
        let candidates = game.factions.filter { $0.factionId != game.playerFactionId }
        let pool = candidates.isEmpty ? game.factions : candidates
        return pool.min { lhs, rhs in
            if lhs.playerStanding != rhs.playerStanding { return lhs.playerStanding < rhs.playerStanding }
            return lhs.factionId < rhs.factionId
        }
    }

    /// Apply the Chairman's Decree political cost: consume one charge, apply stat hits,
    /// and set a `used_decree_turn_N` flag for downstream systems to react to.
    private func applyDecreeCost(for game: Game) {
        game.decreeChargesRemaining = max(0, game.decreeChargesRemaining - 1)

        // Steep political cost — the apparatus does not forgive bypassing committee.
        game.applyStat("eliteLoyalty", change: -20)
        game.applyStat("stability", change: -10)
        game.applyStat("rivalThreat", change: 20)
        game.applyStat("internationalStanding", change: -15)

        let flag = "used_decree_turn_\(game.turnNumber)"
        if !game.flags.contains(flag) {
            game.flags.append(flag)
        }
    }

    /// Reliance keys the surveillance state holds (§3.5, §5.9). The Border
    /// Guard and the General Office are not keys.
    private static let relianceKeys: Set<String> = [
        SecurityAction.OperatorPost.director,
        SecurityAction.OperatorPost.chair,
        SecurityAction.OperatorPost.secretary
    ]

    private func creditOperator(_ postId: String?, amount: Double, game: Game) {
        guard let postId, amount > 0, Self.relianceKeys.contains(postId) else { return }
        ControlHooks.addReliance(postId: postId, amount: amount, game: game)
    }

    /// Agent costs paid when the order is signed (§10.2.3's Self-Account).
    private func applySigningCosts(for action: SecurityAction, game: Game) {
        guard action.id == "rectify_the_organs" else { return }
        let service = NomenklaturaService.shared
        if let chair = service.holder(of: SecurityAction.OperatorPost.chair, in: game) {
            chair.disposition = max(-100, chair.disposition + BalanceConfig.secRectifyChairDisposition)
            // P2: the patron mirror (patronFavor at half size) and §3.5's switch.
        }
        if let minister = service.holder(of: SecurityAction.OperatorPost.publicSecurity, in: game) {
            minister.disposition = max(-100, minister.disposition + BalanceConfig.secRectifyMinisterDisposition)
        }
        // A second within the window: the organs have learned to perform. The
        // window equals the cooldown (§10.2.3 gives both 16), so a repeat at
        // the cooldown's end counts as within it.
        let previous = game.variables[Self.rectifyLastTurnKey].flatMap { Int($0) }
        let repeated = previous.map { game.turnNumber - $0 <= BalanceConfig.secRectifyRepeatWindow } ?? false
        game.variables[Self.rectifyRepeatKey] = repeated ? "1" : "0"
        game.variables[Self.rectifyLastTurnKey] = String(game.turnNumber)
        // P2: surveillance_state.rectifyUntilTurn = turn + secRectifyTurns (capacity P ×0.8).
    }

    private static let rectifyLastTurnKey = "security_rectify_last_turn"
    private static let rectifyRepeatKey = "security_rectify_repeat"

    /// Rank-scaled duration for the merged formal investigation: building a
    /// case against senior officials takes longer. Keeps the timelines of the
    /// absorbed initiate_senior_investigation (3 turns, Positions 5-6) and
    /// investigate_politburo_member (5 turns, Positions 7-8).
    private func scaledExecutionTurns(for action: SecurityAction, targetCharacter: GameCharacter?) -> Int {
        guard action.id == "launch_formal_investigation" else { return action.executionTurns }
        let targetRank = targetCharacter?.positionIndex ?? 0
        if targetRank >= 7 { return 5 }
        if targetRank >= 5 { return 3 }
        return action.executionTurns
    }

    /// Initiate a multi-turn action
    private func initiateMultiTurnAction(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        for game: Game,
        intensified: Bool = false,
        setCooldown: Bool = true
    ) -> ExecutionResult {
        let successChance = calculateSuccessChance(action, targetCharacter: targetCharacter, for: game, intensified: intensified)
        let executionTurns = scaledExecutionTurns(for: action, targetCharacter: targetCharacter)

        // Create pending action record
        let record = SecurityActionRecord(
            id: UUID(),
            actionId: action.id,
            initiatedTurn: game.turnNumber,
            completionTurn: game.turnNumber + executionTurns,
            initiatedBy: "player",
            targetCharacterId: targetCharacter?.id.uuidString,
            targetFactionId: targetFaction?.factionId,
            targetDepartment: nil,
            status: .inProgress,
            successChance: successChance,
            result: nil,
            intensified: intensified && action.hasIntensifiedVariant
        )

        // Store pending action
        var pendingActions = getPendingActions(for: game)
        pendingActions.append(record)
        savePendingActions(pendingActions, for: game)

        // Set cooldown (a Committee item set it when it was queued)
        if setCooldown {
            var cooldowns = getSecurityCooldowns(for: game)
            cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
            saveSecurityCooldowns(cooldowns, for: game)
        }

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: "\(action.name) initiated. Will complete in \(executionTurns) turn(s).",
            effects: SecurityEffects(),
            implicatedCharacters: [],
            detentionCreated: nil,
            tookEffect: true
        )
    }

    /// Rank-scaled stakes for the merged formal investigation. The survivor's
    /// base numbers apply through Position 4; Positions 5-6 use the absorbed
    /// initiate_senior_investigation profile; Positions 7-8 use the absorbed
    /// investigate_politburo_member profile.
    private func rankScaledInvestigationEffects(succeeded: Bool, targetRank: Int) -> SecurityEffects? {
        if targetRank >= 7 {
            return succeeded
                ? SecurityEffects(evidenceGathered: 40, standingChange: 30, eliteLoyaltyChange: 30)
                : SecurityEffects(standingChange: -40, corruptionRisk: 40)
        }
        if targetRank >= 5 {
            return succeeded
                ? SecurityEffects(evidenceGathered: 35, standingChange: 15, eliteLoyaltyChange: 15)
                : SecurityEffects(standingChange: -20, corruptionRisk: 20)
        }
        return nil
    }

    /// Resolve an action immediately. `successChance` is the one number the
    /// portal showed and the record stored; nothing modifies it here.
    private func resolveAction(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        successChance: Int,
        for game: Game,
        modelContext: ModelContext,
        setCooldown: Bool = true,
        intensified: Bool = false
    ) -> ExecutionResult {
        var rng = game.rng
        defer { game.rng = rng }

        // Select effect profiles: intensified variant first, then rank scaling
        // for the merged formal investigation.
        var successEffectsProfile = action.successEffects
        var failureEffectsProfile = action.failureEffects
        if intensified, action.hasIntensifiedVariant {
            successEffectsProfile = action.intensifiedSuccessEffects ?? successEffectsProfile
            failureEffectsProfile = action.intensifiedFailureEffects ?? failureEffectsProfile
        }
        if action.id == "launch_formal_investigation" {
            let targetRank = targetCharacter?.positionIndex ?? 0
            if let scaled = rankScaledInvestigationEffects(succeeded: true, targetRank: targetRank) {
                successEffectsProfile = scaled
            }
            if let scaled = rankScaledInvestigationEffects(succeeded: false, targetRank: targetRank) {
                failureEffectsProfile = scaled
            }
        }

        let roll = action.noRoll ? 0 : Int.random(in: 1...100, using: &rng)
        let succeeded = action.noRoll || roll <= successChance

        // Determine effects
        let effects = succeeded ? successEffectsProfile : failureEffectsProfile

        // Apply effects
        var implicatedCharacters: [String] = []
        var detentionCreated: ShuangguiDetention? = nil

        applyEffects(effects, targetCharacter: targetCharacter, targetFaction: targetFaction, for: game, modelContext: modelContext)

        if succeeded {
            // Handle special triggers
            if effects.initiatesShuanggui, let target = targetCharacter {
                detentionCreated = createShuangguiDetention(for: target, initiatedBy: "Player", game: game, using: &rng)
                // P3: §4.9 rumor anchor cadre:<uuid> from the hold's first phase change.
            }

            if effects.implicatesOthers, let target = targetCharacter {
                implicatedCharacters = generateImplicatedCharacters(from: target, game: game, using: &rng)
            }

            if effects.initiatesTrial, let target = targetCharacter {
                referForTrial(target, game: game, modelContext: modelContext)
            }

            if effects.targetExecuted, let target = targetCharacter {
                arrangeAccident(on: target, game: game, modelContext: modelContext)
            }
        }

        // Per-action hooks (§10.2.2, §10.2.3)
        game.rng = rng
        applyActionHooks(action, succeeded: succeeded, targetCharacter: targetCharacter, targetFaction: targetFaction, game: game)
        rng = game.rng

        if setCooldown {
            // Set cooldown
            var cooldowns = getSecurityCooldowns(for: game)
            cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
            saveSecurityCooldowns(cooldowns, for: game)
        }

        // Generate description
        let description = generateResultDescription(action: action, succeeded: succeeded, targetCharacter: targetCharacter, targetFaction: targetFaction, effects: effects)

        return ExecutionResult(
            succeeded: succeeded,
            roll: roll,
            successChance: successChance,
            description: description,
            effects: effects,
            implicatedCharacters: implicatedCharacters,
            detentionCreated: detentionCreated,
            tookEffect: true
        )
    }

    /// What each action does beyond its effect profile. Society and the
    /// guardians are reached only through their owners' seams (§10.1 rule 4).
    private func applyActionHooks(
        _ action: SecurityAction,
        succeeded: Bool,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        game: Game
    ) {
        switch action.id {
        case "recruit_informant":
            if succeeded, let target = targetCharacter {
                placeSource(on: target, game: game)
            }

        case "plant_evidence":
            if succeeded {
                // P2: only while the keeper is not with you (he knows which files you forged).
                ControlHooks.addPlayerFile(BalanceConfig.secSeedPlayerFile, game: game)
                // P4a: planted_<uuid> marker on a target with corruption ≤ secSeedInnocentCorruption,
                // read at §5.9's three isFalseFinding sites; exposure on a §3.6 breach (P2).
            }

        case "fabricate_conspiracy":
            if succeeded {
                plantFabricatedConspiracy(against: targetFaction, for: game)
                ControlHooks.addPlayerFile(BalanceConfig.secPlotPlayerFile, game: game)
                // P2: loomPlotDetection −3 for 8 turns. P5: "A Foreign Hand" (addConcordAlarm, §4.8 spike).
            }

        case "launch_anti_corruption_campaign":
            // §2.4's impulse lives on the action, so portal and directive match.
            ControlHooks.enqueueSocietyImpulse(
                SocietyImpulse.on(.urbanMiddle, kind: .visibleRepression,
                                  intensity: BalanceConfig.secCampaignImpulseIntensity, visible: true,
                                  source: "launch_anti_corruption_campaign"),
                game: game
            )
            // P4a: §5.9's tracker (Game.launchAntiCorruptionCampaign / end), advanceCampaign,
            // openCommissionInvestigation, the R20 lock (factionCampaignLock) and the runDigest scan.

        case "hold_passport":
            if let target = targetCharacter {
                applyPassportHold(on: target, game: game)
            }

        case "rectify_the_organs":
            resolveSelfAccount(succeeded: succeeded, game: game)

        case "order_vertical_inspection":
            // P4a: §5.10's .region target, auditRegion(waiveCosts: true), evidence on the governor.
            break

        default:
            break
        }
    }

    // MARK: - Effect Application

    /// Apply security effects to game state
    private func applyEffects(
        _ effects: SecurityEffects,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        for game: Game,
        modelContext: ModelContext
    ) {
        // Player effects
        if effects.standingChange != 0 {
            game.applyStat("standing", change: effects.standingChange)
        }
        if effects.networkChange != 0 {
            game.applyStat("network", change: effects.networkChange)
        }

        // Game state effects
        if effects.stabilityChange != 0 {
            game.applyStat("stability", change: effects.stabilityChange)
        }
        if effects.eliteLoyaltyChange > 0 {
            // Repression frightens the voting elite; it does not endear.
            NomenklaturaService.shared.applyRepressionFear(intensity: effects.eliteLoyaltyChange, game: game)
        } else if effects.eliteLoyaltyChange < 0 {
            game.applyStat("eliteLoyalty", change: effects.eliteLoyaltyChange)
        }
        if effects.popularSupportChange != 0 {
            game.applyStat("popularSupport", change: effects.popularSupportChange)
        }
        if effects.internationalStandingChange != 0 {
            game.applyStat("internationalStanding", change: effects.internationalStandingChange)
        }

        // Flags
        if let flag = effects.createsFlag, !game.flags.contains(flag) {
            game.flags.append(flag)
        }
        if let flag = effects.removesFlag, let index = game.flags.firstIndex(of: flag) {
            game.flags.remove(at: index)
        }

        // Evidence accumulation
        if effects.evidenceGathered > 0, let target = targetCharacter {
            gatherEvidence(against: target, amount: effects.evidenceGathered, game: game)
        }

        // Tier D (plant_evidence): corruptionRisk finally has teeth. Botched
        // dirty work accumulates exposure against the Chairman's own office;
        // past the threshold, the apparatus opens a formal inquiry on YOU.
        if effects.corruptionRisk > 0 {
            accrueCorruptionExposure(effects.corruptionRisk, for: game)
        }
    }

    // MARK: - Special Measures

    /// Create a new Special Measures hold
    func createShuangguiDetention(
        for target: GameCharacter,
        initiatedBy: String,
        game: Game,
        using rng: inout SeededRNG
    ) -> ShuangguiDetention {
        let detention = ShuangguiDetention(
            targetCharacterId: target.id.uuidString,
            targetName: target.name,
            targetPosition: target.positionIndex ?? 0,
            initiatedByCharacterId: initiatedBy,
            initiatedByName: initiatedBy == "Player" ? "You" : initiatedBy,
            turn: game.turnNumber,
            using: &rng
        )

        // Store detention
        var detentions = getActiveDetentions(for: game)
        detentions.append(detention)
        saveActiveDetentions(detentions, for: game)

        // Mark character as detained
        target.status = CharacterStatus.detained.rawValue

        return detention
    }

    /// The unresolved hold on a character, if any.
    func liveDetention(of character: GameCharacter, game: Game) -> ShuangguiDetention? {
        getActiveDetentions(for: game).first { $0.targetCharacterId == character.id.uuidString && $0.outcome == nil }
    }

    /// Advance a hold by one turn. The hold lasts at most
    /// `secSpecialMeasuresMaxTurns` (4): isolation at turn 1, interrogation
    /// from turn 2, the confession sought from turn 3 (rolled on the advance
    /// that opens the phase and on every advance after), documentation and
    /// referral by the limit. Press the Case speeds the confession.
    func advanceDetention(_ detention: inout ShuangguiDetention, game: Game, modelContext: ModelContext) {
        var rng = game.rng
        defer { game.rng = rng }

        // A detainee who died outside the hold (an arranged accident, another
        // system's death) ends it: nothing to question, release or arraign,
        // and no second charge for the death.
        guard let target = game.character(withId: detention.targetCharacterId), target.isAlive else {
            detention.outcome = .diedInDetention
            return
        }

        let phaseBeforeAdvance = detention.phase
        detention.turnsInDetention += 1
        let limit = detention.maxDetentionTurns

        // Evidence accumulates each turn
        let evidenceGain = Int.random(in: BalanceConfig.secSpecialMeasuresEvidenceRange, using: &rng)
        detention.evidenceAccumulated = min(100, detention.evidenceAccumulated + evidenceGain)

        // Phase progression by time: one step an advance.
        switch detention.phase {
        case .isolation:
            if detention.turnsInDetention >= 2 {
                detention.phase = .interrogation
            }
        case .interrogation:
            if detention.turnsInDetention >= 3 {
                detention.phase = .confession
            }
        case .documentation:
            if detention.turnsInDetention >= limit {
                detention.phase = .referral
            }
        case .confession, .referral:
            break
        }

        // The confession is sought on the advance that opens the phase, so a
        // 4-turn hold rolls at turns 3 and 4; Press the Case feeds the next roll.
        if detention.phase == .confession {
            let confessionChance = calculateConfessionChance(target: target, detention: detention)
            detention.pressBonus = nil   // the pressure was spent on this roll
            if Int.random(in: 1...100, using: &rng) <= confessionChance {
                detention.confessionObtained = true
                detention.confessionType = determineConfessionType(target: target, using: &rng)

                // Implicates others? Under Full Pressure the names come from anyone.
                if detention.confessionType == .implicatedOthers {
                    detention.implicatedCharacterIds = generateImplicatedCharacters(
                        from: target, game: game, using: &rng,
                        tailFirst: !(detention.fullPressureUsed ?? false)
                    )
                }

                detention.phase = .documentation
            }
        }

        // Keep the canonical prosecution registry in step with detention
        // reality — updateStage refreshes lastUpdatedTurn so pruneStale
        // doesn't mistake a live detention for a stalled prosecution.
        if detention.phase != phaseBeforeAdvance,
           let targetId = UUID(uuidString: detention.targetCharacterId) {
            ProsecutionPipelineService.shared.updateStage(
                for: targetId,
                stage: .arrest,
                evidenceLevel: detention.evidenceAccumulated,
                in: game
            )
        }

        // Check for "accidents" - rare death in custody
        if detention.turnsInDetention >= BalanceConfig.secDetentionDeathTurn
            && detention.evidenceAccumulated >= BalanceConfig.secDetentionDeathEvidence {
            if Int.random(in: 1...100, using: &rng) <= BalanceConfig.secDetentionDeathChance {
                detention.outcome = .diedInDetention
                executeCharacter(target, method: .detention, game: game, modelContext: modelContext)
            }
        }
    }

    /// Calculate confession chance based on target personality and the
    /// pressure applied (Press the Case).
    private func calculateConfessionChance(target: GameCharacter, detention: ShuangguiDetention) -> Int {
        var chance = 30 // Base 30%

        // Time pressure increases chance
        chance += detention.turnsInDetention * 5

        // Evidence pressure
        chance += detention.evidenceAccumulated / 3

        // Press the Case
        chance += detention.pressBonus ?? 0

        // Personality modifiers
        chance -= target.personality.loyal / 3   // High loyalty resists
        if target.personality.paranoid > 50 {
            chance -= 10                        // Paranoid characters resist
        }
        if target.personality.ambitious > 70 {
            chance += 10                        // Ambitious may confess to save themselves
        }
        // P4a: −15 on a false finding (§5.9 isFalseFinding).

        return max(10, min(90, chance))
    }

    /// Determine type of confession
    /// Uses ConfessionType from HistoricalMechanics: .scripted, .resisted, .recanted, .implicatedOthers
    private func determineConfessionType(target: GameCharacter, using rng: inout SeededRNG) -> ConfessionType {
        let roll = Int.random(in: 1...100, using: &rng)

        if target.personality.loyal > 80 {
            // Loyal characters more likely to resist
            if roll <= 50 { return .resisted }
            if roll <= 70 { return .recanted }  // May recant under pressure
            return .scripted
        } else if target.personality.ambitious > 70 {
            // Ambitious characters implicate others to save themselves
            if roll <= 60 { return .implicatedOthers }
            return .scripted
        } else {
            // Normal distribution
            if roll <= 25 { return .resisted }
            if roll <= 45 { return .recanted }
            if roll <= 75 { return .scripted }
            return .implicatedOthers
        }
    }

    /// Generate list of implicated characters from confession. A purge
    /// sweeps the target's tail: their clients and their patron are named
    /// first and most often, then the faction, then anyone. The named are
    /// frightened — fear compels (stanceScore weighs it). Under Full
    /// Pressure (`tailFirst: false`) the names come from any political actor
    /// in cast order: coerced chains name the uninvolved.
    /// Internal (not private) so the board tests can drive it directly.
    func generateImplicatedCharacters(from target: GameCharacter, game: Game, using rng: inout SeededRNG, tailFirst: Bool = true) -> [String] {
        var implicated: [String] = []
        let service = NomenklaturaService.shared
        let patronOf = service.board(in: game)?.patronOf ?? [:]
        let targetKey = target.id.uuidString
        let targetPatron = patronOf[targetKey]

        let associates = game.characters.filter { $0.id != target.id && $0.isAlive && service.isPoliticalActor($0) }
        func inTail(_ character: GameCharacter) -> Bool {
            patronOf[character.id.uuidString] == targetKey || character.id.uuidString == targetPatron
        }
        let ordered = tailFirst
            ? associates.filter(inTail) + associates.filter { !inTail($0) }
            : associates

        for character in ordered {
            let chance: Int
            if tailFirst, inTail(character) {
                chance = BalanceConfig.implicationTailChance
            } else if character.factionId == target.factionId {
                chance = 40   // same faction = more likely to implicate
            } else {
                chance = 15
            }
            if Int.random(in: 1...100, using: &rng) <= chance {
                implicated.append(character.id.uuidString)
                character.fearLevel = min(100, character.fearLevel + BalanceConfig.implicationFear)
            }

            // Limit to 3 implicated
            if implicated.count >= 3 { break }
        }

        return implicated
    }

    // MARK: - Press the Case (§10.2.3)

    struct PressResult {
        let succeeded: Bool
        let description: String
    }

    /// Press is hidden, not merely locked, on a founder's hold: those run
    /// through Firms (§6.3). The portal reads this, never the lock's text.
    func pressIsHidden(_ detention: ShuangguiDetention, game: Game) -> Bool {
        guard let target = game.character(withId: detention.targetCharacterId) else { return false }
        return isFounder(target)
    }

    /// Why a hold cannot be pressed now; nil when it can.
    func pressAvailability(_ detention: ShuangguiDetention, game: Game) -> String? {
        guard detention.outcome == nil else { return "The hold has resolved" }
        if let target = game.character(withId: detention.targetCharacterId), isFounder(target) {
            return "Founders are handled under Firms"
        }
        guard detention.canBePressed else { return "Nothing to press in the \(detention.phase.displayName.lowercased()) phase" }
        if let last = detention.lastPressedTurn, game.turnNumber - last < BalanceConfig.secPressInterval {
            return "Pressed this quarter; again in \(BalanceConfig.secPressInterval - (game.turnNumber - last)) turn(s)"
        }
        guard game.actionPoints >= 1 else { return "No action points" }
        if game.treasury < Int(BalanceConfig.secPressTreasury.rounded(.up)) { return "The treasury cannot cover it" }
        return nil
    }

    /// Press the Case: an Attention control on a live hold (1 AP + treasury,
    /// at once, any phase). Evidence rises and the next confession roll is
    /// easier; Full Pressure doubles down and pays abroad.
    @discardableResult
    func pressCase(detentionId: UUID, fullPressure: Bool, game: Game) -> PressResult {
        var detentions = getActiveDetentions(for: game)
        guard let index = detentions.firstIndex(where: { $0.id == detentionId }) else {
            return PressResult(succeeded: false, description: "No such hold")
        }
        if let reason = pressAvailability(detentions[index], game: game) {
            return PressResult(succeeded: false, description: reason)
        }

        game.actionPoints -= 1
        chargeTreasury(BalanceConfig.secPressTreasury, game: game)

        var evidence = fullPressure ? BalanceConfig.secPressFullEvidence : BalanceConfig.secPressEvidence
        // P2: the live platforms level; the opening level stands in for the phone dump.
        if LayerId.platforms.openingLevel >= BalanceConfig.secPressDeviceLayerLevel {
            evidence += BalanceConfig.secPressDeviceEvidence
        }
        detentions[index].evidenceAccumulated = min(100, detentions[index].evidenceAccumulated + evidence)
        detentions[index].pressBonus = (detentions[index].pressBonus ?? 0)
            + (fullPressure ? BalanceConfig.secPressFullConfession : BalanceConfig.secPressConfession)
        detentions[index].lastPressedTurn = game.turnNumber
        if fullPressure {
            detentions[index].fullPressureUsed = true
            game.applyStat("internationalStanding", change: BalanceConfig.secPressFullInternational)
            // ShowTrialService.calculateResistance adds secPressFullResistance
            // when the hold used Full Pressure and still got no confession
            // (`referForTrial` writes the marker).
        }
        saveActiveDetentions(detentions, for: game)

        if let targetId = UUID(uuidString: detentions[index].targetCharacterId) {
            ProsecutionPipelineService.shared.updateStage(
                for: targetId, stage: .arrest, evidenceLevel: detentions[index].evidenceAccumulated, in: game
            )
        }
        ControlHooks.addReliance(postId: SecurityAction.OperatorPost.secretary, amount: BalanceConfig.secPressReliance, game: game)

        let name = detentions[index].targetName
        let summary = fullPressure
            ? "Full Pressure on \(name): the interrogators work through the night. The file thickens; the names it holds are not all \(name)'s."
            : "The case against \(name) is pressed. The file thickens and the facility grows quieter."
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .purge, summary: summary)
        event.importance = 5
        event.game = game
        game.events.append(event)

        return PressResult(succeeded: true, description: summary)
    }

    // MARK: - Character Fate

    enum ExecutionMethod: String {
        case trial          // Executed after show trial
        case detention      // "Suicide" during a hold
        case accident       // "Accident"
        case purge          // Mass purge execution
    }

    /// Execute a character (death). `chargeCosts: false` when the calling
    /// action's own profile already paid the fear, standing abroad and
    /// stability (Arrange an Accident), so the death is charged once.
    func executeCharacter(
        _ character: GameCharacter,
        method: ExecutionMethod,
        game: Game,
        modelContext: ModelContext,
        chargeCosts: Bool = true
    ) {
        // Set status to executed (permanent death) + clear position via helper
        // (snapshots previousPositionIndex so display code can still show former role)
        character.markRemovedFromPosition(reason: .executed, turn: game.turnNumber)

        // Record death
        let deathDescription: String
        switch method {
        case .trial:
            deathDescription = "\(character.name) was executed following conviction at trial."
        case .detention:
            deathDescription = "\(character.name) died during detention. Official cause: suicide."
        case .accident:
            deathDescription = "\(character.name) died in an accident."
        case .purge:
            deathDescription = "\(character.name) was eliminated during purge operations."
        }

        // Add to game log/journal
        #if DEBUG
        print("[SECURITY] \(deathDescription)")
        #endif

        guard chargeCosts else { return }

        // Effects on game state
        NomenklaturaService.shared.applyRepressionFear(intensity: 10, game: game)  // Fear, not loyalty
        game.applyStat("internationalStanding", change: -5)
        game.applyStat("stability", change: -3)
    }

    /// Arrange an Accident (§10.2.2): the regime's darkest elite tool. The
    /// action's profile is the only charge; the victim's network goes dark;
    /// the record waits for the layers to find it.
    private func arrangeAccident(on target: GameCharacter, game: Game, modelContext: ModelContext) {
        executeCharacter(target, method: .accident, game: game, modelContext: modelContext, chargeCosts: false)

        // A held official's hold ends with him: the record closes here, so the
        // per-turn advance never questions, releases or arraigns a dead man,
        // and the death is charged once (the action's profile).
        var detentions = getActiveDetentions(for: game)
        if let index = detentions.firstIndex(where: { $0.targetCharacterId == target.id.uuidString && $0.outcome == nil }) {
            detentions.remove(at: index)
            saveActiveDetentions(detentions, for: game)
        }
        ProsecutionPipelineService.shared.close(target: target.id, in: game)

        ControlHooks.addPlayerFile(BalanceConfig.secAccidentPlayerFile, game: game)
        ControlHooks.setSocietyTimedTerm(
            SocietyTimedTerm(source: "accident:\(target.id.uuidString)", segments: [:],
                             iq: BalanceConfig.secAccidentIQTerm,
                             untilTurn: game.turnNumber + BalanceConfig.secAccidentIQTurns),
            game: game
        )

        var accidents = accidentRecords(for: game)
        accidents.append(AccidentRecord(victimId: target.id.uuidString, victimName: target.name, turn: game.turnNumber, surfaced: false))
        saveAccidentRecords(accidents, for: game)
        // P2: processAccidentSurfacing — (sensors + platforms) × secAccidentSurfacePerLevel %/turn for
        // secAccidentSurfaceTurns; a hit calls addTrueRumor("accident:<uuid>") (P3), shockCredibility −3,
        // the victim's patron grudge −20, elite_resentment +5, and JudgmentLedger.record(kind: "cadre_elimination");
        // the Archive writes the entry at game end if it never surfaces.
    }

    /// Demote a character by specified levels
    func demoteCharacter(
        _ character: GameCharacter,
        levels: Int,
        game: Game,
        modelContext: ModelContext
    ) {
        if let currentPosition = character.positionIndex, currentPosition > levels {
            vacatePosition(character: character, game: game)
            character.positionIndex = max(0, currentPosition - levels)
            // Title would be updated based on new position
        }

        #if DEBUG
        print("[SECURITY] \(character.name) was demoted by \(levels) position level(s).")
        #endif
    }

    /// Vacate a character's position
    private func vacatePosition(character: GameCharacter, game: Game) {
        // This would integrate with position management system
        // For now, just clear their position
        character.positionIndex = nil
    }

    // MARK: - Show Trial Integration

    /// Refer a held official for public trial (§10.2.2). A live hold is
    /// closed with the `.referredToTrial` outcome and resolved here, so the
    /// per-turn auto-resolve cannot start a second trial; without a hold the
    /// prosecution at arrest goes straight to the court.
    private func referForTrial(_ target: GameCharacter, game: Game, modelContext: ModelContext) {
        var detentions = getActiveDetentions(for: game)
        if let index = detentions.firstIndex(where: { $0.targetCharacterId == target.id.uuidString && $0.outcome == nil }) {
            detentions[index].outcome = .referredToTrial
            detentions[index].referredToTrial = true
            let detention = detentions.remove(at: index)
            saveActiveDetentions(detentions, for: game)
            // The hold is gone by the time the court sits: a detainee who took
            // Full Pressure and still did not confess is hardened, and the flag
            // travels as a marker ShowTrialService.calculateResistance reads
            // (+secPressFullResistance) and clears when the trial completes.
            if detention.fullPressureUsed == true, !detention.confessionObtained {
                game.variables["security_press_full_\(target.id.uuidString)"] = "1"
            }
            applyDetentionOutcome(.referredToTrial, detention: detention, game: game, modelContext: modelContext)
        } else {
            initiateShowTrial(for: target, game: game, modelContext: modelContext)
        }
        // ShowTrialService.initiateTrial keeps max(existing, charges) evidence.

        ControlHooks.enqueueSocietyImpulse(
            SocietyImpulse.on(.urbanMiddle, kind: .visibleRepression,
                              intensity: BalanceConfig.secTrialImpulseIntensity, visible: true,
                              source: "recommend_prosecution"),
            game: game
        )
    }

    /// Initiate show trial for a character.
    /// Creates a REAL trial via ShowTrialService (was previously a no-op stub, which
    /// left the entire 690-line trial engine dormant and stranded "referred to trial"
    /// detainees in underInvestigation forever). The engine drives the trial through
    /// its accusation → confession → public-trial → sentencing phases from here.
    /// (Audit 2026-06.)
    private func initiateShowTrial(
        for character: GameCharacter,
        game: Game,
        modelContext: ModelContext
    ) {
        // Classic show-trial charge pairing: a political headline charge plus a
        // concrete pretext.
        let charges: [TrialCharge] = [.counterRevolutionary, .corruption]
        _ = ShowTrialService.shared.initiateTrial(against: character, charges: charges, game: game)

        // Surface the arraignment to the player so the trial is visible immediately
        // rather than only when the (event-driven) advancement system next fires.
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .purge,
            summary: "\(character.name) has been arraigned before a show trial on charges of \(charges.map { $0.displayName }.joined(separator: " and "))."
        )
        event.importance = 7
        event.game = game
        game.events.append(event)

        #if DEBUG
        print("[SECURITY] Show trial initiated for \(character.name)")
        #endif
    }

    // MARK: - §5.9 hand-off

    /// A target for the rival's investigators (§5.9's NPC side, P4a): a
    /// junior of another faction, weighted by the evidence already on file,
    /// so held evidence on your clients is a liability whoever holds the
    /// store. Cast order breaks ties; the draw is the caller's.
    func findCorruptTarget(for investigator: GameCharacter, game: Game, using rng: inout SeededRNG) -> GameCharacter? {
        let investigatorPosition = investigator.positionIndex ?? 0
        let order = NomenklaturaService.shared.castOrder(game)

        let eligible = game.characters
            .filter { target in
                target.isAlive &&
                target.id != investigator.id &&
                !target.isDetained &&
                NomenklaturaService.shared.isPoliticalActor(target) &&
                (target.positionIndex ?? 0) < investigatorPosition && // Can only target juniors
                (target.factionId != investigator.factionId || investigatorPosition >= 5) // Different faction unless senior
            }
            .sorted { (order[$0.id] ?? 0) < (order[$1.id] ?? 0) }
        guard !eligible.isEmpty else { return nil }

        let weights = eligible.map { 1 + storedEvidence(against: $0, game: game) }
        var pick = Int.random(in: 1...weights.reduce(0, +), using: &rng)
        for (candidate, weight) in zip(eligible, weights) {
            pick -= weight
            if pick <= 0 { return candidate }
        }
        return eligible.last
    }

    // MARK: - Helper: Result Description

    private func generateResultDescription(
        action: SecurityAction,
        succeeded: Bool,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        effects: SecurityEffects
    ) -> String {
        let targetName = targetCharacter?.name ?? targetFaction?.name ?? "the target"

        if succeeded {
            switch action.id {
            case "conduct_surveillance":
                return "Surveillance on \(targetName) yielded useful intelligence."
            case "launch_formal_investigation":
                return "A formal investigation has been opened into \(targetName)."
            case "recruit_informant":
                return "A source is in place beside \(targetName). The first report comes in a few quarters."
            case "order_shuanggui":
                return "\(targetName) has been detained under special measures at a designated location."
            case "recommend_prosecution":
                return "\(targetName)'s case goes to a public court."
            case "hold_passport":
                return "\(targetName)'s exit papers are held, and the family's. The accounts abroad are flagged."
            case "rectify_the_organs":
                return "The work teams have finished with the organs. The Chair's men account for themselves; the Commission keeps the files."
            case "execute_without_trial":
                return "\(targetName) died during detention. The official report cites suicide."
            default:
                return "\(action.name) completed successfully."
            }
        } else {
            switch action.id {
            case "rectify_the_organs":
                return "The work teams were met with closed doors and clean files. The organs have learned to perform; the Chair has learned who sent them."
            default:
                return "\(action.name) failed. \(targetName) may be aware of the attempt."
            }
        }
    }

    // MARK: - Turn Processing

    /// Resolve completed multi-turn security actions.
    @discardableResult
    func processPendingActions(for game: Game, modelContext: ModelContext) -> [SecurityActionRecord] {
        var records = getPendingActions(for: game)
        var completedRecords: [SecurityActionRecord] = []
        let resolvingTurn = game.turnNumber + 1

        for index in records.indices {
            guard records[index].status == .inProgress || records[index].status == .pending else { continue }
            guard resolvingTurn >= records[index].completionTurn else { continue }

            guard let action = SecurityAction.action(withId: records[index].actionId) else {
                records[index].status = .blocked
                records[index].result = SecurityActionRecord.SecurityActionResult(
                    succeeded: false,
                    roll: 0,
                    description: "Action definition missing: \(records[index].actionId)",
                    implicatedCharacterIds: []
                )
                completedRecords.append(records[index])
                continue
            }

            let targetCharacter = records[index].targetCharacterId.flatMap { game.character(withId: $0) }
            let targetFaction = records[index].targetFactionId.flatMap { factionId in
                game.factions.first(where: { $0.factionId == factionId })
            }

            let resolution = resolveAction(
                action,
                targetCharacter: targetCharacter,
                targetFaction: targetFaction,
                successChance: records[index].successChance,
                for: game,
                modelContext: modelContext,
                setCooldown: false,
                intensified: records[index].intensified ?? false
            )

            records[index].status = .completed
            records[index].result = SecurityActionRecord.SecurityActionResult(
                succeeded: resolution.succeeded,
                roll: resolution.roll,
                description: resolution.description,
                implicatedCharacterIds: resolution.implicatedCharacters
            )
            completedRecords.append(records[index])
        }

        if !completedRecords.isEmpty {
            savePendingActions(records, for: game)
        }

        // Per-turn aftermath (this is the service's once-per-turn entry point
        // from GameEngine.processBureauOperations): sources can be burned and
        // report, old fabrications can surface, and holds end with their
        // officials.
        processSourceCompromise(for: game)
        processSourceReports(for: game)
        processFabricationExposure(for: game)
        // P2: processAccidentSurfacing(for: game) after the fabrication roll.
        processPassportHolds(for: game)

        return completedRecords
    }

    /// Advance all active holds by one turn and resolve finished holds.
    @discardableResult
    func processActiveDetentions(for game: Game, modelContext: ModelContext) -> [ShuangguiDetention] {
        var detentions = getActiveDetentions(for: game)
        guard !detentions.isEmpty else { return [] }

        var resolved: [ShuangguiDetention] = []

        for index in detentions.indices {
            if let existingOutcome = detentions[index].outcome {
                applyDetentionOutcome(existingOutcome, detention: detentions[index], game: game, modelContext: modelContext)
                resolved.append(detentions[index])
                continue
            }

            advanceDetention(&detentions[index], game: game, modelContext: modelContext)

            // The hold is bounded (§9.3 #10): at the limit a confession goes
            // to the court and anything else is a release with a warning.
            if detentions[index].outcome == nil &&
                detentions[index].turnsInDetention >= detentions[index].maxDetentionTurns {
                detentions[index].outcome = detentions[index].confessionObtained ? .referredToTrial : .warned
                if detentions[index].confessionObtained { detentions[index].referredToTrial = true }
            }

            if let outcome = detentions[index].outcome {
                applyDetentionOutcome(outcome, detention: detentions[index], game: game, modelContext: modelContext)
                resolved.append(detentions[index])
            }
        }

        detentions.removeAll { $0.outcome != nil }
        saveActiveDetentions(detentions, for: game)

        return resolved
    }

    private func applyDetentionOutcome(
        _ outcome: ShuangguiOutcome,
        detention: ShuangguiDetention,
        game: Game,
        modelContext: ModelContext
    ) {
        guard let target = game.character(withId: detention.targetCharacterId) else { return }

        // A dead detainee is neither released nor arraigned; the lane closes.
        guard target.isAlive else {
            ProsecutionPipelineService.shared.close(target: target.id, in: game)
            return
        }

        switch outcome {
        case .cleared, .warned:
            target.status = CharacterStatus.active.rawValue
        case .demoted:
            demoteCharacter(target, levels: 1, game: game, modelContext: modelContext)
            target.status = CharacterStatus.active.rawValue
        case .expelled:
            target.status = CharacterStatus.exiled.rawValue
        case .referredToTrial:
            target.status = CharacterStatus.underInvestigation.rawValue
            initiateShowTrial(for: target, game: game, modelContext: modelContext)
        case .imprisoned:
            target.status = CharacterStatus.imprisoned.rawValue
        case .diedInDetention:
            if target.currentStatus != .executed && target.currentStatus != .dead {
                executeCharacter(target, method: .detention, game: game, modelContext: modelContext)
            }
        }

        // The detention is resolved — close its prosecution lane so the registry
        // doesn't leak and the target can be prosecuted again later. The trial
        // path is the exception: it owns its own close() on trial completion.
        if outcome != .referredToTrial {
            ProsecutionPipelineService.shared.close(target: target.id, in: game)
        }
    }

    // MARK: - Evidence and exposure (Tier D)

    /// Read the accumulated evidence store against a character (written by
    /// conduct_surveillance, plant_evidence, interrogations, and inspections
    /// via `gatherEvidence`).
    func storedEvidence(against character: GameCharacter, game: Game) -> Int {
        return Int(game.variables["evidence_\(character.id.uuidString)"] ?? "0") ?? 0
    }

    /// Consume the evidence store when a formal investigation opens: the
    /// dossier is handed to the investigators — it adds to the canonical
    /// prosecution's evidence level and is cleared so the same planted
    /// material can't be spent twice. The evidence store's first reader.
    private func consumeStoredEvidence(against target: GameCharacter, for game: Game) {
        let key = "evidence_\(target.id.uuidString)"
        let stored = Int(game.variables[key] ?? "0") ?? 0
        guard stored > 0 else { return }
        game.variables[key] = nil

        // Merge additively and never regress the stage — an escalated
        // prosecution may already be past .investigation.
        let existing = ProsecutionPipelineService.shared.activeProsecution(for: target.id, in: game)
        ProsecutionPipelineService.shared.updateStage(
            for: target.id,
            stage: existing?.stage ?? .investigation,
            evidenceLevel: min(100, (existing?.evidenceLevel ?? 0) + stored),
            in: game
        )
    }

    /// Accumulate corruption exposure from botched security work
    /// (`SecurityEffects.corruptionRisk`, previously write-only). Past the
    /// threshold the exposure discharges into a formal inquiry against the
    /// Chairman's office — the prosecution risk the field always promised.
    private func accrueCorruptionExposure(_ amount: Int, for game: Game) {
        let exposure = game.intVariable("player_corruption_exposure") + amount
        guard exposure >= BalanceConfig.playerCorruptionExposureThreshold else {
            game.setIntVariable("player_corruption_exposure", exposure)
            return
        }

        // The dam breaks. Exposure resets — the inquiry IS the discharge.
        game.setIntVariable("player_corruption_exposure", 0)
        game.applyStat("standing", change: BalanceConfig.corruptionInquiryStandingPenalty)
        game.applyStat("eliteLoyalty", change: BalanceConfig.corruptionInquiryEliteLoyaltyPenalty)
        game.applyStat("rivalThreat", change: BalanceConfig.corruptionInquiryRivalThreatSpike)

        let flag = "chairman_under_investigation_turn_\(game.turnNumber)"
        if !game.flags.contains(flag) {
            game.flags.append(flag)
        }

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .crisis,
            summary: "The Discipline Commission has quietly opened a file on the Chairman's office. Too many operations have left fingerprints — someone senior has decided the pattern is worth documenting."
        )
        event.importance = 9
        event.game = game
        game.events.append(event)
    }

    // MARK: - Placed sources (§10.2.3)

    private static let sourcesKey = "security_informants"

    /// The live sources, in roster order.
    func sourceRoster(for game: Game) -> [SourceRecord] {
        guard let raw = game.variables[Self.sourcesKey],
              let data = raw.data(using: .utf8),
              let roster = try? JSONDecoder().decode([SourceRecord].self, from: data) else {
            return []
        }
        return roster
    }

    private func saveSourceRoster(_ roster: [SourceRecord], for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(roster),
           let string = String(data: data, encoding: .utf8) {
            game.variables[Self.sourcesKey] = string
        }
    }

    /// Place a Source: a record keyed on the official's UUID. The source is
    /// not a character; it is a channel beside one.
    private func placeSource(on target: GameCharacter, game: Game) {
        var roster = sourceRoster(for: game)
        roster.append(SourceRecord(sourceId: UUID().uuidString, targetId: target.id.uuidString,
                                   placedTurn: game.turnNumber, lastReportTurn: nil, lastReportInvented: nil))
        saveSourceRoster(roster, for: game)
        // P2: while the target plots, ConspiracyService's leak chance +secSourceConspiracyLeak and a
        // guardian member's blind penalty is cancelled; a source in a guardian's office reports §3.5's
        // leak to the rival (LANE-NOTES). P2: upkeep secSourceUpkeep/turn on §3.8's Active-orders line.

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: "Someone close to \(target.name) now reports to the General Office. The first report comes in \(BalanceConfig.secSourceReportInterval) quarters."
        )
        event.importance = 5
        event.game = game
        game.events.append(event)
    }

    /// Per-turn compromise risk for placed sources, in roster order: each has
    /// a small chance of being caught, more while the General Office director
    /// stands against you. A burn costs network and standing, and the
    /// official learns he was watched.
    private func processSourceCompromise(for game: Game) {
        let roster = sourceRoster(for: game)
        guard !roster.isEmpty else { return }

        var rng = game.rng
        defer { game.rng = rng }

        let handler = NomenklaturaService.shared.holder(of: SecurityAction.OperatorPost.generalOffice, in: game)
        let hostileHandler = handler.flatMap { stance(of: $0, game: game) }.map { $0 < BalanceConfig.secOperatorMinStance } ?? false
        var chance = BalanceConfig.informantCompromiseChance
        if hostileHandler { chance += BalanceConfig.secSourceHostileHandler }
        // P2: +4 while the Director is against you, −1 at fusion ≥ 3 with a loyal keeper,
        // +L/10 in a guardian's office (and §3.5's switch on a burn there).

        var burned: [(SourceRecord, GameCharacter)] = []
        let survivors = roster.filter { record in
            guard let target = game.character(withId: record.targetId), target.isAlive, target.isActive || target.isDetained else {
                return false // the official is gone — the source goes quiet
            }
            guard Int.random(in: 1...100, using: &rng) <= chance else {
                return true
            }
            burned.append((record, target))
            return false
        }

        guard survivors.count != roster.count else { return }
        saveSourceRoster(survivors, for: game)

        for (_, target) in burned {
            game.applyStat("network", change: BalanceConfig.informantCompromiseNetworkPenalty)
            game.applyStat("standing", change: BalanceConfig.informantCompromiseStandingPenalty)
            target.disposition = max(-100, target.disposition + BalanceConfig.secSourceBurnDisposition)
            target.grudgeLevel = max(-100, target.grudgeLevel + BalanceConfig.secSourceBurnGrudge)
            NomenklaturaService.shared.applyRepressionFear(intensity: BalanceConfig.secSourceBurnFear, game: game)
            let event = GameEvent(
                turnNumber: game.turnNumber,
                eventType: .crisis,
                summary: "The source beside \(target.name) has been found out. The channel is burned, and \(target.name) now knows whose ears were in that office."
            )
            event.importance = 7
            event.game = game
            game.events.append(event)
        }
    }

    /// Every `secSourceReportInterval` turns each source files a report. A
    /// share are invented, and the record cannot tell (§5.9: a case opened on
    /// one is a false finding). Template text until P7's texture registry.
    private func processSourceReports(for game: Game) {
        var roster = sourceRoster(for: game)
        guard !roster.isEmpty else { return }

        var rng = game.rng
        defer { game.rng = rng }
        var changed = false

        for index in roster.indices {
            let since = game.turnNumber - (roster[index].lastReportTurn ?? roster[index].placedTurn)
            guard since >= BalanceConfig.secSourceReportInterval,
                  let target = game.character(withId: roster[index].targetId) else { continue }

            let invented = Int.random(in: 1...100, using: &rng) <= BalanceConfig.secSourceFalseReportChance
            let line = Self.sourceReportTemplates[Int.random(in: 0..<Self.sourceReportTemplates.count, using: &rng)]
            let rating: String
            if invented {
                rating = Self.sourceRatings[Int.random(in: 0..<Self.sourceRatings.count, using: &rng)]
            } else {
                rating = target.disposition >= 60 ? Self.sourceRatings[0] : (target.disposition <= 40 ? Self.sourceRatings[2] : Self.sourceRatings[1])
            }
            let factionName = game.factions.first(where: { $0.factionId == target.factionId })?.name ?? "their faction's"

            roster[index].lastReportTurn = game.turnNumber
            roster[index].lastReportInvented = invented
            changed = true

            let text = line
                .replacingOccurrences(of: "{name}", with: target.name)
                .replacingOccurrences(of: "{faction}", with: factionName)
            let event = GameEvent(
                turnNumber: game.turnNumber,
                eventType: .narrative,
                summary: "SOURCE REPORT — \(target.name). \(text) The source's rating: \(rating)."
            )
            event.importance = 5
            event.game = game
            game.events.append(event)
        }

        if changed { saveSourceRoster(roster, for: game) }
        // P7: TextureKind.sourceReport replaces the template line.
    }

    private static let sourceRatings = ["with you", "wary", "against you"]

    private static let sourceReportTemplates = [
        "{name} dines with {faction} men twice a week now, speaking well of you at the table and otherwise in the car.",
        "{name} has moved money. The driver saw a second ledger; the source could not read the figures.",
        "{name} asked twice this quarter who else is being watched. The source said no one. {name} did not believe it.",
        "{name} keeps a second phone in the glove box. It rings after midnight and is answered in a low voice.",
        "{name} spoke of the General Secretary's health at a private dinner, and of what a plenum might do about it.",
        "{name} has stopped taking calls from their own clients. The source thinks {name} is choosing a side, not which one."
    ]

    // MARK: - Fabricated plots (Tier D)

    /// Marker for a manufactured conspiracy — the lie is kept on file so it
    /// can surface later as a scandal.
    struct FabricationRecord: Codable {
        let turn: Int
        let factionName: String
        let framedNames: [String]
        /// The faction id (optional so older markers decode).
        var factionId: String?
    }

    private func fabricationRecord(for game: Game) -> FabricationRecord? {
        guard let raw = game.variables["fabricated_conspiracy"],
              let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(FabricationRecord.self, from: data)
    }

    /// Tier D (fabricate_conspiracy): the fabricated case becomes REAL game
    /// state. The most senior members of the target faction are written into
    /// a Conspiracy record in ConspiracyService's storage slot — pre-exposed,
    /// so next turn's processing runs the standard Strike / Infiltrate / Watch
    /// machinery against them (real arrests, real roster consequences). A
    /// fabrication marker is kept for the late-game scandal roll.
    private func plantFabricatedConspiracy(against faction: GameFaction?, for game: Game) {
        guard let faction else { return }
        // One conspiracy at a time — never clobber a genuine plot in progress.
        guard game.variables["active_conspiracy"] == nil else { return }

        let order = NomenklaturaService.shared.castOrder(game)
        let framed = game.characters
            .filter { $0.isActive && $0.factionId == faction.factionId && NomenklaturaService.shared.isPoliticalActor($0) }
            .sorted {
                let lhs = $0.positionIndex ?? 0
                let rhs = $1.positionIndex ?? 0
                if lhs != rhs { return lhs > rhs }
                if $0.disposition != $1.disposition { return $0.disposition < $1.disposition }
                return (order[$0.id] ?? 0) < (order[$1.id] ?? 0)
            }
            .prefix(BalanceConfig.fabricatedConspiracyMaxFramed)
        guard let ringleader = framed.first else { return }

        let conspiracy = Conspiracy(
            instigatorId: ringleader.templateId,
            memberIds: framed.map(\.templateId),
            formedTurn: game.turnNumber,
            exposed: true,      // the "discovery" is the product being sold
            whisperSent: true   // no ambient warning for a plot you wrote yourself
        )
        guard let data = try? JSONEncoder().encode(conspiracy),
              let raw = String(data: data, encoding: .utf8) else { return }
        game.variables["active_conspiracy"] = raw   // ConspiracyService's storage key

        // Remember the lie for the late-game scandal roll.
        let marker = FabricationRecord(turn: game.turnNumber, factionName: faction.name, framedNames: framed.map(\.name), factionId: faction.factionId)
        if let markerData = try? JSONEncoder().encode(marker),
           let markerRaw = String(data: markerData, encoding: .utf8) {
            game.variables["fabricated_conspiracy"] = markerRaw
        }

        // Present the "discovered plot" with ConspiracyService's own response
        // flags — its processTurn resolves the player's choice next turn with
        // the real strike/infiltrate/watch machinery.
        let others = framed.count - 1
        let event = DynamicEvent(
            eventType: .urgentInterruption,
            priority: .critical,
            title: "A Conspiracy Uncovered",
            briefText: "The file is complete: call recordings, a payment trail, a chat archive — every page of it assembled on your orders, every page of it damning.\n\n\(ringleader.name) stands at the center of a plot that never existed, with \(others) other member\(others == 1 ? "" : "s") of \(faction.name) named alongside. The apparatus believes it. Now the Chairman must decide what the truth will be.",
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: [
                EventResponse(
                    id: "strike",
                    text: "Strike now — arrest everyone named in the file tonight",
                    shortText: "Strike Now",
                    effects: [:],
                    followUpHint: "Decisive and public — the file will never be questioned by men in cells",
                    setsFlag: "conspiracy_strike"
                ),
                EventResponse(
                    id: "infiltrate",
                    text: "Confront them privately — let them know what the file says",
                    shortText: "Break Quietly",
                    effects: ["network": -15],
                    followUpHint: "Bloodless — they scatter knowing the Chairman holds the evidence",
                    setsFlag: "conspiracy_infiltrate"
                ),
                EventResponse(
                    id: "watch",
                    text: "Hold the file — let the 'plot' ripen before you move",
                    shortText: "Hold",
                    effects: [:],
                    followUpHint: "The fiction stays live — and fictions in the record have a way of recruiting",
                    setsFlag: "conspiracy_watch"
                )
            ],
            iconName: "theatermask.and.paintbrush.fill",
            accentColor: "stampRed"
        )
        game.queueDynamicEvent(event)

        let logEntry = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .purge,
            summary: "A conspiracy case against \(faction.name) has been assembled and entered into the security files, naming \(framed.map(\.name).joined(separator: ", "))."
        )
        logEntry.importance = 8
        logEntry.game = game
        game.events.append(logEntry)
    }

    /// Per-turn scandal roll: a past fabrication can surface. Archives leak,
    /// clerks defect, couriers talk — manufactured conspiracies are the kind
    /// of paper that outlives its author.
    private func processFabricationExposure(for game: Game) {
        guard let record = fabricationRecord(for: game),
              game.turnNumber >= record.turn + BalanceConfig.fabricationExposureGraceTurns else { return }

        var rng = game.rng
        defer { game.rng = rng }
        guard Int.random(in: 1...100, using: &rng) <= BalanceConfig.fabricationExposureChance else { return }
        // P2: a §3.6 insider leak or foreign hack while the marker exists triggers this at once.

        game.variables["fabricated_conspiracy"] = nil
        game.applyStat("standing", change: BalanceConfig.fabricationExposedStandingPenalty)
        game.applyStat("eliteLoyalty", change: BalanceConfig.fabricationExposedEliteLoyaltyPenalty)
        game.applyStat("popularSupport", change: BalanceConfig.fabricationExposedPopularSupportPenalty)
        ControlHooks.shockCredibility(-BalanceConfig.secPlotExposeCredibility,
                                      reason: "fabrication:\(record.factionId ?? record.factionName)", game: game)
        // P3: addTrueRumor("fabrication:<factionId>", severity 4). P5: the loss doubles for A Foreign Hand.

        let flag = "fabrication_exposed_turn_\(game.turnNumber)"
        if !game.flags.contains(flag) {
            game.flags.append(flag)
        }

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .crisis,
            summary: "Documents smuggled out of the archives prove the '\(record.factionName) conspiracy' was manufactured in the Chairman's office. \(record.framedNames.joined(separator: ", ")) — named, broken, and innocent. The whole apparatus now knows what the Chairman's signature is worth."
        )
        event.importance = 9
        event.game = game
        game.events.append(event)
    }

    // MARK: - Hold the Passport (§10.2.3)

    private static let holdsKey = "security_passport_holds"
    /// §3.3's periphery program zone: its officials' families are periphery.
    private static let peripheryRegionId = "zone_7"

    /// Every hold, active and ended, in the order they were placed.
    func passportHolds(for game: Game) -> [PassportHold] {
        guard let raw = game.variables[Self.holdsKey],
              let data = raw.data(using: .utf8),
              let holds = try? JSONDecoder().decode([PassportHold].self, from: data) else {
            return []
        }
        return holds
    }

    private func savePassportHolds(_ holds: [PassportHold], for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(holds),
           let string = String(data: data, encoding: .utf8) {
            game.variables[Self.holdsKey] = string
        }
    }

    /// Whether an official's exit papers are held now.
    func isPassportHeld(_ character: GameCharacter, game: Game) -> Bool {
        passportHolds(for: game).contains { $0.isActive && $0.targetId == character.id.uuidString }
    }

    private func applyPassportHold(on target: GameCharacter, game: Game) {
        var holds = passportHolds(for: game)
        let key = target.id.uuidString

        // A repeat within the window is remembered twice.
        let repeated = holds.contains { hold in
            hold.targetId == key && hold.endedTurn.map { game.turnNumber - $0 < BalanceConfig.secHoldRepeatWindow } == true
        }

        // A corrupt Border Guard commander sells exit permits: the hold leaks.
        let commander = NomenklaturaService.shared.holder(of: SecurityAction.OperatorPost.borderGuard, in: game)
        let leaked = (commander?.personalityCorrupt ?? 0) > BalanceConfig.secHoldLeakCorruption
        let scale = leaked ? 2 : 1

        holds.append(PassportHold(targetId: key, heldTurn: game.turnNumber, leaked: leaked, endedTurn: nil))
        savePassportHolds(holds, for: game)
        game.variables["flight_held_\(key)"] = String(game.turnNumber)

        target.disposition = max(-100, target.disposition + BalanceConfig.secHoldDisposition / scale)
        target.grudgeLevel = max(-100, target.grudgeLevel + BalanceConfig.secHoldGrudge / scale)

        // The family's grievance: the official's home segment (urbanMiddle, or
        // periphery for the Border Zone's holder), in his region if he has one.
        let regionId = postId(heldBy: target, game: game).flatMap { postId in
            NomenklaturaCatalog.posts.first(where: { $0.id == postId })?.regionId
        }
        let homeSegment: SegmentId = regionId == Self.peripheryRegionId ? .periphery : .urbanMiddle
        ControlHooks.enqueueSocietyImpulse(
            SocietyImpulse.on(homeSegment, kind: .grievanceShock, regionId: regionId,
                              intensity: BalanceConfig.secHoldGrievanceIntensity * (repeated ? 2 : 1),
                              visible: false, source: "hold_passport"),
            game: game
        )
        if repeated {
            game.setIntVariable("elite_resentment", min(100, game.intVariable("elite_resentment") + BalanceConfig.secHoldRepeatResentment))
        }
        // P5: §6.3's flight roll × secHoldFlightFactor reads flight_held_<uuid>; §6.6's abroad_family_pressure
        // runs at +secHoldFamilyPressureBonus; a periphery official's exiled kin write varesh_abroad_hold_passport
        // through JudgmentLedger; the relative's citizen file reaches the Desk (P7).
        // P2: secHoldUpkeep/turn on §3.8's Active-orders line (R5); Data Administration bias +2 on him.
        // NPCLifeEventsService.checkDefection skips a held official (isPassportHeld).

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .purge,
            summary: leaked
                ? "\(target.name)'s exit papers are held. The Guard's commander has already sold the official a way around it; the family knows that too."
                : "\(target.name)'s exit papers are held, \"for safekeeping,\" and the family's accounts abroad are flagged. The official stays."
        )
        event.importance = 6
        event.game = game
        game.events.append(event)
    }

    /// Holds end with their officials: a death, a removal or an exile closes
    /// the record, which stays on the books for the repeat rule.
    private func processPassportHolds(for game: Game) {
        var holds = passportHolds(for: game)
        var changed = false
        for index in holds.indices where holds[index].isActive {
            let target = game.character(withId: holds[index].targetId)
            if target == nil || target?.isAlive == false || (target?.isActive == false && target?.isDetained == false) {
                holds[index].endedTurn = game.turnNumber
                game.variables["flight_held_\(holds[index].targetId)"] = nil
                changed = true
            }
        }
        if changed { savePassportHolds(holds, for: game) }
    }

    // MARK: - The Self-Account (§10.2.3)

    /// The resolution of the Self-Account at its fourth turn. Success cuts the
    /// Chair's reliance and leverage and his men's corruption; failure feeds
    /// him and costs you standing. Both frighten the board and bring the
    /// over-arrests (the fear and stability are in the effect profiles).
    private func resolveSelfAccount(succeeded: Bool, game: Game) {
        let service = NomenklaturaService.shared
        let chair = service.holder(of: SecurityAction.OperatorPost.chair, in: game)
        let minister = service.holder(of: SecurityAction.OperatorPost.publicSecurity, in: game)
        let repeated = game.variables[Self.rectifyRepeatKey] == "1"

        if succeeded {
            let cut = repeated ? BalanceConfig.secRectifyRelianceCut / 2 : BalanceConfig.secRectifyRelianceCut
            ControlHooks.addReliance(postId: SecurityAction.OperatorPost.chair, amount: -cut, game: game)
            ControlHooks.addLeverageMod(postId: SecurityAction.OperatorPost.chair, amount: -BalanceConfig.secRectifyLeverageMod, game: game)
            chair?.personalityCorrupt = max(0, (chair?.personalityCorrupt ?? 0) - BalanceConfig.secRectifyCorruptionCut)
            minister?.personalityCorrupt = max(0, (minister?.personalityCorrupt ?? 0) - BalanceConfig.secRectifyCorruptionCut)
        } else {
            ControlHooks.addReliance(postId: SecurityAction.OperatorPost.chair, amount: BalanceConfig.secRectifyFailureReliance, game: game)
            chair?.disposition = max(-100, (chair?.disposition ?? 0) + BalanceConfig.secRectifyFailureDisposition)
        }
        // P2: surveillance_state.overArrestUntilTurn = turn + secRectifyOverArrestTurns (×secRectifyOverArrest,
        // doubled on a repeat), read by §3.4's wrongful rate and reaching §2 as wrongfulDetention (R4).
        // P4a: each of its 4 turns opens cases through openCommissionInvestigation on the top held
        // coercion-post findings in files_cdc (ties by castOrder), under §5.9's case cap and partisanship.
    }

    // MARK: - Accidents

    private static let accidentsKey = "security_accidents"

    func accidentRecords(for game: Game) -> [AccidentRecord] {
        guard let raw = game.variables[Self.accidentsKey],
              let data = raw.data(using: .utf8),
              let records = try? JSONDecoder().decode([AccidentRecord].self, from: data) else {
            return []
        }
        return records
    }

    private func saveAccidentRecords(_ records: [AccidentRecord], for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(records),
           let string = String(data: data, encoding: .utf8) {
            game.variables[Self.accidentsKey] = string
        }
    }

    // MARK: - Storage Helpers

    func getSecurityCooldowns(for game: Game) -> SecurityCooldownTracker {
        guard let data = game.variables["security_cooldowns"],
              let jsonData = data.data(using: .utf8),
              let tracker = try? JSONDecoder().decode(SecurityCooldownTracker.self, from: jsonData) else {
            return SecurityCooldownTracker()
        }
        return tracker
    }

    private func saveSecurityCooldowns(_ tracker: SecurityCooldownTracker, for game: Game) {
        if let data = try? JSONEncoder().encode(tracker),
           let string = String(data: data, encoding: .utf8) {
            game.variables["security_cooldowns"] = string
        }
    }

    func getPendingActions(for game: Game) -> [SecurityActionRecord] {
        guard let data = game.variables["security_pending_actions"],
              let jsonData = data.data(using: .utf8),
              let records = try? JSONDecoder().decode([SecurityActionRecord].self, from: jsonData) else {
            return []
        }
        return records
    }

    private func savePendingActions(_ records: [SecurityActionRecord], for game: Game) {
        if let data = try? JSONEncoder().encode(records),
           let string = String(data: data, encoding: .utf8) {
            game.variables["security_pending_actions"] = string
        }
    }

    func getActiveDetentions(for game: Game) -> [ShuangguiDetention] {
        let raw = game.variables["active_detentions"] ?? game.variables["security_active_detentions"]
        guard let data = raw,
              let jsonData = data.data(using: .utf8),
              let detentions = try? JSONDecoder().decode([ShuangguiDetention].self, from: jsonData) else {
            return []
        }
        return detentions
    }

    private func saveActiveDetentions(_ detentions: [ShuangguiDetention], for game: Game) {
        if let data = try? JSONEncoder().encode(detentions),
           let string = String(data: data, encoding: .utf8) {
            game.variables["active_detentions"] = string
        }
    }

    private func gatherEvidence(against character: GameCharacter, amount: Int, game: Game) {
        let key = "evidence_\(character.id.uuidString)"
        let current = Int(game.variables[key] ?? "0") ?? 0
        game.variables[key] = String(min(100, current + amount))
    }

    // MARK: - Treasury (R5)

    private static let statCarryKey = "security_stat_carry"

    private func statCarry(for game: Game) -> StatCarry {
        guard let raw = game.variables[Self.statCarryKey],
              let data = raw.data(using: .utf8),
              let carry = try? JSONDecoder().decode(StatCarry.self, from: data) else {
            return StatCarry()
        }
        return carry
    }

    private func saveStatCarry(_ carry: StatCarry, for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(carry),
           let string = String(data: data, encoding: .utf8) {
            game.variables[Self.statCarryKey] = string
        }
    }

    /// A one-off treasury charge; fractions accumulate in the bureau's carry
    /// and land as whole points (StatCarry).
    private func chargeTreasury(_ amount: Double, game: Game) {
        guard amount > 0 else { return }
        var carry = statCarry(for: game)
        game.applyCarried(-amount, to: "treasury", carry: &carry)
        saveStatCarry(carry, for: game)
    }
}

// MARK: - The Committee route (R21)

extension SecurityActionService {
    private static let committeeIntensifiedPrefix = "security_committee_intensified:"

    /// Put a committee-flagged action to the Standing Committee instead of
    /// acting now at the bypass cost. The item's id is
    /// `lever:security.<actionId>:<target|none>:<turn>`; the cooldown starts
    /// when it is queued, and it executes with no toll if it passes. Returns
    /// false when the action cannot be queued (not flagged, no committee, or
    /// refused by validation).
    @discardableResult
    func putToCommittee(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        intensified: Bool = false,
        for game: Game
    ) -> Bool {
        guard let committee = game.standingCommittee else { return false }
        let faction = action.targetType == .faction ? (targetFaction ?? defaultFactionTarget(game: game)) : targetFaction
        let validation = validate(action, targetCharacter: targetCharacter, targetFaction: faction,
                                  for: game, viaDecree: false, intensified: intensified, route: .direct)
        guard validation.canExecute else { return false }
        // The vote is offered wherever Act now would charge the bypass cost:
        // the model's flag, or a target above `requiresApprovalAbove`.
        guard action.requiresCommitteeApproval || validation.requiresApproval else { return false }

        let target: DirectiveTarget?
        if let faction { target = .faction(faction.factionId) }
        else if let targetCharacter { target = .character(targetCharacter.id) }
        else { target = nil }
        guard let leverId = LeverAgendaId.make(bureau: .securityServices, actionId: action.id, target: target, turn: game.turnNumber) else {
            return false
        }

        let subject = faction?.name ?? targetCharacter?.name
        var item = CommitteeAgendaItem(
            title: subject.map { "\(action.name): \($0)" } ?? action.name,
            description: action.description,
            category: .security,
            priority: .important,
            sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = leverId
        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda
        if intensified, action.hasIntensifiedVariant {
            game.variables[Self.committeeIntensifiedPrefix + leverId] = "1"
        }

        var cooldowns = getSecurityCooldowns(for: game)
        cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
        saveSecurityCooldowns(cooldowns, for: game)
        game.recordBureauUse(.securityServices)

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .decision,
            summary: "\(item.title) has been put to the Standing Committee."
        )
        event.importance = 5
        event.game = game
        game.events.append(event)
        return true
    }

    /// The character and faction a lever id's target key names.
    private func targets(forKey key: String?, action: SecurityAction, game: Game) -> (GameCharacter?, GameFaction?) {
        guard let key else { return (nil, nil) }
        switch action.targetType {
        case .faction:
            return (nil, game.factions.first { $0.factionId == key })
        case .character:
            return (game.characters.first { $0.id.uuidString == key }, nil)
        default:
            return (nil, nil)
        }
    }
}

// MARK: - BureauActionOwner (§10.1)

extension SecurityActionService: BureauActionOwner {
    var bureau: ExpandedCareerTrack { .securityServices }

    /// The character and faction a directive target names, for this bureau.
    private func resolveTargets(_ target: DirectiveTarget?, game: Game) -> (GameCharacter?, GameFaction?) {
        switch target {
        case .character(let id)?, .cadre(let id)?:
            return (game.characters.first { $0.id == id }, nil)
        case .faction(let factionId)?:
            return (nil, game.factions.first { $0.factionId == factionId })
        default:
            return (nil, nil)
        }
    }

    func availability(of actionId: String, target: DirectiveTarget?, game: Game) -> LockReason? {
        if actionId == SecurityAction.Press.id {
            guard case .detention(let id)? = target,
                  let detention = getActiveDetentions(for: game).first(where: { $0.id == id }) else {
                return .other("Press the Case needs a live hold")
            }
            return pressAvailability(detention, game: game).map { .other($0) }
        }
        guard let action = SecurityAction.action(withId: actionId) else { return .other("Unknown action") }
        let (character, faction) = resolveTargets(target, game: game)
        let validation = validateAction(action, targetCharacter: character, targetFaction: faction, for: game)
        if validation.canExecute { return nil }
        let cooldowns = getSecurityCooldowns(for: game)
        if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            return .cooldownActive(turnsRemaining: cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber))
        }
        return .other(validation.reason ?? "Unavailable")
    }

    /// The projected effects of a success, with no RNG: the stat deltas of
    /// the success profile, the evidence and fear as estimates, and the
    /// reliance the operator gains.
    func preview(_ actionId: String, target: DirectiveTarget?, game: Game) -> LeverPreview {
        var preview = LeverPreview()
        if actionId == SecurityAction.Press.id {
            preview.estimateDeltas["evidence"] = Double(BalanceConfig.secPressEvidence)
            preview.estimateDeltas["confession"] = Double(BalanceConfig.secPressConfession)
            preview.leverageDeltas[SecurityAction.OperatorPost.secretary] = BalanceConfig.secPressReliance
            return preview
        }
        guard let action = SecurityAction.action(withId: actionId) else { return preview }
        let effects = action.successEffects
        func put(_ key: String, _ value: Int) { if value != 0 { preview.statDeltas[key] = value } }
        put("standing", effects.standingChange)
        put("network", effects.networkChange)
        put("stability", effects.stabilityChange)
        put("popularSupport", effects.popularSupportChange)
        put("internationalStanding", effects.internationalStandingChange)
        if effects.eliteLoyaltyChange < 0 { put("eliteLoyalty", effects.eliteLoyaltyChange) }
        if effects.eliteLoyaltyChange > 0 { preview.estimateDeltas["boardFear"] = Double(effects.eliteLoyaltyChange) }
        if effects.evidenceGathered > 0 { preview.estimateDeltas["evidence"] = Double(effects.evidenceGathered) }
        if action.treasuryCost > 0 { preview.estimateDeltas["treasury"] = -action.treasuryCost }
        if action.id == "hold_passport" {
            preview.estimateDeltas["targetDisposition"] = Double(BalanceConfig.secHoldDisposition)
        }

        let (character, _) = resolveTargets(target, game: game)
        let operatorResolution = resolveOperator(for: action, targetCharacter: character, game: game)
        if let postId = operatorResolution.postId, action.operatorReliance > 0, Self.relianceKeys.contains(postId) {
            preview.leverageDeltas[postId] = action.operatorReliance
        }
        return preview
    }

    /// The four costs of each tool (§10.2.2, §10.2.3), and what overuse does.
    func fourCosts(for actionId: String) -> FourCosts? {
        switch actionId {
        case "conduct_surveillance":
            return FourCosts(
                fiscal: "0.5 treasury a trail",
                informational: "A trail shows only what the subject does under watch; it misses the meetings kept off the grid",
                agent: "The Data Administration's reliance +1; the keeper against you halves the yield",
                backlash: "A paranoid target notices",
                overused: "Every trail you pull is another file the keeper holds on how you work"
            )
        case "launch_formal_investigation":
            return FourCosts(
                fiscal: "The case team",
                informational: "A false finding reads as a real one",
                agent: "The Discipline Secretary's reliance +3 per case; under self-policing the Chair runs cases on their own men",
                backlash: "Board fear on success; the exposure of a failure attaches to your office",
                overused: "Rule by cases concentrates leverage in the office that keeps them"
            )
        case "recruit_informant":
            return FourCosts(
                fiscal: "1 treasury, then 0.3 a turn per live source",
                informational: "One report in five is invented, and a source hears only what the principal says aloud",
                agent: "A hostile or incompetent General Office director burns sources",
                backlash: "Each burn tells the board the General Secretary spies on it",
                overused: "Three sources burn between them most years; rule by moles compounds the board's fear and resentment"
            )
        case "order_shuanggui":
            return FourCosts(
                fiscal: "1 treasury (the facility)",
                informational: "A coerced confession poisons later digests",
                agent: "The Discipline Secretary's reliance +3; the operator's stance sets the odds",
                backlash: "Board fear; the hold is a rumor anchor; the wrongly held become martyrs",
                overused: "Every case ends in a confession, so the board learns that Special Measures always produce one"
            )
        case "recommend_prosecution":
            return FourCosts(
                fiscal: "1 treasury (the court)",
                informational: "A public confession first poisons every later digest the defendant touches",
                agent: "The Discipline Secretary's leverage",
                backlash: "Visible repression on the urban middle class; a resisted confession makes a martyr",
                overused: "Trials that always convict stop proving anything"
            )
        case "plant_evidence":
            return FourCosts(
                fiscal: "1 treasury",
                informational: "The forged chain misleads your own analysts: a false finding reads as real",
                agent: "The keeper knows which files you forged (your file deepens); the keeper's reliance +1",
                backlash: "Exposure on a breach: standing, the patron's grudge, credibility",
                overused: "Forgeries accumulate as markers that any leak can light"
            )
        case "hold_passport":
            return FourCosts(
                fiscal: "0.5 treasury, then 0.1 a turn (the watchers)",
                informational: "The official routes decisions and money through proxies abroad; their assessment reads cleaner than it is",
                agent: "A corrupt Border Guard commander sells exit permits, so the hold leaks",
                backlash: "The family's grievance; the diaspora if a relative is already abroad",
                overused: "Holding the board's exits turns every official into a hostage who wants out"
            )
        case "launch_anti_corruption_campaign":
            return FourCosts(
                fiscal: "The inspection teams, 2 a turn for five quarters",
                informational: "False findings prosecuted as real; the campaign's cases cannot tell them apart",
                agent: "The Discipline Secretary's reliance +4 and their leverage from every case",
                backlash: "Visible repression on the urban middle class; partisanship against one patron's clients",
                overused: "A faction under one purge at a time; the board learns the Commission is a weapon"
            )
        case "order_vertical_inspection":
            return FourCosts(
                fiscal: "6 treasury",
                informational: "A governor reprimanded or protected after an inspection hides harder later",
                agent: "The Discipline Secretary's reliance +3",
                backlash: "Every other first secretary takes it as the center trusting no one",
                overused: "The regions learn to pad for the team, not the quarter"
            )
        case "rectify_the_organs":
            return FourCosts(
                fiscal: "3 treasury and a slower funnel for a year",
                informational: "Processing capacity falls while it runs; the backlog and the noise grow",
                agent: "You cut one guardian by feeding the third: the Discipline Secretary's reliance +6; the Chair's and the Minister's dispositions fall",
                backlash: "Board fear, stability, and the organs' answer: more arrests for two years",
                overused: "A second within four years halves the cut and doubles the over-arrests; the patron mirror walks toward the loss"
            )
        case "execute_without_trial":
            return FourCosts(
                fiscal: "1 treasury",
                informational: "A lost source: the victim's network goes dark for a year",
                agent: "The Chair's reliance +6; your file deepens",
                backlash: "Every layer you build is a witness; when it surfaces, credibility, the patron's grudge and the record",
                overused: "History's Judgment keeps the entry whether it surfaces or not"
            )
        case "fabricate_conspiracy":
            return FourCosts(
                fiscal: "2 treasury",
                informational: "A plot built on noise trains the Loom's plot detection on noise",
                agent: "The Director's cooperation: with you +10, against you −20 and your file deepens; the Director's reliance +1",
                backlash: "A breach exposes it: standing, the board, credibility; a foreign sponsor raises the alarm abroad",
                overused: "One failure discharges the corruption inquiry at once"
            )
        case SecurityAction.Press.id:
            return FourCosts(
                fiscal: "0.5 treasury",
                informational: "Coerced chains name the uninvolved, and the record cannot tell",
                agent: "The Discipline Secretary's reliance +1",
                backlash: "Standing abroad under Full Pressure; false findings make martyrs",
                overused: "Every case ends in a confession, so the board learns that Special Measures always produce one"
            )
        default:
            return nil
        }
    }

    /// A Committee-flagged action that was put to the vote (R21). A pass
    /// re-validates and executes with no bypass toll; a rejection or a
    /// failed check lapses the item, and the DP is not refunded.
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard let leverId = item.relatedLeverId,
              let parsed = LeverAgendaId.parse(leverId),
              parsed.bureau == .securityServices,
              let action = SecurityAction.action(withId: parsed.actionId) else { return }

        let intensifiedKey = Self.committeeIntensifiedPrefix + leverId
        let intensified = game.variables[intensifiedKey] == "1"
        game.variables[intensifiedKey] = nil

        let (character, faction) = targets(forKey: parsed.targetKey, action: action, game: game)
        let subject = faction?.name ?? character?.name

        func lapse(_ why: String) {
            let event = GameEvent(
                turnNumber: game.turnNumber,
                eventType: .decision,
                summary: "\(action.name)\(subject.map { " (\($0))" } ?? ""): \(why)"
            )
            event.importance = 5
            event.game = game
            game.events.append(event)
        }

        guard passed else {
            lapse("the Standing Committee declined it.")
            return
        }
        // The Committee voted on a named target; if it is gone the item lapses
        // rather than running against a target the Committee never saw.
        if parsed.targetKey != nil, character == nil, faction == nil {
            lapse("approved, but its target is no longer on the board.")
            return
        }
        guard let context = game.modelContext else {
            lapse("the order lapsed before it could be carried out.")
            return
        }

        let result = perform(action, targetCharacter: character, targetFaction: faction,
                             for: game, modelContext: context, viaDecree: false, intensified: intensified, route: .committeeApproved)
        guard result.tookEffect else {
            lapse("approved, but it lapsed: \(result.description.lowercased())")
            return
        }
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .decision,
            summary: "The Standing Committee approved \(action.name.lowercased())\(subject.map { " against \($0)" } ?? ""). \(result.description)"
        )
        event.importance = 6
        event.game = game
        game.events.append(event)
    }
}

// MARK: - Game Extension

extension Game {
    /// Get character by ID string
    func character(withId id: String) -> GameCharacter? {
        return characters.first { $0.id.uuidString == id }
    }
}

// MARK: - GameCharacter Extension

extension GameCharacter {
    /// Whether character is currently detained
    var isDetained: Bool {
        get { currentStatus == .detained }
        set {
            if newValue {
                status = CharacterStatus.detained.rawValue
            } else if currentStatus == .detained {
                status = CharacterStatus.active.rawValue
            }
        }
    }
}
