//
//  PolicyService.swift
//  Nomenklatura
//
//  Service for managing policy slots, changes, and effects
//

import Foundation
import SwiftData

class PolicyService {
    static let shared = PolicyService()

    private init() {}

    // MARK: - Initialization

    /// Initialize all default policy slots for a new game
    func initializePolicies(for game: Game) {
        // Only initialize if empty
        guard game.policySlots.isEmpty else { return }

        // Create all 27 default policy slots
        let defaultSlots = PolicySlot.createDefaultPolicySlots()

        for slot in defaultSlots {
            slot.game = game
            game.policySlots.append(slot)
        }
    }

    // MARK: - Policy Change Validation

    /// Check if a policy change can be made
    func canChangePolicy(
        game: Game,
        slotId: String,
        toOptionId: String,
        byPlayer: Bool
    ) -> PolicyChangeValidation {
        guard let slot = game.policySlot(withId: slotId) else {
            return PolicyChangeValidation(canChange: false, reason: "Policy slot not found")
        }

        guard let option = slot.option(withId: toOptionId) else {
            return PolicyChangeValidation(canChange: false, reason: "Policy option not found")
        }

        if slot.currentOptionId == toOptionId {
            return PolicyChangeValidation(canChange: false, reason: "This policy is already active")
        }

        if byPlayer {
            // Player-specific checks
            let factionStandings = getFactionStandings(game: game)

            let (canChange, reason) = slot.canChange(
                to: toOptionId,
                playerPower: game.powerConsolidationScore,
                playerPosition: game.currentPositionIndex,
                factionStandings: factionStandings
            )

            if !canChange {
                return PolicyChangeValidation(canChange: false, reason: reason)
            }

            // Check if player has Standing Committee membership for institutional changes
            if slot.category == .institutional && game.currentPositionIndex < BalanceConfig.institutionalChangeMinPosition {
                return PolicyChangeValidation(
                    canChange: false,
                    reason: "Must be on Standing Committee for institutional changes"
                )
            }
        }

        // Calculate requirements for the change
        let requirements = calculateChangeRequirements(slot: slot, option: option, game: game)

        return PolicyChangeValidation(
            canChange: true,
            reason: nil,
            powerRequired: requirements.powerRequired,
            canDecree: requirements.canDecree,
            decreePowerRequired: requirements.decreePowerRequired,
            factionSupportRequired: option.requiredFactionSupport
        )
    }

    // MARK: - Policy Change Execution

    /// Execute a policy change
    func changePolicy(
        game: Game,
        slotId: String,
        toOptionId: String,
        byCharacterId: String?,
        byPlayer: Bool,
        asDecree: Bool
    ) -> PolicyChangeResult {
        guard let slot = game.policySlot(withId: slotId) else {
            return PolicyChangeResult(success: false, message: "Policy slot not found")
        }

        guard let newOption = slot.option(withId: toOptionId) else {
            return PolicyChangeResult(success: false, message: "Policy option not found")
        }

        _ = slot.currentOptionId  // Track for potential future logging
        let previousOption = slot.currentOption

        // Record the change
        var voteResult: PolicyChangeRecord.VoteResult? = nil

        if !asDecree {
            // Simulate Standing Committee vote
            voteResult = simulateVote(game: game, slot: slot, newOption: newOption, byPlayer: byPlayer)

            // Check if vote passed
            if voteResult!.inFavor <= voteResult!.against {
                return PolicyChangeResult(
                    success: false,
                    message: "The Standing Committee rejected the proposal (\(voteResult!.inFavor) for, \(voteResult!.against) against)",
                    voteResult: voteResult
                )
            }
        }

        // Execute the change
        slot.changePolicy(
            to: toOptionId,
            changedByCharacterId: byCharacterId,
            changedByPlayer: byPlayer,
            turn: game.turnNumber,
            wasDecreed: asDecree,
            voteResult: voteResult
        )

        // Invalidate the memoized aggregated-policy-effects cache so derived gates
        // (decreesEnabled / purgesEnabled / stat modifiers) reflect the new policy
        // immediately rather than staying frozen at their first-read value this session.
        game.invalidatePolicyCache()

        // Apply immediate effects
        applyPolicyEffects(game: game, newOption: newOption, previousOption: previousOption)

        // Update game tracking
        if byPlayer {
            game.lawsModifiedCount += 1
        }

        // Generate consequences
        let consequences = generateConsequences(
            game: game,
            slot: slot,
            newOption: newOption,
            previousOption: previousOption,
            wasDecreed: asDecree
        )

        // Track important changes
        if slot.slotId == "presidium_term_limits" && toOptionId == "term_limits_life_tenure" {
            game.termLimitsAbolished = true
            // Keep the Law entity in sync so the Laws UI reflects abolition
            // (mirrors StandingCommitteeService.processLawChangeVote). No
            // extra lawsModifiedCount bump here — the player's change was
            // already counted above, and this is the same single act.
            if let law = game.laws.first(where: { $0.lawId == "term_limits" }),
               law.lawCurrentState != .abolished {
                let changerName = byCharacterId.flatMap { id in
                    game.characters.first(where: { $0.templateId == id })?.name
                } ?? "The Chairman"
                law.modify(to: .abolished, by: changerName, forced: asDecree, turn: game.turnNumber)
            }
        }

        let message = asDecree
            ? "The \(newOption.name) policy has been decreed."
            : "The Standing Committee approved \(newOption.name) (\(voteResult!.inFavor) for, \(voteResult!.against) against)"

        return PolicyChangeResult(
            success: true,
            message: message,
            voteResult: voteResult,
            consequences: consequences
        )
    }

    // MARK: - Voting Simulation

    /// Simulate a Standing Committee vote on a policy change
    private func simulateVote(
        game: Game,
        slot: PolicySlot,
        newOption: PolicyOption,
        byPlayer: Bool
    ) -> PolicyChangeRecord.VoteResult {
        // Get Standing Committee members
        guard let committee = game.standingCommittee else {
            // Default vote if no committee
            return PolicyChangeRecord.VoteResult(inFavor: BalanceConfig.fallbackVoteInFavor, against: BalanceConfig.fallbackVoteAgainst, abstained: 0, unanimous: false)
        }

        var inFavor = 0
        var against = 0
        var abstained = 0
        var rng = game.rng
        defer { game.rng = rng }

        let memberIds = committee.memberIds
        let factionStandings = getFactionStandings(game: game)

        for memberId in memberIds {
            // Find the character — members in custody or exile do not vote
            guard let character = game.characters.first(where: { $0.templateId == memberId && $0.isActive }) else {
                continue
            }
            // Same rules as the meeting tally: candidate members advise but
            // do not vote; the velvet coffin abstains most of the time.
            if committee.candidateMemberIds.contains(memberId) && memberId != committee.chairId {
                abstained += 1
                continue
            }
            if character.hasCeremonialRole(in: game),
               Double.random(in: 0..<1, using: &rng) >= BalanceConfig.ceremonialVoteWeight {
                abstained += 1
                continue
            }

            // Determine vote based on faction alignment and policy effects
            let vote = determineVote(
                character: character,
                newOption: newOption,
                factionStandings: factionStandings,
                byPlayer: byPlayer,
                game: game,
                using: &rng
            )

            switch vote {
            case .inFavor: inFavor += 1
            case .against: against += 1
            case .abstain: abstained += 1
            }
        }

        // GS (if exists and is voting) gets extra weight or breaks ties.
        // Vote weight scales with chairmanship tier, mirroring
        // StandingCommitteeMeetingService.resolveVote — committee deference
        // applies to policy votes too.
        // The chair votes for their own proposals; NPC proposals no longer
        // receive the player's tier-weighted vote automatically.
        let gsVote: Vote = byPlayer ? determineGSVote(game: game, newOption: newOption) : .abstain
        let gsWeight = max(1, game.chairmanshipTier.voteWeight)
        switch gsVote {
        case .inFavor: inFavor += gsWeight
        case .against: against += gsWeight
        case .abstain: abstained += gsWeight
        }

        let unanimous = (against == 0 && abstained == 0) || (inFavor == 0 && abstained == 0)

        return PolicyChangeRecord.VoteResult(
            inFavor: inFavor,
            against: against,
            abstained: abstained,
            unanimous: unanimous
        )
    }

    private enum Vote {
        case inFavor, against, abstain
    }

    private func determineVote(
        character: GameCharacter,
        newOption: PolicyOption,
        factionStandings: [String: Int],
        byPlayer: Bool,
        game: Game,
        using rng: inout SeededRNG
    ) -> Vote {
        var support = 0

        // On the chair's own proposals, members vote their stance toward the
        // chair — the board's stance score, as in meetings and the plenum.
        if byPlayer, let board = NomenklaturaService.shared.board(in: game) {
            support += (NomenklaturaService.shared.stanceScore(of: character, board: board, game: game) - 50) / 2
        }

        // Check if their faction benefits
        if let factionId = character.factionId {
            if newOption.beneficiaries.contains(factionId) {
                support += BalanceConfig.voteFactionBeneficiaryBonus
            }
            if newOption.losers.contains(factionId) {
                support -= BalanceConfig.voteFactionLoserPenalty
            }

            // Check faction modifier in effects
            if let modifier = newOption.effects.factionModifiers[factionId] {
                support += modifier
            }
        }

        // Personality modifiers - determine dominant trait
        let traits = [
            ("loyal", character.personalityLoyal),
            ("ambitious", character.personalityAmbitious),
            ("paranoid", character.personalityParanoid),
            ("ruthless", character.personalityRuthless),
            ("corrupt", character.personalityCorrupt)
        ]
        let dominantPersonality = traits.max(by: { $0.1 < $1.1 })?.0 ?? "pragmatic"
        switch dominantPersonality {
        case "loyal":
            // Loyal characters follow the GS
            if game.currentPositionIndex == 8 {
                support += BalanceConfig.voteLoyalToGSBonus  // Player is GS, loyal follows
            }
        case "ambitious":
            // Ambitious characters support destabilizing changes
            if newOption.isExtreme {
                support += BalanceConfig.voteAmbitiousExtremeBonus
            }
        case "paranoid":
            // Paranoid characters oppose extreme changes
            if newOption.isExtreme {
                support -= BalanceConfig.voteParanoidExtremePenalty
            }
        case "principled":
            // Principled characters vote on ideology
            if newOption.beneficiaries.contains("old_guard") {
                support += 10
            }
        default:
            break
        }

        // Random factor
        support += Int.random(in: BalanceConfig.voteRandomNoiseRange, using: &rng)

        if support > BalanceConfig.voteInFavorThreshold {
            return .inFavor
        } else if support < BalanceConfig.voteAgainstThreshold {
            return .against
        } else {
            return .abstain
        }
    }

    private func determineGSVote(game: Game, newOption: PolicyOption) -> Vote {
        // If player is GS and proposed this, they vote in favor
        if game.currentPositionIndex == 8 {
            return .inFavor
        }

        // Otherwise, determine GS vote based on effects
        // (In future, this would use the GeneralSecretaryAI)
        if newOption.effects.enablesDecrees || newOption.effects.preventsSuccession {
            return .inFavor  // GS tends to support power-concentrating policies
        }

        return .abstain
    }

    // MARK: - Effects Application

    /// Apply the effects of a policy change to the game state
    private func applyPolicyEffects(
        game: Game,
        newOption: PolicyOption,
        previousOption: PolicyOption?
    ) {
        // Compute net change (new - previous) and apply with clamping
        let prevEffects = previousOption?.effects
        game.applyStat("stability", change: newOption.effects.stabilityModifier - (prevEffects?.stabilityModifier ?? 0))
        game.applyStat("popularSupport", change: newOption.effects.popularSupportModifier - (prevEffects?.popularSupportModifier ?? 0))
        game.applyStat("eliteLoyalty", change: newOption.effects.eliteLoyaltyModifier - (prevEffects?.eliteLoyaltyModifier ?? 0))
        game.applyStat("industrialOutput", change: newOption.effects.economicOutputModifier - (prevEffects?.economicOutputModifier ?? 0))
        game.applyStat("militaryLoyalty", change: newOption.effects.militaryLoyaltyModifier - (prevEffects?.militaryLoyaltyModifier ?? 0))
        game.applyStat("internationalStanding", change: newOption.effects.internationalStandingModifier - (prevEffects?.internationalStandingModifier ?? 0))

        // Apply faction standing changes
        for (factionId, modifier) in newOption.effects.factionModifiers {
            if let faction = game.factions.first(where: { $0.factionId == factionId }) {
                faction.playerStanding = max(0, min(100, faction.playerStanding + modifier))
            }
        }

        // Apply secondary cascade effects
        applySecondaryCascadeEffects(game: game, newOption: newOption, previousOption: previousOption)
    }

    // MARK: - Secondary Cascade Effects

    /// Apply cascading effects where one policy change affects related systems
    private func applySecondaryCascadeEffects(
        game: Game,
        newOption: PolicyOption,
        previousOption: PolicyOption?
    ) {
        let optionId = newOption.id

        // 1. Economic policy cascades
        applyEconomicPolicyCascades(game: game, optionId: optionId)

        // 2. Political policy cascades
        applyPoliticalPolicyCascades(game: game, optionId: optionId)

        // 3. Military policy cascades
        applyMilitaryPolicyCascades(game: game, optionId: optionId)

        // 4. Cross-system cascades (policy interactions)
        applyCrossSystemCascades(game: game, optionId: optionId)

        // 5. Foreign relations cascades
        applyForeignRelationsCascades(game: game, optionId: optionId)
    }

    /// Economic policy changes cascade to sectors and regional economies
    private func applyEconomicPolicyCascades(game: Game, optionId: String) {
        switch optionId {
        // Central planning affects multiple sectors
        case "enterprise_central_quotas":
            game.applySectorChange(.heavyIndustry, productionChange: 2, efficiencyChange: -2)
            game.applySectorChange(.lightIndustry, productionChange: -2, efficiencyChange: -3)
            game.applyInflationChange(-2)  // Price stability from controls

        case "enterprise_manager_autonomy":
            game.applySectorChange(.lightIndustry, efficiencyChange: 3)
            game.applySectorChange(.heavyIndustry, efficiencyChange: 1)
            game.applyStat("popularSupport", change: 2)  // Consumer goods improve

        // Private enterprise affects services and agriculture
        case "private_prohibited":
            game.applyStat("foodSupply", change: -5)
            game.applySectorChange(.agriculture, productionChange: -5, moraleChange: -5)

        case "private_small_plots":
            game.applyStat("foodSupply", change: 5)
            game.applySectorChange(.agriculture, productionChange: 5, moraleChange: 5)

        case "private_licensed_businesses":
            game.applyStat("treasury", change: 3)  // Tax revenue from private sector
            game.applySectorChange(.lightIndustry, productionChange: 5)
            game.applyInflationChange(2)  // More market activity

        // Trade policy affects foreign relations and sectors
        case "trade_state_monopoly":
            game.applyStat("internationalStanding", change: -3)
            game.applySectorChange(.transport, productionChange: -3)

        case "trade_joint_ventures":
            game.applyStat("internationalStanding", change: 5)
            game.applySectorChange(.transport, productionChange: 3)
            game.applySectorChange(.heavyIndustry, efficiencyChange: 3)  // Tech transfer

        // Price controls cascade
        case "price_full_control":
            game.applyInflationChange(-5)
            game.applySectorChange(.lightIndustry, productionChange: -5)  // Shortages
            game.applyStat("popularSupport", change: -3)  // Queues and frustration

        case "price_market_signals":
            game.applyInflationChange(5)
            game.applySectorChange(.lightIndustry, productionChange: 5)
            game.applyStat("eliteLoyalty", change: -5)  // Ideological concern

        default:
            break
        }
    }

    /// Political policy changes cascade to stability and factions
    private func applyPoliticalPolicyCascades(game: Game, optionId: String) {
        switch optionId {
        // Leadership succession affects elite dynamics
        case "gs_appointment":
            game.applyStat("eliteLoyalty", change: 3)  // Elite power preserved
            for faction in game.factions {
                if faction.factionId == "old_guard" {
                    faction.power = min(100, faction.power + BalanceConfig.gsAppointmentOldGuardPowerGain)
                }
            }

        case "free_elections":
            game.applyStat("eliteLoyalty", change: -10)  // Elite power threatened
            game.applyStat("popularSupport", change: 10)  // Democratic opening
            game.applyStat("stability", change: -5)  // Uncertainty

        // Security policies cascade
        case "expanded_surveillance":
            game.applyStat("stability", change: 5)
            game.applyStat("popularSupport", change: -5)
            game.applySectorChange(.defense, investmentChange: 5)

        case "rule_of_law":
            game.applyStat("internationalStanding", change: 10)
            game.applyStat("stability", change: -3)  // Less control
            game.applyStat("popularSupport", change: 8)

        // Press freedom cascades
        case "state_media_only":
            game.applyStat("stability", change: 3)
            game.applyStat("internationalStanding", change: -5)

        case "limited_criticism":
            game.applyStat("stability", change: -5)  // Some dissent tolerated
            game.applyStat("popularSupport", change: 5)  // More trusted

        default:
            break
        }
    }

    /// Military policy changes cascade to security and defense sectors
    private func applyMilitaryPolicyCascades(game: Game, optionId: String) {
        switch optionId {
        case "political_officers":
            game.applySectorChange(.defense, moraleChange: -5, efficiencyChange: -3)
            game.applyStat("militaryLoyalty", change: 5)

        case "professional_army":
            game.applySectorChange(.defense, moraleChange: 5, efficiencyChange: 5)
            game.applyStat("militaryLoyalty", change: -3)  // Less political control

        case "mass_mobilization":
            game.applyStat("treasury", change: -10)
            game.applySectorChange(.defense, productionChange: 10)
            game.applyStat("popularSupport", change: -5)  // Conscription burden

        case "nuclear_priority":
            game.applyStat("treasury", change: -15)
            game.applyStat("internationalStanding", change: 5)  // Deterrence
            game.applySectorChange(.energy, investmentChange: 10)

        default:
            break
        }
    }

    /// Cross-system cascades where multiple policy areas interact
    private func applyCrossSystemCascades(game: Game, optionId: String) {
        // Check for policy synergies and conflicts
        let hasMarketReforms = game.policySlot(withId: "economy_private_enterprise")?.currentOptionId == "private_licensed_businesses"
        let hasPriceControls = game.policySlot(withId: "economy_price_controls")?.currentOptionId == "price_full_control"
        let hasOpenTrade = game.policySlot(withId: "economy_foreign_trade")?.currentOptionId == "trade_joint_ventures"

        // Policy conflict: Market reforms + Price controls = Chaos
        if hasMarketReforms && hasPriceControls {
            game.applyStat("stability", change: BalanceConfig.policyContradictionStabilityPenalty)
            game.applyInflationChange(3)  // Black market premium
            if !game.flags.contains("policy_contradiction_economic") {
                game.flags.append("policy_contradiction_economic")
            }
        }

        // Policy synergy: Market reforms + Open trade = Growth
        if hasMarketReforms && hasOpenTrade {
            game.applyStat("gdpIndex", change: BalanceConfig.marketReformSynergyGdpBonus)
            game.applyStat("treasury", change: 2)
            if !game.flags.contains("market_reform_synergy") {
                game.flags.append("market_reform_synergy")
            }
        }

        // Check for security vs. openness tradeoffs
        let hasExpandedSurveillance = game.policySlot(withId: "internal_security")?.currentOptionId == "expanded_surveillance"
        let hasFreePress = game.policySlot(withId: "press_freedom")?.currentOptionId == "independent_press"

        if hasExpandedSurveillance && hasFreePress {
            game.applyStat("stability", change: BalanceConfig.surveillancePressContradictionPenalty)  // Contradiction
            game.applyStat("internationalStanding", change: -3)  // Hypocrisy visible
        }
    }

    /// Foreign relations policy cascades affect diplomatic ties
    private func applyForeignRelationsCascades(game: Game, optionId: String) {
        switch optionId {
        case "socialist_solidarity":
            // Improve relations with socialist countries
            for country in game.foreignCountries where country.politicalBloc == .socialist {
                country.modifyRelationship(by: 5)
            }
            // Worsen with capitalists
            for country in game.foreignCountries where country.politicalBloc == .capitalist {
                country.modifyRelationship(by: -3)
            }

        case "peaceful_coexistence":
            // Moderate improvement with everyone
            for country in game.foreignCountries {
                country.modifyRelationship(by: 2)
            }
            game.applyStat("internationalStanding", change: 5)

        case "world_revolution":
            // Socialist countries pleased, capitalists hostile
            for country in game.foreignCountries where country.politicalBloc == .socialist {
                country.modifyRelationship(by: 10)
            }
            for country in game.foreignCountries where country.politicalBloc == .capitalist {
                country.modifyRelationship(by: -15)
            }
            game.applyStat("stability", change: 3)  // Ideological fervor

        case "nationalist_focus":
            // Mixed effects - the border rival (Korvath) is concerned, others neutral
            if let rival = game.foreignCountries.first(where: { $0.countryId == WorldCast.borderRivalId }) {
                rival.modifyRelationship(by: -10)
            }
            game.applyStat("popularSupport", change: 5)  // Patriotic appeal

        default:
            break
        }
    }

    // MARK: - Consequence Generation

    /// Generate consequences for a policy change
    private func generateConsequences(
        game: Game,
        slot: PolicySlot,
        newOption: PolicyOption,
        previousOption: PolicyOption?,
        wasDecreed: Bool
    ) -> [PolicyConsequence] {
        var consequences: [PolicyConsequence] = []
        var rng = game.rng
        defer { game.rng = rng }

        let baseSeverity = newOption.delayedConsequenceSeverity
        let decreedMultiplier = wasDecreed ? BalanceConfig.decreeConsequenceSeverityMultiplier : 1.0

        // Check if we should generate a consequence based on chance
        let roll = Int.random(in: 1...100, using: &rng)
        if roll > newOption.immediateConsequenceChance {
            return consequences  // No consequences this time
        }

        // Generate based on losers
        for loserFactionId in newOption.losers {
            let delay = Int.random(in: BalanceConfig.factionBacklashDelayRange, using: &rng)
            let severity = Int(Double(baseSeverity * BalanceConfig.backlashSeverityScale) * decreedMultiplier)

            let consequence = PolicyConsequence(
                type: .factionBacklash,
                description: "The \(loserFactionId.replacingOccurrences(of: "_", with: " ")) faction is organizing opposition.",
                triggerTurn: game.turnNumber + delay,
                severity: severity,
                relatedFactionId: loserFactionId,
                relatedSlotId: slot.slotId
            )
            consequences.append(consequence)
        }

        // Decree-specific consequences
        if wasDecreed {
            let consequence = PolicyConsequence(
                type: .eliteResentment,
                description: "Elite resentment grows over the bypassing of the Standing Committee.",
                triggerTurn: game.turnNumber + 3,
                severity: Int(30 * decreedMultiplier),
                relatedSlotId: slot.slotId
            )
            consequences.append(consequence)
        }

        // Extreme policy consequences
        if newOption.isExtreme {
            let consequence = PolicyConsequence(
                type: .internationalPressure,
                description: "International observers condemn the radical policy change.",
                triggerTurn: game.turnNumber + 2,
                severity: BalanceConfig.extremePolicyInternationalSeverity,
                relatedSlotId: slot.slotId
            )
            consequences.append(consequence)
        }

        return consequences
    }

    // MARK: - Helper Methods

    private func getFactionStandings(game: Game) -> [String: Int] {
        var standings: [String: Int] = [:]
        for faction in game.factions {
            standings[faction.factionId] = faction.playerStanding
        }
        return standings
    }

    private func calculateChangeRequirements(
        slot: PolicySlot,
        option: PolicyOption,
        game: Game
    ) -> (powerRequired: Int, canDecree: Bool, decreePowerRequired: Int) {
        let basePower = option.minimumPowerRequired
        let categoryDifficulty = slot.category.modificationDifficulty

        let powerRequired = max(basePower, categoryDifficulty)
        let canDecree = slot.category != .institutional && game.decreesEnabled
        let decreePowerRequired = powerRequired + BalanceConfig.decreeExtraPowerCost

        return (powerRequired, canDecree, decreePowerRequired)
    }
}

// MARK: - Supporting Types

struct PolicyChangeValidation {
    let canChange: Bool
    let reason: String?
    var powerRequired: Int = 0
    var canDecree: Bool = false
    var decreePowerRequired: Int = 0
    var factionSupportRequired: [String: Int]? = nil
}

struct PolicyChangeResult {
    let success: Bool
    let message: String
    var voteResult: PolicyChangeRecord.VoteResult? = nil
    var consequences: [PolicyConsequence] = []
}

struct PolicyConsequence: Codable, Identifiable {
    let id: UUID
    let type: PolicyConsequenceType
    let description: String
    let triggerTurn: Int
    let severity: Int
    let relatedFactionId: String?
    let relatedSlotId: String?

    init(
        type: PolicyConsequenceType,
        description: String,
        triggerTurn: Int,
        severity: Int,
        relatedFactionId: String? = nil,
        relatedSlotId: String? = nil
    ) {
        self.id = UUID()
        self.type = type
        self.description = description
        self.triggerTurn = triggerTurn
        self.severity = severity
        self.relatedFactionId = relatedFactionId
        self.relatedSlotId = relatedSlotId
    }
}

enum PolicyConsequenceType: String, Codable {
    case factionBacklash
    case eliteResentment
    case popularUnrest
    case internationalPressure
    case economicDisruption
    case militaryUnrest
    case regionalTension
    case reformMovement
    case conservativeReaction
}
