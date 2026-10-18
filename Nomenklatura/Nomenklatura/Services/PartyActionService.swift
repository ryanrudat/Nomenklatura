//
//  PartyActionService.swift
//  Nomenklatura
//
//  Executes Party Apparatus actions (design §10.3): the plenum, Dissolve a
//  Faction, Common Cause Work, the Snap Check and the Vet, plus the two
//  propaganda actions that leave in P3. One gate prices every surface
//  (`chargeAndValidate`); the directive point itself is spent only by
//  TurnCoordinator.executeDirective (ruling R17). No NPC runs a Party action
//  (R18). Until their owners land, the Vet (P4a) and Common Cause (P1, until
//  `society_state` exists) are locked in `validateAction` rather than
//  executing only their costs; the Snap Check runs an interim scan (P4a).
//

import Foundation
import SwiftData

// MARK: - Party Action Service

/// Main service for the Party Apparatus bureau
final class PartyActionService: BureauActionOwner {
    static let shared = PartyActionService()

    let bureau: ExpandedCareerTrack = .partyApparatus

    static let plenumActionId = PartyAction.plenumId
    /// `game.variables` key: the turn a carried report's Committee mandate runs to.
    static let plenumMandateKey = "plenum_mandate_until"
    /// `game.variables` key: the consultative councils Common Cause has seated.
    static let commonCauseKey = "party_common_cause"
    /// The post whose holder runs the Discipline Commission (the third guardian).
    static let disciplinePostId = "party_control"
    /// The post whose holder compiles the Cadre Review and runs a dissolution.
    static let organizationPostId = "org_department"

    private init() {
        BureauActionRegistry.register(self)
    }

    // MARK: - Validation

    /// Whether a party action can be signed now with this target. Pure: it
    /// charges nothing. The gate that charges is `chargeAndValidate`.
    /// `plenumMotion` is the motion a plenum would put; a kind the plenum
    /// cannot move is refused here, before any charge.
    func validateAction(
        _ action: PartyAction,
        target: DirectiveTarget? = nil,
        plenumMotion: PlenumMotion? = nil,
        for game: Game
    ) -> ActionValidationResult {
        // Cooldown first (one key shared by the portal and the directive card).
        let cooldowns = getPartyCooldowns(for: game)
        if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            let remaining = cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
            return ActionValidationResult(
                canExecute: false,
                reason: "On cooldown (\(remaining) turns remaining)",
                requiresApproval: action.requiresCommitteeApproval,
                treasuryCost: action.treasuryCost
            )
        }

        // A plenum is a count of the Central Committee; with no board it is
        // refused, and so is a motion that is not the General Secretary's to
        // move (the no-confidence and heir counts have their own paths).
        if action.id == Self.plenumActionId {
            if NomenklaturaService.shared.board(in: game) == nil {
                return refusal("The Central Committee is not seated", action: action)
            }
            if let motion = plenumMotion, !Self.plenumCanMove(motion) {
                return refusal("That motion is not the General Secretary's to move", action: action)
            }
        }

        // P4a: §10.3.2 vet_cadre_appraisals — the Vet acts on §5.8's compiler bias through
        // SocialCreditService.vetNextReview(game:). Until that lands, the action is locked
        // rather than executing only its backlash; it stays in allActions so the card
        // count holds. Delete this gate with the P4a hook.
        if action.id == PartyAction.vetAppraisalsId {
            return refusal("The Cadre Review is not yet compiled", action: action)
        }

        // P1: §10.3.2 common_cause_work — the councils act on society through §2's
        // cofront: timed term and consultation impulse. Until society_state exists
        // (8.1.1) the seams are no-ops and the action would only cost the player, so
        // it is locked; the gate lifts by itself when SocietyService writes its state.
        if action.id == PartyAction.commonCauseId, game.variables["society_state"] == nil {
            return refusal("No consultative councils are chartered yet", action: action)
        }

        // One campaign at a time (the nationwide campaign leaves in P3, which frees Dissolve).
        if action.successEffects.initiatesCampaign, !getActiveCampaigns(for: game).isEmpty {
            return refusal("A campaign is already in progress", action: action)
        }

        // Faction-scale purges and the Snap Check respect the one-purge lock
        // (R20). An explicit target that a purge holds is refused; a nil target
        // auto-picks the most hostile faction that no purge holds.
        if action.targetType == .faction {
            if case .faction(let factionId)? = target,
               let lock = factionCampaignLock(factionId: factionId, game: game) {
                return refusal("\(factionName(factionId, game: game)) is already under \(lock)", action: action)
            }
            guard resolvedFactionId(target, game: game) != nil else {
                let anyRival = mostHostileFactionId(in: game) != nil
                return refusal(anyRival ? "Every rival faction is already under a purge"
                                        : "There is no rival faction to move against", action: action)
            }
        }

        // Common Cause seats at most two councils and has no periphery channel.
        if action.targetType == .segment {
            guard let segment = resolvedSegment(target, game: game) else {
                return refusal("Every Common Cause channel is already seated", action: action)
            }
            if segment == .periphery {
                return refusal("No Common Cause channel reaches the periphery", action: action)
            }
            let councils = commonCauseLedger(for: game)
            let active = councils.values.filter(\.active).count
            if councils[segment.rawValue]?.active != true, active >= BalanceConfig.partyCommonCauseMaxActive {
                return refusal("\(BalanceConfig.partyCommonCauseMaxActive) councils already sit", action: action)
            }
        }

        // One-off treasury: refused when short (10.1 rule 3).
        if action.treasuryCost > 0, game.treasury < action.treasuryCost {
            return refusal("Treasury short (\(action.treasuryCost) needed)", action: action)
        }

        return ActionValidationResult(
            canExecute: true,
            successChance: calculateSuccessChance(action, target: target, for: game),
            requiresApproval: action.requiresCommitteeApproval,
            treasuryCost: action.treasuryCost
        )
    }

    /// The one gate every surface meets (R17, §10.3.3): the cooldown, then the
    /// one-off treasury, which is refused when short and charged here, at
    /// signing, before any roll. It charges nothing for a refused action and
    /// spends no directive point itself.
    @discardableResult
    func chargeAndValidate(
        _ action: PartyAction,
        target: DirectiveTarget? = nil,
        plenumMotion: PlenumMotion? = nil,
        game: Game
    ) -> ActionValidationResult {
        let validation = validateAction(action, target: target, plenumMotion: plenumMotion, for: game)
        guard validation.canExecute else { return validation }
        if action.treasuryCost > 0 {
            game.applyStat("treasury", change: -action.treasuryCost)
        }
        return validation
    }

    /// The motion kinds a General Secretary can put to a plenum. The
    /// no-confidence and heir counts are convened by their own services.
    static func plenumCanMove(_ motion: PlenumMotion) -> Bool {
        motion.kind != .noConfidence && motion.kind != .confirmHeir
    }

    private func refusal(_ reason: String, action: PartyAction) -> ActionValidationResult {
        ActionValidationResult(
            canExecute: false,
            reason: reason,
            requiresApproval: action.requiresCommitteeApproval,
            treasuryCost: action.treasuryCost
        )
    }

    // MARK: - Success Chance Calculation

    /// The chance a rolled party action succeeds: the one number the portal
    /// shows, the campaign stores and the roll uses. The Position-8 bonus is
    /// folded into each base (§10.1 rule 5) and the bureau chief's competence
    /// is applied inside, before the 5–95 clamp. No-roll actions return 100.
    func calculateSuccessChance(
        _ action: PartyAction,
        target: DirectiveTarget? = nil,
        for game: Game
    ) -> Int {
        guard action.rollsDice else { return 100 }
        var chance = action.baseSuccessChance

        // Network bonus: Up to +10% based on network stat (party connections are critical)
        chance += min(10, game.network / 10)

        // Standing bonus: Up to +8% based on standing (political capital)
        chance += min(8, game.standing / 12)

        // Elite loyalty affects party actions
        if game.eliteLoyalty > 60 {
            chance += 5
        } else if game.eliteLoyalty < 30 {
            chance -= 10
        }

        // Stability affects campaigns
        if action.successEffects.initiatesCampaign {
            if game.stability > 60 {
                chance += 5  // Easier to maintain discipline in stable times
            } else if game.stability < 30 {
                chance += 10  // Crisis makes radical measures more acceptable
            }
        }

        // Risk level modifier
        chance += action.riskLevel.successModifier

        // The Organization Department runs a dissolution: −15 when its head
        // belongs to the target faction or is against you.
        if action.id == PartyAction.dissolveFactionId,
           let factionId = resolvedFactionId(target, game: game),
           organizationHeadResists(factionId: factionId, game: game) {
            chance -= BalanceConfig.partyDissolveHostileOrgPenalty
        }

        // The bureau chief's competence scales the chance, inside the clamp.
        let chiefModifier = bureauChief(for: ExpandedCareerTrack.partyApparatus.rawValue, in: game)?.competenceSuccessModifier ?? 1.0
        chance = Int((Double(chance) * chiefModifier).rounded())

        // Clamp to reasonable range
        return max(5, min(95, chance))
    }

    private func organizationHeadResists(factionId: String, game: Game) -> Bool {
        guard let head = NomenklaturaService.shared.holder(of: Self.organizationPostId, in: game) else { return false }
        if head.factionId == factionId { return true }
        return isAgainstYou(head, game: game)
    }

    /// A holder whose Central Committee stance is against you (≤ 45).
    private func isAgainstYou(_ character: GameCharacter, game: Game) -> Bool {
        let board = NomenklaturaService.shared
        guard let seated = board.board(in: game) else { return false }
        return board.stance(forScore: board.stanceScore(of: character, board: seated, game: game)) == .against
    }

    // MARK: - Action Execution

    /// Result of executing an action
    struct ExecutionResult {
        let succeeded: Bool
        let roll: Int
        let successChance: Int
        let description: String
        let effects: PartyEffects
        let campaignStarted: PartyCampaign?
        /// Validated and executed (R17): a failed roll or a no-roll action
        /// included; false on a refusal. The directive point is spent on this.
        let tookEffect: Bool
        /// The Standing Committee item queued under Put to the Committee (R21).
        var queuedItemId: String? = nil

        static func refused(_ reason: String) -> ExecutionResult {
            ExecutionResult(succeeded: false, roll: 0, successChance: 0, description: reason,
                            effects: PartyEffects(), campaignStarted: nil, tookEffect: false)
        }
    }

    /// Execute a party action now ("Act now": a Committee-flagged action pays
    /// the bypass cost). `target` is the faction or segment; nil auto-picks.
    /// `plenumMotion` is the motion put to a plenum; without one the plenum
    /// takes the motion a portal draft carries, else the default motion.
    /// Spends no directive point: the caller does (R17).
    func executeAction(
        _ action: PartyAction,
        target: DirectiveTarget? = nil,
        plenumMotion: PlenumMotion? = nil,
        for game: Game,
        modelContext: ModelContext
    ) -> ExecutionResult {
        // A portal draft keeps the motion picked on its sheet (§10.3.2); the
        // directive card passes none, so the draft is read here.
        let motion = action.id == Self.plenumActionId
            ? (plenumMotion ?? pendingPlenumMotion(in: game))
            : nil
        let validation = chargeAndValidate(action, target: target, plenumMotion: motion, game: game)
        guard validation.canExecute else {
            return .refused(validation.reason ?? "Action cannot be executed")
        }

        // Unilateral execution of a committee-flagged action has a political price.
        if validation.requiresApproval {
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

        let result: ExecutionResult
        switch action.id {
        case Self.plenumActionId:
            result = resolvePlenum(action, motion: motion, for: game)
        case PartyAction.commonCauseId:
            let segment = resolvedSegment(target, game: game) ?? .urbanMiddle
            result = resolveCommonCause(segment: segment, successChance: validation.successChance, for: game)
        case PartyAction.snapCheckId:
            let factionId = resolvedFactionId(target, game: game) ?? ""
            result = runSnapCheck(factionId: factionId, successChance: validation.successChance, for: game)
        case PartyAction.vetAppraisalsId:
            result = resolveVet(successChance: validation.successChance, for: game)
        default:
            if action.executionTurns > 1 && action.successEffects.initiatesCampaign {
                let factionId = action.targetType == .faction ? resolvedFactionId(target, game: game) : nil
                result = initiateCampaign(action, targetFactionId: factionId, successChance: validation.successChance, for: game)
            } else {
                result = resolveAction(action, successChance: validation.successChance, for: game, modelContext: modelContext)
            }
        }

        if result.tookEffect {
            startCooldown(action, for: game)
        }
        return result
    }

    /// Start the cooldown from `turn` (default: now). Never shortens one that
    /// is already running further out.
    private func startCooldown(_ action: PartyAction, from turn: Int? = nil, for game: Game) {
        var cooldowns = getPartyCooldowns(for: game)
        let availableTurn = (turn ?? game.turnNumber) + action.cooldownTurns
        if (cooldowns.cooldowns[action.id] ?? 0) >= availableTurn { return }
        cooldowns.setCooldown(actionId: action.id, availableTurn: availableTurn)
        savePartyCooldowns(cooldowns, for: game)
    }

    /// Lift a running cooldown (a carried vote that could not launch).
    private func clearCooldown(_ action: PartyAction, for game: Game) {
        var cooldowns = getPartyCooldowns(for: game)
        guard cooldowns.cooldowns.removeValue(forKey: action.id) != nil else { return }
        savePartyCooldowns(cooldowns, for: game)
    }

    // MARK: - Put to the Committee (R21)

    /// Queue a Committee-flagged action for the next Standing Committee
    /// meeting instead of acting now. The item is `lever:party.<id>:<target>:<turn>`;
    /// `resolveAgendaItem` launches the action with no toll if it passes. The
    /// cooldown starts when queued (R21); the treasury is charged when it
    /// passes. The caller spends the directive point. The plenum offers no
    /// Committee path: it is the Standing Committee overruled.
    func queueForCommittee(
        _ action: PartyAction,
        target: DirectiveTarget? = nil,
        game: Game
    ) -> ExecutionResult {
        guard action.requiresCommitteeApproval, action.id != Self.plenumActionId else {
            return .refused("\(action.name) is not put to the Committee")
        }
        let validation = validateAction(action, target: target, for: game)
        guard validation.canExecute else {
            return .refused(validation.reason ?? "Action cannot be queued")
        }
        guard let committee = game.standingCommittee else {
            return .refused("No Standing Committee is seated")
        }
        let resolvedTarget: DirectiveTarget? = action.targetType == .faction
            ? resolvedFactionId(target, game: game).map { DirectiveTarget.faction($0) }
            : target
        guard let leverId = LeverAgendaId.make(bureau: bureau, actionId: action.id, target: resolvedTarget, turn: game.turnNumber) else {
            return .refused("Action cannot be queued")
        }

        var title = action.name
        if case .faction(let factionId)? = resolvedTarget {
            title += ": \(factionName(factionId, game: game))"
        }
        var item = CommitteeAgendaItem(
            title: title,
            description: action.detailedDescription,
            category: .personnel,
            priority: .important,
            sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = leverId
        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda

        startCooldown(action, for: game)

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: validation.successChance,
            description: "\(title) is put to the Standing Committee. It launches only if the Committee carries it.",
            effects: PartyEffects(),
            campaignStarted: nil,
            tookEffect: true,
            queuedItemId: item.id
        )
    }

    /// A `lever:party.…` agenda item has been voted on (R21). A carried
    /// dissolution launches at once with no bypass cost; the treasury is
    /// charged now and the campaign is refused when it is short.
    ///
    /// The cooldown runs from the turn the item was queued (R21). The portal's
    /// `queueForCommittee` sets it then; `TurnCoordinator.putToCommittee`
    /// leaves it to this method, so it is set here from the lever id's turn
    /// whichever way the item came. A carried item that can no longer launch
    /// lifts the cooldown: the player won the vote and may bring it back.
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard let parsed = LeverAgendaId.parse(item.relatedLeverId ?? item.id),
              parsed.bureau == bureau,
              let action = PartyAction.action(withId: parsed.actionId) else { return }
        guard passed else {
            startCooldown(action, from: parsed.turn, for: game)
            logEvent("The Standing Committee declines \(item.title).", game: game, kind: "party_committee", importance: 5)
            return
        }

        switch action.id {
        case PartyAction.dissolveFactionId:
            guard let factionId = parsed.targetKey ?? mostHostileFactionId(in: game, unlocked: true) else {
                clearCooldown(action, for: game)
                logEvent("\(item.title) carried, but there is no rival faction left to move against.", game: game, kind: "party_committee", importance: 5)
                return
            }
            if let lock = factionCampaignLock(factionId: factionId, game: game) {
                clearCooldown(action, for: game)
                logEvent("\(item.title) carried, but \(factionName(factionId, game: game)) is already under \(lock).", game: game, kind: "party_committee", importance: 5)
                return
            }
            guard getActiveCampaigns(for: game).isEmpty else {
                clearCooldown(action, for: game)
                logEvent("\(item.title) carried, but a campaign is already in progress.", game: game, kind: "party_committee", importance: 5)
                return
            }
            guard game.treasury >= action.treasuryCost else {
                clearCooldown(action, for: game)
                logEvent("\(item.title) carried, but the treasury cannot pay for it.", game: game, kind: "party_committee", importance: 5)
                return
            }
            game.applyStat("treasury", change: -action.treasuryCost)
            let chance = calculateSuccessChance(action, target: .faction(factionId), for: game)
            let result = initiateCampaign(action, targetFactionId: factionId, successChance: chance, for: game)
            startCooldown(action, from: parsed.turn, for: game)
            logEvent("The Standing Committee carries \(item.title). \(result.description)", game: game, kind: "party_committee", importance: 6)
        default:
            // The plenum has no Committee path; nothing else is Committee-flagged.
            break
        }
    }

    // MARK: - Campaigns (Dissolve a Faction; the nationwide campaign until P3)

    /// Initiate a multi-turn campaign. The caller sets the cooldown.
    private func initiateCampaign(
        _ action: PartyAction,
        targetFactionId: String?,
        successChance: Int,
        for game: Game
    ) -> ExecutionResult {
        let campaign = PartyCampaign(
            id: UUID(),
            actionId: action.id,
            name: action.name,
            description: action.detailedDescription,
            organ: action.organ,
            targetDepartment: nil,
            targetFactionId: targetFactionId,
            initiatedTurn: game.turnNumber,
            completionTurn: game.turnNumber + action.executionTurns,
            successChance: successChance,
            phase: .preparation,
            progress: 0
        )

        var campaigns = getActiveCampaigns(for: game)
        campaigns.append(campaign)
        saveActiveCampaigns(campaigns, for: game)

        var initiationDescription = "\(action.name) campaign initiated. Will complete in \(action.executionTurns) turn(s)."
        if let factionId = targetFactionId {
            initiationDescription = "\(action.name) campaign initiated against \(factionName(factionId, game: game)). Will complete in \(action.executionTurns) turn(s)."
        }

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: initiationDescription,
            effects: PartyEffects(),
            campaignStarted: campaign,
            tookEffect: true
        )
    }

    // MARK: - The Plenum

    /// Convene a Central Committee Plenum: a real vote on a motion, decided by
    /// the count, never a roll. The flat stat path is gone; `validateAction`
    /// refuses the plenum when no board is seated. A carried report buys a
    /// four-turn Committee mandate (`plenum_mandate_until`), not stats.
    private func resolvePlenum(_ action: PartyAction, motion: PlenumMotion?, for game: Game) -> ExecutionResult {
        let board = NomenklaturaService.shared
        guard let motion = motion ?? board.defaultMotion(game: game),
              let projected = board.projectedVotes(on: motion, game: game),
              let result = board.convenePlenum(motion: motion, game: game) else {
            // Validation checked the board; refund the delegates' journey.
            game.applyStat("treasury", change: action.treasuryCost)
            return .refused("The Central Committee is not seated")
        }

        if motion.kind == .endorseReport && result.sustained {
            game.setIntVariable(Self.plenumMandateKey, game.turnNumber + BalanceConfig.partyPlenumMandateTurns)
        }

        return ExecutionResult(
            succeeded: result.sustained,
            roll: result.withYou,
            successChance: projected,
            description: result.narrative,
            effects: PartyEffects(),
            campaignStarted: nil,
            tookEffect: true
        )
    }

    /// Whether a carried report's mandate is live this turn (read by the
    /// Standing Committee's vote on items you sponsor).
    func isPlenumMandateLive(in game: Game) -> Bool {
        game.intVariable(Self.plenumMandateKey) > game.turnNumber
    }

    /// The motion a portal draft of the plenum carries (`DirectiveDraft.variantId`
    /// is the `PlenumMotion.id` picked on the sheet), if it is still on offer.
    /// The latest draft wins; nil when no draft names a motion. The directive
    /// card passes no motion, so `executeAction` and `preview` read this.
    func pendingPlenumMotion(in game: Game) -> PlenumMotion? {
        let drafts = DirectiveDraftStore.drafts(in: game)
        guard let motionId = drafts.last(where: {
            $0.bureau == bureau && $0.actionId == Self.plenumActionId && $0.variantId != nil
        })?.variantId else { return nil }
        return NomenklaturaService.shared.availableMotions(game: game).first { $0.id == motionId }
    }

    // MARK: - Common Cause Work

    /// The consultative councils a segment's leaders sit on.
    struct CommonCauseCouncil: Codable, Equatable {
        var startedTurn: Int
        var untilTurn: Int
        /// The `coordinationSignal` that lands when the council lapses.
        var lapseSignal: Double
        var active: Bool
    }

    /// Seat a segment's own leaders on consultative councils (§10.3.2). No
    /// roll. Writes society only through its owner's channels: a timed term
    /// (org down, expressed up for 8 turns) and a `consultation` impulse.
    private func resolveCommonCause(segment: SegmentId, successChance: Int, for game: Game) -> ExecutionResult {
        let holder = commonCauseChannelHolder(for: segment, game: game)
        let efficacy = commonCauseEfficacy(for: segment, game: game)

        var ledger = commonCauseLedger(for: game)
        let repeated = ledger[segment.rawValue].map {
            $0.startedTurn + BalanceConfig.partyCommonCauseRepeatWindow > game.turnNumber
        } ?? false
        let impulseScale = repeated ? 0.5 : 1.0
        let lapseSignal = BalanceConfig.partyCommonCauseLapseSignal * (repeated ? 2 : 1)

        // The timed term: a repeat on the same source refreshes rather than stacks (R15).
        var delta = SocietyTermDelta.zero
        delta.org = BalanceConfig.partyCommonCauseOrg * efficacy
        delta.expressed = BalanceConfig.partyCommonCauseExpressed
        ControlHooks.setSocietyTimedTerm(
            SocietyTimedTerm(source: "cofront:\(segment.rawValue)",
                             segments: [segment.rawValue: delta],
                             untilTurn: game.turnNumber + BalanceConfig.partyCommonCauseTurns),
            game: game
        )
        ControlHooks.enqueueSocietyImpulse(
            .on(segment, kind: .consultation,
                intensity: BalanceConfig.partyCommonCauseConsultation * efficacy * impulseScale,
                visible: true, source: PartyAction.commonCauseId),
            game: game
        )
        ControlHooks.shockCredibility(BalanceConfig.partyCommonCauseCredibility * (repeated ? 2 : 1),
                                      reason: "bought voices", game: game)

        // The channel holder's clients run the councils: his faction gains power.
        if let brokerFactionId = holder?.factionId,
           let brokerFaction = game.factions.first(where: { $0.factionId == brokerFactionId }) {
            brokerFaction.power = min(100, brokerFaction.power + BalanceConfig.partyCommonCauseBrokerPower)
        }
        // Buying the chambers of commerce costs the Revolution's unions.
        if segment == .entrepreneurs,
           let oldGuard = game.factions.first(where: { $0.factionId == "old_guard" }) {
            oldGuard.playerStanding = max(0, oldGuard.playerStanding - 1)
        }
        // §10.3.2 common_cause_work — "Common Cause stipends" (0.3 a turn per
        // council, ×1.5 under a corrupt holder) are a line of
        // `SocietyService.upkeepBreakdown` (the Society share of the Stability
        // Maintenance bill, R5); no second line belongs in processEconomy.

        ledger[segment.rawValue] = CommonCauseCouncil(
            startedTurn: game.turnNumber,
            untilTurn: game.turnNumber + BalanceConfig.partyCommonCauseTurns,
            lapseSignal: lapseSignal,
            active: true
        )
        saveCommonCauseLedger(ledger, for: game)

        var description = "The Common Cause Department seats \(Self.commonCauseChannelName(segment)) for \(BalanceConfig.partyCommonCauseTurns) turns"
        if let holder {
            description += ", run through \(holder.name)."
        } else {
            description += "; the channel's post is vacant, so the councils are thin."
        }
        if repeated {
            description += " The members have sat before: the councils buy less, and will teach more when they lapse."
        }

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: description,
            effects: PartyEffects(),
            campaignStarted: nil,
            tookEffect: true
        )
    }

    /// Efficacy e of a channel (§4.11's `campaignEfficacy` form): 0.7 + C/167
    /// of the holder, 0.6 when the post is vacant, ×0.7 when the holder is against you.
    func commonCauseEfficacy(for segment: SegmentId, game: Game) -> Double {
        guard let holder = commonCauseChannelHolder(for: segment, game: game) else {
            return BalanceConfig.partyCommonCauseVacantEfficacy
        }
        var efficacy = 0.7 + Double(holder.personalityCompetent) / 167
        if isAgainstYou(holder, game: game) {
            efficacy *= BalanceConfig.partyCommonCauseHostileFactor
        }
        return efficacy
    }

    func commonCauseChannelHolder(for segment: SegmentId, game: Game) -> GameCharacter? {
        guard let postId = BalanceConfig.partyCommonCauseChannels[segment.rawValue] else { return nil }
        return NomenklaturaService.shared.holder(of: postId, in: game)
    }

    /// The councils a segment's leaders are seated on.
    static func commonCauseChannelName(_ segment: SegmentId) -> String {
        switch segment {
        case .urbanMiddle: return "the homeowner and professional councils"
        case .workers: return "the Federation of Labour's courier and platform branches"
        case .rural: return "the village and cooperative councils"
        case .youth: return "the campus and fan-community councils"
        case .entrepreneurs: return "the chambers of commerce"
        case .retirees: return "the pensioners' and veterans' associations"
        case .periphery: return "no council"
        }
    }

    /// Segments Common Cause can reach (no periphery channel).
    static var commonCauseSegments: [SegmentId] {
        SegmentId.allCases.filter { BalanceConfig.partyCommonCauseChannels[$0.rawValue] != nil }
    }

    /// Councils that have lapsed this turn send their `coordinationSignal`:
    /// the members learned to organize through them. Runs in
    /// GameEngine.processBureauOperations beside `advanceCampaigns`.
    /// Returns the display names of the segments whose councils lapsed.
    @discardableResult
    func advanceCommonCause(game: Game) -> [String] {
        var ledger = commonCauseLedger(for: game)
        guard !ledger.isEmpty else { return [] }
        var lapsed: [String] = []
        let resolvingTurn = game.turnNumber + 1

        for key in ledger.keys.sorted() {
            guard var council = ledger[key], council.active, resolvingTurn >= council.untilTurn else { continue }
            council.active = false
            ledger[key] = council
            guard let segment = SegmentId(rawValue: key) else { continue }
            ControlHooks.enqueueSocietyImpulse(
                .on(segment, kind: .coordinationSignal, intensity: council.lapseSignal,
                    visible: true, source: "common_cause_lapse"),
                game: game
            )
            lapsed.append(segment.displayName)
            logEvent("The Common Cause councils for \(segment.displayName.lowercased()) have lapsed; their members keep the habit of meeting.",
                     game: game, kind: "party_common_cause", importance: 6)
        }

        // Lapsed entries stay only as long as the repeat window reads them.
        ledger = ledger.filter { $0.value.active || $0.value.startedTurn + BalanceConfig.partyCommonCauseRepeatWindow > game.turnNumber }
        saveCommonCauseLedger(ledger, for: game)
        return lapsed
    }

    // MARK: - Order a Snap Check

    /// The Discipline Commission checks one faction's office-holders now, out
    /// of cycle. Owns its draws. Returns `succeeded: true` whenever it ran,
    /// findings or none.
    private func runSnapCheck(factionId: String, successChance: Int, for game: Game) -> ExecutionResult {
        let board = NomenklaturaService.shared
        let order = board.castOrder(game)
        let holders = game.characters
            .filter { $0.isAlive && $0.isActive && $0.factionId == factionId && board.holdsWorkingPost($0, in: game) }
            .sorted { (order[$0.id] ?? Int.max) < (order[$1.id] ?? Int.max) }

        // P4a: §10.3.2 discipline_snap_check — SocialCreditService.runDigest(holders:detectionBonus:
        // detectionMultiplier:game:using:) replaces this scan; findings then go to files_cdc
        // through SecurityActionService.addEvidence and arrive as a digest document.
        // Interim: one draw per holder in cast order (the digest's draw shape); a holder
        // at or over the corruption threshold is found on a roll under his corruption,
        // and the first finding without an open case opens one.
        // The draws are written back before any other service runs (Game.rng's
        // house pattern), so a seam owner's own draw can never be clobbered.
        let pipeline = ProsecutionPipelineService.shared
        var findings: [GameCharacter] = []
        var rng = game.rng
        for holder in holders {
            let roll = Int.random(in: 1...100, using: &rng)
            if holder.personalityCorrupt >= BalanceConfig.disciplineInspectionCorruptThreshold,
               roll <= holder.personalityCorrupt,
               !pipeline.hasActive(for: holder.id, in: game) {
                findings.append(holder)
            }
        }
        game.rng = rng

        if let first = findings.first {
            pipeline.initiate(kind: .bureauDirective, target: first, in: game)
            pipeline.updateStage(for: first.id, stage: .investigation,
                                 evidenceLevel: BalanceConfig.disciplineInspectionEvidenceLevel, in: game)
        }

        // The four costs: reliance on the Secretary, the chill on every holder,
        // and the faction's durable resentment.
        ControlHooks.addReliance(postId: Self.disciplinePostId, amount: BalanceConfig.partySnapReliance, game: game)
        board.applyRepressionFear(intensity: BalanceConfig.partySnapFear, game: game)
        if let faction = game.factions.first(where: { $0.factionId == factionId }) {
            faction.playerStanding = max(0, faction.playerStanding - BalanceConfig.partySnapFactionStanding)
        }

        let name = factionName(factionId, game: game)
        var description = "The Discipline Commission's team checked \(name)'s \(holders.count) office-holder\(holders.count == 1 ? "" : "s") against the property and vehicle registries."
        if let first = findings.first {
            description += " A file is opened on \(first.name)"
            if findings.count > 1 {
                description += ", and \(findings.count - 1) further finding\(findings.count == 2 ? "" : "s") are held for the digest"
            }
            description += "."
        } else {
            description += " The declarations hold up; nothing is held."
        }

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: description,
            effects: PartyEffects(),
            campaignStarted: nil,
            tookEffect: true
        )
    }

    // MARK: - Vet the Appraisals

    /// The General Office vets the next Cadre Review. No roll. The strip of the
    /// compiler's bias is §5.8's; the Organization Department's resentment is ours.
    private func resolveVet(successChance: Int, for game: Game) -> ExecutionResult {
        // P4a: §10.3.2 vet_cadre_appraisals — SocialCreditService.vetNextReview(game:) strips
        // f = min(1, 0.4 + C/125) of cadreCompilerBias from the next review and withholds the
        // Department's appraisals of unposted cadres for partyVetWithheldTurns.
        var description = "The General Office will vet the Organization Department's adjustments out of the next Cadre Review."
        if let head = NomenklaturaService.shared.holder(of: Self.organizationPostId, in: game) {
            let hostile = isAgainstYou(head, game: game)
            let dispositionHit = hostile ? BalanceConfig.partyVetHeadDispositionHostile : BalanceConfig.partyVetHeadDisposition
            head.disposition = max(-100, head.disposition + dispositionHit)
            head.grudgeLevel = max(-100, head.grudgeLevel + BalanceConfig.partyVetHeadGrudge)
            if let factionId = head.factionId,
               let faction = game.factions.first(where: { $0.factionId == factionId }) {
                faction.playerStanding = max(0, faction.playerStanding - BalanceConfig.partyVetFactionStanding)
            }
            description += " \(head.name) takes the vetting as the insult it is."
        } else {
            description += " The Department's post is vacant; the appraisals come in unsigned."
        }

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: description,
            effects: PartyEffects(),
            campaignStarted: nil,
            tookEffect: true
        )
    }

    // MARK: - Rolled Actions (the propaganda actions until P3)

    /// Resolve a rolled action at once. The chance already carries the chief's
    /// competence, so the shown, stored and rolled chances are one number.
    private func resolveAction(
        _ action: PartyAction,
        successChance: Int,
        for game: Game,
        modelContext: ModelContext
    ) -> ExecutionResult {
        var rng = game.rng
        let roll = Int.random(in: 1...100, using: &rng)
        game.rng = rng
        let succeeded = roll <= successChance

        let effects = succeeded ? action.successEffects : action.failureEffects
        applyEffects(effects, for: game)

        return ExecutionResult(
            succeeded: succeeded,
            roll: roll,
            successChance: successChance,
            description: resultDescription(action: action, succeeded: succeeded, effects: effects),
            effects: effects,
            campaignStarted: nil,
            tookEffect: true
        )
    }

    // MARK: - Effect Application

    /// Apply party effects to game state
    private func applyEffects(_ effects: PartyEffects, for game: Game) {
        if effects.eliteLoyaltyChange != 0 {
            game.applyStat("eliteLoyalty", change: effects.eliteLoyaltyChange)
        }
        if effects.stabilityChange != 0 {
            game.applyStat("stability", change: effects.stabilityChange)
        }
        if effects.popularSupportChange != 0 {
            game.applyStat("popularSupport", change: effects.popularSupportChange)
        }
        if effects.standingChange != 0 {
            game.applyStat("standing", change: effects.standingChange)
        }
        if effects.networkChange != 0 {
            game.applyStat("network", change: effects.networkChange)
        }
        if effects.patronFavorChange != 0 {
            game.applyStat("patronFavor", change: effects.patronFavorChange)
        }
    }

    // MARK: - Targets

    /// Most hostile faction toward the player (lowest playerStanding, stable
    /// tie-break by factionId), excluding the player's own faction. With
    /// `unlocked`, factions a faction-scale purge holds (R20) are skipped.
    /// Fallback target when the caller supplies no faction for a
    /// faction-targeted action.
    func mostHostileFactionId(in game: Game, unlocked: Bool = false) -> String? {
        game.factions
            .filter { $0.factionId != game.playerFactionId }
            .filter { !unlocked || factionCampaignLock(factionId: $0.factionId, game: game) == nil }
            .min(by: { ($0.playerStanding, $0.factionId) < ($1.playerStanding, $1.factionId) })?
            .factionId
    }

    /// The caller's faction, else the most hostile faction no purge holds: a
    /// locked most-hostile faction must not hide the action from every other.
    private func resolvedFactionId(_ target: DirectiveTarget?, game: Game) -> String? {
        if case .faction(let factionId)? = target { return factionId }
        return mostHostileFactionId(in: game, unlocked: true)
    }

    /// The segment Common Cause acts on: the caller's, or the first channel
    /// that is not already seated, in `SegmentId` order.
    private func resolvedSegment(_ target: DirectiveTarget?, game: Game) -> SegmentId? {
        if case .segment(let segment)? = target { return segment }
        // P1: §10.3.3 — auto-pick the segment with the highest organization
        // estimate (SocietyService.estimate), ties in SegmentId order.
        let councils = commonCauseLedger(for: game)
        return Self.commonCauseSegments.first { councils[$0.rawValue]?.active != true }
            ?? Self.commonCauseSegments.first
    }

    private func factionName(_ factionId: String, game: Game) -> String {
        game.factions.first(where: { $0.factionId == factionId })?.name ?? "The targeted faction"
    }

    /// The faction-scale purge that holds a faction, or nil (R20). Reads the
    /// running dissolution here.
    /// P4a: R20 — SocialCreditService.factionCampaignLock(factionId:game:) also reads §5.9's
    /// Discipline Campaign (Game.activeAntiCorruptionCampaign) and 10.5's Clean Ranks.
    func factionCampaignLock(factionId: String, game: Game) -> String? {
        if getActiveCampaigns(for: game).contains(where: { $0.actionId == PartyAction.dissolveFactionId && $0.targetFactionId == factionId }) {
            return "a dissolution"
        }
        return nil
    }

    // MARK: - Dissolve a Faction: the roster consequences

    /// Resolve the roster consequences of a successful `purge_faction` campaign.
    /// Deterministic (no rng): the scapegoat is the member with the largest
    /// held finding, otherwise the worst disposition, with ties by cast order;
    /// every member takes disposition/grudge hits that feed straight into
    /// ConspiracyService's aggrieved-recruit pool; the faction record loses
    /// power and standing toward the player; the board feels the fear and the
    /// cadres' families see a political case.
    ///
    /// - Returns: a narrative summary to append to the campaign-completion
    ///   description, or nil if no faction/members could be resolved.
    private func resolveFactionPurge(factionId: String?, for game: Game) -> String? {
        guard let purgedFactionId = factionId ?? mostHostileFactionId(in: game) else { return nil }

        let members = game.characters.filter { $0.isAlive && $0.factionId == purgedFactionId }
        guard !members.isEmpty else { return nil }

        // Every member learns what a purge means. (grudgeLevel: -100..100,
        // NEGATIVE = grudge — these hits push members toward ConspiracyService's
        // aggrieved thresholds.)
        for member in members {
            member.disposition = max(-100, member.disposition - BalanceConfig.purgeFactionMemberDispositionHit)
            member.grudgeLevel = max(-100, member.grudgeLevel - BalanceConfig.purgeFactionMemberGrudgeHit)
        }
        // P4a: §10.3.2 — SocialCreditService.warn(characterIds:turns: partyDissolveWarnedTurns, game:):
        // the members' findChance runs ×0.5 while they are warned.

        // The faction itself is weakened and permanently embittered.
        let factionName: String
        if let faction = game.factions.first(where: { $0.factionId == purgedFactionId }) {
            faction.power = max(0, faction.power - BalanceConfig.purgeFactionPowerHit)
            faction.playerStanding = max(0, faction.playerStanding - BalanceConfig.purgeFactionStandingHit)
            factionName = faction.name
        } else {
            factionName = "The targeted faction"
        }

        let purgeFlag = "faction_purged_\(purgedFactionId)_turn_\(game.turnNumber)"
        if !game.flags.contains(purgeFlag) {
            game.flags.append(purgeFlag)
        }

        // The board feels it, and the cadres' families see it (one impulse per campaign).
        let board = NomenklaturaService.shared
        board.applyRepressionFear(intensity: BalanceConfig.partyDissolveFear, game: game)
        ControlHooks.enqueueSocietyImpulse(
            .on(.urbanMiddle, kind: .visibleRepression, intensity: BalanceConfig.partyDissolveFamilyRepression,
                visible: true, source: PartyAction.dissolveFactionId),
            game: game
        )
        ControlHooks.addReliance(postId: Self.disciplinePostId, amount: BalanceConfig.partyDissolveReliance, game: game)

        // The scapegoat: the largest held finding, then the worst disposition,
        // then cast order (never a UUID).
        // P4a: §10.3.2 — rank by the held Crosscheck finding (files_cdc) first.
        let order = board.castOrder(game)
        let pipeline = ProsecutionPipelineService.shared
        let candidates = members.filter { !pipeline.hasActive(for: $0.id, in: game) }
        guard let scapegoat = candidates.min(by: {
            ($0.disposition, order[$0.id] ?? Int.max) < ($1.disposition, order[$1.id] ?? Int.max)
        }) else {
            return "\(factionName) has been broken: \(members.count) cadres marked, though every member already faces prosecution."
        }
        // P4a: §10.3.2 — SecurityActionService.openCommissionInvestigation(target: scapegoat,
        // initialEvidence: max(purgeFactionEvidenceLevel, finding), reliance: 0, game:) replaces the bare initiate.
        pipeline.initiate(kind: .bureauDirective, target: scapegoat, in: game)
        pipeline.updateStage(for: scapegoat.id, stage: .investigation, evidenceLevel: BalanceConfig.purgeFactionEvidenceLevel, in: game)
        // A scapegoat with no finding is a visibly political case.
        ControlHooks.shockCredibility(BalanceConfig.partyDissolvePoliticalCredibility, reason: "political case", game: game)

        return "\(factionName) has been broken: \(scapegoat.name) is under formal investigation and \(members.count) cadres have been marked."
    }

    // MARK: - Result Description

    private func resultDescription(action: PartyAction, succeeded: Bool, effects: PartyEffects) -> String {
        let organName = action.organ.displayName
        if succeeded {
            var desc = "\(action.name) completed successfully through the \(organName)."
            if effects.initiatesCampaign {
                desc += " An ideological campaign has begun."
            }
            if effects.standingChange > 0 {
                desc += " Your political standing has improved."
            }
            return desc
        } else {
            var desc = "\(action.name) failed."
            if action.organ == .propagandaDept {
                desc += " The propaganda effort did not achieve desired results."
            }
            if effects.standingChange < 0 {
                desc += " Your political standing has suffered."
            }
            return desc
        }
    }

    // MARK: - Campaign Management

    /// Advance all active campaigns by one turn
    func advanceCampaigns(for game: Game, modelContext: ModelContext) -> [PartyCampaignCompletionEvent] {
        var campaigns = getActiveCampaigns(for: game)
        var completionEvents: [PartyCampaignCompletionEvent] = []
        let resolvingTurn = game.turnNumber + 1

        for i in campaigns.indices {
            campaigns[i].progress += 1

            // Update phase based on progress
            let totalTurns = campaigns[i].completionTurn - campaigns[i].initiatedTurn
            let progressPercent = Double(campaigns[i].progress) / Double(totalTurns)

            if progressPercent >= 0.75 {
                campaigns[i].phase = .implementation
            } else if progressPercent >= 0.5 {
                campaigns[i].phase = .mobilization
            } else if progressPercent >= 0.25 {
                campaigns[i].phase = .preparation
            }

            // Check for completion
            if resolvingTurn >= campaigns[i].completionTurn {
                let event = completeCampaign(&campaigns[i], for: game, modelContext: modelContext)
                completionEvents.append(event)
            }
        }

        // Remove completed campaigns
        campaigns.removeAll { resolvingTurn >= $0.completionTurn }
        saveActiveCampaigns(campaigns, for: game)

        return completionEvents
    }

    /// Complete a campaign and determine outcome
    private func completeCampaign(
        _ campaign: inout PartyCampaign,
        for game: Game,
        modelContext: ModelContext
    ) -> PartyCampaignCompletionEvent {
        // Roll for success against the stored chance (the chief is already in
        // it). The draw is written back at once, before the roster hooks and
        // the seams run, so none of their own draws is clobbered.
        var rng = game.rng
        let roll = Int.random(in: 1...100, using: &rng)
        game.rng = rng
        let succeeded = roll <= campaign.successChance

        // Get the original action
        guard let action = PartyAction.action(withId: campaign.actionId) else {
            return PartyCampaignCompletionEvent(
                campaignId: campaign.id,
                campaignName: campaign.name,
                succeeded: false,
                description: "Campaign data corrupted",
                effects: PartyEffects()
            )
        }

        let effects = succeeded ? action.successEffects : action.failureEffects
        applyEffects(effects, for: game)

        campaign.phase = succeeded ? .concluded : .failed

        var description = succeeded
            ? "\(campaign.name) campaign completed successfully! Party discipline strengthened across \(campaign.organ.displayName)."
            : "\(campaign.name) campaign failed to achieve objectives. Political work has been undermined."

        // A successful dissolution has real roster consequences — the scapegoat
        // enters the prosecution pipeline, every member takes disposition/grudge
        // hits (conspiracy fuel), and the faction itself is weakened.
        if succeeded && campaign.actionId == PartyAction.dissolveFactionId,
           let purgeSummary = resolveFactionPurge(factionId: campaign.targetFactionId, for: game) {
            description += " " + purgeSummary
        }

        let event = PartyCampaignCompletionEvent(
            campaignId: campaign.id,
            campaignName: campaign.name,
            succeeded: succeeded,
            description: description,
            effects: effects
        )
        recordCampaignOutcome(event, campaign: campaign, game: game)
        return event
    }

    /// The outcome reaches the player: a GameEvent and a Journal entry with a
    /// toast, as `recordPlenum` does for the plenum.
    private func recordCampaignOutcome(_ event: PartyCampaignCompletionEvent, campaign: PartyCampaign, game: Game) {
        let isDissolution = campaign.actionId == PartyAction.dissolveFactionId
        logEvent(event.description, game: game, kind: isDissolution ? "party_dissolution" : "party_campaign",
                 importance: isDissolution ? 8 : 6, eventType: isDissolution ? .purge : .personalAction)
        JournalService.shared.addEntry(
            to: game,
            category: .plotDevelopment,
            title: event.succeeded ? "\(campaign.name): Concluded" : "\(campaign.name): Failed",
            content: event.description,
            relatedFactionId: campaign.targetFactionId,
            importance: isDissolution ? 8 : 6,
            showToast: true
        )
    }

    private func logEvent(_ summary: String, game: Game, kind: String, importance: Int, eventType: EventType = .personalAction) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: eventType, summary: summary)
        event.importance = importance
        event.details = ["kind": kind, "bureau": bureau.rawValue]
        event.game = game
        game.events.append(event)
    }

    // MARK: - BureauActionOwner (the lever contract)

    func availability(of actionId: String, target: DirectiveTarget?, game: Game) -> LockReason? {
        guard let action = PartyAction.action(withId: actionId) else { return .other("Unknown party action") }
        let validation = validateAction(action, target: target, for: game)
        if validation.canExecute { return nil }
        let cooldowns = getPartyCooldowns(for: game)
        if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            return .cooldownActive(turnsRemaining: cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber))
        }
        return .other(validation.reason ?? "Unavailable")
    }

    /// The projected effects, with no RNG. Estimates are the regime's reading,
    /// never the truth.
    func preview(_ actionId: String, target: DirectiveTarget?, game: Game) -> LeverPreview {
        guard let action = PartyAction.action(withId: actionId) else { return LeverPreview() }
        var preview = LeverPreview()
        let board = NomenklaturaService.shared

        switch action.id {
        case Self.plenumActionId:
            // The motion a portal draft carries, else the card's default motion.
            if let motion = pendingPlenumMotion(in: game) ?? board.defaultMotion(game: game) {
                if let projected = board.projectedVotes(on: motion, game: game) {
                    preview.estimateDeltas["plenum.projectedVotes"] = Double(projected)
                }
                if let carry = board.carryChance(on: motion, game: game) {
                    preview.estimateDeltas["plenum.carryChance"] = Double(carry)
                }
                if motion.kind == .endorseReport {
                    preview.statDeltas["eliteLoyalty"] = BalanceConfig.plenumReportEliteGain
                }
            }

        case PartyAction.commonCauseId:
            if let segment = resolvedSegment(target, game: game) {
                let efficacy = commonCauseEfficacy(for: segment, game: game)
                preview.estimateDeltas["society.\(segment.rawValue).organization"] = BalanceConfig.partyCommonCauseOrg * efficacy
                preview.estimateDeltas["society.\(segment.rawValue).expressed"] = BalanceConfig.partyCommonCauseExpressed
                preview.estimateDeltas["credibility"] = BalanceConfig.partyCommonCauseCredibility
                if let brokerFactionId = commonCauseChannelHolder(for: segment, game: game)?.factionId {
                    preview.leverageDeltas["faction.\(brokerFactionId).power"] = Double(BalanceConfig.partyCommonCauseBrokerPower)
                }
            }

        case PartyAction.snapCheckId:
            preview.leverageDeltas["reliance.\(Self.disciplinePostId)"] = BalanceConfig.partySnapReliance
            if let factionId = resolvedFactionId(target, game: game) {
                preview.estimateDeltas["faction.\(factionId).playerStanding"] = -Double(BalanceConfig.partySnapFactionStanding)
            }

        case PartyAction.vetAppraisalsId:
            if let head = board.holder(of: Self.organizationPostId, in: game) {
                let hostile = isAgainstYou(head, game: game)
                preview.estimateDeltas["character.\(Self.organizationPostId).disposition"] =
                    Double(hostile ? BalanceConfig.partyVetHeadDispositionHostile : BalanceConfig.partyVetHeadDisposition)
            }

        default:
            let effects = action.successEffects
            if effects.eliteLoyaltyChange != 0 { preview.statDeltas["eliteLoyalty"] = effects.eliteLoyaltyChange }
            if effects.stabilityChange != 0 { preview.statDeltas["stability"] = effects.stabilityChange }
            if effects.popularSupportChange != 0 { preview.statDeltas["popularSupport"] = effects.popularSupportChange }
            if effects.standingChange != 0 { preview.statDeltas["standing"] = effects.standingChange }
            preview.estimateDeltas["successChance"] = Double(calculateSuccessChance(action, target: target, for: game))
            if action.id == PartyAction.dissolveFactionId {
                preview.leverageDeltas["reliance.\(Self.disciplinePostId)"] = BalanceConfig.partyDissolveReliance
                preview.estimateDeltas["credibility"] = BalanceConfig.partyDissolvePoliticalCredibility
            }
        }
        return preview
    }

    func fourCosts(for actionId: String) -> FourCosts? {
        PartyAction.action(withId: actionId)?.fourCosts
    }

    // MARK: - Persistence Helpers

    /// Get party action cooldowns from game state
    func getPartyCooldowns(for game: Game) -> PartyCooldowns {
        guard let data = game.variables["party_cooldowns"],
              let jsonData = data.data(using: .utf8),
              let cooldowns = try? JSONDecoder().decode(PartyCooldowns.self, from: jsonData) else {
            return PartyCooldowns()
        }
        return cooldowns
    }

    /// Save party action cooldowns to game state
    func savePartyCooldowns(_ cooldowns: PartyCooldowns, for game: Game) {
        if let data = try? JSONEncoder().encode(cooldowns),
           let string = String(data: data, encoding: .utf8) {
            game.variables["party_cooldowns"] = string
        }
    }

    /// Get active party campaigns from game state
    func getActiveCampaigns(for game: Game) -> [PartyCampaign] {
        guard let data = game.variables["party_campaigns"],
              let jsonData = data.data(using: .utf8),
              let campaigns = try? JSONDecoder().decode([PartyCampaign].self, from: jsonData) else {
            return []
        }
        return campaigns
    }

    /// Save active party campaigns to game state
    func saveActiveCampaigns(_ campaigns: [PartyCampaign], for game: Game) {
        if let data = try? JSONEncoder().encode(campaigns),
           let string = String(data: data, encoding: .utf8) {
            game.variables["party_campaigns"] = string
        }
    }

    /// The consultative councils Common Cause has seated, by segment raw value.
    func commonCauseLedger(for game: Game) -> [String: CommonCauseCouncil] {
        guard let data = game.variables[Self.commonCauseKey],
              let jsonData = data.data(using: .utf8),
              let ledger = try? JSONDecoder().decode([String: CommonCauseCouncil].self, from: jsonData) else {
            return [:]
        }
        return ledger
    }

    private func saveCommonCauseLedger(_ ledger: [String: CommonCauseCouncil], for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(ledger),
           let string = String(data: data, encoding: .utf8) {
            game.variables[Self.commonCauseKey] = string
        }
    }
}

// MARK: - Supporting Types

/// Active party campaign state
struct PartyCampaign: Codable, Identifiable {
    let id: UUID
    let actionId: String
    let name: String
    let description: String
    let organ: PartyOrgan
    let targetDepartment: String?
    /// Faction locked in at initiation for faction-targeted campaigns
    /// (purge_faction). Optional so pre-existing saved campaigns decode as nil.
    var targetFactionId: String? = nil
    let initiatedTurn: Int
    let completionTurn: Int
    let successChance: Int
    var phase: PartyCampaignPhase
    var progress: Int
}

/// Phase of a party campaign
enum PartyCampaignPhase: String, Codable {
    case preparation        // Initial mobilization
    case mobilization       // Study sessions begin
    case implementation     // Active enforcement
    case concluded          // Successfully completed
    case failed             // Campaign failed
}

/// Event from completing a party campaign
struct PartyCampaignCompletionEvent {
    let campaignId: UUID
    let campaignName: String
    let succeeded: Bool
    let description: String
    let effects: PartyEffects
}
