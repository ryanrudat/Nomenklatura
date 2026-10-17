//
//  SecurityActionService.swift
//  Nomenklatura
//
//  Service for executing security actions, managing shuanggui detentions,
//  and processing NPC autonomous security behavior following CCP CCDI patterns.
//

import Foundation
import SwiftData

// MARK: - Security Action Service

/// Main service for security operations following CCP CCDI structure
final class SecurityActionService {
    static let shared = SecurityActionService()

    private init() {}

    // MARK: - Validation

    /// Validate whether an action can be executed.
    /// - Parameter viaDecree: When `true`, validates as a Chairman's Decree — bypasses the
    ///   Standing Committee approval gate and the `maxTargetPosition` ceiling, but requires
    ///   `game.decreeChargesRemaining > 0`. The action must also have `canBeDecree == true`.
    func validateAction(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        for game: Game,
        viaDecree: Bool = false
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

        // Check cooldown
        let cooldowns = getSecurityCooldowns(for: game)
        if cooldowns.isOnCooldown(actionId: action.id, currentTurn: game.turnNumber) {
            let remaining = cooldowns.turnsRemaining(actionId: action.id, currentTurn: game.turnNumber)
            return ActionValidationResult(
                canExecute: false,
                reason: "On cooldown (\(remaining) turns remaining)",
                successChance: 0,
                requiresApproval: false,
                targetTooSenior: false
            )
        }

        // Check target requirements
        var targetTooSenior = false
        // Decree bypasses the Standing Committee gate entirely.
        var requiresApproval = viaDecree ? false : action.requiresCommitteeApproval

        if action.targetType == .character, let target = targetCharacter {
            let targetPosition = target.positionIndex ?? 0

            // Decree bypasses the maxTargetPosition ceiling — Chairman can reach anyone.
            if !viaDecree, let maxTarget = action.maxTargetPosition, targetPosition > maxTarget {
                return ActionValidationResult(
                    canExecute: false,
                    reason: "Target is Position \(targetPosition), maximum allowed is Position \(maxTarget)",
                    successChance: 0,
                    requiresApproval: false,
                    targetTooSenior: true
                )
            }

            // Decree also bypasses requiresApprovalAbove thresholds.
            if !viaDecree, let approvalThreshold = action.requiresApprovalAbove, targetPosition > approvalThreshold {
                requiresApproval = true
                targetTooSenior = true
            }
        }

        // Calculate success chance
        let successChance = calculateSuccessChance(action, targetCharacter: targetCharacter, for: game)

        return ActionValidationResult(
            canExecute: true,
            reason: nil,
            successChance: successChance,
            requiresApproval: requiresApproval,
            targetTooSenior: targetTooSenior,
            viaDecree: viaDecree
        )
    }

    // MARK: - Success Chance Calculation

    /// Calculate success chance for an action
    func calculateSuccessChance(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        for game: Game
    ) -> Int {
        var chance = action.baseSuccessChance
        let positionIndex = game.currentPositionIndex

        // Position bonus: +5% per level above minimum
        let positionBonus = (positionIndex - action.effectiveMinimumPosition) * 5
        chance += positionBonus

        // Network bonus: Up to +10% based on network stat
        let networkBonus = min(10, game.network / 10)
        chance += networkBonus

        // Standing bonus: Up to +5% based on standing
        let standingBonus = min(5, game.standing / 20)
        chance += standingBonus

        // Risk level modifier
        chance += action.riskLevel.successModifier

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
        }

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
    }

    /// Execute a security action.
    /// - Parameter viaDecree: When `true`, executes as a Chairman's Decree — consumes a decree
    ///   charge, sets the `used_decree_turn_N` flag, and applies a steep political cost
    ///   (−20 elite loyalty, −10 stability, +20 rival threat, −15 international standing).
    /// - Parameter intensified: When `true` and the action has an intensified variant
    ///   (`hasIntensifiedVariant`), the variant's harsher effect profile and success
    ///   bonus apply — e.g. enhanced interrogation methods, mass detentions. Ignored
    ///   for actions without a variant.
    func executeAction(
        _ action: SecurityAction,
        targetCharacter: GameCharacter?,
        targetFaction: GameFaction?,
        for game: Game,
        modelContext: ModelContext,
        viaDecree: Bool = false,
        intensified: Bool = false
    ) -> ExecutionResult {
        // Validate first
        let validation = validateAction(action, targetCharacter: targetCharacter, targetFaction: targetFaction, for: game, viaDecree: viaDecree)

        guard validation.canExecute else {
            return ExecutionResult(
                succeeded: false,
                roll: 0,
                successChance: 0,
                description: validation.reason ?? "Action cannot be executed",
                effects: SecurityEffects(),
                implicatedCharacters: [],
                detentionCreated: nil
            )
        }

        // Apply decree-specific cost up-front: charge consumed, political cost, flag set.
        if viaDecree {
            applyDecreeCost(for: game)
        }

        // Unilateral execution of a committee-flagged action has a political
        // price — waived when formally decreed (the decree pays its own,
        // larger bill); validation already reports false on the decree path.
        if validation.requiresApproval {
            game.applyCommitteeBypassCost(actionTitle: action.name)
        }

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
            let result = initiateMultiTurnAction(action, targetCharacter: targetCharacter, targetFaction: targetFaction, for: game, intensified: intensified)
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
        let result = resolveAction(action, targetCharacter: targetCharacter, targetFaction: targetFaction, successChance: validation.successChance, for: game, modelContext: modelContext, intensified: intensified)
        if action.id == "launch_formal_investigation", let target = targetCharacter {
            consumeStoredEvidence(against: target, for: game)
        }
        return result
    }

    /// Security action IDs that open / advance a prosecution. Used by the
    /// ProsecutionPipelineService registration in `executeAction`.
    /// (Tier B merge: the absorbed openers — open_case_file, request_shuanggui,
    /// issue_arrest_warrant, prepare_show_trial, initiate_senior_investigation,
    /// investigate_politburo_member — funnel into these three survivors.)
    private static let prosecutionStartingActionIds: Set<String> = [
        "launch_formal_investigation",
        "order_shuanggui",
        "recommend_prosecution"
    ]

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
        intensified: Bool = false
    ) -> ExecutionResult {
        let successChance = calculateSuccessChance(action, targetCharacter: targetCharacter, for: game)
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

        // Set cooldown
        var cooldowns = getSecurityCooldowns(for: game)
        cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
        saveSecurityCooldowns(cooldowns, for: game)

        return ExecutionResult(
            succeeded: true,
            roll: 0,
            successChance: successChance,
            description: "\(action.name) initiated. Will complete in \(executionTurns) turn(s).",
            effects: SecurityEffects(),
            implicatedCharacters: [],
            detentionCreated: nil
        )
    }

    /// Rank-scaled stakes for the merged formal investigation. The survivor's
    /// base numbers apply through Position 4; Positions 5-6 use the absorbed
    /// initiate_senior_investigation profile; Positions 7-8 use the absorbed
    /// investigate_politburo_member profile.
    private func rankScaledInvestigationEffects(succeeded: Bool, targetRank: Int) -> SecurityEffects? {
        if targetRank >= 7 {
            return succeeded
                ? SecurityEffects(suspicionIncrease: 50, evidenceGathered: 40, standingChange: 30, eliteLoyaltyChange: 30)
                : SecurityEffects(standingChange: -40, corruptionRisk: 40)
        }
        if targetRank >= 5 {
            return succeeded
                ? SecurityEffects(suspicionIncrease: 30, evidenceGathered: 35, standingChange: 15, eliteLoyaltyChange: 15)
                : SecurityEffects(standingChange: -20, corruptionRisk: 20)
        }
        return nil
    }

    /// Resolve an action immediately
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
        // Roll for success — bureau chief's competence scales the chance.
        let chiefModifier = bureauChief(for: "securityServices", in: game)?.competenceSuccessModifier ?? 1.0
        var modifiedChance = max(0, min(100, Int((Double(successChance) * chiefModifier).rounded())))

        // Select effect profiles: intensified variant first, then rank scaling
        // for the merged formal investigation.
        var successEffectsProfile = action.successEffects
        var failureEffectsProfile = action.failureEffects
        if intensified, action.hasIntensifiedVariant {
            successEffectsProfile = action.intensifiedSuccessEffects ?? successEffectsProfile
            failureEffectsProfile = action.intensifiedFailureEffects ?? failureEffectsProfile
            modifiedChance = max(0, min(100, modifiedChance + action.intensifiedSuccessBonus))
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

        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= modifiedChance

        // Determine effects
        let effects = succeeded ? successEffectsProfile : failureEffectsProfile

        // Apply effects
        var implicatedCharacters: [String] = []
        var detentionCreated: ShuangguiDetention? = nil

        if succeeded {
            // Apply success effects
            applyEffects(effects, targetCharacter: targetCharacter, targetFaction: targetFaction, for: game, modelContext: modelContext)

            // Handle special triggers
            if effects.initiatesShuanggui, let target = targetCharacter {
                detentionCreated = createShuangguiDetention(for: target, initiatedBy: "Player", game: game, using: &rng)
            }

            if effects.implicatesOthers, let target = targetCharacter {
                implicatedCharacters = generateImplicatedCharacters(from: target, game: game, using: &rng)
            }

            if effects.initiatesTrial, let target = targetCharacter {
                initiateShowTrial(for: target, game: game, modelContext: modelContext)
            }

            if effects.targetExecuted, let target = targetCharacter {
                executeCharacter(target, method: .detention, game: game, modelContext: modelContext)
            }

            if effects.targetDismissed, let target = targetCharacter {
                dismissCharacter(target, game: game, modelContext: modelContext)
            }

            if effects.targetDemoted, let target = targetCharacter {
                demoteCharacter(target, levels: 2, game: game, modelContext: modelContext)
            }

            // Tier D hooks: a successful recruitment places a persistent
            // informant NPC; a successful fabrication plants a real (fake)
            // conspiracy record for the coup machinery to chew on.
            if action.id == "recruit_informant" {
                // trySpawnContact manages game.rng internally — sync our live
                // copy around the call so the seeded chain stays single-stranded.
                game.rng = rng
                spawnRecruitedInformant(for: game)
                rng = game.rng
            }
            if action.id == "fabricate_conspiracy" {
                plantFabricatedConspiracy(against: targetFaction, for: game)
            }
        } else {
            // Apply failure effects
            applyEffects(effects, targetCharacter: targetCharacter, targetFaction: targetFaction, for: game, modelContext: modelContext)
        }

        if setCooldown {
            // Set cooldown
            var cooldowns = getSecurityCooldowns(for: game)
            cooldowns.setCooldown(actionId: action.id, availableTurn: game.turnNumber + action.cooldownTurns)
            saveSecurityCooldowns(cooldowns, for: game)
        }

        // Generate description
        let description = generateResultDescription(action: action, succeeded: succeeded, targetCharacter: targetCharacter, effects: effects)

        return ExecutionResult(
            succeeded: succeeded,
            roll: roll,
            successChance: successChance,
            description: description,
            effects: effects,
            implicatedCharacters: implicatedCharacters,
            detentionCreated: detentionCreated
        )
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

        // Target suspicion (stored in character variables or separate tracking)
        if effects.suspicionIncrease > 0, let target = targetCharacter {
            increaseSuspicion(for: target, by: effects.suspicionIncrease, game: game)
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

    // MARK: - Shuanggui Detention

    /// Create a new shuanggui detention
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

    /// Advance shuanggui detention by one turn
    func advanceDetention(_ detention: inout ShuangguiDetention, game: Game, modelContext: ModelContext) {
        var rng = game.rng
        defer { game.rng = rng }
        let phaseBeforeAdvance = detention.phase
        detention.turnsInDetention += 1

        // Evidence accumulates each turn
        let evidenceGain = Int.random(in: 5...15, using: &rng)
        detention.evidenceAccumulated = min(100, detention.evidenceAccumulated + evidenceGain)

        // Phase progression based on evidence and time
        switch detention.phase {
        case .isolation:
            if detention.turnsInDetention >= 2 {
                detention.phase = .interrogation
            }
        case .interrogation:
            if detention.turnsInDetention >= 4 || detention.evidenceAccumulated >= 50 {
                detention.phase = .confession
            }
        case .confession:
            // Check for confession based on target personality
            if let target = game.character(withId: detention.targetCharacterId) {
                let confessionChance = calculateConfessionChance(target: target, detention: detention)
                if Int.random(in: 1...100, using: &rng) <= confessionChance {
                    detention.confessionObtained = true
                    detention.confessionType = determineConfessionType(target: target, using: &rng)

                    // Implicates others?
                    if detention.confessionType == .implicatedOthers {
                        detention.implicatedCharacterIds = generateImplicatedCharacters(from: target, game: game, using: &rng)
                    }

                    detention.phase = .documentation
                }
            }
        case .documentation:
            if detention.turnsInDetention >= 8 {
                detention.phase = .referral
            }
        case .referral:
            // Ready for outcome
            break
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

        // Check for "accidents" - rare death in detention
        if detention.turnsInDetention > 8 && detention.evidenceAccumulated >= 80 {
            if Int.random(in: 1...100, using: &rng) <= 5 { // 5% chance
                detention.outcome = .diedInDetention
                if let target = game.character(withId: detention.targetCharacterId) {
                    executeCharacter(target, method: .detention, game: game, modelContext: modelContext)
                }
            }
        }
    }

    /// Calculate confession chance based on target personality
    private func calculateConfessionChance(target: GameCharacter, detention: ShuangguiDetention) -> Int {
        var chance = 30 // Base 30%

        // Time pressure increases chance
        chance += detention.turnsInDetention * 5

        // Evidence pressure
        chance += detention.evidenceAccumulated / 3

        // Personality modifiers
        chance -= target.personality.loyal / 3   // High loyalty resists
        if target.personality.paranoid > 50 {
            chance -= 10                        // Paranoid characters resist
        }
        if target.personality.ambitious > 70 {
            chance += 10                        // Ambitious may confess to save themselves
        }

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
    /// frightened — fear compels (stanceScore weighs it).
    /// Internal (not private) so the board tests can drive it directly.
    func generateImplicatedCharacters(from target: GameCharacter, game: Game, using rng: inout SeededRNG) -> [String] {
        var implicated: [String] = []
        let service = NomenklaturaService.shared
        let patronOf = service.board(in: game)?.patronOf ?? [:]
        let targetKey = target.id.uuidString
        let targetPatron = patronOf[targetKey]

        let associates = game.characters.filter { $0.id != target.id && $0.isAlive && service.isPoliticalActor($0) }
        func inTail(_ character: GameCharacter) -> Bool {
            patronOf[character.id.uuidString] == targetKey || character.id.uuidString == targetPatron
        }
        let ordered = associates.filter(inTail) + associates.filter { !inTail($0) }

        for character in ordered {
            let chance: Int
            if inTail(character) {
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

    // MARK: - Character Fate (Death/Dismissal)

    enum ExecutionMethod: String {
        case trial          // Executed after show trial
        case detention      // "Suicide" during shuanggui
        case accident       // "Accident"
        case purge          // Mass purge execution
    }

    /// Execute a character (death)
    func executeCharacter(
        _ character: GameCharacter,
        method: ExecutionMethod,
        game: Game,
        modelContext: ModelContext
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

        // Effects on game state
        NomenklaturaService.shared.applyRepressionFear(intensity: 10, game: game)  // Fear, not loyalty
        game.applyStat("internationalStanding", change: -5)
        game.applyStat("stability", change: -3)
    }

    /// Dismiss a character from their position
    func dismissCharacter(
        _ character: GameCharacter,
        game: Game,
        modelContext: ModelContext
    ) {
        // Remove from current position
        if let positionIndex = character.positionIndex, positionIndex > 0 {
            vacatePosition(character: character, game: game)
            character.positionIndex = 0
            character.title = "Disgraced Former Official"
        }

        #if DEBUG
        print("[SECURITY] \(character.name) was dismissed from their position.")
        #endif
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

    // MARK: - NPC Autonomous Security Behavior

    /// Process autonomous security NPC actions each turn
    func processNPCSecurityActions(game: Game, modelContext: ModelContext) -> [NPCSecurityEvent] {
        var rng = game.rng
        defer { game.rng = rng }
        var events: [NPCSecurityEvent] = []

        // Get security track officials (Position 3+)
        let securityOfficials = game.characters.filter { character in
            character.isAlive &&
            !character.isDetained &&
            character.positionTrack == "securityServices" &&
            (character.positionIndex ?? 0) >= 3
        }

        for official in securityOfficials {
            // 25% chance to take action each turn
            guard Int.random(in: 1...100, using: &rng) <= 25 else { continue }

            if let action = evaluateNPCSecurityAction(for: official, game: game, using: &rng) {
                let event = executeNPCSecurityAction(action, by: official, game: game, modelContext: modelContext)
                events.append(event)
            }
        }

        return events
    }

    /// Evaluate what security action an NPC should take
    private func evaluateNPCSecurityAction(
        for character: GameCharacter,
        game: Game,
        using rng: inout SeededRNG
    ) -> NPCSecurityActionPlan? {
        let position = character.positionIndex ?? 0
        let goals = character.goals ?? []

        // Check for security-related goals
        // Using .rootOutTraitors as the existing goal for security NPCs who investigate
        let hasInvestigateGoal = goals.contains { $0.goalType == .rootOutTraitors || $0.goalType == .purgeEnemies }
        // Note: hasProtectGoal reserved for future defensive actions
        _ = goals.contains { $0.goalType == .protectPosition }

        // Find potential targets based on goals
        if hasInvestigateGoal {
            // Look for characters with high corruption evidence
            if let target = findCorruptTarget(for: character, game: game, using: &rng) {
                // Choose action based on position (Tier B merge: open_case_file
                // folded into launch_formal_investigation, which rank-scales).
                let actionId: String
                if position >= 5 {
                    actionId = "order_shuanggui"
                } else {
                    actionId = "launch_formal_investigation"
                }

                return NPCSecurityActionPlan(
                    actionId: actionId,
                    targetCharacterId: target.id.uuidString,
                    priority: 60
                )
            }
        }

        // Routine surveillance on random characters
        if position >= 2 {
            if let randomTarget = game.characters.filter({ $0.isAlive && $0.id != character.id }).randomElement(using: &rng) {
                return NPCSecurityActionPlan(
                    actionId: "conduct_surveillance",
                    targetCharacterId: randomTarget.id.uuidString,
                    priority: 30
                )
            }
        }

        return nil
    }

    /// Find a corrupt target for investigation
    private func findCorruptTarget(for investigator: GameCharacter, game: Game, using rng: inout SeededRNG) -> GameCharacter? {
        let investigatorPosition = investigator.positionIndex ?? 0

        // Find characters with corruption indicators
        return game.characters
            .filter { target in
                target.isAlive &&
                target.id != investigator.id &&
                !target.isDetained &&
                (target.positionIndex ?? 0) < investigatorPosition && // Can only target juniors
                (target.factionId != investigator.factionId || investigatorPosition >= 5) // Different faction unless senior
            }
            .randomElement(using: &rng)
    }

    /// Execute an NPC security action
    private func executeNPCSecurityAction(
        _ plan: NPCSecurityActionPlan,
        by character: GameCharacter,
        game: Game,
        modelContext: ModelContext
    ) -> NPCSecurityEvent {
        guard let action = SecurityAction.action(withId: plan.actionId) else {
            return NPCSecurityEvent(
                id: UUID().uuidString,
                turn: game.turnNumber,
                characterId: character.id.uuidString,
                characterName: character.name,
                actionId: plan.actionId,
                targetCharacterId: plan.targetCharacterId,
                success: false,
                description: "Action not found"
            )
        }

        let target = plan.targetCharacterId.flatMap { id in
            game.characters.first { $0.id.uuidString == id }
        }

        // Calculate success — bureau chief's competence scales the chance.
        let successChance = calculateSuccessChance(action, targetCharacter: target, for: game)
        let chiefModifier = bureauChief(for: "securityServices", in: game)?.competenceSuccessModifier ?? 1.0
        let modifiedChance = max(0, min(100, Int((Double(successChance) * chiefModifier).rounded())))
        var rng = game.rng
        defer { game.rng = rng }
        let roll = Int.random(in: 1...100, using: &rng)
        let succeeded = roll <= modifiedChance

        // Apply effects if succeeded
        if succeeded {
            applyEffects(action.successEffects, targetCharacter: target, targetFaction: nil as GameFaction?, for: game, modelContext: modelContext)

            // Special handling for detention
            if action.successEffects.initiatesShuanggui || action.successEffects.targetDetained, let target = target {
                _ = createShuangguiDetention(for: target, initiatedBy: character.name, game: game, using: &rng)
            }

            // Death/dismissal
            if action.successEffects.targetExecuted, let target = target {
                executeCharacter(target, method: .purge, game: game, modelContext: modelContext)
            }
            if action.successEffects.targetDismissed, let target = target {
                dismissCharacter(target, game: game, modelContext: modelContext)
            }
        }

        let description = generateNPCActionDescription(
            action: action,
            character: character,
            target: target,
            succeeded: succeeded
        )

        return NPCSecurityEvent(
            id: UUID().uuidString,
            turn: game.turnNumber,
            characterId: character.id.uuidString,
            characterName: character.name,
            actionId: action.id,
            targetCharacterId: plan.targetCharacterId,
            success: succeeded,
            description: description
        )
    }

    /// Generate description for NPC action
    private func generateNPCActionDescription(
        action: SecurityAction,
        character: GameCharacter,
        target: GameCharacter?,
        succeeded: Bool
    ) -> String {
        let targetName = target?.name ?? "unknown subject"
        let title = character.title ?? "Security Official"

        if succeeded {
            switch action.id {
            case "conduct_surveillance":
                return "\(title) \(character.name) placed \(targetName) under surveillance."
            case "launch_formal_investigation":
                return "The State Protection Bureau launched a formal investigation into \(targetName)."
            case "order_shuanggui":
                return "\(targetName) was detained under special measures by order of \(character.name)."
            default:
                return "\(character.name) executed security action: \(action.name)"
            }
        } else {
            return "\(character.name) attempted \(action.name.lowercased()) but was unsuccessful."
        }
    }

    // MARK: - Helper: Result Description

    private func generateResultDescription(
        action: SecurityAction,
        succeeded: Bool,
        targetCharacter: GameCharacter?,
        effects: SecurityEffects
    ) -> String {
        let targetName = targetCharacter?.name ?? "the target"

        if succeeded {
            switch action.id {
            case "conduct_surveillance":
                return "Surveillance on \(targetName) yielded useful intelligence."
            case "launch_formal_investigation":
                return "A formal investigation has been opened into \(targetName)."
            case "order_shuanggui":
                return "\(targetName) has been detained under special measures at a designated location."
            case "execute_without_trial":
                return "\(targetName) died during detention. The official report cites suicide."
            default:
                return "\(action.name) completed successfully."
            }
        } else {
            return "\(action.name) failed. \(targetName) may be aware of the attempt."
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

        // Tier D per-turn aftermath (this is the service's once-per-turn entry
        // point from GameEngine.processBureauOperations): recruited informants
        // can be burned, and old fabrications can surface as scandals.
        processInformantCompromise(for: game)
        processFabricationExposure(for: game)

        return completedRecords
    }

    /// Advance all active detentions by one turn and resolve finished detentions.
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

            // Auto-resolve very long detentions to avoid permanent limbo.
            if detentions[index].outcome == nil &&
                detentions[index].phase == .referral &&
                detentions[index].turnsInDetention >= detentions[index].maxDetentionTurns {
                detentions[index].outcome = detentions[index].confessionObtained ? .referredToTrial : .warned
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

    // MARK: - Tier D Hooks (plant_evidence / recruit_informant / fabricate_conspiracy)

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

    /// A recruited informant on the books — spawned by recruit_informant and
    /// tracked for per-turn compromise risk.
    struct InformantRecord: Codable {
        let templateId: String
        let name: String
        let recruitedTurn: Int
    }

    func informantRoster(for game: Game) -> [InformantRecord] {
        guard let raw = game.variables["security_informants"],
              let data = raw.data(using: .utf8),
              let roster = try? JSONDecoder().decode([InformantRecord].self, from: data) else {
            return []
        }
        return roster
    }

    private func saveInformantRoster(_ roster: [InformantRecord], for game: Game) {
        if let data = try? JSONEncoder().encode(roster),
           let string = String(data: data, encoding: .utf8) {
            game.variables["security_informants"] = string
        }
    }

    /// Tier D (recruit_informant): spawn a persistent informant NPC via
    /// NetworkContactSystem and put them on the books. Reuses the
    /// cultivate_informants template pool — NetworkContactSystem owns the
    /// archetypes; this action is the security bureau's recruiting arm.
    /// Caller must have synced `game.rng` first (trySpawnContact rolls
    /// against game.rng internally).
    private func spawnRecruitedInformant(for game: Game) {
        guard let contact = NetworkContactSystem.shared.trySpawnContact(actionId: "cultivate_informants", game: game) else {
            return // spawn roll failed or contact cap reached — the recruitment stays abstract
        }
        game.characters.append(contact)

        var roster = informantRoster(for: game)
        roster.append(InformantRecord(templateId: contact.templateId, name: contact.name, recruitedTurn: game.turnNumber))
        saveInformantRoster(roster, for: game)

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: "\(contact.name) (\(contact.title ?? "asset")) has agreed to report to your handlers. A new pair of eyes inside the apparatus."
        )
        event.importance = 5
        event.game = game
        game.events.append(event)
    }

    /// Per-turn compromise risk for recruited informants: each active
    /// informant has a small chance of being caught, costing network and
    /// standing and removing them from play.
    private func processInformantCompromise(for game: Game) {
        let roster = informantRoster(for: game)
        guard !roster.isEmpty else { return }

        var rng = game.rng
        defer { game.rng = rng }

        var burned: [InformantRecord] = []
        let survivors = roster.filter { record in
            guard let informant = game.characters.first(where: { $0.templateId == record.templateId }),
                  informant.isActive else {
                return false // dead/removed by other systems — drop off the books silently
            }
            guard Int.random(in: 1...100, using: &rng) <= BalanceConfig.informantCompromiseChance else {
                return true
            }
            informant.markRemovedFromPosition(reason: .imprisoned, turn: game.turnNumber)
            burned.append(record)
            return false
        }

        guard survivors.count != roster.count else { return }
        saveInformantRoster(survivors, for: game)

        for record in burned {
            game.applyStat("network", change: BalanceConfig.informantCompromiseNetworkPenalty)
            game.applyStat("standing", change: BalanceConfig.informantCompromiseStandingPenalty)
            let event = GameEvent(
                turnNumber: game.turnNumber,
                eventType: .crisis,
                summary: "Your informant \(record.name) has been caught passing material. The channel is burned — and the interrogators will want to know who was on the other end."
            )
            event.importance = 7
            event.game = game
            game.events.append(event)
        }
    }

    /// Marker for a manufactured conspiracy — the lie is kept on file so it
    /// can surface later as a scandal.
    struct FabricationRecord: Codable {
        let turn: Int
        let factionName: String
        let framedNames: [String]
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

        let framed = game.characters
            .filter { $0.isActive && $0.factionId == faction.factionId }
            .sorted {
                let lhs = $0.positionIndex ?? 0
                let rhs = $1.positionIndex ?? 0
                if lhs != rhs { return lhs > rhs }
                return $0.disposition < $1.disposition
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
        let marker = FabricationRecord(turn: game.turnNumber, factionName: faction.name, framedNames: framed.map(\.name))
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
            briefText: "The file is complete: photographs, ledgers, a courier's confession — every page of it manufactured on your orders, every page of it damning.\n\n\(ringleader.name) stands at the center of a plot that never existed, with \(others) other member\(others == 1 ? "" : "s") of \(faction.name) named alongside. The apparatus believes it. Now the Chairman must decide what the truth will be.",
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

        game.variables["fabricated_conspiracy"] = nil
        game.applyStat("standing", change: BalanceConfig.fabricationExposedStandingPenalty)
        game.applyStat("eliteLoyalty", change: BalanceConfig.fabricationExposedEliteLoyaltyPenalty)
        game.applyStat("popularSupport", change: BalanceConfig.fabricationExposedPopularSupportPenalty)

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

    private func increaseSuspicion(for character: GameCharacter, by amount: Int, game: Game) {
        // Store suspicion levels in game variables
        let key = "suspicion_\(character.id.uuidString)"
        let current = Int(game.variables[key] ?? "0") ?? 0
        game.variables[key] = String(min(100, current + amount))
    }

    private func gatherEvidence(against character: GameCharacter, amount: Int, game: Game) {
        let key = "evidence_\(character.id.uuidString)"
        let current = Int(game.variables[key] ?? "0") ?? 0
        game.variables[key] = String(min(100, current + amount))
    }
}

// MARK: - Supporting Types

/// Plan for NPC security action
struct NPCSecurityActionPlan {
    let actionId: String
    let targetCharacterId: String?
    let priority: Int
}

/// Event generated by NPC security action
struct NPCSecurityEvent: Identifiable, Codable {
    let id: String
    let turn: Int
    let characterId: String
    let characterName: String
    let actionId: String
    let targetCharacterId: String?
    let success: Bool
    let description: String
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
