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
    func applyDynamicEventResponse(_ response: EventResponse, game: Game) {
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

        for (key, value) in option.statEffects {
            game.applyStat(key, change: value)
        }

        if let personalEffects = option.personalEffects {
            for (key, value) in personalEffects {
                game.applyStat(key, change: value)
            }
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

    private func calculateDispositionChange(option: ScenarioOption, character: GameCharacter) -> Int {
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

        // Advance turn
        game.phase = GamePhase.briefing.rawValue
        game.turnNumber += 1
        game.actionPoints = BalanceConfig.actionPointsPerTurn  // Reset AP for next turn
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
    ///   instead of acting at the bypass cost; the owner's `resolveAgendaItem`
    ///   executes it when it passes. Ignored for actions that need no vote.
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
        guard game.directivePoints >= BalanceConfig.directivePointCost else {
            return .failure("No directive points remaining")
        }
        if viaDecree && game.decreeChargesRemaining <= 0 {
            return .failure("No decree charges remaining")
        }
        guard let bureau = task.bureau else {
            return .failure("Unknown bureau: \(task.bureauTrack)")
        }

        let result: DirectiveResult

        let needsVote = BureauTask.requiresCommitteeApproval(
            actionId: task.actionId, category: task.actionCategory, target: target, game: game
        )
        if viaCommittee && !viaDecree && needsVote {
            result = putToCommittee(task, bureau: bureau, target: target, game: game)
        } else {
            switch task.actionCategory {
            case "security":
                result = BureauOperationsService.shared.executeTask(
                    task, for: game, modelContext: modelContext, target: target, viaDecree: viaDecree
                )

            case "party":
                result = BureauOperationsService.shared.executeTask(
                    task, for: game, modelContext: modelContext, target: target
                )

            case "economic":
                // Economic Planning's rows are Attention levers at AP on the
                // Plan portal (§10.1 rule 3); they are never directives.
                result = .failure("Economic Planning rows are Attention levers on the Plan portal, not directives")

            case "military":
                result = executeMilitaryDirective(task, game: game, modelContext: modelContext, target: target)

            case "diplomatic":
                result = executeDiplomaticDirective(task, game: game, modelContext: modelContext, target: target)

            case "stateMinistry":
                result = executeStateMinistryDirective(task, game: game, modelContext: modelContext, target: target)

            default:
                result = .failure("Unknown bureau category")
            }
        }

        // The one DP spend site (R17): only when the action took effect.
        if result.tookEffect {
            game.directivePoints -= BalanceConfig.directivePointCost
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

    /// Older call shape with one typed parameter per bureau. Maps to a
    /// `DirectiveTarget` and signs through the new path; the harness and the
    /// portal views keep compiling on it.
    @available(*, deprecated, message: "Pass a DirectiveTarget to executeDirective(_:game:modelContext:target:viaCommittee:viaDecree:)")
    func executeDirective(
        _ task: BureauTask,
        game: Game,
        modelContext: ModelContext,
        targetCountry: ForeignCountry? = nil,
        targetOfficer: GameCharacter? = nil,
        targetTheater: TheaterCommand? = nil,
        targetMinistry: MinistryDepartment? = nil,
        targetOfficial: GameCharacter? = nil,
        targetCharacter: GameCharacter? = nil
    ) -> DirectiveResult {
        var target: DirectiveTarget? = nil
        if let country = targetCountry {
            target = .country(country.countryId)
        } else if let officer = targetOfficer {
            target = .character(officer.id)
        } else if let theater = targetTheater {
            target = .region(theater.rawValue)
        } else if let official = targetOfficial {
            target = .character(official.id)
        } else if let character = targetCharacter {
            target = .character(character.id)
        } else if let ministry = targetMinistry {
            // A department rides as its matching government post where one
            // exists (finance, agriculture); the service reads it back.
            target = .post(ministry.rawValue, publish: false)
        }
        return executeDirective(task, game: game, modelContext: modelContext, target: target)
    }

    // MARK: Committee route (R21)

    /// Put a Committee-flagged bureau action to the Standing Committee: an
    /// agenda item carrying `relatedLeverId`, resolved by the bureau owner's
    /// `resolveAgendaItem` from `StandingCommitteeMeetingService.completeMeeting`.
    /// Queuing takes effect (the DP is spent); a rejection refunds nothing.
    private func putToCommittee(
        _ task: BureauTask,
        bureau: ExpandedCareerTrack,
        target: DirectiveTarget?,
        game: Game
    ) -> DirectiveResult {
        guard let committee = game.standingCommittee else {
            return .failure("No Standing Committee is seated to receive the motion")
        }
        guard task.canInitiate else {
            return .failure(task.unavailableReason ?? "Task cannot be initiated")
        }
        if let reason = committeeRouteRefusal(task, target: target, game: game) {
            return .failure(reason)
        }
        guard let leverId = LeverAgendaId.make(bureau: bureau, actionId: task.actionId, target: target, turn: game.turnNumber) else {
            return .failure("This bureau cannot put motions to the Committee")
        }
        if committee.pendingAgenda.contains(where: { $0.relatedLeverId == leverId }) {
            return .failure("\(task.name) is already on the Committee's agenda")
        }
        // A static card's network cost is part of its one price (R17): paid
        // when the point is spent, which for this route is now.
        if task.networkCost > 0 {
            guard game.network >= task.networkCost else {
                return .failure("Insufficient network (need \(task.networkCost), have \(game.network))")
            }
            game.applyStat("network", change: -task.networkCost)
        }

        let targetLine = target.map { " Target: \($0.displayLabel(in: game))." } ?? ""
        var item = CommitteeAgendaItem(
            title: task.name,
            description: "\(task.fullDescription)\(targetLine) Put to the Standing Committee by the General Secretary.",
            category: .policy,
            priority: .important,
            sponsorId: "player",
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = leverId

        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda
        // P0 (R21): the cooldown starts when queued; the owner's resolveAgendaItem
        // sets it, since the services expose no public setCooldown.

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .decision,
            summary: "\(task.name) put to the Standing Committee. The vote comes at its next meeting."
        )
        event.importance = 5
        event.game = game
        game.events.append(event)

        return DirectiveResult(
            succeeded: true,
            roll: 0,
            successChance: 0,
            description: "\(task.name) has been placed on the Standing Committee's agenda. It executes if the Committee carries it; the directive point is spent either way.",
            networkCostApplied: task.networkCost,
            tookEffect: true,
            errorMessage: nil
        )
    }

    /// The service's validation for a Committee-routed action, so a motion
    /// that could not execute is refused before anything is spent.
    private func committeeRouteRefusal(_ task: BureauTask, target: DirectiveTarget?, game: Game) -> String? {
        switch task.actionCategory {
        case "security":
            guard let action = SecurityAction.allActions.first(where: { $0.id == task.actionId }) else {
                return "Security action not found: \(task.actionId)"
            }
            let character: GameCharacter? = {
                if case .character(let id)? = target { return game.characters.first { $0.id == id } }
                return nil
            }()
            let faction: GameFaction? = {
                if case .faction(let id)? = target { return game.factions.first { $0.factionId == id } }
                return nil
            }()
            let validation = SecurityActionService.shared.validateAction(action, targetCharacter: character, targetFaction: faction, for: game)
            return validation.canExecute ? nil : validation.reason
        case "party":
            guard let action = PartyAction.allActions.first(where: { $0.id == task.actionId }) else {
                return "Party action not found: \(task.actionId)"
            }
            let validation = PartyActionService.shared.validateAction(action, targetCadre: resolvedCharacter(target, game: game), for: game)
            return validation.canExecute ? nil : validation.reason
        case "military":
            guard let action = MilitaryAction.allActions.first(where: { $0.id == task.actionId }) else {
                return "Military action not found: \(task.actionId)"
            }
            let validation = MilitaryActionService.shared.validateAction(action, targetOfficer: resolvedCharacter(target, game: game), for: game)
            return validation.canExecute ? nil : validation.reason
        case "diplomatic":
            guard let action = DiplomaticAction.allActions.first(where: { $0.id == task.actionId }) else {
                return "Diplomatic action not found: \(task.actionId)"
            }
            let validation = DiplomaticActionService.shared.validateAction(action, targetCountry: resolvedCountry(target, game: game), for: game)
            return validation.canExecute ? nil : validation.reason
        case "stateMinistry":
            guard let action = StateMinistryAction.allActions.first(where: { $0.id == task.actionId }) else {
                return "State ministry action not found: \(task.actionId)"
            }
            let (ministry, official) = resolvedMinistryTargets(target, game: game)
            let validation = StateMinistryActionService.shared.validateAction(action, targetMinistry: ministry, targetOfficial: official, for: game)
            return validation.canExecute ? nil : validation.reason
        default:
            return "Unknown bureau category"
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

    /// `.post` → the post's holder (and the matching department where the post
    /// id is one: finance, agriculture); `.character`/`.cadre` → the official.
    private func resolvedMinistryTargets(_ target: DirectiveTarget?, game: Game) -> (MinistryDepartment?, GameCharacter?) {
        switch target {
        case .post(let postId, _)?:
            let holder = NomenklaturaService.shared.holder(of: postId, in: game)
            return (MinistryDepartment(rawValue: postId), holder)
        case .character(let id)?, .cadre(let id)?:
            return (nil, game.characters.first { $0.id == id })
        case .region?:
            // P0 (10.7.1): StateMinistryActionService.executeAction takes no region yet.
            return (nil, nil)
        default:
            return (nil, nil)
        }
    }

    // MARK: Per-bureau executors

    /// Validation runs first so a refusal spends nothing; past it the result
    /// took effect whatever the roll (R17).
    private func executeMilitaryDirective(
        _ task: BureauTask,
        game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget?
    ) -> DirectiveResult {
        guard let action = MilitaryAction.allActions.first(where: { $0.id == task.actionId }) else {
            return .failure("Military action not found: \(task.actionId)")
        }
        guard task.canInitiate else {
            return .failure(task.unavailableReason ?? "Task cannot be initiated")
        }

        let officer = resolvedCharacter(target, game: game)
        let theater = resolvedTheater(target)
        if action.targetType == .officer, target != nil, officer == nil {
            return .failure("The named officer could not be found")
        }

        let validation = MilitaryActionService.shared.validateAction(action, targetOfficer: officer, for: game)
        guard validation.canExecute else {
            return .failure(validation.reason ?? "Action cannot be executed")
        }

        let result = MilitaryActionService.shared.executeAction(
            action,
            targetOfficer: officer,
            targetUnit: nil,
            targetTheater: theater,
            for: game,
            modelContext: modelContext
        )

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

    private func executeDiplomaticDirective(
        _ task: BureauTask,
        game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget?
    ) -> DirectiveResult {
        guard let action = DiplomaticAction.allActions.first(where: { $0.id == task.actionId }) else {
            return .failure("Diplomatic action not found: \(task.actionId)")
        }
        guard task.canInitiate else {
            return .failure(task.unavailableReason ?? "Task cannot be initiated")
        }

        let country = resolvedCountry(target, game: game)
        let validation = DiplomaticActionService.shared.validateAction(action, targetCountry: country, for: game)
        guard validation.canExecute else {
            return .failure(validation.reason ?? "Action cannot be executed")
        }

        let result = DiplomaticActionService.shared.executeAction(
            action,
            targetCountry: country,
            for: game,
            modelContext: modelContext
        )

        // P0 (10.6.6 item 3): ActionExecutionResult gains roll/successChance;
        // until then the validated chance stands in for the rolled one.
        return DirectiveResult(
            succeeded: result.succeeded,
            roll: 0,
            successChance: validation.successChance,
            description: result.description,
            networkCostApplied: 0,
            tookEffect: true,
            errorMessage: result.succeeded ? nil : result.description
        )
    }

    private func executeStateMinistryDirective(
        _ task: BureauTask,
        game: Game,
        modelContext: ModelContext,
        target: DirectiveTarget?
    ) -> DirectiveResult {
        guard let action = StateMinistryAction.allActions.first(where: { $0.id == task.actionId }) else {
            return .failure("State ministry action not found: \(task.actionId)")
        }
        guard task.canInitiate else {
            return .failure(task.unavailableReason ?? "Task cannot be initiated")
        }

        let (ministry, official) = resolvedMinistryTargets(target, game: game)
        if action.targetType == .official, target != nil, official == nil {
            return .failure("The named official could not be found")
        }

        let validation = StateMinistryActionService.shared.validateAction(
            action, targetMinistry: ministry, targetOfficial: official, for: game
        )
        guard validation.canExecute else {
            return .failure(validation.reason ?? "Action cannot be executed")
        }

        let result = StateMinistryActionService.shared.executeAction(
            action,
            targetMinistry: ministry,
            targetOfficial: official,
            for: game,
            modelContext: modelContext
        )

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

            let event = GameEvent(
                turnNumber: game.turnNumber,
                eventType: .decision,
                summary: "Left unsigned: the matter raised by \(scenario.presenterName) went unanswered. The apparatus notes the Chairman's silence."
            )
            event.importance = 5
            event.game = game
            game.events.append(event)
        }
    }

    /// Apply negative consequence for not acting on a document
    private func applyDocumentConsequence(_ document: DeskDocument, game: Game) {
        // Mark document as expired/ignored
        document.status = DocumentStatus.expired.rawValue

        // Apply stat penalties based on document urgency and type
        let penalty: Int
        switch document.urgencyEnum {
        case .critical:
            penalty = BalanceConfig.criticalDocNeglectPenalty
            game.applyStat("standing", change: BalanceConfig.criticalDocStandingPenalty)  // Standing hit for ignoring critical items
        case .urgent:
            penalty = BalanceConfig.urgentDocNeglectPenalty
            game.applyStat("standing", change: BalanceConfig.urgentDocStandingPenalty)
        case .priority:
            penalty = BalanceConfig.priorityDocNeglectPenalty
        case .routine:
            penalty = -1
        }

        // Apply the penalty to relevant stats based on document category
        switch document.categoryEnum {
        case .political:
            game.applyStat("eliteLoyalty", change: penalty)
        case .economic:
            game.applyStat("treasury", change: penalty * BalanceConfig.docPenaltyToTreasuryMultiplier)
        case .security:
            game.applyStat("stability", change: penalty)
        case .diplomatic:
            game.applyStat("internationalStanding", change: penalty)
        case .military:
            game.applyStat("militaryLoyalty", change: penalty)
        case .personnel:
            game.applyStat("network", change: penalty / 2)
        case .crisis:
            game.applyStat("stability", change: penalty)
            game.applyStat("standing", change: BalanceConfig.crisisDocNeglectStandingPenalty)  // Crisis neglect hurts standing
        case .personal:
            game.applyStat("patronFavor", change: penalty)
        }

        // Log the consequence
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .decision,
            summary: "Failed to act on: \(document.title)"
        )
        event.game = game
        game.events.append(event)
    }
}
