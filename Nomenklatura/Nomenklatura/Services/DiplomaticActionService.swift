//
//  DiplomaticActionService.swift
//  Nomenklatura
//
//  Handles execution of position-gated diplomatic actions following CCP-style
//  hierarchy. Validates permissions, calculates success, applies effects,
//  and manages cooldowns.
//

import Foundation
import SwiftData

// MARK: - Action Execution Result

/// Result of executing a diplomatic action
struct ActionExecutionResult {
    let succeeded: Bool
    let description: String
    let effectsApplied: DiplomaticEffects
    let triggeredEvents: [String]
    let pendingRecord: DiplomaticActionRecord?

    var isPending: Bool {
        pendingRecord != nil && !succeeded
    }
}

// MARK: - Diplomatic Action Service

@MainActor
class DiplomaticActionService {

    static let shared = DiplomaticActionService()

    // MARK: - Available Actions

    /// Get all actions available to the player (General Secretary has access to all)
    func availableActions(for game: Game) -> [DiplomaticAction] {
        let track = game.currentExpandedTrack

        return DiplomaticAction.allActions.filter { action in
            // Check track requirement if specified
            if let requiredTrack = action.requiredTrack {
                guard track == requiredTrack else { return false }
            }

            return true
        }
    }

    /// Get actions that are locked (not yet available) for preview
    /// As General Secretary, no actions are position-locked
    func lockedActions(for game: Game) -> [DiplomaticAction] {
        return []
    }

    /// Get actions on cooldown
    func actionsOnCooldown(for game: Game) -> [String: Int] {
        let tracker = getCooldownTracker(for: game)
        var onCooldown: [String: Int] = [:]

        for action in DiplomaticAction.allActions {
            let remaining = tracker.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
            if remaining > 0 {
                onCooldown[action.id] = remaining
            }
        }

        return onCooldown
    }

    // MARK: - Validation

    /// Validate whether an action can be executed
    func validateAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        for game: Game
    ) -> ActionValidationResult {
        // Player is General Secretary — no position gate needed

        // Check track requirement
        if let requiredTrack = action.requiredTrack {
            guard game.currentExpandedTrack == requiredTrack else {
                return .failure("Requires \(requiredTrack) track")
            }
        }

        // Check cooldown
        let tracker = getCooldownTracker(for: game)
        if tracker.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            let remaining = tracker.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
            return .failure("On cooldown for \(remaining) more turn(s)")
        }

        // Check target requirement
        if action.targetType == .country && targetCountry == nil {
            return .failure("Must select a target country")
        }

        // Treaty actions need a treaty partner; without one the roll would
        // apply no effects and only burn the cooldown.
        if action.targetType == .treaty {
            guard let country = targetCountry else {
                return .failure("Must select a country with an active treaty")
            }
            guard !country.treaties.isEmpty else {
                return .failure("No active treaty with \(country.name)")
            }
        }

        // Sanction/occupation actions and their reciprocals need matching
        // persistent state — you cannot lift sanctions that don't exist or
        // sanction the same country twice.
        if let country = targetCountry {
            switch action.id {
            case "declare_sanctions":
                if game.sanctionedCountryIds.contains(country.countryId) {
                    return .failure("\(country.name) is already under sanctions")
                }
            case "lift_sanctions":
                if !game.sanctionedCountryIds.contains(country.countryId) {
                    return .failure("No active sanctions against \(country.name)")
                }
            case "authorize_intervention":
                if game.activeOccupations.contains(where: { $0.countryId == country.countryId }) {
                    return .failure("Forces are already committed in \(country.name)")
                }
            case "withdraw_forces":
                if !game.activeOccupations.contains(where: { $0.countryId == country.countryId }) {
                    return .failure("No forces deployed in \(country.name)")
                }
            default:
                break
            }
        }

        // Check treasury cost
        if action.successEffects.treasuryCost > 0 {
            guard game.treasury >= action.successEffects.treasuryCost else {
                return .failure("Insufficient treasury (need \(action.successEffects.treasuryCost))")
            }
        }

        // Calculate success chance
        let successChance = calculateSuccessChance(action, targetCountry: targetCountry, game: game)

        return .success(chance: successChance)
    }

    // MARK: - Success Calculation

    /// Calculate the success chance for an action
    func calculateSuccessChance(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        game: Game
    ) -> Int {
        var chance = action.baseSuccessChance

        // Bonus for higher position (each level above minimum = +5%)
        let positionBonus = (game.currentPositionIndex - action.minimumPositionIndex) * 5
        chance += positionBonus

        // Network bonus (connections help diplomacy)
        let networkBonus = min(10, game.network / 10)
        chance += networkBonus

        // Standing bonus (reputation matters)
        let standingBonus = min(5, game.standing / 20)
        chance += standingBonus

        // Target country relationship modifier
        if let country = targetCountry {
            // Better relations = easier positive actions
            if action.successEffects.relationshipChange > 0 {
                let relationshipBonus = country.relationshipScore / 10
                chance += relationshipBonus
            }
            // Better relations = harder negative actions
            else if action.successEffects.relationshipChange < 0 {
                let relationshipPenalty = country.relationshipScore / 15
                chance -= relationshipPenalty
            }

            // Ally bonus for friendly actions
            if country.politicalBloc == .socialist && action.successEffects.relationshipChange > 0 {
                chance += 10
            }

            // Penalty against powerful nations
            if country.militaryStrength > 70 {
                chance -= 5
            }

            // Intelligence level affects covert actions
            // (backchannel absorbed request_intel's covert-intel niche)
            if action.id == "authorize_backchannel" {
                let intelBonus = country.ourIntelligenceAssets / 10
                chance += intelBonus
            }
        }

        // Risk level affects chance
        switch action.riskLevel {
        case .minimal: chance += 5
        case .low: chance += 0
        case .moderate: chance -= 5
        case .high: chance -= 10
        case .extreme: chance -= 15
        }

        return max(5, min(95, chance))
    }

    // MARK: - Execution

    /// Execute a diplomatic action
    func executeAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        for game: Game,
        modelContext: ModelContext
    ) -> ActionExecutionResult {
        // Final validation
        let validation = validateAction(action, targetCountry: targetCountry, for: game)
        guard validation.canExecute else {
            return ActionExecutionResult(
                succeeded: false,
                description: validation.reason ?? "Cannot execute action",
                effectsApplied: DiplomaticEffects(),
                triggeredEvents: [],
                pendingRecord: nil
            )
        }

        // Unilateral execution of a committee-flagged action has a political
        // price (the service's own helper handles emergency-powers bypass).
        if requiresCommitteeApproval(action, for: game) {
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

        // Check if this is a multi-turn action
        if action.executionTurns > 0 {
            return initiateMultiTurnAction(action, targetCountry: targetCountry, game: game, modelContext: modelContext)
        }

        // Immediate execution
        return resolveAction(action, targetCountry: targetCountry, game: game, modelContext: modelContext, successChance: validation.successChance)
    }

    /// Initiate a multi-turn action (creates pending record)
    private func initiateMultiTurnAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        game: Game,
        modelContext: ModelContext
    ) -> ActionExecutionResult {
        // Create pending action record
        let record = DiplomaticActionRecord(
            actionId: action.id,
            actionName: action.name,
            targetCountryId: targetCountry?.countryId,
            targetBlocId: nil,
            initiatedTurn: game.turnNumber,
            completionTurn: game.turnNumber + action.executionTurns,
            initiatedBy: "player"
        )

        // Store pending action
        addPendingAction(record, for: game)

        // Set cooldown
        setCooldown(actionId: action.id, cooldownTurns: action.cooldownTurns, for: game)

        let description = "\(action.name) initiated. Will complete in \(action.executionTurns) turn(s)."

        return ActionExecutionResult(
            succeeded: false,
            description: description,
            effectsApplied: DiplomaticEffects(),
            triggeredEvents: [],
            pendingRecord: record
        )
    }

    /// Resolve an action (roll for success and apply effects).
    /// `applyCooldown` is false when resolving a pending multi-turn action,
    /// whose cooldown was already set at initiation.
    private func resolveAction(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        game: Game,
        modelContext: ModelContext,
        successChance: Int,
        applyCooldown: Bool = true
    ) -> ActionExecutionResult {
        var rng = game.rng
        defer { game.rng = rng }
        // Roll for success — bureau chief's competence scales the chance.
        let chiefModifier = bureauChief(for: "foreignAffairs", in: game)?.competenceSuccessModifier ?? 1.0
        let modifiedChance = max(0, min(100, Int((Double(successChance) * chiefModifier).rounded())))
        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= modifiedChance

        // Determine effects to apply
        let effects = succeeded ? action.successEffects : action.failureEffects

        // Apply effects
        var triggeredEvents: [String] = []

        applyEffects(effects, targetCountry: targetCountry, game: game)

        if let country = targetCountry {
            // Cascade immediate ripple effects to allies, trade, world tension
            DiplomaticRippleService.shared.processRipples(
                relationshipChange: effects.relationshipChange,
                tensionChange: effects.tensionChange,
                targetCountry: country,
                wasHostile: effects.relationshipChange < 0,
                game: game
            )

            // Schedule delayed diplomatic consequences (retaliation, alliance response)
            if effects.relationshipChange != 0 || effects.tensionChange != 0 {
                ConsequenceEngine.shared.generateDiplomaticConsequences(
                    wasHostile: effects.relationshipChange < 0,
                    targetCountryName: country.name,
                    relationshipChange: effects.relationshipChange,
                    tensionChange: effects.tensionChange,
                    game: game
                )
            }
        }

        // Handle treaty creation
        if succeeded, let treatyType = effects.triggersTreaty, let country = targetCountry {
            createTreaty(type: treatyType, with: country, game: game)
            triggeredEvents.append("treaty_created_\(treatyType.rawValue)")
        }

        // Handle treaty abrogation: withdrawing must actually terminate the
        // treaty, otherwise the player pays the relations penalty while the
        // treaty's per-turn benefits persist (and the action stays repeatable
        // against the same treaty forever).
        if succeeded, action.targetType == .treaty, let country = targetCountry,
           let treaty = country.treaties.first {
            country.removeTreaty(id: treaty.id)
            triggeredEvents.append("treaty_abrogated_\(treaty.type.rawValue)")
        }

        // Sanctions and interventions create persistent state that is read
        // back every turn by processOngoingDiplomaticStates; the lift/withdraw
        // reciprocals tear it down.
        if succeeded, let country = targetCountry {
            applyOngoingStateTransitions(for: action, country: country, game: game, triggeredEvents: &triggeredEvents)
        }

        // Handle event triggering
        if let eventId = effects.triggersEvent {
            triggeredEvents.append(eventId)
        }

        if applyCooldown {
            setCooldown(actionId: action.id, cooldownTurns: action.cooldownTurns, for: game)
        }

        // Generate description
        let description = generateResultDescription(
            action: action,
            succeeded: succeeded,
            targetCountry: targetCountry,
            roll: roll,
            chance: successChance
        )

        return ActionExecutionResult(
            succeeded: succeeded,
            description: description,
            effectsApplied: effects,
            triggeredEvents: triggeredEvents,
            pendingRecord: nil
        )
    }

    // MARK: - Effect Application

    /// Apply diplomatic effects to the game state
    private func applyEffects(
        _ effects: DiplomaticEffects,
        targetCountry: ForeignCountry?,
        game: Game
    ) {
        // Apply relationship changes to target country
        if let country = targetCountry {
            country.modifyRelationship(by: effects.relationshipChange)
            country.diplomaticTension += effects.tensionChange
            country.diplomaticTension = max(0, min(100, country.diplomaticTension))

            // Intelligence changes
            country.ourIntelligenceAssets += effects.intelligenceChange
            country.ourIntelligenceAssets = max(0, min(100, country.ourIntelligenceAssets))
            country.espionageActivity += effects.counterIntelChange
            country.espionageActivity = max(0, min(100, country.espionageActivity))
        }

        // Apply bloc-wide relationship changes
        if effects.blocRelationshipChange != 0, let targetCountry = targetCountry {
            let bloc = targetCountry.politicalBloc
            for country in game.foreignCountries where country.politicalBloc == bloc && country.countryId != targetCountry.countryId {
                country.modifyRelationship(by: effects.blocRelationshipChange)
            }
        }

        // Apply treasury cost/gain and player stats through unified stat pipeline.
        game.applyStat("treasury", change: -effects.treasuryCost)
        game.applyStat("standing", change: effects.standingChange)
        game.applyStat("network", change: effects.networkChange)

        // Handle game flags
        if let flag = effects.createsFlag {
            if !game.flags.contains(flag) {
                game.flags.append(flag)
            }
        }
        if let flag = effects.removesFlag {
            game.flags.removeAll { $0 == flag }
        }
    }

    /// Apply persistent-state transitions for sanctions and interventions.
    /// `declare_sanctions` / `authorize_intervention` open a ledger entry that
    /// processOngoingDiplomaticStates drains every turn; `lift_sanctions` /
    /// `withdraw_forces` close it (and clear the shared game flag once the
    /// last entry is gone).
    private func applyOngoingStateTransitions(
        for action: DiplomaticAction,
        country: ForeignCountry,
        game: Game,
        triggeredEvents: inout [String]
    ) {
        switch action.id {
        case "declare_sanctions":
            var sanctioned = game.sanctionedCountryIds
            if !sanctioned.contains(country.countryId) {
                sanctioned.append(country.countryId)
                game.sanctionedCountryIds = sanctioned
            }
            triggeredEvents.append("sanctions_imposed_\(country.countryId)")

        case "lift_sanctions":
            var sanctioned = game.sanctionedCountryIds
            sanctioned.removeAll { $0 == country.countryId }
            game.sanctionedCountryIds = sanctioned
            if sanctioned.isEmpty {
                game.flags.removeAll { $0 == "sanctions_active" }
            }
            triggeredEvents.append("sanctions_lifted_\(country.countryId)")

        case "authorize_intervention":
            var occupations = game.activeOccupations
            if !occupations.contains(where: { $0.countryId == country.countryId }) {
                occupations.append(MilitaryOccupation(
                    countryId: country.countryId,
                    countryName: country.name,
                    startedTurn: game.turnNumber,
                    decisionTurn: game.turnNumber + BalanceConfig.interventionOccupationTurns
                ))
                game.activeOccupations = occupations
            }
            triggeredEvents.append("occupation_started_\(country.countryId)")

        case "withdraw_forces":
            var occupations = game.activeOccupations
            occupations.removeAll { $0.countryId == country.countryId }
            game.activeOccupations = occupations
            if occupations.isEmpty {
                game.flags.removeAll { $0 == "military_intervention" }
            }
            triggeredEvents.append("forces_withdrawn_\(country.countryId)")

        default:
            break
        }
    }

    /// Create a treaty with a foreign country
    private func createTreaty(type: TreatyType, with country: ForeignCountry, game: Game) {
        let treaty = ActiveTreaty(
            type: type,
            signedTurn: game.turnNumber,
            expirationTurn: nil,
            terms: "\(type.displayName) with \(country.name)",
            isSecret: false
        )
        country.addTreaty(treaty)
    }

    // MARK: - Result Description

    /// Generate a human-readable description of the action result
    private func generateResultDescription(
        action: DiplomaticAction,
        succeeded: Bool,
        targetCountry: ForeignCountry?,
        roll: Int,
        chance: Int
    ) -> String {
        let countryName = targetCountry?.name ?? "target"

        if succeeded {
            switch action.category {
            case .observer:
                return "Successfully completed \(action.name)."
            case .analyst:
                return "Your \(action.name.lowercased()) was well-received."
            case .departmental:
                return "Your proposal for \(action.name.lowercased()) has been approved."
            case .senior:
                return "Successfully negotiated \(action.name.lowercased()) with \(countryName)."
            case .executive:
                return "\(action.name) with \(countryName) executed successfully."
            case .supreme:
                return "Historic \(action.name.lowercased()) with \(countryName) achieved."
            }
        } else {
            let effects = action.failureEffects
            var description = "\(action.name) with \(countryName) failed."

            if effects.relationshipChange < 0 {
                description += " Relations have deteriorated."
            }
            if effects.tensionChange > 0 {
                description += " Tensions have increased."
            }
            if effects.standingChange < 0 {
                description += " Your standing has suffered."
            }

            return description
        }
    }

    // MARK: - Pending Actions

    /// Process pending actions at the start of a turn
    func processPendingActions(for game: Game, modelContext: ModelContext) -> [ActionExecutionResult] {
        // Runs once per end-of-turn (GameEngine wires this call), so it also
        // hosts the recurring costs of sanctions and occupations.
        processOngoingDiplomaticStates(for: game)

        var results: [ActionExecutionResult] = []
        var pendingActions = getPendingActions(for: game)

        for i in pendingActions.indices {
            // Runs during end-of-turn processing, before turnNumber increments,
            // so an action completing on turn N resolves as turn N ends.
            if pendingActions[i].completionTurn <= game.turnNumber && !pendingActions[i].isComplete {
                // This action is ready to resolve
                guard let action = DiplomaticAction.action(withId: pendingActions[i].actionId) else { continue }

                let targetCountry: ForeignCountry? = pendingActions[i].targetCountryId.flatMap { targetId in
                    game.foreignCountries.first { $0.countryId == targetId }
                }

                let successChance = calculateSuccessChance(action, targetCountry: targetCountry, game: game)
                let result = resolveAction(action, targetCountry: targetCountry, game: game, modelContext: modelContext, successChance: successChance, applyCooldown: false)

                // Update the pending record
                pendingActions[i].succeeded = result.succeeded
                pendingActions[i].resultDescription = result.description
                pendingActions[i].effectsApplied = result.effectsApplied

                results.append(result)
            }
        }

        // Save updated pending actions
        savePendingActions(pendingActions, for: game)

        return results
    }

    // MARK: - Ongoing Diplomatic States

    /// The per-turn reader for the `sanctions_active` and `military_intervention`
    /// flags. Sanctions cost trade income on both sides until lifted; an
    /// occupation drains treasury and military loyalty every turn, and after
    /// its decision window fires a withdrawal-decision event (the drain keeps
    /// running until the player executes Withdraw Forces).
    private func processOngoingDiplomaticStates(for game: Game) {
        // Sanctions: our treasury loses a share of the (shrinking) trade
        // volume; the target's trade volume decays while sanctioned.
        for countryId in game.sanctionedCountryIds {
            guard let country = game.foreignCountries.first(where: { $0.countryId == countryId }) else { continue }
            let penalty = max(
                BalanceConfig.sanctionsTreasuryPenaltyFloor,
                country.tradeVolume / BalanceConfig.sanctionsTradePenaltyDivisor
            )
            game.applyStat("treasury", change: -penalty)
            country.tradeVolume = max(0, country.tradeVolume - BalanceConfig.sanctionsTargetTradeDecayPerTurn)
        }

        // Occupations: recurring drain plus a one-time withdrawal-decision event.
        var occupations = game.activeOccupations
        guard !occupations.isEmpty else { return }

        for i in occupations.indices {
            game.applyStat("treasury", change: -BalanceConfig.occupationTreasuryDrainPerTurn)
            game.applyStat("militaryLoyalty", change: -BalanceConfig.occupationMilitaryLoyaltyDrainPerTurn)

            if !occupations[i].decisionEventFired && game.turnNumber >= occupations[i].decisionTurn {
                occupations[i].decisionEventFired = true
                let turnsRunning = game.turnNumber - occupations[i].startedTurn
                logEvent(
                    game,
                    importance: 8,
                    "The occupation of \(occupations[i].countryName) has run \(turnsRunning) turns. Field commanders demand a decision: order Withdraw Forces, or the drain on the treasury and the army's patience continues."
                )
            }
        }
        game.activeOccupations = occupations
    }

    /// Append an importance-weighted crisis entry to the game's event log.
    private func logEvent(_ game: Game, importance: Int, _ summary: String) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
        event.importance = importance
        event.game = game
        game.events.append(event)
    }

    // MARK: - Cooldown Management

    private func getCooldownTracker(for game: Game) -> ActionCooldownTracker {
        guard let data = game.diplomaticCooldownsData else {
            return ActionCooldownTracker()
        }
        return (try? JSONDecoder().decode(ActionCooldownTracker.self, from: data)) ?? ActionCooldownTracker()
    }

    private func setCooldown(actionId: String, cooldownTurns: Int, for game: Game) {
        var tracker = getCooldownTracker(for: game)
        tracker.setCooldown(actionId: actionId, availableTurn: game.turnNumber + cooldownTurns)
        game.diplomaticCooldownsData = try? JSONEncoder().encode(tracker)
    }

    // MARK: - Pending Action Storage

    /// The General Secretary negotiates a summit in person: while one is in
    /// progress you are out of the capital — the opening plenum plotters wait
    /// for (NomenklaturaService.plenumOpening).
    func isGeneralSecretaryAbroad(game: Game) -> Bool {
        getPendingActions(for: game).contains { record in
            record.actionId == "summit_diplomacy" && record.initiatedBy == "player" && record.isPending
        }
    }

    private func getPendingActions(for game: Game) -> [DiplomaticActionRecord] {
        guard let data = game.pendingDiplomaticActionsData else {
            return []
        }
        return (try? JSONDecoder().decode([DiplomaticActionRecord].self, from: data)) ?? []
    }

    private func addPendingAction(_ record: DiplomaticActionRecord, for game: Game) {
        var pending = getPendingActions(for: game)
        pending.append(record)
        game.pendingDiplomaticActionsData = try? JSONEncoder().encode(pending)
    }

    private func savePendingActions(_ actions: [DiplomaticActionRecord], for game: Game) {
        game.pendingDiplomaticActionsData = try? JSONEncoder().encode(actions)
    }

    // MARK: - Committee Approval

    /// Check if an action requires Standing Committee approval
    func requiresCommitteeApproval(_ action: DiplomaticAction, for game: Game) -> Bool {
        guard action.requiresCommitteeApproval else { return false }

        // General Secretary can decree if allowed
        if action.canBeDecree {
            if game.currentPositionIndex >= 7 {
                // Check if emergency powers or similar law allows bypass
                if game.hasFlag("emergency_powers_active") {
                    return false
                }
            }
        }

        return true
    }

    /// Submit an action for Standing Committee approval
    func submitForApproval(
        _ action: DiplomaticAction,
        targetCountry: ForeignCountry?,
        for game: Game
    ) {
        // This would integrate with the Standing Committee service
        // For now, we create a record that gets processed in committee
        let proposal = DiplomaticActionRecord(
            actionId: action.id,
            actionName: action.name,
            targetCountryId: targetCountry?.countryId,
            targetBlocId: nil,
            initiatedTurn: game.turnNumber,
            completionTurn: game.turnNumber + 1, // Committee votes next turn
            initiatedBy: "player"
        )

        addPendingAction(proposal, for: game)
    }
}

// MARK: - Game Extension for Diplomatic Action Storage

extension Game {
    /// Data storage for action cooldowns (uses variables dictionary)
    var diplomaticCooldownsData: Data? {
        get {
            guard let string = variables["_diplomatic_cooldowns"] else { return nil }
            return string.data(using: .utf8)
        }
        set {
            if let data = newValue, let string = String(data: data, encoding: .utf8) {
                variables["_diplomatic_cooldowns"] = string
            } else {
                variables.removeValue(forKey: "_diplomatic_cooldowns")
            }
        }
    }

    /// Data storage for pending diplomatic actions (uses variables dictionary)
    var pendingDiplomaticActionsData: Data? {
        get {
            guard let string = variables["_pending_diplomatic_actions"] else { return nil }
            return string.data(using: .utf8)
        }
        set {
            if let data = newValue, let string = String(data: data, encoding: .utf8) {
                variables["_pending_diplomatic_actions"] = string
            } else {
                variables.removeValue(forKey: "_pending_diplomatic_actions")
            }
        }
    }

    /// Country ids currently under our economic sanctions (uses variables dictionary).
    /// The per-turn reader lives in DiplomaticActionService.processOngoingDiplomaticStates.
    var sanctionedCountryIds: [String] {
        get {
            guard let string = variables["_sanctioned_countries"],
                  let data = string.data(using: .utf8) else { return [] }
            return (try? JSONDecoder().decode([String].self, from: data)) ?? []
        }
        set {
            if !newValue.isEmpty,
               let data = try? JSONEncoder().encode(newValue),
               let string = String(data: data, encoding: .utf8) {
                variables["_sanctioned_countries"] = string
            } else {
                variables.removeValue(forKey: "_sanctioned_countries")
            }
        }
    }

    /// Active military occupations (uses variables dictionary).
    /// Created by `authorize_intervention`, torn down by `withdraw_forces`.
    var activeOccupations: [MilitaryOccupation] {
        get {
            guard let string = variables["_active_occupations"],
                  let data = string.data(using: .utf8) else { return [] }
            return (try? JSONDecoder().decode([MilitaryOccupation].self, from: data)) ?? []
        }
        set {
            if !newValue.isEmpty,
               let data = try? JSONEncoder().encode(newValue),
               let string = String(data: data, encoding: .utf8) {
                variables["_active_occupations"] = string
            } else {
                variables.removeValue(forKey: "_active_occupations")
            }
        }
    }

    /// Check if a game flag is set
    func hasFlag(_ flag: String) -> Bool {
        flags.contains(flag)
    }
}
