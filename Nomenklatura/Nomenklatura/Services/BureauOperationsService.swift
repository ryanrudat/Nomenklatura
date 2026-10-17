//
//  BureauOperationsService.swift
//  Nomenklatura
//
//  Unified service for aggregating bureau operations across all three core bureaus.
//  Maps existing action services (Security, Economic, Party) to unified operation views.
//

import Foundation
import SwiftData

// MARK: - Bureau Operations Service

/// Unified service for accessing bureau operations, activity, and tasks
final class BureauOperationsService {
    static let shared = BureauOperationsService()

    /// The `DirectiveDraft.variantId` the Security portal writes when its
    /// intensified toggle is on (Mass Detentions on the Discipline Campaign);
    /// `executeSecurityTask` reads it back so the toggle travels with the
    /// draft through the one spend site (R17).
    static let securityIntensifiedVariantId = "intensified"

    private init() {}

    // MARK: - Active Operations

    /// Get all active operations for a bureau
    func getActiveOperations(for bureau: ExpandedCareerTrack, game: Game) -> [BureauOperation] {
        switch bureau {
        case .securityServices:
            return getSecurityOperations(for: game)
        case .economicPlanning:
            return getEconomicOperations(for: game)
        case .partyApparatus:
            return getPartyOperations(for: game)
        default:
            return []
        }
    }

    /// Get all active operations across all bureaus (for top leadership view)
    func getAllActiveOperations(for game: Game) -> [BureauOperation] {
        var operations: [BureauOperation] = []
        operations.append(contentsOf: getSecurityOperations(for: game))
        operations.append(contentsOf: getEconomicOperations(for: game))
        operations.append(contentsOf: getPartyOperations(for: game))
        return operations.sorted { $0.initiatedTurn > $1.initiatedTurn }
    }

    // MARK: - Security Operations Mapping

    private func getSecurityOperations(for game: Game) -> [BureauOperation] {
        var operations: [BureauOperation] = []

        // Map pending/in-progress security actions
        let pendingActions = SecurityActionService.shared.getPendingActions(for: game)
        for record in pendingActions where record.status == .inProgress || record.status == .pending {
            let operation = mapSecurityRecord(record, for: game)
            operations.append(operation)
        }

        // Map active detentions
        let detentions = SecurityActionService.shared.getActiveDetentions(for: game)
        for detention in detentions where detention.outcome == nil {
            let operation = mapDetention(detention, for: game)
            operations.append(operation)
        }

        return operations
    }

    private func mapSecurityRecord(_ record: SecurityActionRecord, for game: Game) -> BureauOperation {
        // Get action details
        let action = SecurityAction.action(withId: record.actionId)
        let name = action?.name ?? "Security Operation"

        // Determine operation type
        let operationType: BureauOperationType
        switch record.actionId {
        case let id where id.contains("investigation"):
            operationType = .investigation
        case let id where id.contains("surveillance"):
            operationType = .surveillance
        case let id where id.contains("detention"), let id where id.contains("shuanggui"):
            operationType = .detention
        case let id where id.contains("interrogation"):
            operationType = .interrogation
        case let id where id.contains("purge"):
            operationType = .purge
        default:
            operationType = .investigation
        }

        // Calculate progress
        let totalTurns = record.completionTurn - record.initiatedTurn
        let elapsed = game.turnNumber - record.initiatedTurn
        let progress = totalTurns > 0 ? min(100, (elapsed * 100) / totalTurns) : 0

        return BureauOperation(
            id: record.id,
            bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
            operationType: operationType,
            name: name,
            description: action?.description ?? "Active security operation",
            initiatedTurn: record.initiatedTurn,
            targetCompletionTurn: record.completionTurn,
            progress: progress,
            status: mapSecurityStatus(record.status),
            targetCharacterId: record.targetCharacterId,
            targetCharacterName: getCharacterName(id: record.targetCharacterId, game: game),
            targetDepartment: record.targetDepartment,
            successChance: record.successChance,
            riskLevel: mapRiskLevel(from: action?.riskLevel),
            sourceActionId: record.actionId,
            sourceRecordId: record.id
        )
    }

    private func mapDetention(_ detention: ShuangguiDetention, for game: Game) -> BureauOperation {
        // Calculate progress based on phase
        let progress: Int
        switch detention.phase {
        case .isolation: progress = 15
        case .interrogation: progress = 35
        case .confession: progress = 60
        case .documentation: progress = 80
        case .referral: progress = 95
        }

        let status: OperationStatus
        if detention.confessionObtained {
            status = .awaitingApproval  // Ready for player decision
        } else {
            status = .inProgress
        }

        return BureauOperation(
            id: detention.id,
            bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
            operationType: .detention,
            name: "Detention: \(detention.targetName)",
            description: "Subject held under special measures regulations. Phase: \(detention.phase.rawValue.capitalized)",
            initiatedTurn: detention.initiatedTurn,
            targetCompletionTurn: nil,
            progress: progress,
            status: status,
            targetCharacterId: detention.targetCharacterId,
            targetCharacterName: detention.targetName,
            successChance: detention.evidenceAccumulated,
            riskLevel: detention.targetPosition >= 5 ? .critical : .high
        )
    }

    // MARK: - Economic Operations Mapping

    private func getEconomicOperations(for game: Game) -> [BureauOperation] {
        var operations: [BureauOperation] = []

        // Map active projects
        let projects = EconomicActionService.shared.getActiveProjects(for: game)
        for project in projects {
            let operation = mapEconomicProject(project, for: game)
            operations.append(operation)
        }

        return operations
    }

    private func mapEconomicProject(_ project: EconomicProject, for game: Game) -> BureauOperation {
        // Determine operation type
        let operationType: BureauOperationType
        switch project.actionId {
        case let id where id.contains("quota"):
            operationType = .productionQuota
        case let id where id.contains("allocat"):
            operationType = .resourceAllocation
        case let id where id.contains("project"), let id where id.contains("industrial"):
            operationType = .industrialProject
        case let id where id.contains("five_year"):
            operationType = .fiveYearPlanTarget
        case let id where id.contains("inspection"):
            operationType = .inspectionCampaign
        default:
            operationType = .industrialProject
        }

        // Calculate progress
        let totalTurns = project.completionTurn - project.initiatedTurn
        let progress = totalTurns > 0 ? min(100, (project.progress * 100) / totalTurns) : project.progress

        let status: OperationStatus
        switch project.phase {
        case .completed: status = .completed
        case .failed: status = .failed
        default: status = .inProgress
        }

        return BureauOperation(
            id: project.id,
            bureauTrack: ExpandedCareerTrack.economicPlanning.rawValue,
            operationType: operationType,
            name: project.name,
            description: project.description,
            initiatedTurn: project.initiatedTurn,
            targetCompletionTurn: project.completionTurn,
            progress: progress,
            status: status,
            targetRegionName: project.targetSector?.displayName,
            successChance: project.successChance,
            riskLevel: .moderate,
            sourceActionId: project.actionId,
            sourceRecordId: project.id
        )
    }

    // MARK: - Party Operations Mapping

    private func getPartyOperations(for game: Game) -> [BureauOperation] {
        var operations: [BureauOperation] = []

        // Map active campaigns
        let campaigns = PartyActionService.shared.getActiveCampaigns(for: game)
        for campaign in campaigns {
            let operation = mapPartyCampaign(campaign, for: game)
            operations.append(operation)
        }

        return operations
    }

    private func mapPartyCampaign(_ campaign: PartyCampaign, for game: Game) -> BureauOperation {
        // Determine operation type
        let operationType: BureauOperationType
        switch campaign.actionId {
        case let id where id.contains("ideological"), let id where id.contains("propaganda"):
            operationType = .ideologicalCampaign
        case let id where id.contains("personnel"), let id where id.contains("review"):
            operationType = .personnelReview
        case let id where id.contains("rectification"):
            operationType = .rectificationMovement
        case let id where id.contains("education"), let id where id.contains("study"):
            operationType = .partyEducation
        case let id where id.contains("faction"), let id where id.contains("maneuver"):
            operationType = .factionManeuver
        default:
            operationType = .ideologicalCampaign
        }

        // Calculate progress
        let totalTurns = campaign.completionTurn - campaign.initiatedTurn
        let progress = totalTurns > 0 ? min(100, (campaign.progress * 100) / totalTurns) : campaign.progress

        let status: OperationStatus
        switch campaign.phase {
        case .concluded: status = .completed
        case .failed: status = .failed
        default: status = .inProgress
        }

        return BureauOperation(
            id: campaign.id,
            bureauTrack: ExpandedCareerTrack.partyApparatus.rawValue,
            operationType: operationType,
            name: campaign.name,
            description: campaign.description,
            initiatedTurn: campaign.initiatedTurn,
            targetCompletionTurn: campaign.completionTurn,
            progress: progress,
            status: status,
            targetDepartment: campaign.targetDepartment,
            successChance: campaign.successChance,
            riskLevel: operationType == .rectificationMovement ? .critical : .moderate,
            sourceActionId: campaign.actionId,
            sourceRecordId: campaign.id
        )
    }

    // MARK: - Activity Feed

    /// Get recent activity entries for a bureau
    func getRecentActivity(for bureau: ExpandedCareerTrack, game: Game, limit: Int = 10) -> [BureauActivityEntry] {
        var entries: [BureauActivityEntry] = []

        // Generate entries from completed operations and significant events
        switch bureau {
        case .securityServices:
            entries = getSecurityActivity(for: game, limit: limit)
        case .economicPlanning:
            entries = getEconomicActivity(for: game, limit: limit)
        case .partyApparatus:
            entries = getPartyActivity(for: game, limit: limit)
        default:
            break
        }

        return entries.sorted { $0.turn > $1.turn }.prefix(limit).map { $0 }
    }

    private func getSecurityActivity(for game: Game, limit: Int) -> [BureauActivityEntry] {
        var entries: [BureauActivityEntry] = []

        // Get completed/resolved actions from pending actions
        let pendingActions = SecurityActionService.shared.getPendingActions(for: game)
        for record in pendingActions {
            let entryType: ActivityEntryType
            let title: String
            let wasSuccess: Bool?

            switch record.status {
            case .completed:
                let succeeded = record.result?.succeeded ?? true
                entryType = succeeded ? .operationCompleted : .operationFailed
                title = succeeded ? "Operation Completed" : "Operation Failed"
                wasSuccess = succeeded
            case .pending:
                entryType = .operationStarted
                title = "Operation Initiated"
                wasSuccess = nil
            case .cancelled, .blocked:
                entryType = .operationFailed
                title = record.status == .cancelled ? "Operation Cancelled" : "Operation Blocked"
                wasSuccess = false
            case .inProgress, .awaitingApproval:
                continue  // Skip in-progress items for activity feed
            }

            let action = SecurityAction.action(withId: record.actionId)
            entries.append(BureauActivityEntry(
                id: UUID(),
                bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                turn: record.initiatedTurn,
                entryType: entryType,
                title: title,
                description: action?.name ?? record.actionId,
                relatedOperationId: record.id,
                wasSuccess: wasSuccess
            ))
        }

        // Get detention events
        let detentions = SecurityActionService.shared.getActiveDetentions(for: game)
        for detention in detentions {
            if detention.confessionObtained {
                entries.append(BureauActivityEntry(
                    id: UUID(),
                    bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                    turn: detention.initiatedTurn + detention.turnsInDetention,
                    entryType: .approvalGranted,
                    title: "Confession Obtained",
                    description: "\(detention.targetName) has confessed during interrogation",
                    wasSuccess: true
                ))
            }
        }

        return entries
    }

    private func getEconomicActivity(for game: Game, limit: Int) -> [BureauActivityEntry] {
        var entries: [BureauActivityEntry] = []

        // Get project events
        let projects = EconomicActionService.shared.getActiveProjects(for: game)
        for project in projects {
            let entryType: ActivityEntryType
            let title: String

            switch project.phase {
            case .completed:
                entryType = .operationCompleted
                title = "Project Completed"
            case .failed:
                entryType = .operationFailed
                title = "Project Failed"
            case .planning:
                entryType = .operationStarted
                title = "Project Initiated"
            default:
                // Track phase transitions
                entryType = .resourceAllocated
                title = "Project Phase: \(project.phase.rawValue.capitalized)"
            }

            entries.append(BureauActivityEntry(
                id: UUID(),
                bureauTrack: ExpandedCareerTrack.economicPlanning.rawValue,
                turn: project.initiatedTurn,
                entryType: entryType,
                title: title,
                description: project.name,
                relatedOperationId: project.id,
                wasSuccess: project.phase == .completed
            ))
        }

        return entries
    }

    private func getPartyActivity(for game: Game, limit: Int) -> [BureauActivityEntry] {
        var entries: [BureauActivityEntry] = []

        // Get campaign events
        let campaigns = PartyActionService.shared.getActiveCampaigns(for: game)
        for campaign in campaigns {
            let entryType: ActivityEntryType
            let title: String

            switch campaign.phase {
            case .concluded:
                entryType = .campaignCompleted
                title = "Campaign Concluded"
            case .failed:
                entryType = .operationFailed
                title = "Campaign Failed"
            case .preparation:
                entryType = .campaignLaunched
                title = "Campaign Launched"
            default:
                entryType = .operationProgress
                title = "Campaign Phase: \(campaign.phase.rawValue.capitalized)"
            }

            entries.append(BureauActivityEntry(
                id: UUID(),
                bureauTrack: ExpandedCareerTrack.partyApparatus.rawValue,
                turn: campaign.initiatedTurn,
                entryType: entryType,
                title: title,
                description: campaign.name,
                relatedOperationId: campaign.id,
                wasSuccess: campaign.phase == .concluded
            ))
        }

        return entries
    }

    // MARK: - Available Tasks

    /// The bureau's directive cards with availability and cooldown set. One
    /// builder serves the directive phase, the Ledger and the harness
    /// (design §10.1: `BureauTask.directiveTasks(for:game:)`).
    func getAvailableTasks(for bureau: ExpandedCareerTrack, game: Game) -> [BureauTask] {
        BureauTask.directiveTasks(for: bureau, game: game)
    }

    // MARK: - Helper Methods

    private func mapSecurityStatus(_ status: SecurityActionRecord.SecurityActionStatus) -> OperationStatus {
        switch status {
        case .pending: return .pending
        case .inProgress: return .inProgress
        case .awaitingApproval: return .awaitingApproval
        case .completed: return .completed
        case .cancelled: return .cancelled
        case .blocked: return .failed
        }
    }

    private func mapRiskLevel(from securityRisk: SecurityRiskLevel?) -> BureauRiskLevel {
        guard let risk = securityRisk else { return .moderate }
        switch risk {
        case .minimal: return .minimal
        case .low: return .low
        case .moderate: return .moderate
        case .high: return .high
        case .extreme: return .critical
        }
    }

    private func getCharacterName(id: String?, game: Game) -> String? {
        guard let characterId = id else { return nil }
        return game.characters.first { $0.id.uuidString == characterId }?.name
    }

    // MARK: - Task Execution

    /// Unified result for bureau task execution.
    ///
    /// `tookEffect` (ruling R17) is true on every path past validation: a
    /// won roll, a lost roll, a no-roll action, a started operation or a
    /// queued Committee item. It is false only for a refusal (validation, a
    /// missing target, no network), which spends nothing.
    struct TaskExecutionResult {
        let succeeded: Bool
        let roll: Int
        let successChance: Int
        let description: String
        let networkCostApplied: Int
        let tookEffect: Bool
        let errorMessage: String?

        /// Older name for `tookEffect`, kept so views and the harness compile.
        var operationInitiated: Bool { tookEffect }

        static func failure(_ message: String) -> TaskExecutionResult {
            TaskExecutionResult(
                succeeded: false,
                roll: 0,
                successChance: 0,
                description: message,
                networkCostApplied: 0,
                tookEffect: false,
                errorMessage: message
            )
        }

        func withNetworkCostApplied(_ networkCost: Int) -> TaskExecutionResult {
            TaskExecutionResult(
                succeeded: succeeded,
                roll: roll,
                successChance: successChance,
                description: description,
                networkCostApplied: networkCost,
                tookEffect: tookEffect,
                errorMessage: errorMessage
            )
        }
    }

    /// Execute a Security or Party bureau task by routing to its action service.
    /// `target` is the signed directive's target (design §10.1 `DirectiveTarget`);
    /// a nil target auto-picks where the action needs one. Pass `viaDecree: true`
    /// for Security tasks issued under Chairman's Decree — bypasses committee
    /// approval / maxTargetPosition at a steep political cost (consumes 1 of
    /// game.decreeChargesRemaining, handled inside SecurityActionService).
    ///
    /// `viaCommittee` puts a Committee-flagged action to the Standing Committee
    /// through its owner (`SecurityActionService.putToCommittee`,
    /// `PartyActionService.queueForCommittee`), which starts the cooldown as
    /// it queues (R21); ignored for an action that needs no vote.
    ///
    /// This spends no directive point: `TurnCoordinator.executeDirective` is the
    /// one DP spend site (R17). Economic rows are AP levers on the portal and
    /// are refused here.
    func executeTask(
        _ task: BureauTask,
        for game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget? = nil,
        viaCommittee: Bool = false,
        viaDecree: Bool = false
    ) -> TaskExecutionResult {
        // Verify task can be initiated
        guard task.canInitiate else {
            return .failure(task.unavailableReason ?? "Task cannot be initiated")
        }

        // Check network cost up front; only deduct after the action took effect.
        if task.networkCost > 0 {
            guard game.network >= task.networkCost else {
                return .failure("Insufficient network (need \(task.networkCost), have \(game.network))")
            }
        }

        let execution: TaskExecutionResult

        // Route to appropriate service based on action category
        switch task.actionCategory {
        case "security":
            execution = executeSecurityTask(task, for: game, modelContext: modelContext, target: target,
                                            viaCommittee: viaCommittee, viaDecree: viaDecree)
        case "party":
            execution = executePartyTask(task, for: game, modelContext: modelContext, target: target, viaCommittee: viaCommittee)
        case "economic":
            return .failure("Economic Planning rows are Attention levers on the Plan portal, not directives")
        default:
            return .failure("Unknown action category: \(task.actionCategory)")
        }

        if execution.tookEffect && task.networkCost > 0 {
            game.applyStat("network", change: -task.networkCost)  // clamped (the task may already have lowered network)
            return execution.withNetworkCostApplied(task.networkCost)
        }

        return execution.withNetworkCostApplied(0)
    }

    /// Older call shape (a chosen character); maps to a `.character` target.
    func executeTask(
        _ task: BureauTask,
        for game: Game,
        modelContext: ModelContext,
        targetCharacter: GameCharacter?,
        viaDecree: Bool = false
    ) -> TaskExecutionResult {
        executeTask(task, for: game, modelContext: modelContext,
                    target: targetCharacter.map { .character($0.id) }, viaDecree: viaDecree)
    }

    // MARK: Security

    /// Execute a security task. Resolves the directive target to the character
    /// or faction the service takes, auto-picking only when none was chosen:
    /// a target that was given and does not resolve is refused, never
    /// silently retargeted. Validation runs here first so a refusal spends
    /// nothing; past it the result took effect whatever the roll.
    private func executeSecurityTask(
        _ task: BureauTask,
        for game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget?,
        viaCommittee: Bool,
        viaDecree: Bool
    ) -> TaskExecutionResult {
        guard let action = SecurityAction.allActions.first(where: { $0.id == task.actionId }) else {
            return .failure("Security action not found: \(task.actionId)")
        }

        let resolved = securityTargets(target, game: game)
        var targetCharacter: GameCharacter? = nil
        var targetFaction: GameFaction? = nil
        switch action.targetType {
        case .character:
            if target != nil {
                guard let character = resolved.character else {
                    return .failure("The named target could not be found")
                }
                targetCharacter = character
            } else {
                targetCharacter = pickSecurityTarget(for: action, game: game)
            }
            guard targetCharacter != nil else {
                return .failure("No eligible target available for \(action.name)")
            }
        case .faction:
            if target != nil {
                guard let faction = resolved.faction else {
                    return .failure("The named faction could not be found")
                }
                targetFaction = faction
            } else {
                targetFaction = pickFactionTarget(game: game)
            }
            guard targetFaction != nil else {
                return .failure("No faction target available for \(action.name)")
            }
        case .sector:
            // §5.10: the Inspection Team takes a region. Resolved here (chosen
            // or auto-picked) so the lever id and the record name it.
            // P4a (10.2.4): SecurityActionService.executeAction takes no region yet.
            _ = resolvedRegionId(target, game: game)
        case .department, .country, .none:
            break
        }

        // The portal's intensified toggle rides the draft as its variant.
        let intensified = action.hasIntensifiedVariant && DirectiveDraftStore.drafts(in: game).contains {
            $0.bureau == .securityServices && $0.actionId == action.id && $0.variantId == Self.securityIntensifiedVariantId
        }

        let validation = SecurityActionService.shared.validateAction(
            action, targetCharacter: targetCharacter, targetFaction: targetFaction, for: game,
            viaDecree: viaDecree, intensified: intensified
        )
        guard validation.canExecute else {
            return .failure(validation.reason ?? "Action cannot be executed")
        }

        // Put to the Committee (R21): the owner queues the lever item and
        // starts the cooldown; the vote decides the rest. Only a flagged
        // action can be queued; a refusal here spends nothing.
        if viaCommittee && !viaDecree && validation.requiresApproval {
            let queued = SecurityActionService.shared.putToCommittee(
                action, targetCharacter: targetCharacter, targetFaction: targetFaction,
                intensified: intensified, for: game
            )
            guard queued else {
                return .failure("\(action.name) cannot be put to the Committee as it stands")
            }
            return TaskExecutionResult(
                succeeded: true,
                roll: 0,
                successChance: validation.successChance,
                description: "\(task.name) has been placed on the Standing Committee's agenda. It executes if the Committee carries it; the directive point is spent either way.",
                networkCostApplied: 0,
                tookEffect: true,
                errorMessage: nil
            )
        }

        let result = SecurityActionService.shared.executeAction(
            action,
            targetCharacter: targetCharacter,
            targetFaction: targetFaction,
            for: game,
            modelContext: modelContext,
            viaDecree: viaDecree,
            intensified: intensified
        )

        // The service's own gate decides what took effect (R17).
        guard result.tookEffect else {
            return .failure(result.description)
        }

        return TaskExecutionResult(
            succeeded: result.succeeded,
            roll: result.roll,
            successChance: result.successChance,
            description: result.description,
            networkCostApplied: 0,
            tookEffect: true,
            errorMessage: result.succeeded ? nil : result.description
        )
    }

    // MARK: Party

    /// Execute a party task. The DirectiveTarget goes to the service as it is
    /// (`.faction`, `.character`/`.cadre`, `.segment`); a nil target
    /// auto-picks inside the service (`mostHostileFactionId`). The old
    /// `.department` branch is gone: no Party action takes a department.
    private func executePartyTask(
        _ task: BureauTask,
        for game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget?,
        viaCommittee: Bool
    ) -> TaskExecutionResult {
        guard let action = PartyAction.allActions.first(where: { $0.id == task.actionId }) else {
            return .failure("Party action not found: \(task.actionId)")
        }

        // `.faction`, `.character`/`.cadre` and `.segment` travel inside the
        // DirectiveTarget; the service resolves them and auto-picks on nil.
        let validation = PartyActionService.shared.validateAction(action, target: target, for: game)
        guard validation.canExecute else {
            return .failure(validation.reason ?? "Action cannot be executed")
        }

        // Put to the Committee (R21): the owner queues the item and starts the
        // cooldown; the plenum has no vote route and is refused here.
        let result: PartyActionService.ExecutionResult
        if viaCommittee && validation.requiresApproval {
            result = PartyActionService.shared.queueForCommittee(action, target: target, game: game)
        } else {
            result = PartyActionService.shared.executeAction(
                action,
                target: target,
                for: game,
                modelContext: modelContext
            )
        }

        // The service's own gate decides what took effect (R17): a refusal
        // inside it spends nothing here either.
        guard result.tookEffect else {
            return .failure(result.description)
        }

        return TaskExecutionResult(
            succeeded: result.succeeded,
            roll: result.roll,
            successChance: result.successChance,
            description: result.description,
            networkCostApplied: 0,
            tookEffect: true,
            errorMessage: result.succeeded ? nil : result.description
        )
    }

    // MARK: Target resolution

    /// The character and faction a Security directive target names: a
    /// `.character`/`.cadre` by id, a `.detention` by its detainee (detentions
    /// store `id.uuidString`), a `.faction` by its id. Anything else, or an
    /// id that matches nothing, resolves to nil; the caller decides whether
    /// nil means auto-pick (no target given) or refusal (a stale target).
    func securityTargets(_ target: DirectiveTarget?, game: Game) -> (character: GameCharacter?, faction: GameFaction?) {
        switch target {
        case .character(let id)?, .cadre(let id)?:
            return (game.characters.first { $0.id == id }, nil)
        case .detention(let id)?:
            guard let detention = SecurityActionService.shared.getActiveDetentions(for: game)
                .first(where: { $0.id == id }) else { return (nil, nil) }
            return (game.characters.first { $0.id.uuidString == detention.targetCharacterId }, nil)
        case .faction(let factionId)?:
            return (nil, game.factions.first { $0.factionId == factionId })
        default:
            return (nil, nil)
        }
    }

    // MARK: Auto-picks

    /// Whether a character may be auto-picked as a bureau target. Network
    /// contacts and informants are the player's own assets (10.2: "contacts
    /// and informants out of the target filters"); founders join in P5.
    static func isAutoPickable(_ character: GameCharacter, game: Game) -> Bool {
        guard character.isAlive && character.isActive else { return false }
        if character.currentStatus == .detained || character.currentStatus == .underInvestigation {
            return false
        }
        switch character.currentRole {
        case .contact, .informant:
            return false
        default:
            break
        }
        // Placed sources (SecurityActionService.sourceRoster) sit beside an
        // official and are not characters, so the role check above covers them.
        return true
    }

    private func pickSecurityTarget(for action: SecurityAction, game: Game) -> GameCharacter? {
        let maxPosition = action.maxTargetPosition ?? Int.max

        let eligible = game.characters.filter { character in
            guard Self.isAutoPickable(character, game: game) else { return false }
            return (character.positionIndex ?? 0) <= maxPosition
        }

        if let rival = game.primaryRival,
           eligible.contains(where: { $0.id == rival.id }) {
            return rival
        }

        // Ties break on cast order, never on templateId or a UUID string.
        let order = NomenklaturaService.shared.castOrder(game)
        return eligible.max {
            let lhsScore = $0.personalityCorrupt + (100 - $0.disposition)
            let rhsScore = $1.personalityCorrupt + (100 - $1.disposition)
            if lhsScore != rhsScore { return lhsScore < rhsScore }
            return (order[$0.id] ?? Int.max) > (order[$1.id] ?? Int.max)
        }
    }

    private func pickFactionTarget(game: Game) -> GameFaction? {
        let nonPlayerFactions = game.factions.filter { faction in
            faction.factionId != game.playerFactionId
        }
        let pool = nonPlayerFactions.isEmpty ? game.factions : nonPlayerFactions
        return pool.min {
            if $0.playerStanding != $1.playerStanding { return $0.playerStanding < $1.playerStanding }
            return $0.factionId < $1.factionId
        }
    }

    /// The region a region-targeted action lands on: the chosen one, else the
    /// region with the worst reported status, ties by regionId (design §10.1).
    func resolvedRegionId(_ target: DirectiveTarget?, game: Game) -> String? {
        if case .region(let regionId)? = target,
           game.regions.contains(where: { $0.regionId == regionId }) {
            return regionId
        }
        return pickRegionTarget(game: game)?.regionId
    }

    /// NEW `.region` auto-pick: the worst reported status, ties by regionId.
    func pickRegionTarget(game: Game) -> Region? {
        game.regions.max {
            let lhs = $0.status.severity
            let rhs = $1.status.severity
            if lhs != rhs { return lhs < rhs }
            return $0.regionId > $1.regionId
        }
    }

    // MARK: - Summary Statistics

    /// Get summary statistics for a bureau's operations. Pass `tasks` when the
    /// caller has already built the bureau's cards this render, so the
    /// builder (every service's validateAction) does not run a second time.
    func getOperationsSummary(for bureau: ExpandedCareerTrack, game: Game, tasks: [BureauTask]? = nil) -> BureauOperationsSummary {
        let operations = getActiveOperations(for: bureau, game: game)
        let activity = getRecentActivity(for: bureau, game: game, limit: 20)
        let tasks = tasks ?? getAvailableTasks(for: bureau, game: game)

        let activeCount = operations.filter { $0.status.isActive }.count
        let pendingApproval = operations.filter { $0.status == .awaitingApproval }.count
        let recentSuccesses = activity.filter { $0.wasSuccess == true }.count
        let recentFailures = activity.filter { $0.wasSuccess == false }.count
        let availableTasks = tasks.filter { $0.canInitiate }.count

        return BureauOperationsSummary(
            bureau: bureau,
            activeOperations: activeCount,
            pendingApproval: pendingApproval,
            recentSuccesses: recentSuccesses,
            recentFailures: recentFailures,
            availableTaskCount: availableTasks,
            totalTasks: tasks.count
        )
    }
}

// MARK: - Operations Summary

/// Summary statistics for bureau operations
struct BureauOperationsSummary {
    let bureau: ExpandedCareerTrack
    let activeOperations: Int
    let pendingApproval: Int
    let recentSuccesses: Int
    let recentFailures: Int
    let availableTaskCount: Int
    let totalTasks: Int

    var successRate: Double {
        let total = recentSuccesses + recentFailures
        guard total > 0 else { return 0 }
        return Double(recentSuccesses) / Double(total)
    }
}
