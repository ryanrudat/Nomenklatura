//
//  TurnCoordinator.swift
//  Nomenklatura
//
//  Orchestrates turn flow: turn start, scenario decisions, phase
//  transitions, directives, and end-of-turn neglect penalties.
//  Views call into this so a headless harness can drive full games
//  through the same code path as the UI.
//

import Foundation
import SwiftData

@MainActor
final class TurnCoordinator {
    static let shared = TurnCoordinator()

    private init() {}

    // MARK: - Phase Advance Result

    /// Describes where the turn flow landed after a phase transition so the
    /// view layer can react (navigation, sheets, game-over UI) without owning
    /// any of the underlying game-state logic.
    enum PhaseAdvance {
        case enteredStandingCommittee
        case enteredDirective
        case enteredPersonalAction
        case gameEnded(GameEndCheck)
    }

    /// Result of advancing to the next turn: what the view needs to surface.
    struct TurnAdvanceResult {
        let promotedTo: LadderPosition?
        let retirementOfferAvailable: Bool
    }

    // MARK: - Turn Start

    /// Per-turn upkeep that runs when a new turn begins on the Desk:
    /// project progression/completions and the document queue cycle.
    func startTurn(game: Game) {
        // A loaded save may meet the Committee or build its cards before any
        // bureau surface is touched: the owners must be registered first.
        BureauActionRegistry.ensureRegistered()
        // The society lever resolver and the Square's card route, likewise.
        SocietyService.ensureRegistered()
        // Arrivals since last turn join the cast's saved order.
        NomenklaturaService.shared.recordCastOrder(game)

        ProjectService.shared.updateProjectsForTurn(game: game)
        let completions = ProjectService.shared.checkProjectCompletions(game: game)

        for completion in completions {
            ProjectService.shared.applyCompletionEffects(completion: completion, game: game)
            if let event = ProjectService.shared.generateCompletionEvent(completion: completion, game: game) {
                game.queueDynamicEvent(event)
            }
        }

        // Document queue: check expirations and generate new documents
        DocumentQueueService.shared.checkExpiredDocuments(game: game)
        DocumentQueueService.shared.generateDocumentsForTurn(game: game)
    }

    // MARK: - Dynamic Event Responses

    /// Apply a response chosen on a dynamic event popup: its stat effects,
    /// its flags, and any system that acts on the choice at once (the
    /// nomenklatura board's plenum answers spend action points now, while
    /// you still have them). DeskView and the simulation harness both call
    /// this; their own bookkeeping (journal, cooldowns) stays with them.
    func applyDynamicEventResponse(_ response: EventResponse, event: DynamicEvent? = nil, game: Game) {
        // The new loop records the answer under the event's own title
        // ("You answered: <event>") when the caller passes the event.
        if let event, game.isTodayLoop {
            game.withCause(Cause.eventAnswer(event, response: response, game: game)) {
                applyDynamicEventResponseEffects(response, game: game)
            }
        } else {
            applyDynamicEventResponseEffects(response, game: game)
        }
    }

    private func applyDynamicEventResponseEffects(_ response: EventResponse, game: Game) {
        // Effects and flags — routed to the region or country the event is
        // about when the response names one, and to the registered owner of
        // a control-state route (society:, srv:, firm:, abroad:, tw_) through
        // ControlRouteHandlers (DynamicEventResponseService; design §8.3) —
        // then the board's own responses (plenum leaks, sweeps, lobbying).
        // A dismissal with no answer reaches here through
        // DynamicEventResponseService.applyDefaultResponse (§7.4.4).
        DynamicEventResponseService.shared.apply(response, game: game)
        NomenklaturaService.shared.handleEventResponse(response, game: game)
    }

    // MARK: - Scenario Decision

    /// Apply the chosen scenario option to the game: stat effects, the
    /// decision GameEvent, character discovery/interactions, plot threads,
    /// story summary, and the phase move to Outcome. Returns the OutcomeData
    /// the outcome screen needs.
    func applyScenarioDecision(
        scenario: Scenario,
        option: ScenarioOption,
        game: Game,
        wasAIGenerated: Bool
    ) -> OutcomeData {
        let outcomeData = OutcomeData.create(
            from: option,
            game: game,
            scenarioId: scenario.templateId
        )

        // Sorted key order: a clamp resolves the same way on every launch, and
        // the new loop's ledger records the same changes in the same order.
        game.applyStatEffects(option.statEffects)
        if let personalEffects = option.personalEffects {
            game.applyStatEffects(personalEffects)
        }

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .decision,
            summary: "Chose: \(option.shortDescription)"
        )
        event.decisionContext = scenario.briefing
        event.optionChosen = option.shortDescription
        event.optionArchetype = option.archetype.displayName
        event.fullBriefing = scenario.briefing
        event.presenterName = scenario.presenterName
        event.presenterTitle = scenario.presenterTitle
        event.wasAIGenerated = wasAIGenerated

        let optionSummaries = scenario.options.map { opt in
            OptionSummary(
                id: opt.id,
                shortDescription: opt.shortDescription,
                archetype: opt.archetype.rawValue,
                wasChosen: opt.id == option.id
            )
        }
        event.setAllOptions(optionSummaries)

        if let metadata = ScenarioManager.shared.lastNarrativeMetadata {
            event.narrativeSummary = metadata.narrativeSummary
            event.charactersInvolved = metadata.charactersInvolved
            event.narrativeWeight = metadata.suggestedCallbackTurn != nil ? 7 : 5

            let newCharacters = CharacterDiscoveryService.shared.processCharactersFromScenario(
                metadata: metadata,
                presenterName: scenario.presenterName,
                presenterTitle: scenario.presenterTitle,
                briefingText: scenario.briefing,
                game: game,
                turnNumber: game.turnNumber
            )

            for character in newCharacters {
                character.game = game
                game.characters.append(character)

                NotificationService.shared.notifyNewCharacter(
                    name: character.name,
                    title: character.title,
                    turn: game.turnNumber
                )
            }

            CharacterDiscoveryService.shared.updateCharacterAppearances(
                characterNames: metadata.charactersInvolved,
                game: game,
                turnNumber: game.turnNumber
            )

            processCharacterInteractions(
                metadata: metadata,
                option: option,
                scenario: scenario,
                game: game
            )

            if let newThread = metadata.newThread {
                let thread = PlotThread(
                    id: newThread.id,
                    title: newThread.title,
                    summary: newThread.summary,
                    turnIntroduced: game.turnNumber,
                    keyCharacters: metadata.charactersInvolved
                )
                game.updatePlotThread(thread)
                event.plotThreadIds = [newThread.id]

                NotificationService.shared.notifyNewPlotThread(
                    title: newThread.title,
                    turn: game.turnNumber
                )
            }

            if !metadata.continuesThreadIds.isEmpty {
                event.plotThreadIds = metadata.continuesThreadIds
            }

            if let summary = metadata.narrativeSummary {
                game.appendToStorySummary(summary)
            }

            if event.narrativeWeight >= 7 {
                game.addKeyMoment("Turn \(game.turnNumber): \(option.shortDescription)")
            }
        } else if !scenario.isFallback {
            event.narrativeWeight = scenario.category == .crisis ? 7 : 5
        }

        event.game = game
        game.events.append(event)

        game.phase = GamePhase.outcome.rawValue

        return outcomeData
    }

    // MARK: - Character Interactions

    private func processCharacterInteractions(
        metadata: ScenarioNarrativeMetadata,
        option: ScenarioOption,
        scenario: Scenario,
        game: Game
    ) {
        for name in metadata.charactersInvolved {
            guard let character = CharacterDiscoveryService.shared.findExistingCharacter(
                name: name,
                in: game.characters
            ) else { continue }

            let outcomeEffect = determineOutcomeEffect(option: option, character: character)
            let dispChange = calculateDispositionChange(option: option, character: character)

            character.recordInteraction(
                turn: game.turnNumber,
                scenario: scenario.briefing,
                choice: option.shortDescription,
                outcome: outcomeEffect,
                dispositionChange: dispChange
            )

            character.disposition = max(-100, min(100, character.disposition + dispChange))

            if let statusChange = character.updateRelationshipStatus(currentTurn: game.turnNumber, game: game) {
                let relationEvent = GameEvent(
                    turnNumber: game.turnNumber,
                    eventType: .narrative,
                    summary: statusChange
                )
                relationEvent.importance = 6
                relationEvent.game = game
                game.events.append(relationEvent)
            }

            if character.checkPersonalityReveal(networkStat: game.network, currentTurn: game.turnNumber) {
                let revealEvent = GameEvent(
                    turnNumber: game.turnNumber,
                    eventType: .narrative,
                    summary: "You now understand \(character.name)'s true nature"
                )
                revealEvent.importance = 4
                revealEvent.game = game
                game.events.append(revealEvent)
            }
        }
    }

    private func determineOutcomeEffect(option: ScenarioOption, character: GameCharacter) -> String {
        switch option.archetype {
        case .repress, .attack, .investigate, .surveil, .military, .mobilize:
            return character.isRival ? "positive" : "negative"
        case .reform, .appease, .production, .allocate:
            return "positive"
        case .negotiate, .international, .trade:
            return character.disposition > 50 ? "positive" : "neutral"
        case .deflect, .delay, .administrative, .governance, .regulate:
            return "neutral"
        case .sacrifice, .loyalty, .ideological, .personnel, .orthodox:
            return "negative"
        }
    }

    func calculateDispositionChange(option: ScenarioOption, character: GameCharacter) -> Int {
        var change = 0

        switch option.archetype {
        case .repress, .attack, .investigate, .surveil, .military, .mobilize:
            change = character.isRival ? 0 : BalanceConfig.repressiveOptionDispositionPenalty
        case .reform, .appease, .production, .allocate:
            change = BalanceConfig.conciliatoryOptionDispositionGain
        case .negotiate, .international, .trade:
            change = BalanceConfig.negotiateOptionDispositionGain
        case .deflect, .administrative, .governance:
            change = BalanceConfig.evasiveOptionDispositionPenalty
        case .delay, .regulate:
            change = BalanceConfig.delayOptionDispositionPenalty
        case .sacrifice, .loyalty, .ideological, .personnel, .orthodox:
            change = BalanceConfig.hardlineOptionDispositionPenalty
        }

        if character.isPatron, let effects = option.personalEffects {
            if let favorChange = effects["patronFavor"] {
                change = favorChange / BalanceConfig.patronFavorToDispositionDivisor
            }
        }
        if character.isRival, let effects = option.personalEffects {
            if let threatChange = effects["rivalThreat"] {
                change = -threatChange / BalanceConfig.rivalThreatToDispositionDivisor
            }
        }

        return change
    }

    // MARK: - Phase Transitions

    /// After the decision/outcome: check game end, then route to the Standing
    /// Committee meeting (if one is due this turn) or straight to directives.
    func advanceAfterDecision(game: Game, ladder: [LadderPosition]) -> PhaseAdvance {
        let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
        if endCheck.gameOver {
            return .gameEnded(endCheck)
        }

        if StandingCommitteeMeetingService.shared.shouldHaveMeeting(game: game) {
            game.phase = GamePhase.standingCommittee.rawValue
            return .enteredStandingCommittee
        }

        return beginDirectivePhase(game: game)
    }

    /// Enter the directive phase, regenerating directive points.
    @discardableResult
    func beginDirectivePhase(game: Game) -> PhaseAdvance {
        // audit-tuning: directives now feel like a resource, not a free 2-per-turn.
        // Regenerate +1/turn capped at 2. Stockpile by skipping, but spend both
        // and you only have 1 next turn — forces real prioritization between bureaus.
        game.directivePoints = min(game.directivePoints + BalanceConfig.directivePointRegenPerTurn, BalanceConfig.maxDirectivePoints)
        // The Grid's earmarked points (design §7.1.7 "The budget"): +1 to a
        // cap of 2, spent by Grid orders before the general pool. Bureau
        // directives cannot use them.
        GridOrderService.shared.regenerateGridPoints(game: game)
        game.phase = GamePhase.directive.rawValue
        return .enteredDirective
    }

    /// Enter the personal action phase after checking game end conditions.
    func beginPersonalActionPhase(game: Game, ladder: [LadderPosition]) -> PhaseAdvance {
        let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
        if endCheck.gameOver {
            return .gameEnded(endCheck)
        }

        game.phase = GamePhase.personalAction.rawValue
        return .enteredPersonalAction
    }

    /// Advance to the next turn: count position tenure, execute any due
    /// promotion, reset per-turn resources, clear the pipeline sentinel, and
    /// log the new turn. Returns what the view needs to surface (promotion
    /// notification, retirement offer).
    func advanceToNextTurn(
        game: Game,
        ladder: [LadderPosition],
        countCompletedTurnTowardPosition: Bool = true
    ) -> TurnAdvanceResult {
        var promotedTo: LadderPosition?

        if countCompletedTurnTowardPosition {
            // Count the completed turn before evaluating promotion timing.
            game.turnsInCurrentPosition += 1

            // Check for promotion eligibility
            let promotionCheck = GameEngine.shared.checkPromotionEligibility(game: game, ladder: ladder)
            if promotionCheck.canPromote, let nextPosition = promotionCheck.nextPosition {
                GameEngine.shared.executePromotion(game: game, to: nextPosition)
                promotedTo = nextPosition
            }
        }

        // Unsigned directive drafts do not carry over (ruling R17).
        DirectiveDraftStore.clear(game: game)
        // Nor do unsigned Grid orders (design §7.1.7 "Why drafts").
        GridOrderService.shared.clear(game: game)

        // Advance turn
        game.phase = GamePhase.briefing.rawValue
        game.turnNumber += 1
        // Reset AP for next turn: two Hours in the new loop (TurnLoop.swift).
        game.actionPoints = game.isTodayLoop ? TodayLoop.hoursPerTurn : BalanceConfig.actionPointsPerTurn
        game.usedActionsThisTurn = []  // Clear used actions for new turn

        // Turn fully advanced — clear the interruption sentinel so a later
        // launch doesn't try to resume this (finished) pipeline.
        GameEngine.shared.completeTurnPipeline(game: game)

        // Log the new turn only after progression state is finalized.
        let turnEvent = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: "Turn \(game.turnNumber) begins."
        )
        turnEvent.importance = 3
        turnEvent.game = game
        game.events.append(turnEvent)

        // Offer optional "retire with honor" (Survival victory) once tenure is
        // reached, instead of force-ending the game. Re-offered every 15 turns if
        // declined so it nudges without nagging. (Endgame rework 2026-06.)
        var retirementOfferAvailable = false
        if GameEngine.shared.survivalRetirementAvailable(game: game) {
            let declinedTurn = game.intVariable("retirement_declined_turn")
            if declinedTurn == 0 || (game.turnNumber - declinedTurn) >= BalanceConfig.retirementReofferCooldownTurns {
                retirementOfferAvailable = true
            }
        }

        return TurnAdvanceResult(
            promotedTo: promotedTo,
            retirementOfferAvailable: retirementOfferAvailable
        )
    }

    // MARK: - Directive Execution

    typealias DirectiveResult = BureauOperationsService.TaskExecutionResult

    /// Sign a bureau directive (design §10.1, rulings R17 and R21). This is
    /// the one place a directive point is spent.
    ///
    /// - `target`: the directive's target, resolved here to whatever the
    ///   bureau's executor takes (a character, a faction, a country, a theater,
    ///   a post holder). A nil target auto-picks where the action needs one.
    /// - `viaCommittee`: for a Committee-flagged action, queue a
    ///   `CommitteeAgendaItem` (`lever:<bureau>.<actionId>:<target|none>:<turn>`)
    ///   instead of acting at the bypass cost. Each bureau's owner queues its
    ///   own item and starts the action's cooldown as it does (R21:
    ///   `SecurityActionService.putToCommittee`, `PartyActionService` and
    ///   `StateMinistryActionService.queueForCommittee`, the Military and
    ///   Diplomatic `executeAction(viaCommittee:)`); its `resolveAgendaItem`
    ///   executes the item when it passes. Ignored for actions that need no
    ///   vote, and for the Party plenum, which has no vote route.
    /// - `viaDecree`: Security's decree path (a charge replaces the vote).
    ///
    /// The DP is spent, the bureau's use recorded and affinity paid when the
    /// result `tookEffect`: validated and executed (a failed roll included) or
    /// queued. A refusal spends nothing.
    func executeDirective(
        _ task: BureauTask,
        game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget? = nil,
        viaCommittee: Bool = false,
        viaDecree: Bool = false
    ) -> DirectiveResult {
        guard game.signingPoints >= BalanceConfig.directivePointCost else {
            return .failure(game.isTodayLoop ? "No Hours left today" : "No directive points remaining")
        }
        if viaDecree && game.decreeChargesRemaining <= 0 {
            return .failure("No decree charges remaining")
        }
        guard let bureau = task.bureau else {
            return .failure("Unknown bureau: \(task.bureauTrack)")
        }

        // The Committee route (R21): only for an action that needs the vote
        // and offers the route, with a Committee seated and no motion for the
        // same action and target already pending.
        var queue = false
        if viaCommittee && !viaDecree {
            let needsVote = BureauTask.requiresCommitteeApproval(
                actionId: task.actionId, category: task.actionCategory, target: target, game: game
            )
            let offersRoute = BureauTask.offersCommitteeRoute(actionId: task.actionId, category: task.actionCategory)
            if needsVote && offersRoute {
                guard game.standingCommittee != nil else {
                    return .failure("No Standing Committee is seated to receive the motion")
                }
                if isPendingOnCommittee(bureau: bureau, actionId: task.actionId, target: target, game: game) {
                    return .failure("\(task.name) is already on the Committee's agenda")
                }
                queue = true
            }
        }

        let result: DirectiveResult

        switch task.actionCategory {
        case "security":
            result = BureauOperationsService.shared.executeTask(
                task, for: game, modelContext: modelContext, target: target, viaCommittee: queue, viaDecree: viaDecree
            )

        case "party":
            result = BureauOperationsService.shared.executeTask(
                task, for: game, modelContext: modelContext, target: target, viaCommittee: queue
            )

        case "economic":
            // Economic Planning's rows are Attention levers at AP on the
            // Plan portal (§10.1 rule 3); they are never directives.
            result = .failure("Economic Planning rows are Attention levers on the Plan portal, not directives")

        case "military":
            result = executeMilitaryDirective(task, game: game, modelContext: modelContext, target: target, viaCommittee: queue)

        case "diplomatic":
            result = executeDiplomaticDirective(task, game: game, modelContext: modelContext, target: target, viaCommittee: queue)

        case "stateMinistry":
            result = executeStateMinistryDirective(task, game: game, modelContext: modelContext, target: target, viaCommittee: queue)

        default:
            result = .failure("Unknown bureau category")
        }

        // The one DP spend site (R17): only when the action took effect. The
        // new loop pays the same price in Hours (`Game.signingPoints`).
        if result.tookEffect {
            game.spendSigningPoints(BalanceConfig.directivePointCost)
            game.recordBureauUse(bureau)
            game.addTrackAffinity(
                track: bureau,
                amount: BalanceConfig.directiveTrackAffinityGain,
                source: .personalAction,
                description: viaDecree ? "Decreed: \(task.name)" : "Issued directive: \(task.name)"
            )
        }

        return result
    }

    // MARK: Committee route (R21)

    /// Whether a motion for this action is already pending before the
    /// Standing Committee. Compares the bureau, the action and (when one was
    /// chosen) the target key, never the turn in the lever id: meetings are
    /// periodic, so the same motion signed on consecutive turns would
    /// otherwise queue twice and execute twice. With no target chosen, any
    /// pending motion for the action counts.
    private func isPendingOnCommittee(
        bureau: ExpandedCareerTrack,
        actionId: String,
        target: DirectiveTarget?,
        game: Game
    ) -> Bool {
        guard let committee = game.standingCommittee else { return false }
        let targetKey = target?.leverKey
        return committee.pendingAgenda.contains { item in
            guard let leverId = item.relatedLeverId, let parsed = LeverAgendaId.parse(leverId) else { return false }
            guard parsed.bureau == bureau, parsed.actionId == actionId else { return false }
            guard let targetKey = targetKey else { return true }
            return parsed.targetKey == targetKey
        }
    }

    // MARK: Target resolution

    private func resolvedCharacter(_ target: DirectiveTarget?, game: Game) -> GameCharacter? {
        switch target {
        case .character(let id)?, .cadre(let id)?:
            return game.characters.first { $0.id == id }
        default:
            return nil
        }
    }

    private func resolvedCountry(_ target: DirectiveTarget?, game: Game) -> ForeignCountry? {
        switch target {
        case .country(let countryId)?:
            return game.foreignCountries.first { $0.countryId == countryId }
        case .treaty(let treatyId)?:
            return game.foreignCountries.first { country in
                country.treaties.contains { $0.id == treatyId }
            }
        default:
            return nil
        }
    }

    /// Theaters travel as `.region(theater.rawValue)` (10.5.1 fix 10: the
    /// lever key is the theater's raw value); a zone id is not a theater.
    private func resolvedTheater(_ target: DirectiveTarget?) -> TheaterCommand? {
        if case .region(let raw)? = target { return TheaterCommand(rawValue: raw) }
        return nil
    }

    // MARK: Per-bureau executors

    /// Validation runs first so a refusal spends nothing; past it the result
    /// took effect whatever the roll (R17). A target that was given and does
    /// not resolve is refused, never run untargeted.
    private func executeMilitaryDirective(
        _ task: BureauTask,
        game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget?,
        viaCommittee: Bool
    ) -> DirectiveResult {
        guard let action = MilitaryAction.allActions.first(where: { $0.id == task.actionId }) else {
            return .failure("Military action not found: \(task.actionId)")
        }
        guard task.canInitiate else {
            return .failure(task.unavailableReason ?? "Task cannot be initiated")
        }

        let officer = resolvedCharacter(target, game: game)
        let theater = resolvedTheater(target)
        switch target {
        case .character?, .cadre?:
            if officer == nil { return .failure("The named officer could not be found") }
        case .region?:
            // A zone id, or anything that is not a theater command, is refused
            // rather than widened to the whole army.
            if theater == nil { return .failure("The named command could not be found") }
        case nil:
            break
        default:
            return .failure("This directive does not take that kind of target")
        }

        let validation = MilitaryActionService.shared.validateAction(
            action, targetOfficer: officer, targetTheater: theater, for: game
        )
        guard validation.canExecute else {
            return .failure(validation.reason ?? "Action cannot be executed")
        }

        // The service pays the treasury, the bypass cost or (viaCommittee) queues
        // the motion and starts the cooldown (R21), and records the bureau's use.
        let result = MilitaryActionService.shared.executeAction(
            action,
            targetOfficer: officer,
            targetTheater: theater,
            viaCommittee: viaCommittee,
            for: game,
            modelContext: modelContext
        )
        // The service's own gate decides what took effect (R17): a refusal
        // inside it spends nothing even where the pre-check disagreed.
        guard result.tookEffect else {
            return .failure(result.description)
        }

        return DirectiveResult(
            succeeded: result.succeeded,
            roll: result.roll,
            successChance: result.successChance,
            description: result.description,
            networkCostApplied: 0,
            tookEffect: true,
            errorMessage: result.succeeded || result.queuedForCommittee ? nil : result.description
        )
    }

    private func executeDiplomaticDirective(
        _ task: BureauTask,
        game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget?,
        viaCommittee: Bool
    ) -> DirectiveResult {
        guard let action = DiplomaticAction.allActions.first(where: { $0.id == task.actionId }) else {
            return .failure("Diplomatic action not found: \(task.actionId)")
        }
        guard task.canInitiate else {
            return .failure(task.unavailableReason ?? "Task cannot be initiated")
        }

        let country = resolvedCountry(target, game: game)
        if target != nil, country == nil {
            return .failure("The named country could not be found")
        }
        // A `.treaty` target names the treaty a withdrawal is aimed at.
        var treatyId: String? = nil
        if case .treaty(let id)? = target { treatyId = id }

        let validation = DiplomaticActionService.shared.validateAction(
            action, targetCountry: country, treatyId: treatyId, for: game
        )
        guard validation.canExecute else {
            return .failure(validation.reason ?? "Action cannot be executed")
        }

        // The service pays the bypass cost or (viaCommittee) queues the motion
        // and starts the cooldown (R21); `executeDirective` records the
        // bureau's use when the result took effect.
        let result = DiplomaticActionService.shared.executeAction(
            action,
            targetCountry: country,
            treatyId: treatyId,
            viaCommittee: viaCommittee,
            for: game,
            modelContext: modelContext
        )
        guard result.tookEffect else {
            return .failure(result.description)
        }

        let queued = result.triggeredEvents.contains { $0.hasPrefix("committee_queued_") }
        return DirectiveResult(
            succeeded: result.succeeded || queued,
            roll: result.roll,
            successChance: result.successChance,
            description: result.description,
            networkCostApplied: 0,
            tookEffect: true,
            errorMessage: result.succeeded || queued || result.isPending ? nil : result.description
        )
    }

    private func executeStateMinistryDirective(
        _ task: BureauTask,
        game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget?,
        viaCommittee: Bool
    ) -> DirectiveResult {
        guard let action = StateMinistryAction.allActions.first(where: { $0.id == task.actionId }) else {
            return .failure("State ministry action not found: \(task.actionId)")
        }
        guard task.canInitiate else {
            return .failure(task.unavailableReason ?? "Task cannot be initiated")
        }

        // The DirectiveTarget (.region, .post, .issue) goes to the service as it is (§10.7.1).
        let validation = StateMinistryActionService.shared.validateAction(action, target: target, for: game)
        guard validation.canExecute else {
            return .failure(validation.reason ?? "Action cannot be executed")
        }

        // Put to the Committee (R21): the owner queues the item and starts the
        // cooldown; nil means it could not be queued, and nothing is spent.
        if viaCommittee && validation.requiresApproval {
            guard StateMinistryActionService.shared.queueForCommittee(action, target: target, game: game) != nil else {
                return .failure("\(action.name) cannot be put to the Committee as it stands")
            }
            return DirectiveResult(
                succeeded: true,
                roll: 0,
                successChance: validation.successChance,
                description: "\(task.name) has been placed on the Standing Committee's agenda. It executes if the Committee carries it; the directive point is spent either way.",
                networkCostApplied: 0,
                tookEffect: true,
                errorMessage: nil
            )
        }

        let result = StateMinistryActionService.shared.executeAction(
            action,
            target: target,
            for: game,
            modelContext: modelContext
        )
        guard result.tookEffect else {
            return .failure(result.description)
        }

        return DirectiveResult(
            succeeded: result.succeeded,
            roll: result.roll,
            successChance: result.successChance,
            description: result.description,
            networkCostApplied: 0,
            tookEffect: true,
            errorMessage: result.succeeded ? nil : result.description
        )
    }

    // MARK: - End-of-Turn Neglect Penalties

    /// Apply consequences for documents left unhandled and (optionally) the
    /// day's central decision left unsigned when the player ends the turn.
    func applyEndOfTurnNeglectPenalties(game: Game, unresolvedScenario: Scenario?) {
        // Apply consequences for pending documents
        let pendingDocs = DocumentQueueService.shared.getActiveDocuments(for: game).filter { $0.requiresDecision }
        for doc in pendingDocs {
            applyDocumentConsequence(doc, game: game)
        }

        // The day's central decision was left unsigned. Ducking the dilemma
        // is itself a decision — the apparatus notices indecision at the top.
        // Sting is deliberately milder than most bad option outcomes.
        if let scenario = unresolvedScenario, scenario.requiresDecision {
            game.applyStat("standing", change: BalanceConfig.unsignedScenarioStandingPenalty)
            game.applyStat("patronFavor", change: BalanceConfig.unsignedScenarioPatronFavorPenalty)

            // Logged as a consequence, not a decision, so the overnight
            // digest shows it with what it cost (core-loop redesign, step 0).
            let changes = StatDescriptions.changeList([
                "standing": BalanceConfig.unsignedScenarioStandingPenalty,
                "patronFavor": BalanceConfig.unsignedScenarioPatronFavorPenalty,
            ])
            let event = GameEvent(
                turnNumber: game.turnNumber,
                eventType: .narrative,
                summary: "Because you left it unsigned: the matter raised by \(scenario.presenterName) went unanswered, and the apparatus noted the Chairman's silence (\(changes))."
            )
            event.isConsequence = true
            event.consequenceNote = "Left unsigned"
            event.importance = 5
            event.game = game
            game.events.append(event)
        }
    }

    /// What leaving `document` unanswered charges, in the order it is
    /// charged: a standing hit by urgency, then the penalty on the stat its
    /// category names. The Agenda card shows the sum before the day ends
    /// (`documentNeglectCosts`), so a lapse is never a surprise.
    func documentNeglectCharges(_ document: DeskDocument, game: Game) -> [(stat: String, change: Int)] {
        var charges: [(stat: String, change: Int)] = []
        let penalty: Int
        switch document.urgencyEnum {
        case .critical:
            penalty = BalanceConfig.criticalDocNeglectPenalty
            charges.append(("standing", BalanceConfig.criticalDocStandingPenalty))  // Standing hit for ignoring critical items
        case .urgent:
            penalty = BalanceConfig.urgentDocNeglectPenalty
            charges.append(("standing", BalanceConfig.urgentDocStandingPenalty))
        case .priority:
            penalty = BalanceConfig.priorityDocNeglectPenalty
        case .routine:
            penalty = -1
        }

        // The penalty lands on the stat the document's category names
        switch document.categoryEnum {
        case .political:
            charges.append(("eliteLoyalty", penalty))
        case .economic:
            let multiplier = game.isTodayLoop
                ? BalanceConfig.todayDocPenaltyToTreasuryMultiplier
                : BalanceConfig.docPenaltyToTreasuryMultiplier
            charges.append(("treasury", penalty * multiplier))
        case .security:
            charges.append(("stability", penalty))
        case .diplomatic:
            charges.append(("internationalStanding", penalty))
        case .military:
            charges.append(("militaryLoyalty", penalty))
        case .personnel:
            charges.append(("network", penalty / 2))
        case .crisis:
            charges.append(("stability", penalty))
            charges.append(("standing", BalanceConfig.crisisDocNeglectStandingPenalty))  // Crisis neglect hurts standing
        case .personal:
            charges.append(("patronFavor", penalty))
        }
        return charges
    }

    /// `documentNeglectCharges` summed by stat, zeros dropped: what the
    /// Agenda card names as "if unanswered".
    func documentNeglectCosts(_ document: DeskDocument, game: Game) -> [String: Int] {
        documentNeglectCharges(document, game: game)
            .reduce(into: [String: Int]()) { $0[$1.stat, default: 0] += $1.change }
            .filter { $0.value != 0 }
    }

    /// What leaving the day's central decision unsigned costs.
    static var unsignedScenarioCosts: [String: Int] {
        [
            "standing": BalanceConfig.unsignedScenarioStandingPenalty,
            "patronFavor": BalanceConfig.unsignedScenarioPatronFavorPenalty,
        ].filter { $0.value != 0 }
    }

    /// Apply negative consequence for not acting on a document
    private func applyDocumentConsequence(_ document: DeskDocument, game: Game) {
        // Mark document as expired/ignored
        document.status = DocumentStatus.expired.rawValue

        // Apply stat penalties based on document urgency and type. Each
        // change is also noted, so the log can say what the lapse cost.
        var costs: [String: Int] = [:]
        for (stat, change) in documentNeglectCharges(document, game: game) {
            game.applyStat(stat, change: change)
            costs[stat, default: 0] += change
        }
        let importance: Int
        switch document.urgencyEnum {
        case .critical: importance = 7
        case .urgent: importance = 6
        case .priority: importance = 5
        case .routine: importance = 4
        }

        // Log it as a consequence with its cause and cost, so the overnight
        // digest shows it (it used to be a .decision, which the digest hides).
        let changes = StatDescriptions.changeList(costs)
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: "Because you let “\(document.title)” lapse unanswered" + (changes.isEmpty ? "." : ": \(changes).")
        )
        event.isConsequence = true
        event.consequenceNote = "Left unanswered"
        event.importance = importance
        event.game = game
        game.events.append(event)
    }
}
