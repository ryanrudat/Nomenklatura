//
//  StateMinistryActionService.swift
//  Nomenklatura
//
//  Service for executing State Ministry actions: the Council of Ministers'
//  projects, audits, budgets and campaigns (design §10.7). It is the bureau's
//  `BureauActionOwner` (§10.1): one price, one availability, one preview per
//  action, with every target a `DirectiveTarget`.
//

import Foundation
import SwiftData

// MARK: - State Ministry Action Service

/// Main service for State Ministry operations
final class StateMinistryActionService: BureauActionOwner, DirectiveTargetOptions {
    static let shared = StateMinistryActionService()

    private init() {
        // Registered on first access of `shared`. GameEngine touches the
        // service every turn (advanceProjects) and the directive phase on
        // every build of its cards; a cold start that resolves a persisted
        // `lever:ministry.…` item before either needs the bootstrap to touch
        // the six services once (docs/plans/lanes/p0-ministry.md).
        BureauActionRegistry.register(self)
    }

    var bureau: ExpandedCareerTrack { .stateMinistry }

    /// The five sector-minister posts a `.post` target may name, in
    /// `NomenklaturaCatalog.posts` order (the ids `MinistryEconomy.postId(for:)`
    /// returns: premier, heavy_industry, agriculture, energy, defense_industry).
    static var ministryPostIds: [String] {
        let ids = Set(EconomicSector.allCases.map { MinistryEconomy.postId(for: $0) })
        return NomenklaturaCatalog.posts.map(\.id).filter { ids.contains($0) }
    }

    // MARK: - Targets

    /// The targets an action can be signed with (§10.7.1): regions in sorted
    /// `regionId` order, the five ministry posts in catalog order (each with
    /// Publish and Quiet), or the six redress issues in `allCases` order. Empty
    /// for a national action. `DirectivePhaseView` and the portal read this
    /// through `DirectiveTargetOptions` for their pickers.
    func targetOptions(for actionId: String, game: Game) -> [DirectiveTarget] {
        guard let action = StateMinistryAction.action(actionId) else { return [] }
        switch action.targetKind {
        case .none:
            return []
        case .region:
            return game.regions.map(\.regionId).sorted().map { DirectiveTarget.region($0) }
        case .post:
            return Self.ministryPostIds.flatMap { [DirectiveTarget.post($0, publish: true), DirectiveTarget.post($0, publish: false)] }
        case .issue:
            return MinistryRedressIssue.allCases.map { DirectiveTarget.issue($0.rawValue) }
        }
    }

    /// Rebuild a target from a lever id's target part (ruling R21), by kind.
    private func directiveTarget(forKey key: String?, kind: MinistryTargetKind) -> DirectiveTarget? {
        guard let key else { return nil }
        switch kind {
        case .none: return nil
        case .region: return .region(key)
        case .issue: return .issue(key)
        case .post:
            let suffix = "+publish"
            if key.hasSuffix(suffix) {
                return .post(String(key.dropLast(suffix.count)), publish: true)
            }
            return .post(key, publish: false)
        }
    }

    /// Why a target is unacceptable for an action, or nil.
    private func targetProblem(_ action: StateMinistryAction, target: DirectiveTarget?, game: Game) -> String? {
        guard let target else { return nil }
        guard action.targetKind.accepts(target) else {
            return "This directive takes \(action.targetKind.displayName)"
        }
        switch target {
        case .region(let regionId):
            if !game.regions.contains(where: { $0.regionId == regionId }) { return "Unknown region" }
        case .post(let postId, _):
            if !Self.ministryPostIds.contains(postId) { return "Not a ministry post" }
        case .issue(let issueId):
            if MinistryRedressIssue(rawValue: issueId) == nil { return "Unknown issue" }
        default:
            break
        }
        return nil
    }

    /// The holder of a `.post` target, if seated. The audit's odds and its
    /// holder effects read him; a vacant post can still be audited.
    private func targetHolder(for target: DirectiveTarget?, game: Game) -> GameCharacter? {
        guard case .post(let postId, _) = target else { return nil }
        return NomenklaturaService.shared.holder(of: postId, in: game)
    }

    /// How a target reads in result text.
    private func targetDescription(_ target: DirectiveTarget?, game: Game) -> String? {
        switch target {
        case .region(let regionId):
            return game.regions.first { $0.regionId == regionId }?.name ?? regionId
        case .post(let postId, let publish):
            let title = NomenklaturaCatalog.posts.first { $0.id == postId }?.title ?? postId
            return publish ? "\(title) (published)" : "\(title) (quietly)"
        case .issue(let issueId):
            return MinistryRedressIssue(rawValue: issueId)?.displayName ?? issueId
        default:
            return nil
        }
    }

    // MARK: - Validation

    /// What locks an action now, or nil: the target, then the cooldown, then
    /// the project cap. `availability` and `validateAction` both read this,
    /// so the card and the portal show one reason. `checkCooldown` is false
    /// on the Committee's pass path, where queuing already started the cooldown.
    private func lockReason(
        _ action: StateMinistryAction,
        target: DirectiveTarget?,
        game: Game,
        checkCooldown: Bool
    ) -> LockReason? {
        if let problem = targetProblem(action, target: target, game: game) {
            return .other(problem)
        }

        if checkCooldown {
            let cooldowns = getMinistryCooldowns(for: game)
            if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
                return .cooldownActive(turnsRemaining: cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber))
            }
        }

        // Active project cap, shared by the Flagship and the Drive.
        if action.successEffects.initiatesProject {
            let projects = getActiveProjects(for: game)
            if projects.count >= BalanceConfig.ministryProjectCap {
                return .other("Maximum active projects reached (\(BalanceConfig.ministryProjectCap))")
            }
        }

        return nil
    }

    /// Validate whether a state ministry action can be executed
    func validateAction(
        _ action: StateMinistryAction,
        target: DirectiveTarget?,
        for game: Game
    ) -> ActionValidationResult {
        // Player is General Secretary — no position or track gate applies.
        if let lock = lockReason(action, target: target, game: game, checkCooldown: true) {
            return ActionValidationResult(
                canExecute: false,
                reason: lock.directiveReason,
                successChance: 0,
                requiresApproval: action.requiresCommitteeApproval
            )
        }

        return ActionValidationResult(
            canExecute: true,
            reason: nil,
            successChance: calculateSuccessChance(action, target: target, for: game),
            requiresApproval: action.requiresCommitteeApproval
        )
    }

    // MARK: - Success Chance Calculation

    /// Calculate success chance for a state ministry action. The base already
    /// carries the Position-8 bonus (§10.7.1), and the bureau chief's
    /// competence modifier is applied here, before the 5–95 clamp, so the
    /// shown, stored and rolled chances are one number.
    func calculateSuccessChance(
        _ action: StateMinistryAction,
        target: DirectiveTarget?,
        for game: Game
    ) -> Int {
        var chance = action.baseSuccessChance

        // Network bonus: Up to +10% based on network stat (bureaucratic connections)
        let networkBonus = min(10, game.network / 10)
        chance += networkBonus

        // Standing bonus: Up to +8% based on standing (political capital)
        let standingBonus = min(8, game.standing / 12)
        chance += standingBonus

        // Stability affects administrative actions
        if game.stability > 60 {
            chance += 8  // Stable environment aids administration
        } else if game.stability < 30 {
            chance -= 10  // Chaos hampers bureaucracy
        }

        // Treasury affects budget-related actions
        if action.department == .finance || action.successEffects.treasuryChange != 0 {
            if game.treasury > 70 {
                chance += 5  // Plenty of resources
            } else if game.treasury < 30 {
                chance -= 10  // Budget constraints
            }
        }

        // Risk level modifier
        chance += action.riskLevel.successModifier

        // Department-specific modifiers
        chance += departmentSpecificModifier(action.department, for: game)

        // The audited post's holder resists in proportion to his rank and fear.
        if let holder = targetHolder(for: target, game: game) {
            chance += targetDifficultyModifier(target: holder, for: action)
        }

        // Commission actions are more authoritative
        if let dept = action.department, dept.isCommission {
            chance += 5
        }

        // Bureau chief's competence scales the chance (inside the clamp).
        let chiefModifier = bureauChief(for: ExpandedCareerTrack.stateMinistry.rawValue, in: game)?.competenceSuccessModifier ?? 1.0
        let scaled = Int((Double(chance) * chiefModifier).rounded())

        // Clamp to reasonable range
        return max(5, min(95, scaled))
    }

    /// Get modifier based on department and game state
    private func departmentSpecificModifier(_ department: MinistryDepartment?, for game: Game) -> Int {
        guard let dept = department else { return 0 }

        switch dept {
        case .finance:
            // Finance work benefits from strong treasury
            return game.treasury > 50 ? 5 : (game.treasury < 30 ? -5 : 0)
        case .developmentReform:
            // Development commission benefits from industrial output
            return game.industrialOutput > 50 ? 5 : 0
        case .audit:
            // Audit work is easier when there's corruption to find
            return game.stability < 40 ? 5 : 0
        case .generalOffice:
            // General Office benefits from network (coordination role)
            return game.network > 50 ? 5 : 0
        case .humanResources:
            // HR work benefits from standing (influence over appointments)
            return game.standing > 50 ? 5 : 0
        case .commerce:
            // Commerce benefits from international standing
            return game.internationalStanding > 50 ? 5 : 0
        case .industry:
            // Industry benefits from industrial output
            return game.industrialOutput > 60 ? 5 : 0
        default:
            return 0
        }
    }

    /// Get difficulty modifier for targeting a post's holder
    private func targetDifficultyModifier(target: GameCharacter, for action: StateMinistryAction) -> Int {
        let targetPosition = target.positionIndex ?? 0
        var modifier = 0

        // Higher position targets are harder to affect
        modifier -= targetPosition * 3

        // Well-connected targets have more protection
        if target.fearLevel > 60 {
            modifier -= 10
        }

        // Targets with high disposition toward player are easier to work with
        if target.disposition > 30 {
            modifier += 10
        } else if target.disposition < -30 {
            modifier -= 10
        }

        return modifier
    }

    // MARK: - BureauActionOwner (§10.1)

    /// nil when the action can be signed now with this target.
    func availability(of actionId: String, target: DirectiveTarget?, game: Game) -> LockReason? {
        guard let action = StateMinistryAction.action(actionId) else {
            return .other("Unknown State Ministry action: \(actionId)")
        }
        return lockReason(action, target: target, game: game, checkCooldown: true)
    }

    /// The projected effects, with no RNG: the stat deltas a success applies.
    /// Later phases add the estimate and leverage deltas their mechanics move.
    func preview(_ actionId: String, target: DirectiveTarget?, game: Game) -> LeverPreview {
        guard let action = StateMinistryAction.action(actionId) else { return LeverPreview() }
        return LeverPreview(statDeltas: action.successEffects.statDeltas)
    }

    /// The four costs of an action that exists. `assume_county_debt` has its
    /// text in the table but no row until P2, so it reads nil here.
    func fourCosts(for actionId: String) -> FourCosts? {
        guard StateMinistryAction.action(actionId) != nil else { return nil }
        return StateMinistryAction.fourCosts(for: actionId)
    }

    // MARK: - Committee path (ruling R21, §10.7.1)

    /// Start an action's cooldown from the turn it was put to the Committee.
    /// R21 starts the cooldown when the item is queued (`queueForCommittee`);
    /// `resolveAgendaItem` also calls it, so an item queued by any route still
    /// gets its cooldown from the queue turn.
    func startCooldown(for action: StateMinistryAction, queuedTurn: Int, in game: Game) {
        var cooldowns = getMinistryCooldowns(for: game)
        let availableTurn = queuedTurn + action.cooldownTurns
        if (cooldowns.cooldowns[action.id] ?? Int.min) < availableTurn {
            cooldowns.setCooldown(actionId: action.id, availableTurn: availableTurn)
            saveMinistryCooldowns(cooldowns, for: game)
        }
    }

    /// *Put to the Committee* (R21): queue the `lever:ministry.…` item for the
    /// next meeting and start the cooldown now. The directive point is spent
    /// by `TurnCoordinator.executeDirective`, the one spend site, which calls
    /// this; the effects wait for the vote. nil when the action would be
    /// refused, needs no vote, or no Committee is seated — nothing is spent.
    @discardableResult
    func queueForCommittee(
        _ action: StateMinistryAction,
        target: DirectiveTarget?,
        game: Game
    ) -> CommitteeAgendaItem? {
        guard let committee = game.standingCommittee else { return nil }
        let validation = validateAction(action, target: target, for: game)
        guard validation.canExecute, validation.requiresApproval else { return nil }
        guard let leverId = LeverAgendaId.make(bureau: bureau, actionId: action.id, target: target, turn: game.turnNumber) else {
            return nil
        }
        if committee.pendingAgenda.contains(where: { $0.relatedLeverId == leverId }) { return nil }

        var title = action.name
        if let target { title += ": \(target.displayLabel(in: game))" }
        var item = CommitteeAgendaItem(
            title: title,
            description: action.detailedDescription,
            category: .policy,
            priority: action.riskLevel == .extreme ? .critical : .important,
            sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = leverId
        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda

        startCooldown(for: action, queuedTurn: game.turnNumber, in: game)

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .decision,
            summary: "\(title) has been put to the Standing Committee."
        )
        event.importance = 5
        game.events.append(event)
        return item
    }

    /// A `lever:ministry.…` item the Committee voted on. On a pass the cap
    /// and the target are re-checked and the action executes with no toll;
    /// a blocked or rejected item lapses with no refund. The cooldown runs
    /// from the queue turn either way.
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard let leverId = item.relatedLeverId,
              let parsed = LeverAgendaId.parse(leverId),
              parsed.bureau == .stateMinistry,
              let action = StateMinistryAction.action(parsed.actionId)
        else { return }

        let target = directiveTarget(forKey: parsed.targetKey, kind: action.targetKind)
        startCooldown(for: action, queuedTurn: parsed.turn, in: game)

        guard passed else {
            recordCommitteeOutcome("\(action.name): the Standing Committee rejected the motion. The directive lapses.", importance: 5, game: game)
            return
        }

        if let lock = lockReason(action, target: target, game: game, checkCooldown: false) {
            recordCommitteeOutcome("\(action.name): approved by the Standing Committee, but it can no longer proceed (\(lock.directiveReason)). The directive lapses.", importance: 5, game: game)
            return
        }

        let chance = calculateSuccessChance(action, target: target, for: game)
        let result = perform(action, target: target, successChance: chance, for: game, startsCooldown: false)
        recordCommitteeOutcome("\(action.name): approved by the Standing Committee. \(result.description)", importance: 6, game: game)
    }

    /// A carried order that executed is a bureau result (importance 6, §8.3);
    /// a lapse is noted at 5.
    private func recordCommitteeOutcome(_ summary: String, importance: Int, game: Game) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .decision, summary: summary)
        event.importance = importance
        game.events.append(event)
    }

    // MARK: - Action Execution

    /// Result of executing an action
    struct ExecutionResult {
        let succeeded: Bool
        let roll: Int
        let successChance: Int
        let description: String
        let effects: MinistryEffects
        let projectStarted: MinistryProject?
        let auditInitiated: Bool
        let reformInitiated: Bool
        /// Validated and executed (a failed roll or a project start included);
        /// false on a refusal. The directive point is spent on this (R17).
        let tookEffect: Bool

        static func refused(_ reason: String) -> ExecutionResult {
            ExecutionResult(
                succeeded: false,
                roll: 0,
                successChance: 0,
                description: reason,
                effects: MinistryEffects(),
                projectStarted: nil,
                auditInitiated: false,
                reformInitiated: false,
                tookEffect: false
            )
        }
    }

    /// Execute a state ministry action now ("Act now"). A Committee-flagged
    /// action pays the bypass toll here; the vote is
    /// `TurnCoordinator.executeDirective(viaCommittee: true)`, which queues
    /// the `lever:ministry.…` item that `resolveAgendaItem` executes. Every
    /// surface reaches this through `TurnCoordinator.executeDirective`, the
    /// one place the directive point is spent (R17).
    func executeAction(
        _ action: StateMinistryAction,
        target: DirectiveTarget?,
        for game: Game,
        modelContext: ModelContext
    ) -> ExecutionResult {
        let validation = validateAction(action, target: target, for: game)

        guard validation.canExecute else {
            return .refused(validation.reason ?? "Action cannot be executed")
        }

        // Unilateral execution of a committee-flagged action has a political price.
        if validation.requiresApproval {
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

        return perform(action, target: target, successChance: validation.successChance, for: game, startsCooldown: true)
    }

    /// Start a project or resolve an instant action. The chance has the chief
    /// modifier already applied, so a project stores and later rolls the same
    /// number an instant action rolls now.
    private func perform(
        _ action: StateMinistryAction,
        target: DirectiveTarget?,
        successChance: Int,
        for game: Game,
        startsCooldown: Bool
    ) -> ExecutionResult {
        if action.executionTurns > 1 && action.successEffects.initiatesProject {
            return initiateProject(action, target: target, successChance: successChance, for: game, startsCooldown: startsCooldown)
        }
        return resolveAction(action, target: target, successChance: successChance, for: game, startsCooldown: startsCooldown)
    }

    /// Initiate a multi-turn project
    private func initiateProject(
        _ action: StateMinistryAction,
        target: DirectiveTarget?,
        successChance: Int,
        for game: Game,
        startsCooldown: Bool
    ) -> ExecutionResult {
        // Create project record
        let project = MinistryProject(
            id: UUID(),
            actionId: action.id,
            name: action.name,
            description: action.detailedDescription,
            department: action.department ?? .generalOffice,
            target: target,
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
            setCooldown(for: action, in: game)
        }

        var description = "\(action.name) project initiated. Will complete in \(action.executionTurns) turn(s)."
        if let targetText = targetDescription(target, game: game) {
            description += " Target: \(targetText)."
        }

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: description,
            effects: MinistryEffects(),
            projectStarted: project,
            auditInitiated: false,
            reformInitiated: false,
            tookEffect: true
        )
    }

    /// Resolve an action immediately
    private func resolveAction(
        _ action: StateMinistryAction,
        target: DirectiveTarget?,
        successChance: Int,
        for game: Game,
        startsCooldown: Bool
    ) -> ExecutionResult {
        var rng = game.rng
        defer { game.rng = rng }
        // The chance already carries the chief's modifier and the clamp.
        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= successChance

        // Determine effects
        let effects = succeeded ? action.successEffects : action.failureEffects

        // Apply effects
        let holder = targetHolder(for: target, game: game)
        applyEffects(effects, targetHolder: holder, for: game)

        // TIER D hooks — systemic consequences beyond the flat stat effects.
        var auditHookSummary: String? = nil
        var reformHookSummary: String? = nil
        if succeeded && effects.initiatesAudit {
            auditHookSummary = emitAuditEvidence(for: game, using: &rng)
            if let falsifiedSummary = EconomicActionService.shared.resolveFalsifiedReportsAudit(for: game) {
                auditHookSummary = [auditHookSummary, falsifiedSummary].compactMap { $0 }.joined(separator: " ")
            }
        }
        if succeeded && effects.initiatesReform {
            reformHookSummary = grantReformCredit(for: game)
        }

        if startsCooldown {
            setCooldown(for: action, in: game)
        }

        // Generate description
        var description = generateResultDescription(
            action: action,
            succeeded: succeeded,
            target: target,
            effects: effects,
            game: game
        )
        if let auditSummary = auditHookSummary {
            description += " \(auditSummary)"
        }
        if let reformSummary = reformHookSummary {
            description += " \(reformSummary)"
        }

        return ExecutionResult(
            succeeded: succeeded,
            roll: roll,
            successChance: successChance,
            description: description,
            effects: effects,
            projectStarted: nil,
            auditInitiated: succeeded && effects.initiatesAudit,
            reformInitiated: succeeded && effects.initiatesReform,
            tookEffect: true
        )
    }

    private func setCooldown(for action: StateMinistryAction, in game: Game) {
        var cooldowns = getMinistryCooldowns(for: game)
        cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
        saveMinistryCooldowns(cooldowns, for: game)
    }

    // MARK: - Effect Application

    /// Apply ministry effects to game state
    private func applyEffects(
        _ effects: MinistryEffects,
        targetHolder: GameCharacter?,
        for game: Game
    ) {
        // State/national effects
        if effects.stabilityChange != 0 {
            game.applyStat("stability", change: effects.stabilityChange)
        }
        if effects.popularSupportChange != 0 {
            game.applyStat("popularSupport", change: effects.popularSupportChange)
        }
        if effects.treasuryChange != 0 {
            game.applyStat("treasury", change: effects.treasuryChange)
        }
        if effects.industrialOutputChange != 0 {
            game.applyStat("industrialOutput", change: effects.industrialOutputChange)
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

        // Target effects: the holder of the targeted post
        if let target = targetHolder {
            if effects.targetDispositionChange != 0 {
                target.disposition = max(-100, min(100, target.disposition + effects.targetDispositionChange))
            }
            if effects.targetStandingChange != 0 {
                // Simulate effect on target's standing - affects their fear/power level
                target.fearLevel = max(0, min(100, target.fearLevel + effects.targetStandingChange))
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

    // MARK: - Tier D Hooks

    /// Tier D hook for `initiate_audit`: a successful department audit files
    /// real evidence — a corrupt official (seeded rng pick among the worst
    /// offenders; caller owns the live generator) enters the prosecution
    /// pipeline as a bureau-directive case, with evidence scaled to how dirty
    /// their books are. Pairs with the economy-side `falsify_reports`
    /// counterplay. P4a replaces this with the Ministry Audit of the targeted
    /// post's holder (§10.7.6).
    ///
    /// - Returns: a narrative summary to append to the action result, or nil
    ///   if the audit found no prosecutable official.
    private func emitAuditEvidence(for game: Game, using rng: inout SeededRNG) -> String? {
        let pipeline = ProsecutionPipelineService.shared
        let corruptOfficials = game.characters.filter { character in
            character.isAlive &&
            character.positionIndex != nil &&
            character.personalityCorrupt >= BalanceConfig.ministryAuditCorruptThreshold &&
            !pipeline.hasActive(for: character.id, in: game)
        }
        // The dirtiest ledgers surface first — pick among the worst offenders
        // (stable ordering before the seeded draw; ties on the cast's order,
        // never on an id string).
        let order = NomenklaturaService.shared.castOrder(game)
        let worstOffenders = corruptOfficials
            .sorted {
                if $0.personalityCorrupt != $1.personalityCorrupt { return $0.personalityCorrupt > $1.personalityCorrupt }
                return (order[$0.id] ?? Int.max) < (order[$1.id] ?? Int.max)
            }
            .prefix(3)
        guard let target = worstOffenders.randomElement(using: &rng) else { return nil }

        pipeline.initiate(kind: .bureauDirective, target: target, in: game)
        let evidence = min(100, BalanceConfig.ministryAuditEvidenceBase + target.personalityCorrupt / 2)
        pipeline.updateStage(for: target.id, stage: .investigation, evidenceLevel: evidence, in: game)

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .crisis,
            summary: "State audit exposes \(target.name): irregular accounts referred to investigators."
        )
        event.importance = 6
        game.events.append(event)

        return "Auditors uncovered irregular accounts kept by \(target.name); the file has been referred to investigators."
    }

    /// Tier D hook for `reorganize_ministry`: routes `initiatesReform` into
    /// the shipped R1/R2 reform system. A successful restructuring earns the
    /// same reform credit a successful pilot zone does — the apparatus has
    /// demonstrated it can implement change — discounting the next
    /// liberalizing Economic Constitution step by
    /// `PilotZone.reformCreditDiscount` power (consumed on passage; see
    /// LawChangeRequirement.requirements and ReformLaws.applyAxisChange).
    ///
    /// - Returns: a narrative summary to append to the action result, or nil
    ///   if a reform credit is already banked (it does not stack).
    private func grantReformCredit(for game: Game) -> String? {
        guard !game.flags.contains(PilotZone.reformCreditFlag) else { return nil }
        game.flags.append(PilotZone.reformCreditFlag)

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .crisis,
            summary: "The ministerial reorganization proves the apparatus can be remade. The reformers pocket the precedent. (Next liberalizing Economic Constitution step: −\(PilotZone.reformCreditDiscount) power required.)"
        )
        event.importance = 6
        game.events.append(event)

        return "The restructured apparatus strengthens the case for constitutional economic reform."
    }

    // MARK: - Result Description

    /// Generate description of action result
    private func generateResultDescription(
        action: StateMinistryAction,
        succeeded: Bool,
        target: DirectiveTarget?,
        effects: MinistryEffects,
        game: Game
    ) -> String {
        let categoryName = action.category.displayName

        if succeeded {
            var desc = "\(action.name) completed successfully at the \(categoryName) level."

            if let targetText = targetDescription(target, game: game) {
                desc += " Target: \(targetText)."
            }

            if effects.initiatesReform {
                desc += " Administrative reforms have been initiated."
            }

            if effects.initiatesAudit {
                desc += " A formal audit has been launched."
            }

            if effects.initiatesProject {
                desc += " A major state project has begun."
            }

            if effects.treasuryChange > 0 {
                desc += " The ministry's budget has been secured."
            }

            if effects.standingChange > 0 {
                desc += " Your reputation in the bureaucracy has improved."
            }

            return desc
        } else {
            var desc = "\(action.name) failed."

            if action.department == .finance {
                desc += " Budget negotiations did not achieve desired results."
            } else if action.department == .audit {
                desc += " The audit encountered resistance or found insufficient evidence."
            } else if action.department == .developmentReform {
                desc += " The Development and Reform Commission could not advance the proposal."
            } else {
                desc += " Administrative obstacles blocked progress."
            }

            if effects.standingChange < 0 {
                desc += " Your bureaucratic standing has suffered."
            }

            return desc
        }
    }

    // MARK: - Project Management

    /// Advance all active projects by one turn
    func advanceProjects(for game: Game, modelContext: ModelContext) -> [MinistryProjectCompletionEvent] {
        var projects = getActiveProjects(for: game)
        var completionEvents: [MinistryProjectCompletionEvent] = []
        let resolvingTurn = game.turnNumber + 1

        for i in projects.indices {
            projects[i].progress += 1

            // Update phase based on progress
            let totalTurns = projects[i].completionTurn - projects[i].initiatedTurn
            let progressPercent = Double(projects[i].progress) / Double(totalTurns)

            if progressPercent >= 0.75 {
                projects[i].phase = .completion
            } else if progressPercent >= 0.5 {
                projects[i].phase = .execution
            } else if progressPercent >= 0.25 {
                projects[i].phase = .implementation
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

    /// Complete a project and determine outcome. The stored chance already
    /// carries the chief's modifier from signing (§10.7.1).
    private func completeProject(
        _ project: inout MinistryProject,
        for game: Game
    ) -> MinistryProjectCompletionEvent {
        var rng = game.rng
        defer { game.rng = rng }
        // Roll for success
        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= project.successChance

        // Get the original action
        guard let action = StateMinistryAction.action(project.actionId) else {
            return MinistryProjectCompletionEvent(
                projectId: project.id,
                projectName: project.name,
                succeeded: false,
                description: "Project data corrupted",
                effects: MinistryEffects()
            )
        }

        let effects = succeeded ? action.successEffects : action.failureEffects
        applyEffects(effects, targetHolder: targetHolder(for: project.target, game: game), for: game)

        project.phase = succeeded ? .completed : .failed

        let description = succeeded
            ? "\(project.name) project completed successfully! The \(project.department.displayName) has achieved its objectives."
            : "\(project.name) project failed to meet targets. Administrative resources have been wasted."

        return MinistryProjectCompletionEvent(
            projectId: project.id,
            projectName: project.name,
            succeeded: succeeded,
            description: description,
            effects: effects
        )
    }

    // MARK: - Persistence Helpers

    /// Get ministry action cooldowns from game state
    func getMinistryCooldowns(for game: Game) -> MinistryCooldowns {
        guard let data = game.variables["ministry_cooldowns"],
              let jsonData = data.data(using: .utf8),
              let cooldowns = try? JSONDecoder().decode(MinistryCooldowns.self, from: jsonData) else {
            return MinistryCooldowns()
        }
        return cooldowns
    }

    /// Save ministry action cooldowns to game state (sorted keys: the
    /// dictionary's JSON must not vary between runs).
    func saveMinistryCooldowns(_ cooldowns: MinistryCooldowns, for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(cooldowns),
           let string = String(data: data, encoding: .utf8) {
            game.variables["ministry_cooldowns"] = string
        }
    }

    /// Get active ministry projects from game state
    func getActiveProjects(for game: Game) -> [MinistryProject] {
        guard let data = game.variables["ministry_projects"],
              let jsonData = data.data(using: .utf8),
              let projects = try? JSONDecoder().decode([MinistryProject].self, from: jsonData) else {
            return []
        }
        return projects
    }

    /// Save active ministry projects to game state (sorted keys)
    func saveActiveProjects(_ projects: [MinistryProject], for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(projects),
           let string = String(data: data, encoding: .utf8) {
            game.variables["ministry_projects"] = string
        }
    }

    /// The bureau's saved state (`ministry_state`, §10.7.12); `.init()` when unset.
    func ministryState(for game: Game) -> MinistryState {
        guard let raw = game.variables[Self.ministryStateKey],
              let data = raw.data(using: .utf8),
              let state = try? JSONDecoder().decode(MinistryState.self, from: data) else {
            return MinistryState()
        }
        return state
    }

    /// Save the bureau's state with sorted keys (DeterminismTests compare the JSON).
    func saveMinistryState(_ state: MinistryState, for game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(state),
           let string = String(data: data, encoding: .utf8) {
            game.variables[Self.ministryStateKey] = string
        }
    }

    static let ministryStateKey = "ministry_state"
}

// MARK: - Supporting Types

/// Active ministry project state
struct MinistryProject: Codable, Identifiable {
    let id: UUID
    let actionId: String
    let name: String
    let description: String
    let department: MinistryDepartment
    /// The region (Flagship) or issue (Redress Drive) it was signed with.
    let target: DirectiveTarget?
    let initiatedTurn: Int
    /// Moves back a turn when an installment goes unpaid (§10.7.1, P2).
    var completionTurn: Int
    let successChance: Int
    var phase: MinistryProjectPhase
    var progress: Int
}

/// Phase of a ministry project
enum MinistryProjectPhase: String, Codable {
    case planning           // Initial planning phase
    case implementation     // Beginning implementation
    case execution          // Active execution
    case completion         // Finalizing work
    case completed          // Successfully completed
    case failed             // Project failed

    var displayName: String {
        switch self {
        case .planning: return "Planning"
        case .implementation: return "Implementation"
        case .execution: return "Execution"
        case .completion: return "Completion"
        case .completed: return "Completed"
        case .failed: return "Failed"
        }
    }
}

/// Event generated when a project completes
struct MinistryProjectCompletionEvent {
    let projectId: UUID
    let projectName: String
    let succeeded: Bool
    let description: String
    let effects: MinistryEffects
}
