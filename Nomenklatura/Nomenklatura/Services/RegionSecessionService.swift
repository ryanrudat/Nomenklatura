//
//  RegionSecessionService.swift
//  Nomenklatura
//
//  Service for managing regional stability, secession mechanics, and territorial integrity
//

import Foundation

// MARK: - Region Secession Service

@MainActor
class RegionSecessionService {

    static let shared = RegionSecessionService()

    private init() {}

    // MARK: - Turn Processing

    /// Process all regional dynamics at end of turn
    func processTurn(game: Game) {
        let nationalStability = game.stability

        for region in game.regions {
            // Update secession progress based on conditions
            region.updateSecessionProgress(nationalStability: nationalStability, currentTurn: game.turnNumber)

            // Apply governor effects (a seceded region has no secretary of ours)
            if region.status != .seceded {
                region.applyGovernorEffects()
            }

            // Check for status transitions
            updateRegionStatus(region: region, game: game)

            // Increment time in current status
            region.turnsInCurrentStatus += 1
        }

        // Check for cascade effects
        processCascadeEffects(game: game)

        // Check for game-over conditions
        checkTerritorialIntegrity(game: game)
    }

    // MARK: - Status Management

    /// Update region status based on current conditions
    private func updateRegionStatus(region: Region, game: Game) {
        let previousStatus = region.status

        // Martial law is an emergency, not a permanent state: once the
        // separatist movement is broken and the army has held the region a
        // while, it is lifted (the region re-enters normal status updates
        // next turn). It used to last forever, counting as a crisis region
        // and capping extraction for the rest of the game.
        if region.status == .martial {
            if region.secessionProgress == 0
                && region.turnsInCurrentStatus >= BalanceConfig.martialLawMinTurns {
                liftMartialLaw(from: region, game: game)
                region.turnsInCurrentStatus = 0
            }
            return
        }

        // Don't update if seceded
        guard region.status != .seceded else { return }

        // Calculate instability factors
        let instabilityScore = calculateInstabilityScore(region: region, game: game)

        // Determine appropriate status
        let newStatus: RegionStatus
        if instabilityScore >= BalanceConfig.regionRebellionInstabilityThreshold {
            newStatus = .rebellion
        } else if instabilityScore >= BalanceConfig.regionCrisisInstabilityThreshold {
            newStatus = .crisis
        } else if instabilityScore >= BalanceConfig.regionUnrestInstabilityThreshold {
            newStatus = .unrest
        } else {
            newStatus = .stable
        }

        // Status can only change one step at a time (except for dramatic events)
        if newStatus.severity > previousStatus.severity {
            region.status = RegionStatus(rawValue: RegionStatus.allCases.first {
                $0.severity == previousStatus.severity + 1
            }?.rawValue ?? newStatus.rawValue) ?? newStatus
        } else if newStatus.severity < previousStatus.severity
                    && region.turnsInCurrentStatus >= BalanceConfig.regionRecoveryMinTurns {
            // Slow recovery: one step down after conditions have held for a
            // few turns. (The old rule demanded a two-step improvement, so a
            // region in unrest could never return to stable and one in crisis
            // only recovered if conditions were fully stable — a ratchet.)
            region.status = RegionStatus(rawValue: RegionStatus.allCases.first {
                $0.severity == previousStatus.severity - 1
            }?.rawValue ?? newStatus.rawValue) ?? newStatus
        }

        // Reset counter if status changed
        if region.status != previousStatus {
            region.turnsInCurrentStatus = 0
        }
    }

    /// Calculate overall instability score for a region
    private func calculateInstabilityScore(region: Region, game: Game) -> Int {
        var score = 0

        // Base from autonomy desire
        score += region.autonomyDesire / BalanceConfig.autonomyDesireInstabilityDivisor

        // Party control (inverted - low control = high instability)
        score += (100 - region.partyControl) / BalanceConfig.controlLoyaltyInstabilityDivisor

        // Popular loyalty (inverted)
        score += (100 - region.popularLoyalty) / 3

        // Military presence stabilizes
        score -= region.militaryPresence / BalanceConfig.militaryPresenceInstabilityDivisor

        // National factors
        if game.stability < BalanceConfig.nationalCrisisStabilityThreshold {
            score += BalanceConfig.nationalCrisisInstabilityPenalty
        } else if game.stability < 50 {
            score += 10
        }

        // Cultural factors
        if region.hasDistinctCulture {
            score += 10
        }
        if region.hasDistinctLanguage {
            score += 10
        }

        // Historical grievances
        score += region.historicalGrievances.count * BalanceConfig.grievanceInstabilityWeight

        // Governor effects
        if let governor = region.governor {
            if governor.loyaltyToPlayer < 30 {
                score += 10
            }
            if governor.corruption > 70 {
                score += 5
            }
        }

        // The Ministry of Internal Affairs: a competent, clean minister's
        // militia keeps order everywhere; a corrupt one sells it.
        score += MinistryEconomy.internalAffairsInstability(in: game)

        return max(0, min(100, score))
    }

    // MARK: - Cascade Effects

    /// Process how instability in one region affects others
    private func processCascadeEffects(game: Game) {
        // Count regions in crisis or worse
        let crisisRegions = game.regions.filter { $0.status.severity >= 2 }
        let rebellingRegions = game.regions.filter { $0.status.severity >= 3 }

        // Widespread crisis affects national stability
        // NOTE: This is the sole stability penalty for 3+ crisis regions.
        // EconomyService.calculateAggregateRegionalEffects() handles only the
        // eliteLoyalty penalty and flag for the same condition, to avoid double-penalizing.
        if crisisRegions.count >= BalanceConfig.widespreadCrisisRegionCount {
            game.applyStat("stability", change: BalanceConfig.widespreadCrisisStabilityDrain)
        }

        // Multiple rebellions inspire others
        if rebellingRegions.count >= 2 {
            for region in game.regions where region.status.severity < 3 {
                if region.hasDistinctCulture || region.autonomyDesire > 50 {
                    region.autonomyDesire = min(100, region.autonomyDesire + BalanceConfig.rebellionContagionAutonomyGain)
                }
            }
        }

        // Successful secession dramatically increases risk elsewhere (one-time cascade per secession)
        let secededRegions = game.regions.filter { $0.status == .seceded }
        for seceded in secededRegions {
            let cascadeKey = "secession_cascade_\(seceded.regionId)"
            // Only apply cascade once per seceded region
            guard game.variables[cascadeKey] == nil else { continue }
            game.variables[cascadeKey] = String(game.turnNumber)

            for region in game.regions where region.canSecede && region.status != .seceded {
                // Cascade effect is proportional to cultural similarity
                let cascadeMultiplier = region.hasDistinctCulture ? BalanceConfig.distinctCultureCascadeMultiplier : 1.0
                region.secessionProgress = min(100, region.secessionProgress + Int(BalanceConfig.secessionCascadeProgressGain * cascadeMultiplier))
                region.autonomyDesire = min(100, region.autonomyDesire + Int(8.0 * cascadeMultiplier))
            }
        }
    }

    // MARK: - Interventions

    /// Send troops to stabilize a region
    func deployTroops(to region: Region, game: Game, level: DeploymentLevel) {
        switch level {
        case .minimal:
            region.militaryPresence = min(100, region.militaryPresence + 10)
            region.partyControl = min(100, region.partyControl + 5)
            region.popularLoyalty = max(0, region.popularLoyalty - 3)
            game.applyStat("treasury", change: -5)

        case .moderate:
            region.militaryPresence = min(100, region.militaryPresence + 25)
            region.partyControl = min(100, region.partyControl + 15)
            region.popularLoyalty = max(0, region.popularLoyalty - 8)
            game.applyStat("treasury", change: -15)
            game.applyStat("worldTension", change: 5)

        case .overwhelming:
            region.militaryPresence = min(100, region.militaryPresence + 50)
            region.partyControl = min(100, region.partyControl + 30)
            region.popularLoyalty = max(0, region.popularLoyalty - 20)
            // Heavy occupation suppresses autonomy expression through fear
            // Long-term resentment is modeled by the loyalty penalty
            region.autonomyDesire = max(0, region.autonomyDesire - 5)
            game.applyStat("treasury", change: -30)
            game.applyStat("worldTension", change: 15)
            game.applyStat("reputation", change: -10)
        }

        game.flags.append("deployed_troops_\(region.regionId)_\(game.turnNumber)")
    }

    /// Impose martial law on a region
    func imposeMartialLaw(on region: Region, game: Game) {
        region.imposeMartialLaw()
        game.applyStatEffects(martialLawNationalCosts(for: region))
        game.flags.append("martial_law_\(region.regionId)_\(game.turnNumber)")
    }

    /// What martial law costs the nation — also what a crisis card offering
    /// it shows. Occupying a region with its own culture draws more
    /// international reaction.
    func martialLawNationalCosts(for region: Region) -> [String: Int] {
        [
            "stability": -5,
            "worldTension": region.hasDistinctCulture ? 20 : 10,
            "internationalStanding": -15,
            "treasury": -20,
        ]
    }

    /// Lift martial law from a region
    func liftMartialLaw(from region: Region, game: Game) {
        region.liftMartialLaw()
        game.flags.append("lifted_martial_law_\(region.regionId)_\(game.turnNumber)")
    }

    /// Offer concessions to a restless region
    func offerConcessions(to region: Region, game: Game, type: ConcessionType) {
        concessionRegionShift(type).apply(to: region)
        if type == .culturalAutonomy {
            // May inspire other regions
            for other in game.regions where other.hasDistinctCulture && other.regionId != region.regionId {
                other.autonomyDesire = min(100, other.autonomyDesire + 3)
            }
        }
        game.applyStatEffects(concessionNationalEffects(type))
        game.flags.append("concession_\(type.rawValue)_\(region.regionId)_\(game.turnNumber)")
    }

    /// What a concession does to the region itself.
    func concessionRegionShift(_ type: ConcessionType) -> RegionShift {
        switch type {
        case .economicInvestment: return RegionShift(autonomyDesire: -5, popularLoyalty: 10, infrastructureQuality: 15)
        case .culturalAutonomy: return RegionShift(autonomyDesire: -10, partyControl: -5, popularLoyalty: 15)
        case .politicalRepresentation: return RegionShift(autonomyDesire: -15, partyControl: -10, popularLoyalty: 20)
        case .amnesty: return RegionShift(partyControl: -15, popularLoyalty: 25)
        case .economicExploitation: return RegionShift(autonomyDesire: 15, popularLoyalty: -20)   // harsh extraction
        }
    }

    /// What a concession costs (or yields) the nation — also what a crisis
    /// card offering it shows.
    func concessionNationalEffects(_ type: ConcessionType) -> [String: Int] {
        switch type {
        case .economicInvestment: return ["treasury": -25]
        case .culturalAutonomy: return [:]
        case .politicalRepresentation: return ["reputationLoyal": -5]   // seen as ideological deviation
        case .amnesty: return ["standing": -5]                          // seen as weakness
        case .economicExploitation: return ["treasury": 20, "internationalStanding": -5]
        }
    }

    // MARK: - Crisis Responses

    /// A regional crisis response, routed here by DynamicEventResponseService.
    /// The response acts on the region that raised the crisis: service calls
    /// (martial law, concessions) plus the region shift in
    /// BalanceConfig.regionalResponseShifts. The national side totals exactly
    /// the card's effects — whatever the service call doesn't apply itself is
    /// applied flat.
    func applyCrisisResponse(_ response: RegionalCrisisResponse, to region: Region, cardEffects: [String: Int], game: Game) {
        guard region.status != .seceded else {
            game.applyStatEffects(cardEffects)
            return
        }

        var remainder = cardEffects
        for (key, value) in serviceEffects(for: response, region: region) {
            remainder[key, default: 0] -= value
        }

        var shiftKey = response.rawValue
        switch response {
        case .martialLaw:
            imposeMartialLaw(on: region, game: game)
        case .autonomyTalks:
            offerConcessions(to: region, game: game, type: .culturalAutonomy)
        case .strikeConcede:
            offerConcessions(to: region, game: game, type: .economicInvestment)
        case .infiltrate:
            var rng = game.rng
            let roll = Int.random(in: 1...100, using: &rng)
            game.rng = rng
            if roll > infiltrationSuccessChance(for: region) {
                shiftKey = Self.infiltrationFailedKey
            }
        default:
            break
        }

        BalanceConfig.regionalResponseShifts[shiftKey]?.apply(to: region)
        game.applyStatEffects(remainder.filter { $0.value != 0 })
        game.flags.append("regional_response_\(shiftKey)_\(region.regionId)_\(game.turnNumber)")
    }

    static let infiltrationFailedKey = "infiltrateFailed"

    /// Penetrating a movement's leadership is a gamble; a region the Party
    /// still holds gives the security organs more to work with.
    func infiltrationSuccessChance(for region: Region) -> Int {
        max(10, min(90, BalanceConfig.infiltrationBaseSuccessChance + region.partyControl / 4))
    }

    /// Everything a response does to the region itself — its service call's
    /// shift plus its BalanceConfig shift — as the card prints it.
    /// `failed` selects the infiltration backfire.
    func regionShift(for response: RegionalCrisisResponse, failed: Bool = false) -> RegionShift {
        let key = failed && response == .infiltrate ? Self.infiltrationFailedKey : response.rawValue
        let table = BalanceConfig.regionalResponseShifts[key] ?? RegionShift()
        switch response {
        case .martialLaw: return RegionShift.martialLawOccupation.merged(with: table)
        case .autonomyTalks: return concessionRegionShift(.culturalAutonomy).merged(with: table)
        case .strikeConcede: return concessionRegionShift(.economicInvestment).merged(with: table)
        default: return table
        }
    }

    /// The national effects a response's service call applies by itself.
    func serviceEffects(for response: RegionalCrisisResponse, region: Region) -> [String: Int] {
        switch response {
        case .martialLaw: return martialLawNationalCosts(for: region)
        case .autonomyTalks: return concessionNationalEffects(.culturalAutonomy)
        case .strikeConcede: return concessionNationalEffects(.economicInvestment)
        default: return [:]
        }
    }

    /// Replace regional governor
    func replaceGovernor(in region: Region, game: Game, newGovernorId: String, isLoyalist: Bool) {
        var rng = game.rng
        defer { game.rng = rng }
        let loyaltyToPlayer = isLoyalist ? Int.random(in: 70...90, using: &rng) : Int.random(in: 30...60, using: &rng)
        let competence = isLoyalist ? Int.random(in: 40...70, using: &rng) : Int.random(in: 50...80, using: &rng)

        region.governor = RegionGovernor(
            characterId: newGovernorId,
            turn: game.turnNumber,
            loyaltyToPlayer: loyaltyToPlayer,
            competence: competence,
            isPlayerAppointed: true,
            using: &rng
        )

        // Loyalist appointments may anger locals
        if isLoyalist && region.hasDistinctCulture {
            region.popularLoyalty = max(0, region.popularLoyalty - 10)
            region.autonomyDesire = min(100, region.autonomyDesire + 5)
        }

        game.flags.append("governor_replaced_\(region.regionId)_\(game.turnNumber)")
    }

    // MARK: - Game Over Checks

    /// Check if territorial disintegration has triggered game over
    private func checkTerritorialIntegrity(game: Game) {
        let secededRegions = game.regions.filter { $0.status == .seceded }

        // Calculate population and economic loss
        _ = secededRegions.reduce(0) { $0 + $1.population }
        let lostEconomy = secededRegions.reduce(0) { $0 + $1.economicContribution }

        // Game over if capital falls or too much territory lost
        if secededRegions.contains(where: { $0.type == .capital }) {
            game.variables["game_over_reason"] = "capital_seceded"
            game.variables["game_over_turn"] = String(game.turnNumber)
        } else if secededRegions.count >= BalanceConfig.territorialCollapseRegions {
            game.variables["game_over_reason"] = "territorial_disintegration"
            game.variables["game_over_turn"] = String(game.turnNumber)
        } else if lostEconomy >= BalanceConfig.secessionEconomicCollapseThreshold {
            game.variables["game_over_reason"] = "economic_collapse_secession"
            game.variables["game_over_turn"] = String(game.turnNumber)
        }

        // Severe instability even without game over.
        // Apply the heavy one-time shock ONCE per new secession-count level (so each
        // additional region that secedes lands a discrete blow), then a modest,
        // survivable recurring drain — instead of re-applying the full -20/-30 every
        // turn, which previously guaranteed an unstoppable patron-purge loss in ~2 turns.
        if secededRegions.count >= 2 {
            let penalizedLevel = game.intVariable("territorial_shock_level")
            if secededRegions.count > penalizedLevel {
                // New territory just fell — discrete shock.
                game.applyStat("stability", change: BalanceConfig.newSecessionStabilityShock)
                game.applyStat("patronFavor", change: -10)
                game.applyStat("worldTension", change: 15)
                game.setIntVariable("territorial_shock_level", secededRegions.count)
            } else {
                // Ongoing fragmentation — recurring but recoverable pressure.
                game.applyStat("stability", change: BalanceConfig.ongoingFragmentationStabilityDrain)
                game.applyStat("patronFavor", change: -2)
            }
        }
    }

    // MARK: - Event Generation

    /// Generate regional events based on conditions
    /// Rate-limited: max 1 regional crisis event per turn, with per-region cooldowns
    func generateRegionalEvents(for game: Game) -> [RegionalCrisisEvent] {
        var rng = game.rng
        defer { game.rng = rng }
        var events: [RegionalCrisisEvent] = []

        for region in game.regions {
            // Skip stable regions usually
            if region.status == .stable && Int.random(in: 1...10, using: &rng) > 2 {
                continue
            }

            // Per-region cooldown: skip if this region had an event within last 3 turns
            let cooldownKey = "regional_event_cooldown_\(region.regionId)"
            let lastEventTurn = game.intVariable(cooldownKey)
            if lastEventTurn > 0 && (game.turnNumber - lastEventTurn) < BalanceConfig.regionalEventCooldownTurns {
                continue
            }

            // Determine if event should occur
            let eventChance = calculateEventChance(region: region, game: game)
            guard Int.random(in: 1...100, using: &rng) <= eventChance else { continue }

            // Generate appropriate event type
            if let event = generateEvent(for: region, game: game, using: &rng) {
                events.append(event)
                game.setIntVariable(cooldownKey, game.turnNumber)
            }
        }

        // Cap at 1 regional event per turn to prevent overwhelming the player
        if events.count > 1 {
            // Keep the most severe event
            events.sort { severity($0) > severity($1) }
            return Array(events.prefix(1))
        }

        return events
    }

    private func severity(_ event: RegionalCrisisEvent) -> Int {
        switch event.eventType {
        case .secessionMovement, .borderIncident, .militaryMutiny: return 5
        case .ethnicTension, .sabotage: return 4
        case .demonstration, .laborStrike: return 3
        default: return 2
        }
    }

    private func calculateEventChance(region: Region, game: Game) -> Int {
        var chance = 5 // Reduced base chance (was 10)

        // Status-based — reduced from original values
        switch region.status {
        case .stable: chance += 2
        case .unrest: chance += 10
        case .crisis: chance += 20
        case .rebellion: chance += 35
        case .seceding: chance += 30
        case .seceded: chance = 0
        case .martial: chance += 8
        }

        // Instability factors — halved
        chance += (100 - region.partyControl) / 10
        chance += region.autonomyDesire / 10

        // National crisis increases regional events — reduced
        if game.stability < 30 {
            chance += 10
        }

        return min(BalanceConfig.regionalEventChanceCap, chance)
    }

    private func generateEvent(for region: Region, game: Game, using rng: inout SeededRNG) -> RegionalCrisisEvent? {
        // Weight event types based on region characteristics
        var weights: [RegionEventType: Int] = [:]

        // Industrial regions more prone to strikes
        if region.type == .industrial {
            weights[.laborStrike] = 30
            weights[.sabotage] = 20
            weights[.infrastructureFailure] = 15
        }

        // Autonomous/distinct culture regions prone to ethnic tension
        if region.hasDistinctCulture {
            weights[.ethnicTension] = 25
            weights[.religiousRevival] = 20
            weights[.secessionMovement] = region.autonomyDesire / 3
        }

        // Border regions
        if region.type == .border {
            weights[.borderIncident] = 30
            weights[.smugglingRing] = 20
        }

        // Universal possibilities
        weights[.partyCorruption] = 15
        weights[.demonstration] = region.status.severity >= 2 ? 25 : 10
        weights[.militaryMutiny] = region.militaryPresence > 60 && region.popularLoyalty < 40 ? 10 : 2

        // Select event type based on weights
        let totalWeight = weights.values.reduce(0, +)
        guard totalWeight > 0 else { return nil }

        var roll = Int.random(in: 1...totalWeight, using: &rng)
        var selectedType: RegionEventType = .demonstration

        for type in RegionEventType.allCases {
            guard let weight = weights[type] else { continue }
            roll -= weight
            if roll <= 0 {
                selectedType = type
                break
            }
        }

        return RegionalCrisisEvent(
            id: UUID().uuidString,
            regionId: region.regionId,
            eventType: selectedType,
            severity: selectedType.severity,
            turn: game.turnNumber
        )
    }

    // MARK: - Information

    /// Get regions at risk of secession
    func regionsAtRisk(game: Game) -> [Region] {
        game.regions
            .filter { $0.canSecede && $0.secessionProgress > 25 }
            .sorted { $0.secessionProgress > $1.secessionProgress }
    }

    /// Get overall territorial stability assessment
    func territorialStabilityAssessment(game: Game) -> TerritorialAssessment {
        let totalRegions = game.regions.count
        let stableRegions = game.regions.filter { $0.status == .stable }.count
        let crisisRegions = game.regions.filter { $0.status.severity >= 2 }.count
        _ = game.regions.filter { $0.status == .seceding || $0.status == .seceded }.count

        let avgLoyalty = game.regions.reduce(0) { $0 + $1.popularLoyalty } / max(1, totalRegions)
        let avgPartyControl = game.regions.reduce(0) { $0 + $1.partyControl } / max(1, totalRegions)

        return TerritorialAssessment(
            overallStability: calculateOverallTerritorialStability(game: game),
            stableRegionCount: stableRegions,
            crisisRegionCount: crisisRegions,
            secessionRiskCount: regionsAtRisk(game: game).count,
            averageLoyalty: avgLoyalty,
            averagePartyControl: avgPartyControl,
            mostAtRisk: regionsAtRisk(game: game).first,
            recommendations: generateRecommendations(game: game)
        )
    }

    private func calculateOverallTerritorialStability(game: Game) -> Int {
        guard !game.regions.isEmpty else { return 100 }

        let stabilityScores = game.regions.map { $0.stabilityScore }
        let avgStability = stabilityScores.reduce(0, +) / game.regions.count

        // Penalty for regions in crisis
        let crisisPenalty = game.regions.filter { $0.status.severity >= 2 }.count * 5
        let secessionPenalty = game.regions.filter { $0.status == .seceding }.count * 15

        return max(0, min(100, avgStability - crisisPenalty - secessionPenalty))
    }

    private func generateRecommendations(game: Game) -> [String] {
        var recommendations: [String] = []

        for region in game.regions {
            if region.status == .rebellion {
                recommendations.append("URGENT: \(region.name) is in open rebellion. Decisive action required.")
            } else if region.status == .crisis && region.secessionProgress > 50 {
                recommendations.append("WARNING: \(region.name) approaching secession threshold. Consider intervention.")
            } else if region.partyControl < 40 {
                recommendations.append("Strengthen Party presence in \(region.name) - control dangerously low.")
            } else if region.popularLoyalty < 30 && region.hasDistinctCulture {
                recommendations.append("Consider concessions to \(region.name) - loyalty critically low.")
            }
        }

        if recommendations.isEmpty {
            recommendations.append("Territorial integrity stable. Continue monitoring.")
        }

        return recommendations
    }
}

// MARK: - Supporting Types

enum DeploymentLevel: String, Codable, CaseIterable {
    case minimal        // Show of force
    case moderate       // Serious reinforcement
    case overwhelming   // Full military occupation

    var displayName: String {
        switch self {
        case .minimal: return "Show of Force"
        case .moderate: return "Reinforcement"
        case .overwhelming: return "Military Occupation"
        }
    }
}

enum ConcessionType: String, Codable, CaseIterable {
    case economicInvestment         // Build infrastructure, create jobs
    case culturalAutonomy           // Allow local language, customs
    case politicalRepresentation    // More local voices in government
    case amnesty                    // Forgive past "crimes"
    case economicExploitation       // Opposite - extract more from region

    var displayName: String {
        switch self {
        case .economicInvestment: return "Economic Investment"
        case .culturalAutonomy: return "Cultural Autonomy"
        case .politicalRepresentation: return "Political Representation"
        case .amnesty: return "General Amnesty"
        case .economicExploitation: return "Increased Extraction"
        }
    }
}

/// A response to a regional crisis card. The raw value travels in the
/// response id (EventResponseRoute.regional) and keys
/// BalanceConfig.regionalResponseShifts.
enum RegionalCrisisResponse: String, CaseIterable {
    // Labor strike
    case strikeTalks, strikeSuppress, strikeConcede
    // Demonstration
    case disperse, dialogue, wait
    // Secession movement
    case martialLaw, autonomyTalks, infiltrate
    // Everything else
    case investigate, crackdown, contain
}

struct RegionalCrisisEvent: Identifiable, Codable {
    var id: String
    var regionId: String
    var eventType: RegionEventType
    var severity: Int
    var turn: Int
    var resolved: Bool = false
    var resolutionMethod: String?

    var headline: String {
        "\(eventType.displayName) in Region"
    }
}

struct TerritorialAssessment {
    var overallStability: Int
    var stableRegionCount: Int
    var crisisRegionCount: Int
    var secessionRiskCount: Int
    var averageLoyalty: Int
    var averagePartyControl: Int
    var mostAtRisk: Region?
    var recommendations: [String]

    var statusDescription: String {
        if overallStability >= 80 {
            return "Excellent - Union is strong"
        } else if overallStability >= 60 {
            return "Good - Minor concerns in some regions"
        } else if overallStability >= 40 {
            return "Concerning - Multiple regions require attention"
        } else if overallStability >= 20 {
            return "Critical - Territorial integrity at serious risk"
        } else {
            return "Catastrophic - Union is disintegrating"
        }
    }
}

// MARK: - DynamicEvent Integration

extension RegionSecessionService {

    /// Convert a regional crisis to a DynamicEvent for presentation
    func createDynamicEvent(from crisis: RegionalCrisisEvent, region: Region, currentTurn: Int) -> DynamicEvent {
        let responses = generateEventResponses(for: crisis, region: region)

        // Determine priority based on severity
        let eventPriority: EventPriority
        switch crisis.severity {
        case 0...2: eventPriority = .normal
        case 3: eventPriority = .elevated
        case 4: eventPriority = .urgent
        default: eventPriority = .critical
        }

        return DynamicEvent(
            eventType: .urgentInterruption,
            priority: eventPriority,
            title: "\(crisis.eventType.displayName): \(region.name)",
            briefText: generateEventSummary(crisis: crisis, region: region),
            turnGenerated: currentTurn,
            expiresOnTurn: crisis.severity >= 4 ? currentTurn + 1 : currentTurn + 2,
            isUrgent: crisis.severity >= 4,
            responseOptions: responses,
            iconName: RegionType(rawValue: region.regionType)?.iconName ?? "map.fill"
        )
    }

    private func generateEventSummary(crisis: RegionalCrisisEvent, region: Region) -> String {
        switch crisis.eventType {
        case .laborStrike:
            return "Workers in \(region.name) have stopped production, demanding better conditions. Factories stand idle as the strike spreads."

        case .ethnicTension:
            return "Ethnic clashes have erupted in \(region.name). The local population and settlers are at odds, with violence threatening to spiral."

        case .religiousRevival:
            return "Underground religious meetings in \(region.name) have grown into a mass movement. The faithful gather in defiance of official atheism."

        case .demonstration:
            return "Crowds have gathered in the streets of \(region.name), demanding change. The militia awaits orders."

        case .secessionMovement:
            return "Independence activists in \(region.name) have declared their intention to leave the union. This is no longer underground—it is open defiance."

        case .borderIncident:
            return "Armed clashes on the \(region.name) border have left casualties on both sides. Tensions with our neighbors are at a breaking point."

        case .militaryMutiny:
            return "Troops stationed in \(region.name) have refused orders. Their commanders report loss of control over key units."

        case .partyCorruption:
            return "Reports from \(region.name) reveal systematic corruption among local Party officials. Public trust in the Party is collapsing."

        case .infrastructureFailure:
            return "A major industrial accident in \(region.name) has caused widespread damage. Casualties are mounting and production has halted."

        case .sabotage:
            return "Key facilities in \(region.name) have been sabotaged. Counter-revolutionary elements are suspected."

        case .naturalDisaster:
            return "Natural disaster has struck \(region.name). Emergency response is required immediately."

        case .smugglingRing:
            return "A major smuggling operation has been uncovered in \(region.name), undermining state control of the economy."
        }
    }

    private func generateEventResponses(for crisis: RegionalCrisisEvent, region: Region) -> [EventResponse] {
        switch crisis.eventType {
        case .laborStrike:
            return [
                response(.strikeTalks, crisis: crisis, region: region,
                         text: "Negotiate with strike leaders", shortText: "Negotiate",
                         effects: ["treasury": -10, "stability": -5], riskLevel: .medium),
                response(.strikeSuppress, crisis: crisis, region: region,
                         text: "Send security forces to end the strike", shortText: "Suppress",
                         effects: ["stability": -5, "standing": -5], riskLevel: .high),
                response(.strikeConcede, crisis: crisis, region: region,
                         text: "Meet worker demands", shortText: "Concede",
                         effects: ["standing": -5], riskLevel: .low)
            ]

        case .demonstration:
            return [
                response(.disperse, crisis: crisis, region: region,
                         text: "Order militia to disperse the crowds", shortText: "Disperse",
                         effects: ["stability": -8, "internationalStanding": -5], riskLevel: .high),
                response(.dialogue, crisis: crisis, region: region,
                         text: "Send Party representatives to dialogue", shortText: "Dialogue",
                         effects: ["standing": -3], riskLevel: .medium),
                response(.wait, crisis: crisis, region: region,
                         text: "Wait and observe", shortText: "Wait",
                         effects: ["patronFavor": -5], riskLevel: .low)
            ]

        case .secessionMovement:
            return [
                response(.martialLaw, crisis: crisis, region: region,
                         text: "Declare martial law immediately", shortText: "Martial Law",
                         effects: [:], riskLevel: .high),
                response(.autonomyTalks, crisis: crisis, region: region,
                         text: "Open negotiations on autonomy", shortText: "Negotiate",
                         effects: ["eliteLoyalty": -10, "standing": -10], riskLevel: .medium),
                response(.infiltrate, crisis: crisis, region: region,
                         text: "Infiltrate and arrest leadership", shortText: "Infiltrate",
                         effects: ["patronFavor": 5, "stability": -5], riskLevel: .high)
            ]

        default:
            return [
                response(.investigate, crisis: crisis, region: region,
                         text: "Order full investigation", shortText: "Investigate",
                         effects: ["treasury": -5], riskLevel: .low),
                response(.crackdown, crisis: crisis, region: region,
                         text: "Launch security crackdown", shortText: "Crackdown",
                         effects: ["stability": -5, "patronFavor": 3], riskLevel: .high),
                response(.contain, crisis: crisis, region: region,
                         text: "Contain and manage quietly", shortText: "Contain",
                         effects: ["standing": -3], riskLevel: .medium)
            ]
        }
    }

    /// One regional response card. Its id routes it back to this region
    /// (DynamicEventResponseService); its effects are the full national
    /// cost — the response's own plus whatever its service call applies.
    private func response(
        _ kind: RegionalCrisisResponse,
        crisis: RegionalCrisisEvent,
        region: Region,
        text: String,
        shortText: String,
        effects: [String: Int],
        riskLevel: EventResponse.RiskLevel
    ) -> EventResponse {
        EventResponse(
            id: EventResponseRoute.regional(action: kind.rawValue, regionId: region.regionId)
                .responseId(suffix: crisis.id),
            text: text,
            shortText: shortText,
            effects: effects.merging(serviceEffects(for: kind, region: region)) { $0 + $1 },
            riskLevel: riskLevel,
            followUpHint: regionHint(for: kind, region: region)
        )
    }

    /// The card's statement of what the response does to the region — the
    /// same numbers applyCrisisResponse applies.
    func regionHint(for kind: RegionalCrisisResponse, region: Region) -> String {
        switch kind {
        case .infiltrate:
            let chance = infiltrationSuccessChance(for: region)
            return "\(region.name), \(chance)% chance: \(regionShift(for: kind).summary). "
                + "If it fails: \(regionShift(for: kind, failed: true).summary)."
        case .autonomyTalks:
            return "\(region.name): \(regionShift(for: kind).summary). Other autonomous regions: autonomy +3."
        default:
            return "\(region.name): \(regionShift(for: kind).summary)."
        }
    }
}
