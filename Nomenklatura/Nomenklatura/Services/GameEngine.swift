//
//  GameEngine.swift
//  Nomenklatura
//
//  Core game logic: actions, promotions, win/lose conditions
//

import Foundation
import SwiftData
import os.log

private let gameLogger = Logger(subsystem: "com.ryanrudat.Nomenklatura", category: "GameEngine")

// MARK: - Game Engine

@MainActor
class GameEngine {
    static let shared = GameEngine()

    /// Personal action IDs that open a prosecution pipeline lane against the
    /// primary rival. Mirrors the .purgeEnemies category in PersonalActionGenerator
    /// — kept in lockstep with that file.
    fileprivate static let purgeStartingActionIds: Set<String> = [
        "order_show_trial",
        "launch_anticorruption"
    ]

    // MARK: - Personal Action Execution

    /// Execute a personal action and return the result
    func executeAction(_ action: PersonalAction, game: Game, ladder: [LadderPosition]) -> ActionResult {
        // Check if action is available
        let availability = action.isAvailable(game: game)
        guard availability.available else {
            return ActionResult(
                success: false,
                outcomeText: availability.reason ?? "This action is not available."
            )
        }

        // Check AP cost
        guard game.actionPoints >= action.costAP else {
            return ActionResult(
                success: false,
                outcomeText: "Not enough action points."
            )
        }

        // Check if action already used this turn
        guard !game.usedActionsThisTurn.contains(action.id) else {
            return ActionResult(
                success: false,
                outcomeText: "You have already performed this action this turn."
            )
        }

        // Prosecution pipeline registration: purge-style personal actions
        // (order_show_trial, launch_anticorruption) open a prosecution
        // lane. The target is the
        // player's current primary rival (this category targets rivals by
        // design). If a prosecution already exists, the UI is responsible
        // for having surfaced the Reinforce / Cancel prompt; this call is
        // a soft-no-op when conflict exists and escalate wasn't requested.
        if Self.purgeStartingActionIds.contains(action.id), let rival = game.primaryRival {
            _ = ProsecutionPipelineService.shared.initiate(kind: .personalAction, target: rival, in: game)
        }

        // Deduct AP and track action as used
        game.actionPoints -= action.costAP
        game.usedActionsThisTurn.append(action.id)

        // Calculate risk of discovery
        let discoveryResult = calculateDiscovery(action: action, game: game)

        // Base effects (always apply)
        var statChanges = action.effects

        // If discovered, there are consequences
        var outcomeText = ""
        var newFlags: [String] = []

        // One-shot opportunity flags are consumed by the action that spends
        // them: evidence is used up in the denunciation, a scandal goes stale
        // once exploited. Re-collect before playing the card again.
        var removedFlags: [String] = []
        switch action.id {
        case "denounce_rival": removedFlags.append("rival_evidence_collected")
        case "exploit_scandal": removedFlags.append("rival_scandal_brewing")
        default: break
        }

        if discoveryResult.wasDiscovered {
            // Discovery consequences based on action type
            let discoveryOutcome = handleDiscovery(action: action, game: game, discoveredBy: discoveryResult.discoveredBy)
            outcomeText = discoveryOutcome.text
            statChanges.merge(discoveryOutcome.additionalEffects) { _, new in new }
            newFlags = discoveryOutcome.newFlags
        } else {
            // Success - generate appropriate outcome text
            outcomeText = generateSuccessOutcome(action: action, game: game)

            // Some actions grant flags on success
            newFlags = getSuccessFlags(action: action)
        }

        // Apply stat changes
        for (key, value) in statChanges {
            game.applyStat(key, change: value)
        }

        // Family actions operate on the household model, not applyStat keys.
        if let family = game.playerFamily, family.hasFamily {
            switch action.id {
            case "family_evening":
                family.improveHarmony(amount: 8)
                family.relievePressure()
            case "root_out_informant":
                let cleared = family.clearInformants()
                family.damageHarmony(amount: 15)
                if !cleared.isEmpty {
                    outcomeText = "The truth comes out at the kitchen table: \(cleared.joined(separator: ", ")) had been reporting to State Security handlers. There are tears, promises, and a silence that will take years to mend. But the leak is closed."
                }
            default: break
            }
        }

        // Try to spawn a network contact for network-building actions
        if !discoveryResult.wasDiscovered && action.category == .buildNetwork {
            if let newContact = NetworkContactSystem.shared.trySpawnContact(actionId: action.id, game: game) {
                game.characters.append(newContact)
            }
        }

        // Apply flags
        for flag in newFlags {
            if !game.flags.contains(flag) {
                game.flags.append(flag)
            }
        }
        for flag in removedFlags {
            game.flags.removeAll { $0 == flag }
        }

        // Handle special action side effects (only on success)
        if !discoveryResult.wasDiscovered {
            switch action.id {
            case "abolish_term_limits":
                game.termLimitsAbolished = true
                // Keep the Laws registry in sync with the mechanic — without
                // this the Laws UI still shows term limits intact while the
                // succession clock is gone. Mirrors the SC law pipeline's
                // bookkeeping (StandingCommitteeService.processLawChangeVote).
                if let law = game.laws.first(where: { $0.lawId == "term_limits" }),
                   law.lawCurrentState != .abolished {
                    law.modify(to: .abolished, by: "The Chairman", forced: true, turn: game.turnNumber)
                    game.lawsModifiedCount += 1
                }
                // The norm-breaking act that gates Supreme Chairman (design §5/§7):
                // it removes the succession clock but spikes elite resentment and
                // draws international condemnation. (Tiers 2026-06.)
                game.setIntVariable("elite_resentment", min(100, game.intVariable("elite_resentment") + 25))
                game.applyStat("internationalStanding", change: -10)
            case "order_show_trial":
                // Create a REAL show trial against the rival this action targets,
                // rather than only setting a cosmetic flag. ShowTrialService drives
                // the accusation → confession → sentencing arc and coordinates the
                // already-opened prosecution lane (above). (Audit 2026-06.)
                if let rival = game.primaryRival {
                    let charges: [TrialCharge] = [.counterRevolutionary, .economicSabotage]
                    _ = ShowTrialService.shared.initiateTrial(against: rival, charges: charges, game: game)
                }
            case "pack_standing_committee":
                // Tier D hook: real roster mutation — swap the committee's most
                // hostile member for a loyalist. Mechanics live in
                // PersonalActionGenerator.applyPackStandingCommittee.
                if let packNarrative = PersonalActionGenerator.applyPackStandingCommittee(game: game) {
                    outcomeText += "\n\n" + packNarrative
                }
            case "modify_constitution":
                // Tier D hook: force the next amendment on the slate through the
                // Laws registry (one-time per law). Mechanics live in
                // PersonalActionGenerator.applyModifyConstitution.
                if let amendNarrative = PersonalActionGenerator.applyModifyConstitution(game: game) {
                    outcomeText += "\n\n" + amendNarrative
                }
            default:
                break
            }

            // Apply track affinity for personal action category
            let actionTrack: ExpandedCareerTrack? = {
                switch action.category {
                case .purgeEnemies: return .securityServices
                case .undermineRivals: return .securityServices
                case .controlInformation: return .partyApparatus
                case .securePosition: return .partyApparatus
                case .consolidatePower: return .stateMinistry
                case .buildNetwork, .makeYourPlay: return nil
                }
            }()
            if let actionTrack = actionTrack {
                game.addTrackAffinity(
                    track: actionTrack,
                    amount: 2,
                    source: .personalAction,
                    description: "Personal action: \(action.title)"
                )
            }
        }

        // Log the event
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .personalAction,
            summary: discoveryResult.wasDiscovered ?
                "[DISCOVERED] \(action.title)" : action.title
        )
        event.importance = discoveryResult.wasDiscovered ? 8 : 5
        event.game = game
        game.events.append(event)

        return ActionResult(
            success: !discoveryResult.wasDiscovered,
            outcomeText: outcomeText,
            statChanges: statChanges,
            wasDiscovered: discoveryResult.wasDiscovered,
            discoveredBy: discoveryResult.discoveredBy,
            newFlags: newFlags,
            removedFlags: removedFlags
        )
    }

    private func calculateDiscovery(action: PersonalAction, game: Game) -> (wasDiscovered: Bool, discoveredBy: String?) {
        // Base discovery chance based on risk level
        var discoveryChance: Int
        switch action.riskLevel {
        case .low: discoveryChance = BalanceConfig.discoveryChanceLowRisk
        case .medium: discoveryChance = BalanceConfig.discoveryChanceMediumRisk
        case .high: discoveryChance = BalanceConfig.discoveryChanceHighRisk
        }

        // Modifiers
        // High network reduces discovery chance
        if game.network >= 50 {
            discoveryChance -= 10
        } else if game.network < 20 {
            discoveryChance += 10
        }

        // High rival threat increases discovery (they're watching)
        if game.rivalThreat >= 70 {
            discoveryChance += 15
        } else if game.rivalThreat >= 50 {
            discoveryChance += 5
        }

        // Low patron favor means less protection
        if game.patronFavor < 30 {
            discoveryChance += 10
        }

        // An informant inside your own household reports what they see.
        if game.playerFamily?.hasInformant == true {
            discoveryChance += 10
        }

        // Clamp
        discoveryChance = max(0, min(80, discoveryChance))

        // Roll — use seeded RNG so player bug reports are reproducible.
        var rng = game.rng
        defer { game.rng = rng }
        let roll = Int.random(in: 1...100, using: &rng)
        let wasDiscovered = roll <= discoveryChance

        // Who discovered?
        var discoveredBy: String? = nil
        if wasDiscovered {
            // Usually the rival or security apparatus
            if let rival = game.primaryRival {
                discoveredBy = rival.name
            } else if let patron = game.patron, Int.random(in: 1...100, using: &rng) <= 30 {
                discoveredBy = patron.name
            } else {
                discoveredBy = "State Security"
            }
        }

        return (wasDiscovered, discoveredBy)
    }

    private func handleDiscovery(action: PersonalAction, game: Game, discoveredBy: String?) -> (text: String, additionalEffects: [String: Int], newFlags: [String]) {
        var text = ""
        var effects: [String: Int] = [:]
        var flags: [String] = []

        let discoverer = discoveredBy ?? "unknown parties"

        switch action.category {
        case .buildNetwork:
            text = "Your attempt to expand your network has been noticed by \(discoverer). They watch you more closely now."
            effects["rivalThreat"] = 10
            effects["patronFavor"] = -5

        case .undermineRivals:
            text = "\(discoverer) has uncovered your scheme. Your reputation for loyalty takes a significant hit, and your rivals know you're a threat."
            effects["rivalThreat"] = 20
            effects["patronFavor"] = -15
            effects["reputationLoyal"] = -15
            effects["reputationCunning"] = 5 // They know you play the game

        case .securePosition:
            text = "Your defensive maneuvers were noticed by \(discoverer). It raises questions about why you feel the need to protect yourself."
            effects["patronFavor"] = -10
            effects["rivalThreat"] = 5

        case .makeYourPlay:
            text = "\(discoverer) has exposed your power grab. This is a serious blow to your position. The Politburo questions your loyalty."
            effects["standing"] = -20
            effects["patronFavor"] = -25
            effects["rivalThreat"] = 25
            effects["reputationLoyal"] = -20
            flags.append("exposed_ambition")

        case .purgeEnemies:
            text = "\(discoverer) has learned of your purge preparations. Potential targets are now on high alert and building counter-alliances."
            effects["rivalThreat"] = 20
            effects["eliteLoyalty"] = -15
            effects["reputationRuthless"] = 10

        case .controlInformation:
            text = "\(discoverer) has exposed your propaganda manipulation. Your credibility with the press and public takes a severe hit."
            effects["popularSupport"] = -10
            effects["reputationCunning"] = 5
            effects["internationalStanding"] = -5

        case .consolidatePower:
            text = "\(discoverer) has uncovered your power consolidation schemes. The Standing Committee questions your intentions."
            effects["eliteLoyalty"] = -20
            effects["rivalThreat"] = 15
            effects["standing"] = -10
            flags.append("exposed_consolidation")
        }

        return (text, effects, flags)
    }

    private func generateSuccessOutcome(action: PersonalAction, game: Game) -> String {
        // Generate contextual success text based on action
        switch action.id {
        case "plant_ally_security":
            return "A trusted operative within State Security now reports directly to your office. The intelligence may prove invaluable."
        case "cultivate_military":
            return "The officer corps appreciates a General Secretary who understands their concerns. Loyalty deepens."
        case "gather_intel_rival":
            return "Your intelligence network has uncovered details about your rival's activities. Their position may not be as strong as it appears."
        case "leak_failures":
            return "The press office received materials about certain production shortfalls. Questions are being asked. Your rival scrambles to explain."
        case "frame_conspiracy":
            return "Certain documents have found their way to the appropriate authorities. Difficult questions will follow."
        case "private_meeting_secretary":
            return "Your private audience with your key ally went well. The alliance remains strong."
        case "public_praise_patron":
            return "Your speech acknowledging your ally's contributions was well-received. Their faction rallies behind you."
        case "prepare_dossier":
            return "You've compiled intelligence on potential threats to your leadership. Should a challenge come, you'll be prepared."
        case "propose_promotion":
            return "Your chosen loyalist has been installed in the key position. The apparatus responds to your will."
        case "challenge_rival":
            return "Your accusations ring through the Standing Committee chamber. Your rival's face drains of color. The evidence is damning."
        case "begin_coup":
            return "The plotters have been identified and neutralized before they could act. Your decisiveness sends a clear message."
        default:
            return "Your political maneuvering proceeds according to plan."
        }
    }

    private func getSuccessFlags(action: PersonalAction) -> [String] {
        switch action.id {
        case "gather_intel_rival":
            // Unlocks the "Formally denounce" high-stakes play — evidence is
            // the gate, whether honestly gathered or fabricated.
            return ["rival_evidence_collected"]
        case "begin_coup":
            return ["coup_preparations_begun"]
        case "frame_conspiracy":
            return ["rival_evidence_collected"]
        case "order_show_trial":
            return ["show_trial_conducted"]
        case "launch_anticorruption":
            return ["anticorruption_campaign_active"]
        case "create_security_agency":
            return ["parallel_security_created"]
        case "abolish_term_limits":
            return ["term_limits_abolished_via_action"]
        default:
            return []
        }
    }

    // MARK: - Promotion Logic

    /// Default minimum turns in a position before promotion (if not specified in config)
    /// With 2 weeks per turn, 6 turns = ~3 months minimum in each position
    private let defaultMinimumTurnsInPosition = BalanceConfig.defaultMinTurnsInPosition

    /// Check if player can be promoted and return available positions
    func checkPromotionEligibility(game: Game, ladder: [LadderPosition]) -> PromotionCheck {
        let currentPosition = game.currentPositionIndex
        let nextPositionIndex = currentPosition + 1
        let highestPositionIndex = ladder.map(\.index).max() ?? currentPosition

        // Already at top tier
        guard nextPositionIndex <= highestPositionIndex else {
            return PromotionCheck(
                canPromote: false,
                nextPosition: nil,
                reason: "You have reached the pinnacle of power."
            )
        }

        guard let nextPosition = resolveLadderPosition(for: game, at: nextPositionIndex, ladder: ladder) else {
            return PromotionCheck(
                canPromote: false,
                nextPosition: nil,
                reason: "No valid promotion path is available from your current track."
            )
        }

        let currentLadderPosition = resolveLadderPosition(for: game, at: currentPosition, ladder: ladder)

        // Check minimum turns in current position
        let minimumTurns = currentLadderPosition?.minimumTurnsInPosition ?? defaultMinimumTurnsInPosition
        let turnsInPosition = game.turnsInCurrentPosition

        if turnsInPosition < minimumTurns {
            let turnsRemaining = minimumTurns - turnsInPosition
            let weeksRemaining = turnsRemaining * 2
            return PromotionCheck(
                canPromote: false,
                nextPosition: nextPosition,
                reason: "Consolidation requires time. \(turnsRemaining) more turns (~\(weeksRemaining) weeks) in current role."
            )
        }

        // Check standing requirement
        if game.standing < nextPosition.requiredStanding {
            return PromotionCheck(
                canPromote: false,
                nextPosition: nextPosition,
                reason: "Your standing is too low. You need \(nextPosition.requiredStanding) standing."
            )
        }

        // Check patron favor if required
        if let requiredFavor = nextPosition.requiredPatronFavor, game.patronFavor < requiredFavor {
            return PromotionCheck(
                canPromote: false,
                nextPosition: nextPosition,
                reason: "Your patron does not favor you enough. You need \(requiredFavor) patron favor."
            )
        }

        // Check network if required
        if let requiredNetwork = nextPosition.requiredNetwork, game.network < requiredNetwork {
            return PromotionCheck(
                canPromote: false,
                nextPosition: nextPosition,
                reason: "Your network is insufficient. You need \(requiredNetwork) network."
            )
        }

        // Check faction support if required
        if let factionRequirements = nextPosition.requiredFactionSupport {
            for (factionId, requiredStanding) in factionRequirements {
                if let faction = game.factions.first(where: { $0.factionId == factionId }) {
                    if faction.playerStanding < requiredStanding {
                        return PromotionCheck(
                            canPromote: false,
                            nextPosition: nextPosition,
                            reason: "The \(faction.name) does not support you. You need \(requiredStanding) standing with them."
                        )
                    }
                }
            }
        }

        // Check for vacancy (simplified: check if max holders not exceeded)
        let holdersAtPosition = game.characters.filter {
            $0.positionIndex == nextPosition.index && $0.isAlive
        }.count

        if holdersAtPosition >= nextPosition.maxHolders {
            return PromotionCheck(
                canPromote: false,
                nextPosition: nextPosition,
                reason: "There is no vacancy at this level. Someone must fall for you to rise."
            )
        }

        // Check rival threat - if too high, rival blocks promotion
        if game.rivalThreat >= BalanceConfig.rivalPromotionBlockThreshold {
            return PromotionCheck(
                canPromote: false,
                nextPosition: nextPosition,
                reason: "Your rival's faction holds enough Standing Committee votes to block your proposals. Weaken their position first."
            )
        }

        // All requirements met!
        return PromotionCheck(
            canPromote: true,
            nextPosition: nextPosition,
            reason: "You are eligible for promotion to \(nextPosition.title)."
        )
    }

    private func resolveLadderPosition(for game: Game, at index: Int, ladder: [LadderPosition]) -> LadderPosition? {
        let positionsAtIndex = ladder.filter { $0.index == index }
        guard !positionsAtIndex.isEmpty else { return nil }
        if positionsAtIndex.count == 1 { return positionsAtIndex.first }

        // Top leadership converges to shared positions.
        if index >= 7,
           let sharedPosition = positionsAtIndex.first(where: { $0.expandedTrack == .shared }) {
            return sharedPosition
        }

        if let committedTrack = game.currentCommittedTrack,
           let committedPosition = positionsAtIndex.first(where: { $0.expandedTrack == committedTrack }) {
            return committedPosition
        }

        let currentTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        if currentTrack != .shared,
           let currentTrackPosition = positionsAtIndex.first(where: { $0.expandedTrack == currentTrack }) {
            return currentTrackPosition
        }

        if let dominantTrack = game.trackAffinityScores.dominantTrack,
           let dominantPosition = positionsAtIndex.first(where: { $0.expandedTrack == dominantTrack }) {
            return dominantPosition
        }

        if let factionTrack = preferredTrackForFaction(game.playerFactionId),
           let factionPosition = positionsAtIndex.first(where: { $0.expandedTrack == factionTrack }) {
            return factionPosition
        }

        return positionsAtIndex.first(where: { $0.expandedTrack == .shared }) ?? positionsAtIndex.first
    }

    private func preferredTrackForFaction(_ factionId: String?) -> ExpandedCareerTrack? {
        switch factionId {
        case "old_guard":
            return .securityServices
        case "princelings":
            return .militaryPolitical
        case "reformists":
            return .economicPlanning
        case "youth_league":
            return .partyApparatus
        case "regional":
            return .regional
        default:
            return nil
        }
    }

    /// Execute a promotion
    func executePromotion(game: Game, to position: LadderPosition) {
        // Track position history - record the promotion
        PositionHistoryService.shared.recordPlayerPromotion(
            game: game,
            toPositionIndex: position.index,
            positionTitle: position.title,
            track: position.track
        )

        game.currentPositionIndex = position.index
        game.currentTrack = position.track.rawValue  // Update career track when branching
        game.currentExpandedTrack = position.expandedTrack.rawValue  // Update specialized bureau track
        game.turnsInCurrentPosition = 0

        // If moving to a specialized track, add affinity and commit
        if position.expandedTrack != .shared {
            game.addTrackAffinity(
                track: position.expandedTrack,
                amount: 10,
                source: .positionHeld,
                description: "Promoted to \(position.title)"
            )

            // Commit to track when accepting a specialized position
            if game.currentTrackCommitment != .committed {
                game.commitToTrack(position.expandedTrack)
            }
        }

        // Check for apex position
        if position.isApexPosition {
            game.recordApexPosition(track: position.expandedTrack)
        }

        // Log event
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .promotion,
            summary: "Promoted to \(position.title)"
        )
        event.importance = 10
        event.game = game
        game.events.append(event)

        // Promotion affects stats
        game.applyStat("standing", change: 10)
        game.applyStat("rivalThreat", change: 15) // More visible = more enemies

        // If promoted to top position (General Secretary), game mode changes
        if position.index == 8 {
            game.flags.append("reached_general_secretary")
            game.turnsAsGeneralSecretary = 0
            game.variables["turns_as_leader"] = "0"
        }
    }

    // MARK: - Win/Lose Condition Checks

    /// Check all end-game conditions and return result
    func checkGameEndConditions(game: Game, ladder: [LadderPosition]) -> GameEndCheck {
        // A mid-pipeline system (e.g. ConspiracyService on coup defeat) may have
        // already ended the game by writing status/endReason directly. Surface
        // that stored outcome so it flows through the normal endGame path
        // instead of being silently skipped by re-derivation.
        if let storedStatus = GameStatus(rawValue: game.status),
           storedStatus != .active,
           let storedReason = game.endReason {
            return GameEndCheck(gameOver: true, result: storedStatus, reason: storedReason)
        }

        // A removal staged by the plenum, the committee or a successful coup
        // (Game.stageRemoval). Like every other personal loss it may pass to a
        // designated heir.
        if let removal = game.variables[Game.pendingRemovalKey] {
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: removal,
                allowsHeirSuccession: hasImmediateHeirSuccessionPath(game: game)
            )
        }

        // Check loss conditions first
        if let lossResult = checkLossConditions(game: game) {
            return lossResult
        }

        // Check win conditions
        if let winResult = checkWinConditions(game: game, ladder: ladder) {
            return winResult
        }

        // Game continues
        return GameEndCheck(gameOver: false, result: nil, reason: nil)
    }

    private func checkLossConditions(game: Game) -> GameEndCheck? {
        // Structured system-collapse failures from the richer game-over model
        // should end the run immediately, regardless of the simpler balance checks below.
        if let structuredSystemLoss = checkStructuredSystemLossConditions(game: game) {
            return structuredSystemLoss
        }

        // The street's loss route (design §2.7, §7.6.1). The society step
        // writes `end_kind` when the capital garrison refuses to clear
        // Founders' Square or the uprising holds for a third turn. Both are
        // plain losses with no heir: the regime, not the ruler, has fallen.
        if let streetLoss = checkStreetLossConditions(game: game) {
            return streetLoss
        }

        // Explicit personal-failure flags that were previously dormant in the active flow.
        if let flaggedPersonalLoss = checkFlaggedPersonalLossConditions(game: game) {
            return flaggedPersonalLoss
        }

        // EARLY GAME PROTECTION: Don't trigger loss conditions in first 5 turns
        // This gives players time to understand the game and recover from initial events
        // Exception: Catastrophic failures (state collapse) can still end the game
        let earlyGameProtection = game.turnNumber <= BalanceConfig.earlyGameProtectionTurns
        let canUseImmediateHeirSuccession = hasImmediateHeirSuccessionPath(game: game)

        // LOSS: Patron turns on you (purge)
        // Threshold lowered to 10 (from 15) to give more margin
        // Early game protection applies - patron wouldn't act this fast.
        // A patron can only send men at dawn while alive, free, and holding a
        // working post: a dead, jailed or sidelined patron commands no one.
        if !earlyGameProtection && game.patronFavor < BalanceConfig.patronPurgeLossThreshold,
           let patron = game.patron,
           NomenklaturaService.shared.holdsWorkingPost(patron, in: game) {
            let patronName = patron.name
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: "Your patron has turned against you. \(patronName)'s men arrive at dawn. Your political career—and perhaps your life—is over.",
                allowsHeirSuccession: canUseImmediateHeirSuccession
            )
        }

        // LOSS: Standing collapses (dismissed)
        // Early game protection applies - takes time to be fully dismissed
        if !earlyGameProtection && game.standing < BalanceConfig.standingDismissalThreshold {
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: "Your standing has collapsed. You are quietly removed from all positions and reassigned to a minor posting in the Eastern Territories. Your political career is finished.",
                allowsHeirSuccession: canUseImmediateHeirSuccession
            )
        }

        // LOSS: Rival threat maxed (rival coup)
        // Use BalanceConfig threshold - requires extreme rival threat. Shares
        // the early-game grace window with the other personal-failure losses.
        if !earlyGameProtection && game.rivalThreat >= BalanceConfig.assassinationRivalThreat {
            // Also require low network (no protection) as per BalanceConfig
            if game.network <= BalanceConfig.assassinationNetworkThreshold {
                return GameEndCheck(
                    gameOver: true,
                    result: .lost,
                    reason: "Your rivals have outmaneuvered you completely. At the next Politburo meeting, you find yourself facing accusations of counter-revolutionary activity. The vote is unanimous.",
                    allowsHeirSuccession: canUseImmediateHeirSuccession
                )
            }
        }

        // LOSS: Multiple critical stats (state collapse)
        // This is a catastrophic failure - NO early game protection
        // Use stricter threshold (< 10 instead of < 15) for state collapse
        let criticalStats = [
            game.stability,
            game.popularSupport,
            game.foodSupply
        ]
        let criticalCount = criticalStats.filter { $0 < BalanceConfig.stateCollapseCriticalStatThreshold }.count
        if criticalCount >= BalanceConfig.stateCollapseCriticalStatCount {
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: "The state crumbles around you. Riots in the streets, empty shelves in the stores, and the army grows restless. In the chaos, you are swept away with the old regime."
            )
        }

        // LOSS: Military coup (if player at top and military loyalty too low)
        // Use BalanceConfig thresholds
        if (game.currentPositionIndex >= 7 || game.flags.contains("reached_general_secretary")) &&
           game.militaryLoyalty <= BalanceConfig.coupMilitaryLoyaltyThreshold &&
           game.stability <= BalanceConfig.coupStabilityThreshold {
            // Name the actual senior military figure — the cast has no
            // "Marshal Anderson". Fall back to a generic title when no
            // active military-track character exists.
            let coupLeader: String
            if let chief = bureauChief(for: ExpandedCareerTrack.militaryPolitical.rawValue, in: game) {
                coupLeader = chief.title.map { "\(chief.name), \($0)," } ?? chief.name
            } else {
                coupLeader = "The Marshal of the Armed Forces"
            }
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: "Tanks roll through the capital at dawn. \(coupLeader) appears on state television. 'The people's patience has limits,' the announcement declares. Your reign is over."
            )
        }

        // LOSS: Popular revolution (if player at top and popular support too low)
        // Use BalanceConfig thresholds - requires both low stability AND low support
        if (game.currentPositionIndex >= 7 || game.flags.contains("reached_general_secretary")) &&
           game.popularSupport <= BalanceConfig.revolutionPopularSupportThreshold &&
           game.stability <= BalanceConfig.revolutionStabilityThreshold {
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: "The crowds fill the streets. 'Bread! Freedom! Down with the tyrant!' they chant. The security forces refuse to fire on their own people. The palace falls."
            )
        }

        return nil
    }

    /// `game.variables["end_kind"]` (§7.6): "square_refused" when Force at
    /// Founders' Square found a garrison that would not fire and no heir path
    /// stood, "square_streets" on the third consecutive uprising turn. The
    /// guardian's "guardian_detention" travels through `stageRemoval` and is
    /// not read here. No `GameOverType` case is added (§7.6).
    private func checkStreetLossConditions(game: Game) -> GameEndCheck? {
        switch game.variables[SocietyService.endKindKey] {
        case SocietyService.endKindRefused:
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: "The order went to the Capital Garrison at dusk: clear Founders' Square. The commander read it twice and did not give it. By morning the conscripts had put their rifles down among the crowd, the Secretariat's telephones rang unanswered, and the Chairman's car was turned back at the ring road. The regime did not fall to a rival. It fell to a square that would not empty.",
                allowsHeirSuccession: false
            )
        case SocietyService.endKindStreets:
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: "Three quarters of the year the streets belonged to the crowd. The ministries emptied floor by floor, the first secretaries stopped answering the Secretariat, and the state television carried a test pattern. On the last morning a provisional committee read a declaration from the steps of the Secretariat, and nobody in the Capital Garrison moved to stop it. The regime fell in the streets.",
                allowsHeirSuccession: false
            )
        default:
            return nil
        }
    }

    private func checkStructuredSystemLossConditions(game: Game) -> GameEndCheck? {
        guard let condition = GameOverChecker.checkGameOver(game: game) else {
            return nil
        }

        switch condition.type {
        case .nuclearWar, .territorialDisintegration, .capitalFalls, .foreignInvasion:
            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: systemLossReason(for: condition)
            )
        default:
            return nil
        }
    }

    private func checkFlaggedPersonalLossConditions(game: Game) -> GameEndCheck? {
        let canUseImmediateHeirSuccession = hasImmediateHeirSuccessionPath(game: game)

        if game.flags.contains("player_death_imminent") {
            let cause = game.variables["death_cause"] ?? "Natural causes"
            let reason = canUseImmediateHeirSuccession
                ? "Your predecessor has died. Official reports cite \(cause.lowercased())."
                : "Time claims all comrades eventually. Without a successor to continue your work, your influence dies with you."

            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: reason,
                allowsHeirSuccession: canUseImmediateHeirSuccession
            )
        }

        let protectionLevel = game.patronFavor + game.standing
        if game.flags.contains("corruption_exposed"),
           game.corruptionEvidence >= 70,
           protectionLevel < 50 {
            let reason = canUseImmediateHeirSuccession
                ? "The evidence against your predecessor is undeniable. Security forces move before the scandal can be contained."
                : "The evidence was undeniable. Your corruption was laid bare for all to see. The Party makes examples of such betrayals."

            return GameEndCheck(
                gameOver: true,
                result: .lost,
                reason: reason,
                allowsHeirSuccession: canUseImmediateHeirSuccession
            )
        }

        return nil
    }

    private func hasImmediateHeirSuccessionPath(game: Game) -> Bool {
        game.resolveHeirForContinuation() != nil
    }

    private func systemLossReason(for condition: GameOverCondition) -> String {
        let cause = condition.cause.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cause.isEmpty else {
            return condition.type.epitaph
        }

        if cause.hasSuffix(".") || cause.hasSuffix("!") || cause.hasSuffix("?") {
            return "\(cause) \(condition.type.epitaph)"
        }

        return "\(cause). \(condition.type.epitaph)"
    }

    /// True once the player has held power long enough to claim a Survival
    /// victory. This is no longer a terminal auto-win — it is OFFERED to the
    /// player as an optional honorable retirement (see the retirement offer in the
    /// UI). Ambition victories below take precedence and end the game outright.
    func survivalRetirementAvailable(game: Game) -> Bool {
        game.intVariable("turns_as_leader") >= BalanceConfig.survivalRetirementTurns
    }

    private func checkWinConditions(game: Game, ladder: [LadderPosition]) -> GameEndCheck? {
        // Ambition victories are the real climax — checked FIRST and can fire any
        // turn they are met. Survival is intentionally NOT here anymore: it no
        // longer force-ends the game at turn 40; it is offered as an optional
        // retirement so a consolidation-focused player can keep ruling toward one
        // of these greater endings. (Endgame rework 2026-06.)

        // Legacy: all national stats above 70 for 5 consecutive turns
        if game.intVariable("consecutive_high_stat_turns") >= BalanceConfig.legacyVictoryStreakTurns {
            return GameEndCheck(
                gameOver: true,
                result: .won,
                reason: VictoryType.legacy.epitaph,
                victoryType: .legacy
            )
        }

        // Absolute Power: power consolidation >= 90 for 10 consecutive turns
        if game.intVariable("consecutive_supreme_leader_turns") >= BalanceConfig.absolutePowerStreakTurns {
            return GameEndCheck(
                gameOver: true,
                result: .won,
                reason: VictoryType.absolutePower.epitaph,
                victoryType: .absolutePower
            )
        }

        // Reformer: high popular support and international standing with stability (snapshot)
        if game.popularSupport >= 80 &&
           game.internationalStanding >= 80 &&
           game.stability >= 60 {
            return GameEndCheck(
                gameOver: true,
                result: .won,
                reason: VictoryType.reformer.epitaph,
                victoryType: .reformer
            )
        }

        return nil
    }

    /// Call this at end of each turn to update game state
    func endTurnUpdates(game: Game, ladder: [LadderPosition], recordHistory: Bool = true) {
        // Snapshot critical pre-turn invariants so we can detect a half-applied turn.
        let preTurnNumber = game.turnNumber
        let preTreasury = game.treasury
        let preStability = game.stability
        defer {
            // Sanity check: turn number must have stayed the same during processing
            // (the caller increments it AFTER endTurnUpdates returns).
            if game.turnNumber != preTurnNumber {
                print("[GameEngine] WARNING: turnNumber mutated inside endTurnUpdates: \(preTurnNumber) -> \(game.turnNumber)")
            }
            // Touch the pre-snapshot variables to ensure they are retained for future
            // half-applied-turn detection (suppressing unused-let warnings).
            _ = preTreasury
            _ = preStability
        }

        // Increment turns as leader if at General Secretary position
        runStep("trackTurnsAsLeader") {
            if game.currentPositionIndex >= 7 || game.flags.contains("reached_general_secretary") {
                game.setIntVariable("turns_as_leader", game.intVariable("turns_as_leader") + 1)
            }
        }

        // Chairman's Decree pool regen — decree authority scales with chairmanship
        // tier: higher tiers cap MORE charges and regenerate them faster, so
        // consolidating visibly buys you the lever the Committee cannot stop.
        // (Tiers 2026-06. Uses last turn's official tier — a 1-turn lag is fine.)
        runStep("regenerateDecreeCharges") {
            let tier = game.chairmanshipTier
            let maxCharges = tier.decreeMax
            let regenInterval = tier.decreeRegenInterval   // 50 → 18 across tiers
            let turnsSinceLastRegen = game.turnNumber - game.lastDecreeRegenTurn
            if turnsSinceLastRegen >= regenInterval && game.decreeChargesRemaining < maxCharges {
                game.decreeChargesRemaining = min(maxCharges, game.decreeChargesRemaining + 1)
                game.lastDecreeRegenTurn = game.turnNumber
            }
            // Dropping a tier can cost you decree authority — clamp down to the cap.
            if game.decreeChargesRemaining > maxCharges {
                game.decreeChargesRemaining = maxCharges
            }
        }

        // Track consecutive high-stat turns for Legacy Victory
        runStep("trackHighStatStreak") {
            let allStatsHigh = game.stability > 70 &&
                               game.popularSupport > 70 &&
                               game.industrialOutput > 70 &&
                               game.internationalStanding > 70
            if allStatsHigh {
                game.setIntVariable("consecutive_high_stat_turns", game.intVariable("consecutive_high_stat_turns") + 1)
            } else {
                game.setIntVariable("consecutive_high_stat_turns", 0)
            }
        }

        // Track consecutive supreme leader turns for Absolute Power Victory
        runStep("trackPowerConsolidation") {
            game.updatePowerConsolidation()
            // Absolute Power needs the same Supreme gate as the tier (term
            // limits abolished) and a secure Central Committee behind it.
            if game.powerConsolidationScore >= BalanceConfig.absolutePowerScoreThreshold
                && game.termLimitsAbolished
                && Self.chairmanshipCeiling(game: game) ?? .supremeChairman == .supremeChairman {
                game.setIntVariable("consecutive_supreme_leader_turns", game.intVariable("consecutive_supreme_leader_turns") + 1)
            } else {
                game.setIntVariable("consecutive_supreme_leader_turns", 0)
            }

            // Resolve the OFFICIAL chairmanship tier with hysteresis (a deadband at
            // band edges so a one-point wobble doesn't thrash) and the Supreme gate
            // (score alone isn't enough — you must have abolished term limits).
            // Store it for Game.chairmanshipTier and announce on a real change so
            // the player FEELS their grip tighten or slip. (Tiers 2026-06.)
            let currentTier = game.chairmanshipTier
            let resolvedTier = resolveOfficialTier(game: game, current: currentTier)
            game.setIntVariable("official_chairmanship_tier", resolvedTier.rawValue)
            if game.intVariable("chairmanship_tier_seeded") == 1 {
                if resolvedTier != currentTier {
                    announceTierChange(from: currentTier, to: resolvedTier, game: game)
                }
            } else {
                game.setIntVariable("chairmanship_tier_seeded", 1)
            }
        }

        // Natural stat drift
        runStep("applyStatDrift") {
            applyStatDrift(game: game)
        }

        // Chairmanship control-vs-stability tradeoff: elite resentment accrues at
        // the top tiers and, once high, erodes loyalty/stability — the strongman's
        // fragility. Runs after trackPowerConsolidation set this turn's tier.
        runStep("processChairmanshipTradeoff") {
            processChairmanshipTradeoff(game: game)
        }

        // Rival moves (Wave 5 / Audit "deep-politics"):
        //   - expire any overdue moves and apply their pendingEffect
        //   - generate a new named scheme if none currently pending
        // Runs BEFORE simulateNPCActions so the Desk surfaces a fresh
        // move on the same turn the NPC pipeline runs against it.
        // A new principal rival rises if the previous one was removed — so the
        // antagonist seat is rarely empty for long. Runs before move processing so
        // a freshly-emerged rival can immediately begin scheming.
        runStep("processRivalEmergence") {
            processRivalEmergence(game: game)
        }

        runStep("processRivalMoves") {
            RivalMoveGenerator.shared.processTurn(for: game)
        }

        // Heir/successor cultivation: age each active mentoring relationship,
        // accrue neglect, decay loyalty, and let neglected high-ambition
        // proteges turn rival. Previously never called, so turnsActive stayed
        // 0 (the mentoring/neglect mechanic + the_mentor achievement were inert).
        runStep("processSuccessionRelationships") {
            var rng = game.rng
            defer { game.rng = rng }
            for relationship in game.successorRelationships where relationship.isActive {
                relationship.processTurn(currentTurn: game.turnNumber, using: &rng)
            }
        }

        // Returns from disgrace — fallen cadres flagged "may resurface"
        // (canReturnFlag + returnProbability) finally get their roll; the
        // Dossier has advertised this for a while with nothing behind it.
        // See processFallenReturns for the revenge-loop wiring: rehabilitation
        // restores standing, not forgiveness.
        runStep("processFallenReturns") {
            processFallenReturns(game: game)
        }

        // Character actions (rivals plotting, etc.)
        runStep("simulateNPCActions") {
            simulateNPCActions(game: game)
        }

        // Random events that affect stats
        runStep("applyRandomEvents") {
            applyRandomEvents(game: game)
        }

        // International dynamics - foreign relations, treaties, espionage, world tension
        // (Runs early so diplomatic actions are reflected before world events generate)
        runStep("processInternationalDynamics") {
            processInternationalDynamics(game: game)
        }

        // NPC Behavior System - process decay, detection, and updates
        runStep("processNPCBehaviorSystem") {
            processNPCBehaviorSystem(game: game)
        }

        // Bureau-chief agency: chiefs notice when they've been ignored for too
        // many consecutive turns and act on their own initiative. Runs AFTER
        // directive-phase issuance (which completed before endTurnUpdates was
        // called) and BEFORE economic processing — chiefs act before the books
        // close. See BureauChiefAgencyService for the full mechanic.
        runStep("processBureauChiefAgency") {
            BureauChiefAgencyService.shared.processNeglect(for: game)
        }

        // Personality drift: scan recent personnel events and apply modest
        // trait shifts (demotion → ambition+resentment, promotion → loyalty,
        // witnessed purge → paranoia, sustained patron protection → loyalty).
        // Self-contained; reads game.events + character state, writes only
        // personality fields + dedupe flags. See PersonalityDriftService.
        runStep("processPersonalityDrift") {
            PersonalityDriftService.shared.processDrift(for: game)
        }

        // Macro economic processing - GDP, inflation, unemployment, trade balance
        // (runs before political AI so NPCs react to current economic conditions)
        // Treasury snapshot brackets the whole economic block (domestic + foreign
        // economies + strategic-resource feedback) so the recorded delta below is
        // the REAL applied change, not the partial in-service figure.
        let treasuryBeforeEconomy = game.treasury
        runStep("processEconomicSystem") {
            processEconomicSystem(game: game)
        }

        // Economic conditions affect political stability
        runStep("applyEconomicPoliticalFeedback") {
            applyEconomicPoliticalFeedback(game: game)
        }

        // Authoritative economy delta for the turn — overwrites the earlier
        // in-service write from EconomyService.processEconomy, which runs before
        // auto-import charges and foreign-economy treasury effects land.
        runStep("recordEconomyTreasuryDelta") {
            let realDelta = game.treasury - treasuryBeforeEconomy
            game.setIntVariable("last_economy_treasury_delta", realDelta)

            // Sustained-surplus feedback (rebalance 2026-05): every 3 consecutive
            // turns where the treasury actually GAINED from the economy, the
            // apparatus rewards the chairman with +1 elite loyalty. Resets on a
            // deficit turn. Re-triggers every 3 surplus turns afterwards.
            // Lives HERE, after the re-base, so the streak keys on the
            // authoritative bracket delta (including auto-import charges) —
            // not the passive pre-import figure processEconomy recorded.
            if realDelta > 0 {
                game.consecutiveSurplusTurns += 1
                if game.consecutiveSurplusTurns >= BalanceConfig.surplusStreakForLoyaltyBonus {
                    game.applyStat("eliteLoyalty", change: 1)
                    game.consecutiveSurplusTurns = 0
                }
            } else {
                game.consecutiveSurplusTurns = 0
            }
        }

        // The control state (design §8.2.1, slots 19a–19f). Each step is a
        // no-op until its service lands: §3 surveillance (P2), §4 thought work
        // (P3), §5 social credit (P4), §6 firms (P5), §1.5 control tech (P6),
        // §2 society (P1). They run after the treasury bracket, so none of
        // them touches the surplus streak, and before the political AI and
        // the regional dynamics, which will read what they write.
        runStep("processSurveillance") { }
        runStep("processThoughtWork") { }
        runStep("processSocialCredit") { }
        runStep("processTechFirms") { }
        runStep("processControlTech") { }
        runStep("processSociety") { SocietyService.shared.processTurn(game: game) }

        // Political AI - NPC policy proposals and voting
        runStep("processPoliticalAI") {
            processPoliticalAI(game: game)
        }

        // Standing Committee roster upkeep — purged, dead, and exiled members
        // vacate their seats, candidate members step up, and patronage refills
        // the bench. Every 20 turns the Party Congress re-elects the committee
        // outright (the cadence SessionsView advertises).
        runStep("processCommitteeRoster") {
            guard let committee = game.standingCommittee else { return }
            let service = StandingCommitteeService.shared

            // Senior tenure feeds SC eligibility (12+ turns at position 4+) —
            // without this accrual the candidate pool never grows.
            service.updateSeniorTenure(game: game)

            for change in service.processVacancies(committee: committee, game: game) {
                let event = GameEvent(
                    turnNumber: game.turnNumber,
                    eventType: .standingCommitteeMeeting,
                    summary: change
                )
                event.importance = 6
                event.game = game
                game.events.append(event)
            }

            if game.turnNumber > 0 && game.turnNumber % 20 == 0 {
                // The Congress re-elects every delegation behind its holder,
                // then that Central Committee elects the Standing Committee.
                NomenklaturaService.shared.applyCongressRealignment(game: game)
                let result = service.runPartyCongressElection(game: game)
                let event = GameEvent(
                    turnNumber: game.turnNumber,
                    eventType: .standingCommitteeMeeting,
                    summary: result.narrative
                )
                event.importance = 8
                event.game = game
                game.events.append(event)

                JournalService.shared.addEntry(
                    to: game,
                    category: .committeeActivity,
                    title: "Party Congress: Standing Committee Elected",
                    content: result.narrative,
                    importance: 8,
                    showToast: true
                )
            }
        }

        // Nomenklatura board — vacate posts of the purged, dead and demoted,
        // keep holders' rank/track/title mirrored, grow appointees' grip on
        // their Central Committee delegations, sync regional governors.
        runStep("processNomenklatura") {
            NomenklaturaService.shared.processTurn(game: game)
        }

        // Corruption pressure: wealth visibility fades as people forget, and
        // an open Discipline Commission inquiry (stance flag set by the
        // investigation event) resolves with real consequences.
        runStep("processCorruption") {
            CorruptionService.shared.applyVisibilityDecay(for: game)

            if let stanceFlag = game.flags.first(where: { $0.hasPrefix("corruption_inv_") }) {
                game.flags.removeAll { $0.hasPrefix("corruption_inv_") }
                let modifier: Int
                switch stanceFlag {
                case "corruption_inv_cooperate": modifier = -10
                case "corruption_inv_patron": modifier = -20
                default: modifier = 5   // stonewalling looks guilty
                }
                let result = CorruptionService.shared.handleInvestigation(for: game, modifier: modifier)
                let event = GameEvent(
                    turnNumber: game.turnNumber,
                    eventType: .crisis,
                    summary: result.message
                )
                event.importance = result.outcome == .cleared ? 6 : 8
                event.game = game
                game.events.append(event)
            }
        }

        // Conspiracy — grudges and regime weakness aggregate into an actual
        // plot: forms silently, recruits, leaks through your network, and
        // climaxes in a coup attempt resolved against your real defenses.
        runStep("processConspiracy") {
            ConspiracyService.shared.processTurn(game: game)
        }

        // The new loop's storylines (core-loop redesign, step 1): the rival's
        // challenge takes its night's beat after the board and the plot have
        // moved. Nothing in the classic loop. Inserted by layout "4".
        runStep("advanceStorylines") {
            StorylineService.shared.advanceNight(game: game)
        }

        // Show trials — advance any in-flight trials through their phases so a
        // launched trial actually reaches verdict instead of stalling forever.
        runStep("advanceShowTrials") {
            ShowTrialService.shared.advanceTrialsEndOfTurn(game: game)
        }

        // Family pressure — the household as attack surface. State Security and the
        // rival reach for your family when you're exposed; members who break
        // become informants inside your own home.
        runStep("processFamily") {
            guard let family = game.playerFamily, family.hasFamily else { return }
            family.processTurn(game: game)

            var rng = game.rng
            defer { game.rng = rng }

            // One pressure attempt per turn at most, when you're exposed.
            var pressureChance = 0
            if game.rivalThreat >= 60 { pressureChance += 12 }
            if game.corruptionEvidence >= 40 { pressureChance += 8 }
            let untouched = family.allFamilyMembers.filter { !$0.isUnderPressure && !$0.isInformant }
            if pressureChance > 0, !untouched.isEmpty,
               Int.random(in: 1...100, using: &rng) <= pressureChance,
               let target = untouched.randomElement(using: &rng) {
                let hadInformant = family.hasInformant
                family.applyPressure(memberId: target.id, using: &rng)

                let event = GameEvent(
                    turnNumber: game.turnNumber,
                    eventType: .crisis,
                    summary: "\(target.name) came home shaken. Men with official credentials had questions — about schedules, about visitors, about you."
                )
                event.importance = 6
                event.game = game
                game.events.append(event)

                // The break itself is secret — only a strong network hears of it.
                if !hadInformant && family.hasInformant && game.network >= 50 {
                    let intel = GameEvent(
                        turnNumber: game.turnNumber,
                        eventType: .crisis,
                        summary: "Your sources report that someone inside your own household has begun meeting with State Security handlers."
                    )
                    intel.importance = 8
                    intel.game = game
                    game.events.append(intel)
                }
            }

            // A broken family member reports on everything they see. The
            // new loop shows no household and has no answer to it (the one
            // counter is a classic personal action), so there it would be a
            // drain with no face and no lever, like the bureau chiefs' orders
            // (`BureauChiefAgencyService.processNeglect`): off until the
            // family joins the cast (CORE_LOOP_REDESIGN.md §4).
            if family.hasInformant && !game.isTodayLoop {
                game.applyStat("corruptionEvidence", change: 2)
                game.applyStat("rivalThreat", change: 1)
            }
        }

        // The Chairman ages — seeded decline from an onset turn, health scares
        // with conceal/treat/appear stances, and death-in-office that routes
        // through the existing player_death_imminent succession machinery.
        // Publicly failing health feeds conspiracy formation (the succession
        // question). See ChairmanHealthService.
        runStep("processChairmanHealth") {
            ChairmanHealthService.shared.processTurn(game: game)
        }

        // Position offers - check expirations and generate new offers
        runStep("processPositionOffers") {
            processPositionOffers(game: game)
        }

        // World simulation - dynamic world events (RDR2-style living world)
        // (Runs after diplomatic state is updated so events reflect current relations)
        runStep("simulateWorldEvents") {
            simulateWorldEvents(game: game)
        }

        // Regional dynamics - stability, secession progress, territorial integrity
        runStep("processRegionalDynamics") {
            processRegionalDynamics(game: game)
        }

        // Intelligence leaks - generate secret intel based on Network stat
        runStep("processIntelligenceLeaks") {
            processIntelligenceLeaks(game: game)
        }

        // Threat pre-warnings - alert player when threats approach critical
        runStep("generateThreatWarnings") {
            generateThreatWarnings(game: game)
        }

        // Prune stale/closed prosecutions so the registry doesn't leak entries
        // forever and permanently block re-prosecution of once-targeted characters.
        runStep("pruneProsecutions") {
            ProsecutionPipelineService.shared.pruneStale(in: game)
        }

        // Achievement checks — evaluate predicates against final post-turn state
        // and award any newly-earned badges. Placed late so all stat-mutating
        // systems above have settled before predicates evaluate.
        runStep("processAchievementChecks") {
            let unlockedIds = Set(game.earnedBadges.map { $0.badgeId })
            let newlyEarned = AchievementService.shared.checkAchievements(game: game, unlockedIds: unlockedIds)
            for id in newlyEarned {
                game.awardBadge(id, circumstance: "Achievement earned end of turn \(game.turnNumber)")
            }
        }

        // Desk texture from the control state (design §7.3; slot 34a, P7).
        runStep("generateGridTexture") { }

        if recordHistory {
            // Record stat history for sparklines (at end of turn after all processing)
            runStep("recordAllStatHistory") {
                game.recordAllStatHistory()
            }
        }
    }

    // MARK: - Turn pipeline scaffolding

    /// Invoke a single turn-step closure, tagging it with a step name.
    /// Currently a thin wrapper — no step methods throw, so wrapping them in
    /// try/catch caught nothing today AND emitted spurious "no calls to
    /// throwing functions" warnings. The name parameter is retained as a
    /// hook for future per-step timing / logging / telemetry.
    ///
    /// When an individual step needs to fail gracefully, change its closure
    /// to `throws` and wrap that one call site in do/try/catch using
    /// `logTurnStepFailure` — the helper below is still available.
    // MARK: - Turn-pipeline interruption safety
    //
    // iOS can kill the app at any moment during the multi-second end-of-turn
    // pipeline (backgrounding, a phone call), leaving a half-processed turn
    // in the autosaved store. Every pipeline stage is counted, and the last
    // completed index persists alongside that stage's own mutations (same
    // ModelContext — they flush together, so any persisted prefix is a
    // consistent prefix). variables["pipeline_in_flight"] stays set until
    // the caller finishes post-pipeline bookkeeping (turn increment) via
    // completeTurnPipeline; on relaunch, an orphaned sentinel means the
    // pipeline re-runs with completed stages skipped. Caveat: an autosave
    // can land mid-stage, so recovery can re-apply at most ONE stage's
    // effects — bounded, versus an unbounded half turn.

    private var pipelineStepCounter = 0
    private var pipelineSkipThrough = 0
    private var activePipelineGame: Game?
    /// Resume counts are positional, so a save interrupted mid-turn on an
    /// older pipeline layout must be re-aligned around inserted stages.
    /// Layout 2 inserted `processNomenklatura` after `processCommitteeRoster`;
    /// layout 3 inserted the seven control-state steps (design §8.2.2);
    /// layout 4 inserted the new loop's storyline step (core-loop redesign).
    private static let pipelineLayoutVersion = "4"
    /// The steps each layout inserted. A resume from an older layout skips
    /// every step inserted since, because the saved count never included it.
    private static let insertedSteps: [String: [String]] = [
        "2": ["processNomenklatura"],
        "3": ["processSurveillance", "processThoughtWork", "processSocialCredit", "processTechFirms",
              "processControlTech", "processSociety", "generateGridTexture"],
        "4": ["advanceStorylines"],
    ]
    private var skippedInsertedSteps: Set<String> = []

    /// Steps inserted by layouts newer than `layout` (nil or unknown = the first layout).
    static func stepsInserted(after layout: String?) -> Set<String> {
        let saved = Int(layout ?? "1") ?? 1
        var skipped: Set<String> = []
        for (version, steps) in insertedSteps where (Int(version) ?? 0) > saved {
            skipped.formUnion(steps)
        }
        return skipped
    }

    func hasInterruptedTurnPipeline(game: Game) -> Bool {
        game.variables["pipeline_in_flight"] == "1"
    }

    private func beginTurnPipeline(game: Game) {
        pipelineStepCounter = 0
        pipelineSkipThrough = hasInterruptedTurnPipeline(game: game)
            ? game.intVariable("pipeline_completed_steps") : 0
        skippedInsertedSteps = pipelineSkipThrough > 0
            ? Self.stepsInserted(after: game.variables["pipeline_layout"]) : []
        game.variables["pipeline_layout"] = Self.pipelineLayoutVersion
        if pipelineSkipThrough > 0 {
            gameLogger.info("Resuming interrupted turn pipeline: skipping \(self.pipelineSkipThrough) completed stages")
        }
        game.variables["pipeline_in_flight"] = "1"
        activePipelineGame = game
    }

    /// Called by the turn orchestrator AFTER post-pipeline bookkeeping
    /// (turn-number increment, phase reset), so a kill anywhere in between
    /// remains recoverable on next launch.
    func completeTurnPipeline(game: Game) {
        game.variables["pipeline_in_flight"] = nil
        game.setIntVariable("pipeline_completed_steps", 0)
        activePipelineGame = nil
        pipelineSkipThrough = 0
        pipelineStepCounter = 0
        skippedInsertedSteps = []
    }

    private func runStep(_ name: String, _ body: () -> Void) {
        // Standalone use (tests/previews) without a begun pipeline: run plain.
        guard activePipelineGame != nil else { body(); return }
        pipelineStepCounter += 1
        // A legacy-layout resume that already passed this inserted stage's
        // position never ran it: skip it and shift the remaining count.
        if pipelineStepCounter <= pipelineSkipThrough && skippedInsertedSteps.contains(name) {
            pipelineSkipThrough += 1
            return
        }
        if pipelineStepCounter <= pipelineSkipThrough { return }
        // Every change the step makes is recorded under it ("The economy",
        // "Society"); the new loop's Morning reads them (Cause.swift).
        if let game = activePipelineGame {
            game.withCause(StepCauseLabels.cause(forStep: name, game: game)) { body() }
        } else {
            body()
        }
        activePipelineGame?.setIntVariable("pipeline_completed_steps", pipelineStepCounter)
    }

    private func runStepAsync(_ name: String, _ body: () async -> Void) async {
        guard activePipelineGame != nil else { await body(); return }
        pipelineStepCounter += 1
        if pipelineStepCounter <= pipelineSkipThrough { return }
        if let game = activePipelineGame {
            game.pushCause(StepCauseLabels.cause(forStep: name, game: game))
            await body()
            game.popCause()
        } else {
            await body()
        }
        activePipelineGame?.setIntVariable("pipeline_completed_steps", pipelineStepCounter)
    }

    /// Log a turn-step failure both to the OS logger and as a `GameEvent` so the
    /// failure is visible in-game/journal rather than silently lost.
    private func logTurnStepFailure(step: String, error: Error, turnNumber: Int) {
        gameLogger.error("Turn step '\(step)' failed at turn \(turnNumber): \(String(describing: error))")
        #if DEBUG
        print("[GameEngine] turn step '\(step)' failed at turn \(turnNumber): \(error)")
        #endif
        let event = GameEvent(
            turnNumber: turnNumber,
            eventType: .systemError,
            summary: "Turn step '\(step)' failed: \(error.localizedDescription)"
        )
        event.details["step"] = step
        event.details["error"] = String(describing: error)
        event.importance = 8
        // Do not insert into a ModelContext here — endTurnUpdates is intentionally
        // context-agnostic. Callers that have a context can persist these via
        // their normal event-logging path; the print() above ensures the failure
        // is observable in DEBUG even without persistence.
        _ = event
    }

    /// Announce a consolidation tier change as a journal beat (with toast) plus a
    /// GameEvent, so crossing a band edge reads as a regime shift rather than a
    /// silent threshold flip.
    private func announceTierChange(from old: ChairmanshipTier, to new: ChairmanshipTier, game: Game) {
        let rising = new > old
        let title = rising ? "Power Consolidated — \(new.label)" : "Authority Slips — \(new.label)"
        let body = rising
            ? "Your grip on power has tightened. You are now \(new.regimeDescriptor)."
            : "Your grip on power has weakened. You are now \(new.regimeDescriptor)."

        JournalService.shared.addEntry(
            to: game,
            category: .plotDevelopment,
            title: title,
            content: body,
            importance: 8,
            showToast: true
        )

        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: title
        )
        event.importance = 8
        event.game = game
        game.events.append(event)
    }

    /// Resolve the official chairmanship tier from the score, applying the Supreme
    /// gate and edge hysteresis so the tier doesn't flicker at band boundaries.
    /// The highest tier the Central Committee's projected count supports
    /// (nil when no board is seated — legacy saves and bare test games).
    static func chairmanshipCeiling(game: Game) -> ChairmanshipTier? {
        guard let projection = NomenklaturaService.shared.projection(game: game) else { return nil }
        switch projection.band {
        case .lost: return .firstAmongEquals
        case .contested: return .paramountChairman
        case .working: return .theCore
        case .secure: return .supremeChairman
        }
    }

    private func resolveOfficialTier(game: Game, current: ChairmanshipTier) -> ChairmanshipTier {
        let score = game.powerConsolidationScore
        var raw = ChairmanshipTier.from(score: score)

        // Supreme gate (§5): becoming Supreme Chairman requires an ACT — abolishing
        // term limits — not just a high number. Otherwise cap at The Core.
        if raw == .supremeChairman && !game.termLimitsAbolished {
            raw = .theCore
        }

        // Central Committee gate: authority rests on the votes behind it. A
        // leader without a majority cannot rule as The Core, and only a secure
        // Central Committee supports a Supreme Chairman. A lost majority
        // demotes at once (no hysteresis — the plenum does not wait).
        if let ceiling = Self.chairmanshipCeiling(game: game) {
            if raw > ceiling { raw = ceiling }
            if current > ceiling { return ceiling }
        }

        if raw == current { return current }

        // Hysteresis deadband: require the score to be a margin past the band edge
        // before the official tier flips.
        let margin = 3
        if raw > current {
            return score >= raw.lowerBound + margin ? raw : current
        } else {
            return score <= current.lowerBound - margin ? raw : current
        }
    }

    /// The control-vs-stability tradeoff (design doc §7): the top tiers are more
    /// powerful but less stable. Elite Resentment accrues at The Core / Supreme
    /// Chairman and, once high, erodes elite loyalty and stability — feeding the
    /// existing coup/collapse loss checks. Lower tiers let resentment cool.
    private func processChairmanshipTradeoff(game: Game) {
        let tier = game.chairmanshipTier
        var resentment = game.intVariable("elite_resentment")

        switch tier {
        case .supremeChairman: resentment += 3
        case .theCore: resentment += 2
        case .paramountChairman: resentment = max(0, resentment - 1)
        default: resentment = max(0, resentment - 2)
        }
        resentment = max(0, min(100, resentment))
        game.setIntVariable("elite_resentment", resentment)

        // Total power, total exposure: accumulated resentment bites at the top.
        if tier >= .theCore {
            if resentment >= BalanceConfig.eliteResentmentSevereThreshold {
                game.applyStat("eliteLoyalty", change: -2)
                game.applyStat("stability", change: -1)
            } else if resentment >= 50 {
                game.applyStat("eliteLoyalty", change: -1)
            }
        }
    }

    /// Extended end-of-turn processing that includes Codex and Consequence integration
    /// Call this instead of endTurnUpdates when you have a ModelContext available
    func endTurnUpdatesWithContext(game: Game, ladder: [LadderPosition], context: ModelContext) async {
        // Resolve multi-turn bureau operations first so diplomatic action
        // results are visible to turn processing (e.g. world event generation).
        beginTurnPipeline(game: game)
        // One ledger write for the whole night, not one per step.
        game.beginCauseBatch()

        runStep("processBureauOperations") {
            processBureauOperations(game: game, context: context)
        }

        // Run standard end-of-turn updates (each internal step shares the
        // same pipeline counter)
        endTurnUpdates(game: game, ladder: ladder, recordHistory: false)

        // Consequences + their Codex reactions are one stage: the reactions
        // depend on the in-memory consequence list.
        await runStepAsync("consequencesAndCodexReactions") {
            let firedConsequences = ConsequenceEngine.shared.processConsequences(game: game)
            await self.processConsequenceCodexReactions(consequences: firedConsequences, game: game, context: context)
        }

        // Process event-driven Codex messages (relationship triggers, state thresholds, check-ins)
        await runStepAsync("codexEventMessages") {
            await CodexService.shared.processEventDrivenMessages(game: game, context: context)
        }

        // Record stat history once after all turn effects are applied.
        runStep("recordStatHistory") {
            game.recordAllStatHistory()
        }

        game.endCauseBatch()
        gameLogger.info("End-of-turn processing complete.")
    }

    /// Advance every bureau's standing operations and record each result that
    /// resolves this turn as a GameEvent and a Journal line, so the player sees
    /// what the apparatus did with the orders (design §10.1; 10.5.1 fix 6).
    private func processBureauOperations(game: Game, context: ModelContext) {
        for record in SecurityActionService.shared.processPendingActions(for: game, modelContext: context) {
            let name = SecurityAction.action(withId: record.actionId)?.name ?? record.actionId
            let outcome = record.result?.description ?? "resolved"
            recordBureauOperationResult(
                title: "Security Services: \(name)",
                summary: "\(name): \(outcome)",
                succeeded: record.result?.succeeded,
                game: game
            )
        }
        for detention in SecurityActionService.shared.processActiveDetentions(for: game, modelContext: context) {
            let outcome = detention.outcome.map { "\($0.rawValue.replacingOccurrences(of: "_", with: " "))" } ?? "concluded"
            recordBureauOperationResult(
                title: "Security Services: detention concluded",
                summary: "The detention of \(detention.targetName) has concluded: \(outcome).",
                succeeded: detention.confessionObtained,
                game: game
            )
        }
        for completion in EconomicActionService.shared.advanceProjects(for: game, modelContext: context) {
            recordBureauOperationResult(
                title: "Economic Planning: \(completion.projectName)",
                summary: "\(completion.projectName): \(completion.description)",
                succeeded: completion.succeeded,
                game: game
            )
        }
        // Common Cause councils lapse on their own clock (10.3); the lapse
        // signal fires inside the service.
        _ = PartyActionService.shared.advanceCommonCause(game: game)
        for completion in PartyActionService.shared.advanceCampaigns(for: game, modelContext: context) {
            recordBureauOperationResult(
                title: "Party Apparatus: \(completion.campaignName)",
                summary: "\(completion.campaignName): \(completion.description)",
                succeeded: completion.succeeded,
                game: game
            )
        }
        for completion in MilitaryActionService.shared.advanceCampaigns(for: game, modelContext: context) {
            recordBureauOperationResult(
                title: "Military-Political: \(completion.campaignName)",
                summary: "\(completion.campaignName): \(completion.description)",
                succeeded: completion.succeeded,
                game: game
            )
        }
        for completion in StateMinistryActionService.shared.advanceProjects(for: game, modelContext: context) {
            recordBureauOperationResult(
                title: "State Ministry: \(completion.projectName)",
                summary: "\(completion.projectName): \(completion.description)",
                succeeded: completion.succeeded,
                game: game
            )
        }
        for result in DiplomaticActionService.shared.processPendingActions(for: game, modelContext: context) {
            let name = result.pendingRecord?.actionName ?? "Foreign Affairs"
            recordBureauOperationResult(
                title: "Foreign Affairs: \(name)",
                summary: result.description,
                succeeded: result.succeeded,
                game: game
            )
        }
    }

    /// One bureau result: a GameEvent (importance 6) plus a Journal line.
    private func recordBureauOperationResult(title: String, summary: String, succeeded: Bool?, game: Game) {
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .outcome,
            summary: summary
        )
        event.importance = BalanceConfig.bureauOperationEventImportance
        event.narrativeWeight = 5
        if let succeeded = succeeded {
            event.details["succeeded"] = succeeded ? "true" : "false"
        }
        event.game = game
        game.events.append(event)

        JournalService.shared.addEntry(
            to: game,
            category: .plotDevelopment,
            title: title,
            content: summary,
            importance: BalanceConfig.bureauOperationEventImportance,
            showToast: false
        )
    }

    /// Generate Codex messages for characters affected by fired consequences
    private func processConsequenceCodexReactions(consequences: [ProcessedConsequence], game: Game, context: ModelContext) async {
        for processed in consequences {
            // Check if consequence has a related character
            if let characterId = processed.consequence.relatedCharacterId {
                CodexService.shared.queueConsequenceReaction(
                    consequenceType: processed.consequence.type.rawValue,
                    consequenceDescription: processed.consequence.description,
                    characterId: characterId,
                    game: game,
                    context: context
                )
            }

            // For elite backlash, have patron comment if patron exists and favor is low
            if processed.consequence.type == .eliteBacklash, let patron = game.patron {
                if game.patronFavor < 50 {
                    CodexService.shared.queueConsequenceReaction(
                        consequenceType: "eliteBacklash",
                        consequenceDescription: processed.consequence.description,
                        characterId: patron.templateId,
                        game: game,
                        context: context
                    )
                }
            }

            // For coalition forming, have rival gloat if rival exists
            if processed.consequence.type == .coalitionForms, let rival = game.primaryRival {
                CodexService.shared.queueConsequenceReaction(
                    consequenceType: "coalitionForms",
                    consequenceDescription: processed.consequence.description,
                    characterId: rival.templateId,
                    game: game,
                    context: context
                )
            }
        }
    }

    /// Process intelligence leaks based on player's Network stat
    private func processIntelligenceLeaks(game: Game) {
        // Only check every other turn to avoid spam
        guard game.turnNumber % 2 == 0 else { return }

        if let leak = IntelligenceLeakService.shared.tryGenerateLeakEvent(for: game) {
            gameLogger.info("Generated intelligence leak: \(leak.title)")
            IntelligenceLeakService.shared.processLeakToJournal(leak: leak, game: game)
        }
    }

    /// Process macro economic indicators each turn
    private func processEconomicSystem(game: Game) {
        gameLogger.info("Processing macro economy for turn \(game.turnNumber)")

        // Process PSR's macro economy (GDP, inflation, unemployment)
        EconomyService.shared.processEconomy(game: game)

        // Process foreign country economies
        EconomyService.shared.processForeignEconomies(game: game)

        // Keep desk/report UI in sync without applying a second treasury model.
        EconomyService.shared.snapshotEconomicReport(game: game)

        gameLogger.info("Economic indicators - GDP: \(game.gdpIndex), Inflation: \(game.inflationRate)%, Unemployment: \(game.unemploymentRate)%")
    }

    /// Apply political consequences of economic conditions.
    ///
    /// Conditions reach public mood once (design §2.5, §8.2.5 rule 1): food,
    /// jobs, prices and growth reach `popularSupport` and `stability` only
    /// through the society step's grievance → real → expressed support, so
    /// this pass no longer writes either stat. The food, unemployment,
    /// inflation and growth writes it carried were 0 at the opening. What
    /// stays is the apparatus's own mood: treasury → eliteLoyalty and
    /// growth → eliteLoyalty.
    private func applyEconomicPoliticalFeedback(game: Game) {
        // Treasury crisis erodes elite confidence
        if game.treasury < BalanceConfig.treasuryCrisisThreshold {
            game.applyStat("eliteLoyalty", change: -2)
        } else if game.treasury < 35 {
            game.applyStat("eliteLoyalty", change: -1)
        }

        // Strong economy reassures the apparatus (positive feedback)
        if game.gdpGrowthRate > 5 && game.treasury > 60 {
            game.applyStat("eliteLoyalty", change: 1)
        }

        // (Sustained-surplus elite-loyalty feedback lives in the
        // recordEconomyTreasuryDelta pipeline step — it must run AFTER the
        // authoritative bracket delta is re-based, which happens after this
        // feedback pass applies auto-import charges.)

        // Phase 3.7: Strategic resource feedback into political stats
        applyStrategicResourceFeedback(game: game)
    }

    /// Phase 3.7: After the supply chain runs, translate resource deficits and
    /// starved sectors into political stat changes so the new economy actually
    /// matters politically. Healthy supply chain → no penalties; crisis →
    /// compounding penalties across loyalty/support/output.
    func applyStrategicResourceFeedback(game: Game) {
        // Simplified 3-resource economy: a shortfall is auto-IMPORTED for a VISIBLE
        // treasury cost (charged again each turn the deficit persists) instead of a
        // hidden political-stat bleed through a ledger the player was never shown.
        // If the treasury can't cover the emergency import, THEN the shortage bites
        // the constituency that depends on it. (Economy simplification 2026-06.)
        let deficits = Set(game.lastSupplyChainResult?.deficitResources ?? [])
        let importCost = BalanceConfig.strategicImportCost
        var unmetShortages = 0
        var importedResources: Set<StrategicResource> = []

        for resource in [StrategicResource.components, .grain, .energy] where deficits.contains(resource.rawValue) {
            if game.treasury >= importCost {
                game.applyStat("treasury", change: -importCost)
                // A paid import must actually land in the stockpile, or the
                // deficit persists forever and the treasury is charged again
                // every turn. Credit one full turn of demand: active-recipe
                // inputs, plus civilian consumption for grain — the population
                // eats via the engine's STEP 2.5, not via any recipe, so
                // recipe demand alone leaves a grain import ~1 unit against
                // ~16/turn of draw. (Deficit reserves are stored as 0, so this
                // covers the shortfall with a small buffer.)
                var demand = 0
                for sector in EconomicSector.allCases {
                    guard let recipe = SectorRecipe.recipe(for: game.sectorFocus(for: sector)),
                          recipe.sector == sector,
                          game.currentTechEra >= recipe.requiredTechEra else { continue }
                    demand += recipe.inputs[resource] ?? 0
                }
                if resource == .grain {
                    demand += EconomySupplyChainEngine.shared.civilianGrainDemand(for: game)
                }
                var reserves = game.strategicReserves
                reserves[resource, default: 0] += max(1, demand)
                game.strategicReserves = reserves
                importedResources.insert(resource)
            } else {
                switch resource {
                case .grain:
                    // Hunger reaches the public through grievance, not a
                    // direct write (§2.5): rural 2, workers 1.5, retirees 2.
                    ControlHooks.enqueueSocietyImpulse(SocietyImpulse(
                        kind: .grievanceShock,
                        segmentWeights: BalanceConfig.societyGrainShortfallWeights,
                        regionId: nil,
                        intensity: BalanceConfig.societyGrainShortfallIntensity,
                        visible: false,
                        source: "grain_shortfall"
                    ), game: game)
                case .components:
                    game.applyStat("militaryLoyalty", change: -2)
                    game.applyStat("eliteLoyalty", change: -1)
                case .energy:
                    game.applyStat("industrialOutput", change: -2)
                    game.applyStat("stability", change: -1)
                }
                unmetShortages += 1
            }
        }

        // Sector capacity feedback — sectors running below half capacity have
        // political consequences proportional to their constituency. A
        // shortfall the treasury already paid to import is not ALSO charged to
        // the constituency: the visible import cost replaces the bleed.
        if let result = game.lastSupplyChainResult {
            for (sectorRaw, satisfaction) in result.shortfallBySector.sorted(by: { $0.key < $1.key }) where satisfaction < 50 {
                guard let sector = EconomicSector(rawValue: sectorRaw) else { continue }
                if let recipe = SectorRecipe.recipe(for: game.sectorFocus(for: sector)), recipe.sector == sector {
                    let starvedInputs = recipe.inputs.keys.filter { deficits.contains($0.rawValue) }
                    if !starvedInputs.isEmpty && starvedInputs.allSatisfy({ importedResources.contains($0) }) {
                        continue
                    }
                }
                switch sector {
                case .agriculture:
                    // A starved farm sector used to write popularSupport −2.
                    // It sends nothing now (§8.2.5 rule 1): the farms' lost
                    // output lowers foodSupply, which reaches the public
                    // once, through the food index, and an unmet grain
                    // import is its own shock above. A third channel for
                    // the same hunger would count it again.
                    break
                case .defense:
                    game.applyStat("militaryLoyalty", change: -2)
                case .lightIndustry:
                    // Empty shelves in the towns, likewise through grievance.
                    ControlHooks.enqueueSocietyImpulse(SocietyImpulse(
                        kind: .grievanceShock,
                        segmentWeights: BalanceConfig.societyStarvedLightIndustryWeights,
                        regionId: nil,
                        intensity: BalanceConfig.societyStarvedLightIndustryIntensity,
                        visible: false,
                        source: "sector_starved_light_industry"
                    ), game: game)
                case .heavyIndustry:
                    game.applyStat("eliteLoyalty", change: -1)
                case .energy:
                    game.applyStat("industrialOutput", change: -2)
                    game.applyStat("stability", change: -1)
                case .mining, .construction, .transport:
                    game.applyStat("eliteLoyalty", change: -1)
                }
            }
        }

        // Crisis only when the state genuinely can't cover its needs — i.e. the
        // treasury couldn't even afford to import 2+ shortfalls this turn.
        if unmetShortages >= 2 {
            let event = GameEvent(
                turnNumber: game.turnNumber,
                eventType: .crisis,
                summary: "Strategic resource crisis: the treasury can no longer afford to import \(unmetShortages) depleted commodities. Sectors are starving across the apparatus."
            )
            event.importance = 9
            event.details = ["type": "strategic_resource_crisis", "unmetShortages": String(unmetShortages)]
            event.game = game
            game.events.append(event)

            NotificationService.shared.notify(
                .statCriticalLow,
                title: "RESERVES EXHAUSTED — TREASURY DRY",
                detail: "You can't afford to import \(unmetShortages) depleted commodities. Shift a sector focus to produce them, or find treasury fast.",
                turn: game.turnNumber
            )
        }
    }

    /// Process international dynamics - foreign relations, treaties, espionage
    private func processInternationalDynamics(game: Game) {
        gameLogger.info("Processing international dynamics for turn \(game.turnNumber)")

        // Process relationship drift, treaty effects, espionage, world tension
        InternationalEventService.shared.processTurn(game: game)

        // Generate and queue international crisis events
        let crisisEvents = InternationalEventService.shared.generateInternationalEvents(for: game)
        for crisis in crisisEvents {
            if let country = game.foreignCountries.first(where: { $0.countryId == crisis.countryId }) {
                let event = InternationalEventService.shared.createDynamicEvent(
                    from: crisis,
                    country: country,
                    currentTurn: game.turnNumber
                )
                game.queueDynamicEvent(event)
                gameLogger.info("Queued international crisis: \(crisis.headline)")
            }
        }

        // Log current world state
        let hostileCount = game.foreignCountries.filter { $0.diplomaticTension > 60 }.count
        gameLogger.info("International state - Hostile countries: \(hostileCount)")
    }

    /// Process regional dynamics - stability, secession, territorial integrity
    private func processRegionalDynamics(game: Game) {
        gameLogger.info("Processing regional dynamics for turn \(game.turnNumber)")

        // Process regional stability, secession progress, cascade effects
        RegionSecessionService.shared.processTurn(game: game)

        // Generate and queue regional crisis events
        let regionalEvents = RegionSecessionService.shared.generateRegionalEvents(for: game)
        for crisis in regionalEvents {
            if let region = game.regions.first(where: { $0.regionId == crisis.regionId }) {
                let event = RegionSecessionService.shared.createDynamicEvent(
                    from: crisis,
                    region: region,
                    currentTurn: game.turnNumber
                )
                game.queueDynamicEvent(event)
                gameLogger.info("Queued regional crisis: \(crisis.eventType.rawValue) in \(region.name)")
            }
        }

        // Log regional state
        let crisisRegions = game.regions.filter { $0.status.severity >= 2 }.count
        let secedingRegions = game.regions.filter { $0.status == .seceding || $0.status == .seceded }.count
        gameLogger.info("Regional state - Crisis regions: \(crisisRegions), Seceding: \(secedingRegions)")
    }

    /// Process position offers - expiration and generation
    private func processPositionOffers(game: Game) {
        gameLogger.info("Processing position offers for turn \(game.turnNumber)")
        PositionOfferService.shared.processTurn(game: game)

        // Check for pending offers that need to be presented as events
        let pendingOffers = game.positionOffers.filter { $0.status == .pending && !$0.hasBeenPresented }
        for offer in pendingOffers {
            // Create and queue the offer event
            let event = PositionOfferService.shared.createOfferEvent(for: offer, currentTurn: game.turnNumber)
            game.queueDynamicEvent(event)
            offer.hasBeenPresented = true
            gameLogger.info("Queued position offer event: \(offer.positionName)")
        }
    }

    /// Process NPC political activity - policy proposals, votes, decrees
    private func processPoliticalAI(game: Game) {
        gameLogger.info("Processing political AI for turn \(game.turnNumber)")

        // Initialize policy slots if not done
        if game.policySlots.isEmpty {
            PolicyService.shared.initializePolicies(for: game)
        }

        // Run political AI to process NPC political behavior
        let politicalEvents = PoliticalAIService.shared.processPoliticalActivity(game: game)

        // Convert to game events and add to game log
        for event in politicalEvents {
            let gameEvent = GameEvent(
                turnNumber: event.turn,
                eventType: .decision,
                summary: event.narrative
            )
            gameEvent.importance = event.eventType == .gsDecree ? 9 : 6
            gameEvent.game = game
            game.events.append(gameEvent)

            gameLogger.info("Political event: \(event.eventType.rawValue) - \(event.narrative)")
        }
    }

    /// Process NPC behavior system updates each turn
    private func processNPCBehaviorSystem(game: Game) {
        gameLogger.info("Processing NPC behavior system for turn \(game.turnNumber)")
        let agencyService = CharacterAgencyService.shared

        // Initialize NPC relationships if they don't exist (handles existing saves)
        if game.npcRelationships.isEmpty {
            agencyService.initializeNPCRelationships(game: game)
        }

        // Initialize behavior system for any new characters
        agencyService.initializeBehaviorSystem(game: game)

        // Process need decay for all active characters
        for character in game.characters where character.isActive {
            agencyService.processNeedDecay(character: character, game: game)
        }

        // Process memory system effects (decay, disposition updates, goal generation)
        MemoryIntegrationService.shared.processTurnMemoryEffects(game: game)

        // Process ambient activities for living world feel
        AmbientActivityService.shared.processAmbientActivities(game: game)

        // Process NPC relationship decay
        agencyService.processNPCRelationshipDecay(game: game)

        // Process spy detection (checks if any spies get caught)
        agencyService.processSpyDetection(game: game)

        // Process organic NPC life events (personality-driven deaths, scandals, breakdowns, etc.)
        // These create visible world events based on player's Network stat (layered visibility)
        let lifeEvents = NPCLifeEventsService.shared.processLifeEvents(game: game)
        if !lifeEvents.isEmpty {
            gameLogger.info("Generated \(lifeEvents.count) NPC life events this turn")
        }
    }

    /// Simulate world events for the living world system
    private func simulateWorldEvents(game: Game) {
        // Run world simulation
        let worldEvents = WorldSimulationService.shared.simulateTurn(game: game)

        // Persist world events to game history for narrative coherence
        for event in worldEvents {
            game.recordWorldEvent(event)
        }

        // Surface intelligence reports into the General Secretary's journal
        // (reachable via the Desk notification bell / Dossier). World events
        // themselves are already recorded above; previously the generated
        // intelligence reports — and a NewsBriefing summary — were computed
        // every turn and discarded, so the player never saw them. The briefing
        // summary overlaps with the newspaper system and is dropped; only the
        // actionable per-event intel is surfaced here.
        if !worldEvents.isEmpty {
            let reports = WorldSimulationService.shared.generateIntelligenceReports(
                events: worldEvents,
                game: game
            )
            for report in reports {
                game.addJournalEntry(JournalEntry(
                    turnDiscovered: game.turnNumber,
                    category: .secretIntelligence,
                    title: report.subject,
                    content: "\(report.source)\n\n\(report.analysis)"
                ))
            }
        }
    }

    private func applyStatDrift(game: Game) {
        // Stats naturally drift based on current conditions
        // Low stats tend to get worse (instability breeds instability)
        // High stats tend to decay (hard to maintain excellence)
        // Note: Treasury is NOT included here - it has its own economy system.
        // popularSupport is not included either (design §2.5, §8.2.5 rule 2):
        // the society step is the one writer of the public number, which
        // follows expressed support; a drift here would be a second writer.

        let driftStats = [
            ("stability", game.stability)
        ]

        for (key, value) in driftStats {
            var drift = 0
            if value < 25 {
                drift = BalanceConfig.crisisStatDriftPerTurn // Crisis situations spiral
            } else if value > 75 {
                drift = -1 // Hard to maintain excellence
            } else if value < 35 {
                drift = -1 // Moderate concern
            }

            if drift != 0 {
                game.applyStat(key, change: drift)
            }
        }

        // §10.5.1 fix 9: the barracks forget the drive. Above the ceiling,
        // militaryLoyalty falls a point a turn, so holding it high takes
        // directives rather than a one-off campaign.
        if game.militaryLoyalty > BalanceConfig.milLoyaltyDriftCeiling {
            game.applyStat("militaryLoyalty", change: -BalanceConfig.milLoyaltyDriftPerTurn)
        }
    }

    private func simulateNPCActions(game: Game) {
        // Rivals always scheming — but only from a working post. A rival you
        // have sidelined to an honorary chair or an embassy, or dismissed,
        // has no machine to scheme with, and the threat fades.
        // (The RNG copy is scoped to this roll: a function-wide copy written
        // back by `defer` used to erase every draw the nested NPC systems
        // below made.)
        if let rival = game.primaryRival, rival.isAlive {
            if NomenklaturaService.shared.holdsWorkingPost(rival, in: game) {
                // The threat grows with the machine behind the rival — their
                // post's votes plus their tail — not a flat roll. Saves and
                // bare games without a board keep the legacy 1–3 roll.
                if let structural = NomenklaturaService.shared.rivalThreatGrowth(for: rival, game: game) {
                    game.applyStat("rivalThreat", change: structural)
                } else {
                    var rng = game.rng
                    let threatIncrease = Int.random(in: BalanceConfig.rivalThreatGrowthRange, using: &rng)
                    game.rng = rng
                    game.applyStat("rivalThreat", change: threatIncrease)
                }
            } else {
                game.applyStat("rivalThreat", change: BalanceConfig.sidelinedRivalThreatDecay)
            }
        } else if game.primaryRival == nil, NomenklaturaService.shared.board(in: game) != nil {
            // No contender at all (the interregnum before a new rival rises):
            // there is no machine behind the threat, so it fades too.
            game.applyStat("rivalThreat", change: BalanceConfig.sidelinedRivalThreatDecay)
        }

        // Patron favor decays only when neglected (no interaction in 3+ turns)
        // This removes the "maintenance treadmill" while still requiring engagement
        if game.isPatronNeglected && game.patronFavor > 30 {
            let favorDecay = BalanceConfig.patronFavorDecayPerTurn
            game.applyStat("patronFavor", change: -favorDecay)
        }

        // Check for character fate events
        checkCharacterFates(game: game)

        // Autonomous NPC actions - NPCs should ALWAYS be doing something for immersive gameplay
        // (Skip only the very first turn to let player read the intro)
        guard game.turnNumber > 1 else { return }

        // IMMERSIVE DESIGN: The world is alive. NPCs are always scheming, maneuvering, and acting.
        // We evaluate ALL three action systems each turn to ensure the player feels the political
        // ecosystem is dynamic and responsive. Each system has its own internal probability gates.

        var npcActionsThisTurn: [DynamicEvent] = []

        // 1. Character agency - patron/rival/ally direct actions (high priority relationships)
        if let characterEvent = CharacterAgencyService.shared.evaluateCharacterActions(game: game) {
            npcActionsThisTurn.append(characterEvent)
        }

        // 2. Goal-driven agency - NPCs pursuing their ambitions (career advancement, rivalry, etc.)
        let goalEvents = GoalDrivenAgencyService.shared.evaluateGoalDrivenActions(game: game)
        npcActionsThisTurn.append(contentsOf: goalEvents.prefix(2)) // Up to 2 goal events

        // 3. Memory-driven agency - grudges, gratitude, and past interactions surfacing
        let memoryEvents = MemoryIntegrationService.shared.evaluateMemoryDrivenActions(game: game)
        npcActionsThisTurn.append(contentsOf: memoryEvents.prefix(1)) // Up to 1 memory event

        // 4. NPC-to-NPC world actions - visible events of NPCs interacting with each other
        // These use layered visibility based on player's Network stat
        let worldActions = NPCWorldActionService.shared.processWorldActions(game: game)
        if !worldActions.isEmpty {
            gameLogger.info("Generated \(worldActions.count) NPC world action events")
        }

        // Queue up to 3 NPC events per turn (prevents overwhelming but ensures activity)
        for event in npcActionsThisTurn.prefix(3) {
            game.queueDynamicEvent(event)
        }

        // Log NPC activities to the Journal for player visibility
        logNPCActivitiesToJournal(events: npcActionsThisTurn, game: game)
    }

    /// Log significant NPC autonomous actions to the player's journal
    private func logNPCActivitiesToJournal(events: [DynamicEvent], game: Game) {
        // Only log if there were meaningful NPC actions this turn
        guard !events.isEmpty else { return }

        // Create a summary of NPC activity for the journal
        for event in events.prefix(2) { // Log up to 2 entries per turn
            // Try to find the initiating character by name (since ID is UUID, not templateId)
            if let characterName = event.initiatingCharacterName,
               let character = game.characters.first(where: { $0.name == characterName }) {
                JournalService.shared.onNPCActivity(
                    character: character,
                    activitySummary: event.title,
                    details: event.briefText,
                    game: game
                )
            }
        }
    }

    // MARK: - Principal Rival Designation

    /// Designate ONE principal rival, chosen at random from credible senior peers
    /// rather than a fixed seeded character — so the ambitious, capable figure with
    /// their own base who could replace you varies each game. Clears any
    /// pre-flagged rival first. (Rival rework 2026-06.)
    @discardableResult
    func designatePrimaryRival(game: Game) -> GameCharacter? {
        var rng = game.rng
        defer { game.rng = rng }

        // Clear existing rival flags so a seeded default doesn't dominate.
        for character in game.characters where character.isRival {
            character.isRival = false
        }

        // Intel gathered on the previous rival doesn't transfer to the new one —
        // stale evidence/scandal opportunities must be re-earned.
        game.flags.removeAll { $0 == "rival_evidence_collected" || $0 == "rival_scandal_brewing" }

        // Credible peers: alive, not the patron, senior (positionIndex >= 5), with
        // real ambition — the figures who could actually replace you.
        let candidates = game.characters.filter { character in
            character.isActive                       // not in custody or exile
                && !character.isPatron
                && !character.hasCeremonialRole(in: game)   // the velvet coffin is no base
                && (character.positionIndex ?? 0) >= 5
                && character.personalityAmbitious >= 45
        }
        guard !candidates.isEmpty else { return nil }

        // Weight by ambition + capability: a charismatic, capable peer is the
        // dangerous one, not a mediocre placeholder.
        let weights = candidates.map { character in
            max(1, character.personalityAmbitious
                + character.personalityRuthless / 2
                + character.personalityCompetent / 2)
        }
        guard let rival = weightedRandom(candidates, weights: weights, using: &rng) else { return nil }

        rival.isRival = true
        rival.disposition = min(rival.disposition, 35)   // openly antagonistic

        let baseFlag = "rival_designated_\(rival.id.uuidString)"
        if !game.flags.contains(baseFlag) {
            game.flags.append(baseFlag)
        }
        // Live rival-threat floor so the antagonist matters from the start.
        if game.rivalThreat < BalanceConfig.rivalDesignationThreatFloor {
            game.rivalThreat = BalanceConfig.rivalDesignationThreatFloor
        }

        let portfolio = rival.title ?? "a senior member of the apparatus"
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: "\(rival.name), \(portfolio), is emerging as your principal rival — ambitious, capable, and quietly building a following of their own."
        )
        event.importance = 7
        event.game = game
        game.events.append(event)

        JournalService.shared.addEntry(
            to: game,
            category: .factionDiscovery,
            title: "A Rival Emerges",
            content: "\(rival.name) (\(portfolio)) is positioning to replace you. Co-opt them or break them before they build an unstoppable base.",
            relatedCharacterId: rival.id.uuidString,
            importance: 7,
            showToast: true
        )

        return rival
    }

    /// Returns from disgrace, with teeth (revenge loop 2026-07). After a quiet
    /// period (6+ turns since the fall) each eligible fallen cadre rolls
    /// returnProbability once per turn; at most one return fires per turn so
    /// rehabilitations stay rare. The returnee is restored to good standing but
    /// no position — and rehabilitation restores standing, NOT forgiveness:
    /// they come back carrying a grudge scaled to how they fell, which makes
    /// them prime conspiracy material (see ConspiracyService's embittered-
    /// returnee wiring). Every purge is a loan against the future.
    /// Internal (not private) so the regression suite can drive it directly.
    func processFallenReturns(game: Game) {
        var rng = game.rng
        defer { game.rng = rng }

        for character in game.characters {
            guard character.mightReturn,
                  character.returnProbability > 0,
                  let fellTurn = character.statusChangedTurn,
                  game.turnNumber - fellTurn >= 6 else { continue }
            guard Int.random(in: 1...100, using: &rng) <= character.returnProbability else { continue }

            // Capture how they fell BEFORE the status flips — the harsher the
            // fall, the deeper the grudge they bring back with them.
            let fallStatus = character.currentStatus
            let grudgeFloor: Int
            switch fallStatus {
            case .imprisoned, .detained, .disappeared:
                grudgeFloor = -60   // broken in a cell; they remember every name
            default:
                grudgeFloor = -40   // exile / investigation — humiliated, not broken
            }

            character.status = CharacterStatus.rehabilitated.rawValue
            character.statusChangedTurn = game.turnNumber
            character.canReturnFlag = false
            character.returnProbability = 0

            // grudgeLevel is -100..100 with negative = grudge; floor, never
            // erase an even deeper existing grudge.
            character.grudgeLevel = max(-100, min(character.grudgeLevel, grudgeFloor))
            character.disposition = max(-100, min(character.disposition, -15))

            let event = GameEvent(
                turnNumber: game.turnNumber,
                eventType: .narrative,
                summary: "\(character.name) has been rehabilitated and returned to public life. Errors, it is announced, have been corrected. \(character.name) remembers precisely who made them."
            )
            event.importance = 7
            event.game = game
            game.events.append(event)
            break   // cap: one return per turn keeps rehabilitations rare
        }
    }

    /// Power abhors a vacuum: if the principal rival has been removed (purged,
    /// co-opted, or dead) a new contender rises after a short interregnum.
    private func processRivalEmergence(game: Game) {
        if let rival = game.primaryRival {
            // A rival without a working post — sidelined to an honorary chair
            // or an embassy, or dismissed — is no longer a contender. The
            // field reopens, and in a few turns someone else rises.
            if NomenklaturaService.shared.board(in: game) != nil,
               !NomenklaturaService.shared.holdsWorkingPost(rival, in: game) {
                rival.isRival = false
                game.invalidateCharacterRoleCaches()
                let event = GameEvent(
                    turnNumber: game.turnNumber,
                    eventType: .narrative,
                    summary: "With \(rival.name) out of the running, the question of who comes after you is open again. Someone will step into the gap."
                )
                event.importance = 6
                event.game = game
                game.events.append(event)
            } else {
                game.setIntVariable("rival_vacuum_since_turn", 0)
                return
            }
        }
        let since = game.intVariable("rival_vacuum_since_turn")
        if since == 0 {
            game.setIntVariable("rival_vacuum_since_turn", game.turnNumber)
        } else if game.turnNumber - since >= 4 {
            _ = designatePrimaryRival(game: game)
            game.setIntVariable("rival_vacuum_since_turn", 0)
        }
    }

    private func applyRandomEvents(game: Game) {
        var rng = game.rng
        defer { game.rng = rng }

        // Small random fluctuations to keep things dynamic
        let roll = Int.random(in: 1...100, using: &rng)

        if roll <= 10 {
            // Minor economic fluctuation
            let change = Int.random(in: -5...5, using: &rng)
            game.applyStat("treasury", change: change)
        } else if roll <= 20 {
            // International event
            let change = Int.random(in: -3...3, using: &rng)
            game.applyStat("internationalStanding", change: change)
        }
    }

    // MARK: - Character Fate System

    private func checkCharacterFates(game: Game) {
        // Check every turn after turn 5, with lower probabilities to maintain balance
        // This makes fates feel more responsive to player actions
        guard game.turnNumber > 5 else { return }

        var rng = game.rng
        defer { game.rng = rng }

        let activeCharacters = game.characters.filter { $0.isAlive && !$0.isPatron }

        for character in activeCharacters {
            let fateRoll = Int.random(in: 1...100, using: &rng)

            // Rivals can be eliminated if rival threat is very low (you've won)
            // ~5% per turn (was 15% every 3 turns = same overall rate)
            if character.isRival && game.rivalThreat < 20 {
                if fateRoll <= 5 {
                    let fates: [CharacterStatus] = [.executed, .imprisoned, .exiled]
                    applyFate(to: character, fate: fates.randomElement(using: &rng)!, game: game, using: &rng)
                    continue
                }
            }

            // Low disposition characters are at risk during purges
            // ~3% per turn (was 10% every 3 turns)
            if character.disposition < 30 && game.stability < 40 {
                if fateRoll <= 3 {
                    let fates: [CharacterStatus] = [.detained, .disappeared, .imprisoned]
                    applyFate(to: character, fate: fates.randomElement(using: &rng)!, game: game, using: &rng)
                    continue
                }
            }

            // Random deaths/accidents (very rare, ~1% per turn)
            if fateRoll <= 1 {
                let fates: [CharacterStatus] = [.dead, .disappeared, .retired]
                let weights = [1, 2, 3] // Retirement most common, death least
                let fate = weightedRandom(fates, weights: weights, using: &rng) ?? .retired
                applyFate(to: character, fate: fate, game: game, using: &rng)
                continue
            }

            // Corrupt characters can get caught (~2% per turn)
            if character.personalityCorrupt > 70 && fateRoll <= 2 {
                applyFate(to: character, fate: .underInvestigation, game: game, using: &rng)
                continue
            }

            // Very old patrons can die naturally (~3% per turn after turn 20)
            if character.currentRole == .leader && game.turnNumber > 20 && fateRoll <= 3 {
                applyFate(to: character, fate: .dead, game: game, using: &rng)
            }
        }

        // Check if patron needs to die (very rare, destabilizing event)
        if let patron = game.patron, game.turnNumber > 15 {
            let patronDeathRoll = Int.random(in: 1...100, using: &rng)
            if patronDeathRoll <= 3 { // 3% chance after turn 15
                applyFate(to: patron, fate: .dead, game: game, using: &rng)
                // Losing patron is significant but not campaign-ending
                // Player must find a new patron but shouldn't be instantly doomed
                game.applyStat("patronFavor", change: -30)
                game.applyStat("standing", change: -15)
            }
        }
    }

    private func applyFate(to character: GameCharacter, fate: CharacterStatus, game: Game, using rng: inout SeededRNG) {
        switch fate {
        case .dead, .executed, .imprisoned, .exiled, .retired:
            // Removal statuses must vacate the position slot (same vacancy fix
            // as the rest of the purge machinery) so successors can fill it.
            character.markRemovedFromPosition(reason: fate, turn: game.turnNumber)
        default:
            // Temporary/pending statuses: the character is still nominally in
            // role, so positionIndex must NOT be cleared.
            character.status = fate.rawValue
            character.statusChangedTurn = game.turnNumber
        }

        // Invalidate patron/rival cache since status affects cache validity
        if character.isPatron || character.isRival {
            game.invalidateCharacterRoleCaches()
        }

        // Generate narrative using the death system
        let cause = fateToDeathCause(fate)
        let notification = CharacterDeathSystem.shared.generateDeathNotification(
            character: character,
            cause: cause,
            game: game,
            using: &rng
        )

        // Store the narrative on the character
        character.fateNarrative = notification.details
        character.statusDetails = notification.headline

        // Set return possibility for non-permanent fates
        switch fate {
        case .disappeared:
            character.canReturnFlag = true
            character.returnProbability = Int.random(in: 10...40, using: &rng)
            character.remainingInfluence = Int.random(in: 20...50, using: &rng)
        case .imprisoned, .exiled:
            character.canReturnFlag = true
            character.returnProbability = Int.random(in: 5...20, using: &rng)
            character.remainingInfluence = Int.random(in: 10...30, using: &rng)
        case .underInvestigation, .detained:
            character.canReturnFlag = true
            character.returnProbability = Int.random(in: 30...60, using: &rng)
        default:
            character.canReturnFlag = false
            character.returnProbability = 0
        }

        // Log the event
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .death,
            summary: "\(character.name): \(notification.headline)"
        )
        event.importance = notification.isSignificant ? 8 : 5
        event.game = game
        game.events.append(event)

        // Notify player of character fate change
        NotificationService.shared.notifyCharacterFate(
            name: character.name,
            fate: fate.displayText,
            turn: game.turnNumber
        )
    }

    private func fateToDeathCause(_ fate: CharacterStatus) -> DeathCause {
        switch fate {
        case .dead: return .naturalCauses
        case .executed: return .executed
        case .disappeared: return .disappeared
        case .imprisoned, .detained: return .arrested
        case .exiled: return .exiled
        case .underInvestigation: return .arrested
        case .retired: return .naturalCauses
        case .active, .rehabilitated: return .naturalCauses
        }
    }

    private func weightedRandom<T>(_ items: [T], weights: [Int], using rng: inout SeededRNG) -> T? {
        // Guard against empty arrays - return nil instead of crashing
        guard !items.isEmpty else {
            assertionFailure("weightedRandom called with empty items array")
            return nil
        }

        let totalWeight = weights.reduce(0, +)

        // If all weights are zero, return first item as fallback
        guard totalWeight > 0 else {
            return items[0]
        }

        var random = Int.random(in: 0..<totalWeight, using: &rng)

        for (index, weight) in weights.enumerated() {
            random -= weight
            if random < 0 {
                return items[index]
            }
        }
        return items[0]
    }
}

// MARK: - Supporting Types

struct PromotionCheck {
    var canPromote: Bool
    var nextPosition: LadderPosition?
    var reason: String
}

struct GameEndCheck {
    var gameOver: Bool
    var result: GameStatus?
    var reason: String?
    var allowsHeirSuccession: Bool = false
    var victoryType: VictoryType?
}

// MARK: - Threat Pre-Warning System

extension GameEngine {

    /// Generate intelligence alerts when threat vectors approach dangerous levels.
    /// Uses ThreatCalculator to evaluate all five threat vectors and fires
    /// alerts at the "elevated" (0.5) and "high" (0.75) severity thresholds.
    /// Deduplication is handled by flag-based cooldowns: each threat/severity
    /// combo fires at most once per 5 turns.
    func generateThreatWarnings(game: Game) {
        guard game.turnNumber > 5 else { return }

        let threats = ThreatCalculator.getThreatLevels(game: game)

        for threat in threats {
            if threat.severity >= 0.75 {
                emitThreatAlert(game: game, threat: threat, tier: .high)
            } else if threat.severity >= 0.50 {
                emitThreatAlert(game: game, threat: threat, tier: .elevated)
            } else if threat.severity < 0.25 {
                // Clear flags when threat subsides so warnings can re-fire later
                let highFlag = "threat_warning_high_\(threat.id)"
                let elevatedFlag = "threat_warning_elevated_\(threat.id)"
                game.flags.removeAll { $0 == highFlag || $0 == elevatedFlag }
            }
        }
    }

    private func emitThreatAlert(game: Game, threat: ThreatLevel, tier: WarningSeverity) {
        let tierKey = tier == .high ? "high" : "elevated"
        let flag = "threat_warning_\(tierKey)_\(threat.id)"
        let cooldownKey = "threat_cooldown_\(threat.id)_\(tierKey)"
        let lastWarningTurn = Int(game.variables[cooldownKey] ?? "0") ?? 0

        guard game.turnNumber - lastWarningTurn >= 5, !game.flags.contains(flag) else { return }

        IntelligenceAlertService.shared.createAlert(
            for: game,
            category: .secretIntelligence,
            title: tier == .high ? "URGENT INTELLIGENCE BRIEF" : "INTELLIGENCE BRIEF",
            content: threatWarningMessage(threat: threat, severity: tier),
            importance: tier == .high ? 9 : 7
        )
        game.variables[cooldownKey] = "\(game.turnNumber)"
        game.flags.append(flag)
    }

    private enum WarningSeverity {
        case elevated, high
    }

    private func threatWarningMessage(threat: ThreatLevel, severity: WarningSeverity) -> String {
        switch (threat.id, severity) {
        // Military Coup
        case ("military_coup", .elevated):
            return "Military officers are expressing discontent with civilian leadership. Loyalty among the General Staff is eroding. Consider strengthening military ties before the situation deteriorates further."
        case ("military_coup", .high):
            return "CRITICAL: Senior military commanders are holding unauthorized meetings. Sources report discussions of 'restoring order.' A coup attempt is a real possibility. Immediate action required."

        // Popular Revolution
        case ("revolution", .elevated):
            return "Underground opposition networks are growing in major cities. Worker dissatisfaction is spreading. The security apparatus reports increasing difficulty containing unrest."
        case ("revolution", .high):
            return "CRITICAL: Mass demonstrations are being planned. Opposition leaders are coordinating across regions. The popular mood is dangerously volatile. The regime's grip is slipping."

        // Assassination
        case ("assassination", .elevated):
            return "Your rival is consolidating support among disaffected elements. Intelligence suggests they may be exploring 'direct action' against your person. Strengthen your protective network."
        case ("assassination", .high):
            return "CRITICAL: Credible intelligence indicates an assassination plot is being organized. Your rival's network has penetrated close to your inner circle. Your personal security is gravely compromised."

        // State Collapse
        case ("state_collapse", .elevated):
            return "Multiple national indicators are approaching critical thresholds simultaneously. The state's capacity to maintain basic functions is under severe strain."
        case ("state_collapse", .high):
            return "CRITICAL: The state is on the verge of systemic failure. Essential services are collapsing in multiple sectors. Without immediate intervention, total state dissolution is imminent."

        // SC Revolt / Party Purge
        case ("sc_revolt", .elevated):
            return "Establishment figures are expressing dissatisfaction with your leadership. Whispered conversations in the corridors of power suggest a loss of confidence. Shore up your political alliances."
        case ("sc_revolt", .high):
            return "CRITICAL: Party elites are actively discussing your removal. A vote of no confidence within the Standing Committee is being organized. Your position is in immediate danger."

        default:
            return "Threat conditions are developing in the \(threat.name.lowercased()) sector. Monitoring continues."
        }
    }
}

// MARK: - Assassination Risk System

extension GameEngine {

    /// Check for assassination attempts against player and NPCs
    func checkAssassinationRisks(game: Game) -> DynamicEvent? {
        // Check player assassination risk first
        if let playerEvent = checkPlayerAssassinationRisk(game: game) {
            return playerEvent
        }

        // Check NPC-to-NPC assassinations (rare)
        if let npcEvent = checkNPCAssassinationRisk(game: game) {
            return npcEvent
        }

        return nil
    }

    /// Calculate player's assassination risk
    private func checkPlayerAssassinationRisk(game: Game) -> DynamicEvent? {
        // Only check occasionally
        guard game.turnNumber > 5 && game.turnNumber % 3 == 0 else { return nil }

        let riskScore = calculateAssassinationRisk(game: game)

        // Threshold: if risk > 60, assassination attempt possible (10% per check)
        guard riskScore > BalanceConfig.assassinationAttemptRiskThreshold else { return nil }

        var rng = game.rng
        defer { game.rng = rng }

        let attemptChance = Double(riskScore - 50) / 500.0 // 2-10% chance
        guard Double.random(in: 0...1, using: &rng) < attemptChance else { return nil }

        // Assassination attempt!
        return generateAssassinationAttempt(game: game, riskScore: riskScore, using: &rng)
    }

    /// Calculate assassination risk score for player
    func calculateAssassinationRisk(game: Game) -> Int {
        var riskScore = 0

        // Enemies contribute to risk
        if let rival = game.primaryRival, rival.isActive {
            riskScore += rival.grudgeMagnitude / 2
            riskScore += rival.personalityRuthless / 4
        }

        // Count other hostile NPCs
        let hostileCount = game.characters.filter {
            $0.isActive && $0.disposition < -50 && $0.personalityRuthless > 50
        }.count
        riskScore += hostileCount * 10

        // Protection factors (reduce risk)
        riskScore -= game.network / 2  // Network provides protection
        riskScore -= game.patronFavor / 3  // Patron protection

        // Position affects risk
        if game.currentPositionIndex >= 6 {
            riskScore += 20  // High value target
        }

        // Old Guard faction standing reduces risk (they control security services)
        if let oldGuardFaction = game.factions.first(where: { $0.factionId == "old_guard" }) {
            riskScore -= oldGuardFaction.playerStanding / 3
        }

        // Low stability = chaotic environment = more risk
        if game.stability < 40 {
            riskScore += (40 - game.stability) / 2
        }

        return max(0, min(100, riskScore))
    }

    /// Generate assassination attempt event
    private func generateAssassinationAttempt(game: Game, riskScore: Int, using rng: inout SeededRNG) -> DynamicEvent {
        // Determine method
        let method = AssassinationMethod.allCases.randomElement(using: &rng)!

        // Calculate survival
        let survivalChance = calculateSurvivalChance(game: game, method: method)
        let survived = Double.random(in: 0...1, using: &rng) < survivalChance

        let (title, text, responses) = generateAssassinationText(
            method: method,
            survived: survived,
            game: game,
            using: &rng
        )

        return DynamicEvent(
            eventType: .urgentInterruption,
            priority: .urgent,
            title: title,
            briefText: text,
            initiatingCharacterId: game.primaryRival?.id,
            initiatingCharacterName: survived ? nil : "Unknown Assailant",
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: responses,
            iconName: method.iconName,
            accentColor: "stampRed"
        )
    }

    /// Calculate survival chance
    private func calculateSurvivalChance(game: Game, method: AssassinationMethod) -> Double {
        var chance = 0.5  // Base 50% survival

        // Network provides protection
        if game.network > 50 { chance += 0.15 }
        if game.network > 75 { chance += 0.10 }

        // Old Guard faction alliance (they control security services)
        if let oldGuardFaction = game.factions.first(where: { $0.factionId == "old_guard" }) {
            if oldGuardFaction.playerStanding > 60 { chance += 0.15 }
        }

        // Method-specific modifiers
        switch method {
        case .poison:
            chance -= 0.10  // Hard to detect, often too late when symptoms appear
        case .accident:
            chance += 0.05  // More variables, witnesses, things that can go wrong
        case .directAttack:
            chance += 0.10  // More defensive options, bodyguards can intervene
        case .medicatedSleep:
            chance -= 0.15  // Very hard to survive - victim is unconscious and defenseless
        case .windowFall:
            chance += 0.08  // Can grab ledges, awnings, or survive the fall with injuries
        case .foodPoisoning:
            chance -= 0.05  // Similar to poison but slightly easier to detect (shared meals, tasters)
        }

        // Paranoid players are more vigilant (simulate via rival threat awareness)
        if game.rivalThreat > 70 { chance += 0.10 }

        return min(0.90, max(0.20, chance))
    }

    /// Generate assassination attempt text
    private func generateAssassinationText(method: AssassinationMethod, survived: Bool, game: Game, using rng: inout SeededRNG) -> (title: String, text: String, responses: [EventResponse]) {
        if survived {
            let (title, text) = method.survivedText(using: &rng)
            let responses = [
                EventResponse(
                    id: "investigate",
                    text: "Launch investigation into the attempt",
                    shortText: "Investigate",
                    effects: ["rivalThreat": -10, "network": -5]
                ),
                EventResponse(
                    id: "retaliate",
                    text: "Retaliate against suspected enemies",
                    shortText: "Retaliate",
                    effects: ["reputationRuthless": 10, "rivalThreat": -20],
                    riskLevel: .high
                ),
                EventResponse(
                    id: "quietly",
                    text: "Handle this quietly - show no weakness",
                    shortText: "Stay Quiet",
                    effects: [:]
                )
            ]
            return (title, text, responses)
        } else {
            // Player dies - this will trigger game over
            let (title, text) = method.deathText(using: &rng)
            let responses = [
                EventResponse(
                    id: "dead",
                    text: "Your story ends here",
                    shortText: "Accept Fate",
                    effects: ["standing": -100]  // Triggers game over
                )
            ]
            return (title, text, responses)
        }
    }

    /// Check for NPC-to-NPC assassinations
    private func checkNPCAssassinationRisk(game: Game) -> DynamicEvent? {
        var rng = game.rng
        defer { game.rng = rng }

        // Very rare event
        guard Double.random(in: 0...1, using: &rng) < 0.02 else { return nil }

        // Find ruthless NPCs with enemies
        let ruthlessNPCs = game.characters.filter {
            $0.isActive && $0.personalityRuthless > 70 && !$0.isPatron
        }

        guard let assassin = ruthlessNPCs.randomElement(using: &rng) else { return nil }

        // Find potential victims (NPCs the assassin hates)
        let potentialVictims = game.characters.filter { target in
            guard target.id != assassin.id && target.isActive else { return false }
            // Check if assassin has grudge against target
            if let relationship = game.npcRelationships.first(where: {
                $0.sourceCharacterId == assassin.templateId && $0.targetCharacterId == target.templateId
            }) {
                return relationship.grudgeLevel > 50 || relationship.isRival
            }
            return false
        }

        guard let victim = potentialVictims.randomElement(using: &rng) else { return nil }

        // 60% chance the attempt succeeds
        let succeeded = Double.random(in: 0...1, using: &rng) < 0.6

        if succeeded {
            // Victim dies
            applyFate(to: victim, fate: .dead, game: game, using: &rng)
            victim.fateNarrative = "Died under mysterious circumstances. Foul play suspected."
        }

        // Generate event for player awareness
        let title = succeeded ? "Death in the Apparatus" : "Rumors of an Attempt"
        let text = succeeded
            ? "\(victim.name) has died under mysterious circumstances. Official cause: \"heart failure.\" Your sources suggest otherwise.\n\n\(assassin.name)'s name is whispered in connection, though nothing can be proven."
            : "Whispers reach you of an attempt on \(victim.name)'s life. They survived, but are shaken. \(assassin.name) is rumored to be involved."

        return DynamicEvent(
            eventType: .networkIntel,
            priority: .elevated,
            title: title,
            briefText: text,
            initiatingCharacterId: assassin.id,
            initiatingCharacterName: assassin.name,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "note", text: "Note this information", shortText: "Note", effects: [:]),
                EventResponse(id: "investigate", text: "Have your network investigate", shortText: "Investigate", effects: ["network": -3])
            ],
            iconName: "exclamationmark.triangle.fill",
            accentColor: "stampRed"
        )
    }
}

// MARK: - Assassination Types

enum AssassinationMethod: String, CaseIterable {
    case poison           // Subtle, 60% success - classic method
    case accident         // "Car accident", plausible deniability, 50% success
    case directAttack     // Bold, 40% success
    case medicatedSleep   // "Heart attack in sleep" - very subtle
    case windowFall       // "Defenestration" - sends a message
    case foodPoisoning    // Canteen/banquet, more deniable than poison

    var iconName: String {
        switch self {
        case .poison: return "drop.fill"
        case .accident: return "car.fill"
        case .directAttack: return "bolt.fill"
        case .medicatedSleep: return "bed.double.fill"
        case .windowFall: return "arrow.down.square.fill"
        case .foodPoisoning: return "fork.knife"
        }
    }

    var baseSurvivalChance: Double {
        switch self {
        case .poison: return 0.40
        case .accident: return 0.50
        case .directAttack: return 0.60
        case .medicatedSleep: return 0.30
        case .windowFall: return 0.25
        case .foodPoisoning: return 0.55
        }
    }

    func survivedText(using rng: inout SeededRNG) -> (title: String, text: String) {
        switch self {
        case .poison:
            let variants = [
                (
                    "Poisoning Attempt",
                    "You notice something wrong with your tea - a faint bitterness, an unusual film. Training from your early security days saves your life.\n\nSomeone in your household has been turned. But who? And by whom?"
                ),
                (
                    "The Tainted Glass",
                    "The vodka has an aftertaste. You've drunk enough of it over the years to know. Your stomach heaves as you force yourself to vomit.\n\nThe doctors say you ingested a lethal dose - but not quite enough. Your enemies miscalculated."
                )
            ]
            return variants.randomElement(using: &rng)!

        case .accident:
            let variants = [
                (
                    "\"Accident\" Averted",
                    "Your driver's reflexes save you as the truck runs a red light. Later inspection reveals the brakes on your official car had been tampered with.\n\nThis was no accident. Someone wants you dead."
                ),
                (
                    "The Failed Collision",
                    "The ZiL swerves at the last moment as the military truck bears down on you. Your chauffeur - a man you've trusted for years - is pale and shaking.\n\n\"They tried to box us in, Comrade. It was deliberate.\""
                )
            ]
            return variants.randomElement(using: &rng)!

        case .directAttack:
            let variants = [
                (
                    "Attack Survived",
                    "The shot misses by inches. Your security detail tackles the assailant, who takes a cyanide pill before questioning can begin.\n\nProfessional work. State-trained, by the look of it. This attack has official fingerprints."
                ),
                (
                    "The Missed Shot",
                    "Glass shatters. Your bodyguard dives in front of you as you're bundled into the car. The bodyguard will live - barely.\n\nThe shooter had a clear line of sight. Someone told them where you'd be."
                )
            ]
            return variants.randomElement(using: &rng)!

        case .medicatedSleep:
            return (
                "A Night Terror",
                "You wake gasping, heart racing, drenched in sweat. The doctor you summoned finds elevated traces of cardiac medication in your system - far above any therapeutic dose.\n\nSomeone has access to your bedroom. The thought keeps you awake for weeks."
            )

        case .windowFall:
            return (
                "The Ledge",
                "Strong hands seize you from behind. For one terrible moment you teeter on the balcony edge, five floors above the courtyard.\n\nYour own training saves you - an elbow strike, a twist. The would-be killer falls instead. The body makes no sound that reaches your ears."
            )

        case .foodPoisoning:
            return (
                "The Banquet",
                "Halfway through the ministry reception, your stomach cramps violently. You excuse yourself just in time.\n\nLater, you learn three others were taken ill. But only your portion had the concentrated dose. The chef has disappeared."
            )
        }
    }

    func deathText(using rng: inout SeededRNG) -> (title: String, text: String) {
        switch self {
        case .poison:
            let variants = [
                (
                    "The Final Toast",
                    "The tea tastes bitter. By the time you realize something is wrong, it's too late. The room spins.\n\n\"Heart failure,\" the official report will say. History will remember a different story - if anyone dares write it."
                ),
                (
                    "The Last Drink",
                    "Your hand trembles as you set down the glass. The numbness starts in your fingers, spreads to your arms, your chest.\n\nThe last face you see is your aide's - expressionless, watching. Waiting. The aide has been one of them all along."
                )
            ]
            return variants.randomElement(using: &rng)!

        case .accident:
            let variants = [
                (
                    "A Fatal \"Accident\"",
                    "The truck comes out of nowhere. The last thing you see is the driver's cold, professional eyes.\n\n\"Tragic accident,\" the newspapers will report. Your family will never know the truth."
                ),
                (
                    "The Crash",
                    "The ZiL's brakes fail on the mountain road. Time slows as the car breaks through the barrier.\n\nThe People's Voice will report a tragic accident. Your successor has already been chosen."
                )
            ]
            return variants.randomElement(using: &rng)!

        case .directAttack:
            let variants = [
                (
                    "End of the Line",
                    "The shot rings out across the plaza. You never hear the second one.\n\nThey'll say it was a lone madman. But you know - knew - that in this world, there are no lone madmen."
                ),
                (
                    "The Palace Steps",
                    "You see the gun barrel rising. You see the flash. Then nothing.\n\nThe assassin will be killed 'resisting arrest'. The investigation will conclude quickly. The truth will be buried with you."
                )
            ]
            return variants.randomElement(using: &rng)!

        case .medicatedSleep:
            return (
                "The Endless Sleep",
                "You drift off in your study, tired from another long session. The injected sedative ensures you don't feel the cardiac medication stopping your heart.\n\n\"Died peacefully in their sleep,\" they will say. \"The strain of office.\""
            )

        case .windowFall:
            return (
                "Defenestration",
                "Strong hands grip your shoulders. A moment of weightlessness. The cobblestones rush up.\n\n\"Suicide,\" the report will read. \"The pressures of investigation.\" Your enemies have sent a very clear message to anyone else who might oppose them."
            )

        case .foodPoisoning:
            return (
                "The Last Supper",
                "The banquet seems endless. By the time the cramping starts, it's too late. You slump forward into your soup while conversations continue around you.\n\n\"Food poisoning,\" the official verdict. \"Unfortunate contamination.\" The kitchens will be blamed. The real culprit will be promoted."
            )
        }
    }
}

// MARK: - Assassination Warning Signs

extension GameEngine {
    /// Generate warning events that foreshadow potential assassination attempts
    func checkForAssassinationWarnings(game: Game) -> DynamicEvent? {
        let riskScore = calculateAssassinationRisk(game: game)

        // Only generate warnings at moderate-high risk
        guard riskScore > 40, riskScore < 70 else { return nil }

        var rng = game.rng
        defer { game.rng = rng }

        // Small chance per turn at this risk level
        guard Double.random(in: 0...1, using: &rng) < 0.05 else { return nil }

        let warningTypes: [(title: String, text: String, effects: [String: Int])] = [
            (
                "Suspicious Behavior",
                "Your security chief reports that a member of your household staff has been observed meeting with unknown individuals. The meetings appear clandestine in nature.\n\nIt could be nothing - a romantic affair, perhaps. Or something far more sinister.",
                ["network": -3]
            ),
            (
                "The Missing Dossier",
                "A classified file on your daily movements has disappeared from the archives. Your chief of security cannot explain how it was accessed.\n\nSomeone is studying your routine.",
                ["rivalThreat": 5]
            ),
            (
                "Whispers in the Corridor",
                "Your informants report hushed conversations that stop when you approach. Meaningful glances exchanged between colleagues.\n\nIt may be nothing. Or it may be everything.",
                [:]
            ),
            (
                "The Reluctant Taster",
                "Your food taster has requested transfer to another position. When pressed, they refuse to explain.\n\n\"Some things, Comrade, it is better not to know,\" the taster says, and will say no more.",
                ["network": -5]
            ),
            (
                "Change in the Guard",
                "Several members of your security detail have been suddenly reassigned without your approval. The replacements are unknown to you.\n\nYour patron claims it's routine rotation. The patron's eyes suggest otherwise.",
                ["patronFavor": -5]
            )
        ]

        let warning = warningTypes.randomElement(using: &rng)!

        return DynamicEvent(
            eventType: .ambientTension,
            priority: .normal,
            title: warning.title,
            briefText: warning.text,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(
                    id: "investigate_warning",
                    text: "Launch a discreet investigation",
                    shortText: "Investigate",
                    effects: ["network": -5, "rivalThreat": -10],
                    riskLevel: .medium,
                    followUpHint: "Knowledge is protection."
                ),
                EventResponse(
                    id: "increase_security",
                    text: "Increase personal security measures",
                    shortText: "More Guards",
                    effects: ["treasury": -3],
                    riskLevel: .low,
                    followUpHint: "Better safe than dead."
                ),
                EventResponse(
                    id: "ignore_warning",
                    text: "You cannot show fear",
                    shortText: "Ignore",
                    effects: [:],
                    riskLevel: .high,
                    followUpHint: "Courage - or foolishness?"
                )
            ],
            iconName: "exclamationmark.shield.fill"
        )
    }
}
