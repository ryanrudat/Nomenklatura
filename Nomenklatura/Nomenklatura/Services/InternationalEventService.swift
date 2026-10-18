//
//  InternationalEventService.swift
//  Nomenklatura
//
//  Service for managing international relations, diplomatic events, and world crises
//

import Foundation

// MARK: - International Event Service

@MainActor
class InternationalEventService {

    static let shared = InternationalEventService()

    private init() {}

    // MARK: - Turn Processing

    /// Process all international dynamics at end of turn
    func processTurn(game: Game) {
        // Update relationship dynamics
        processRelationshipChanges(game: game)

        // Process treaty effects
        processTreatyEffects(game: game)

        // Trade: the one per-turn trade model (ledger, hostility gate, income).
        // Runs before the economy step, so a suspended agreement's commodity
        // flows stop this very turn.
        TradeService.shared.processTurn(game: game)

        // Check for triggered events
        processTriggeredEvents(game: game)

        // Update world tension
        updateWorldTension(game: game)

        // Process espionage activities
        processEspionage(game: game)
    }

    // MARK: - Relationship Management

    /// Natural relationship drift — the one drift pass. (WorldSimulationService
    /// used to run a second, stronger one every turn, so bloc pull acted twice
    /// and capitalist powers slid to -80.) Bloc pull toward a resting band and
    /// trade ties; each country's diplomatic tension eases while we look
    /// steady. Deterministic: world events supply the variety.
    func processRelationshipChanges(game: Game) {
        for country in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) {
            var change = 0

            // Bloc alignment naturally affects relations
            switch country.politicalBloc {
            case .socialist:
                // Socialist allies drift toward friendship
                if country.relationshipScore < 60 {
                    change += 1
                }
            case .capitalist:
                // Capitalist bloc drifts toward hostility
                if country.relationshipScore > -40 {
                    change -= 1
                }
            case .nonAligned:
                // Non-aligned drift toward neutral
                if country.relationshipScore > 20 {
                    change -= 1
                } else if country.relationshipScore < -20 {
                    change += 1
                }
            case .rival:
                // Rivals drift toward hostility
                if country.relationshipScore > -20 {
                    change -= 1
                }
            }

            // Trade ties: heavy commerce warms a relationship; a capitalist
            // power we barely trade with has nothing to lose by cooling.
            if country.tradeVolume > BalanceConfig.tradeTiesWarmingVolume
                && country.relationshipScore < BalanceConfig.tradeTiesWarmingCeiling {
                change += 1
            } else if country.politicalBloc == .capitalist
                        && country.tradeVolume < BalanceConfig.tradeTiesColdVolume
                        && country.relationshipScore > BalanceConfig.tradeTiesColdFloor {
                change -= 1
            }

            // National stability affects bloc relations
            if game.stability < BalanceConfig.weaknessStabilityThreshold {
                // Weakness attracts predators, worries allies
                if country.politicalBloc == .capitalist || country.politicalBloc == .rival {
                    country.diplomaticTension = min(100, country.diplomaticTension + 2)
                } else if country.politicalBloc == .socialist {
                    change -= 2 // Allies worry about our stability
                }
            } else if country.diplomaticTension > BalanceConfig.diplomaticTensionRestingLevel {
                // Crises fade when the regime looks steady: without this,
                // hostility only ever accumulated (the polarization treadmill)
                // and every long game ended in a nuclear exchange.
                country.diplomaticTension = max(
                    BalanceConfig.diplomaticTensionRestingLevel,
                    country.diplomaticTension - BalanceConfig.diplomaticTensionDecayPerTurn
                )
            }

            // Apply change
            if change != 0 {
                country.modifyRelationship(by: change)
            }
        }
    }

    /// Process active treaty effects
    private func processTreatyEffects(game: Game) {
        for country in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) {
            for treaty in country.treaties {
                switch treaty.type {
                case .tradeAgreement:
                    // Trade income runs through the treaty's ledger agreement
                    // (TradeService), behind the hostility gate.
                    break

                case .aidPackage:
                    if country.politicalBloc == .socialist {
                        game.applyStat("treasury", change: -5)
                        country.modifyRelationship(by: 1)
                    }

                case .mutualDefense:
                    // Keeps tension with enemies higher
                    if country.politicalBloc == .socialist {
                        for enemy in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) where enemy.politicalBloc == .capitalist {
                            enemy.diplomaticTension = min(100, enemy.diplomaticTension + 1)
                        }
                    }

                case .culturalExchange:
                    country.modifyRelationship(by: 1)

                case .espionageAgreement:
                    country.ourIntelligenceAssets = min(100, country.ourIntelligenceAssets + 1)

                default:
                    break
                }

                // Check for treaty expiration
                if let expiration = treaty.expirationTurn, expiration <= game.turnNumber {
                    country.removeTreaty(id: treaty.id)
                    game.flags.append("treaty_expired_\(country.countryId)_\(treaty.type.rawValue)")
                }
            }
        }
    }

    /// Check for and process triggered international events
    private func processTriggeredEvents(game: Game) {
        // Check for proxy war opportunities
        checkProxyWarOpportunities(game: game)

        // Check for diplomatic crises
        checkDiplomaticCrises(game: game)

        // Check for alliance strains
        checkAllianceStrains(game: game)
    }

    // MARK: - World Tension

    /// Update global tension levels
    private func updateWorldTension(game: Game) {
        var tensionChange = 0

        // Count hostile relationships
        let hostileCountries = game.foreignCountries.filter { $0.diplomaticTension > BalanceConfig.hostileTensionThreshold }
        tensionChange += hostileCountries.count

        // Nuclear tensions
        let nuclearTensions = game.foreignCountries.filter { $0.hasNuclearWeapons && $0.diplomaticTension > 70 }
        tensionChange += nuclearTensions.count * BalanceConfig.nuclearTensionMultiplier

        // Stability affects tension
        if game.stability < BalanceConfig.tensionWeaknessStabilityThreshold {
            tensionChange += BalanceConfig.weaknessTensionPenalty // Our weakness emboldens enemies
        }

        // Apply change (capped)
        if tensionChange > 0 {
            game.applyStat("worldTension", change: tensionChange / BalanceConfig.worldTensionDampingDivisor)
        }

        // Natural de-escalation when nothing dramatic happening — down to the
        // Resting floor; below it only deliberate diplomacy lowers tension.
        if hostileCountries.count < BalanceConfig.deescalationHostileMax
            && game.stability > BalanceConfig.deescalationStabilityFloor
            && game.worldTension > BalanceConfig.worldTensionNaturalFloor {
            game.applyStat("worldTension", change: -1)
        }
    }

    // MARK: - Espionage

    /// Process espionage activities
    private func processEspionage(game: Game) {
        var rng = game.rng
        defer { game.rng = rng }
        for country in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) {
            // Their spying on us
            if country.espionageActivity > 50 {
                let discoveryRoll = Int.random(in: 1...100, using: &rng)
                if discoveryRoll <= country.espionageActivity / BalanceConfig.enemyEspionageDiscoveryDivisor {
                    // They discovered something
                    let effect = processEspionageDiscovery(country: country, game: game, using: &rng)
                    if effect {
                        game.flags.append("espionage_incident_\(country.countryId)_\(game.turnNumber)")
                    }
                }
            }

            // Our spying on them
            if country.ourIntelligenceAssets > 30 {
                let counterIntelRoll = Int.random(in: 1...100, using: &rng)
                if counterIntelRoll <= country.espionageActivity / BalanceConfig.counterIntelCompromiseDivisor {
                    // Our agents discovered/compromised
                    country.ourIntelligenceAssets = max(0, country.ourIntelligenceAssets - BalanceConfig.agentCompromiseAssetLoss)
                    country.modifyRelationship(by: -5)
                    game.flags.append("agents_compromised_\(country.countryId)_\(game.turnNumber)")
                }
            }
        }
    }

    private func processEspionageDiscovery(country: ForeignCountry, game: Game, using rng: inout SeededRNG) -> Bool {
        // Random type of intelligence loss
        let discoveryType = Int.random(in: 1...4, using: &rng)
        switch discoveryType {
        case 1:
            // Military secrets
            game.applyStat("militaryReadiness", change: -3)
            return true
        case 2:
            // Economic information
            game.applyStat("treasury", change: -5)
            return true
        case 3:
            // Political intelligence
            game.applyStat("reputation", change: -3)
            return true
        default:
            return false
        }
    }

    // MARK: - Event Triggers

    /// Minimum turns between consecutive proxy-war opportunity flags for the
    /// same country. Without this, a non-aligned country with diplomaticTension
    /// > 50 could repeatedly overwrite its flag on consecutive turns when the
    /// 5% RNG roll lands, blurring the "fresh opportunity" signal.
    private static let proxyOpportunityCooldownTurns: Int = 6

    /// Minimum turns between diplomatic crises for the same country. At
    /// tension=100 the crisis roll is 25% per turn — without a cooldown
    /// you can chain "diplomatic crisis with Zimograd" three turns in a row,
    /// which feels like broken AI rather than escalating tension.
    private static let diplomaticCrisisCooldownTurns: Int = 4

    private func checkProxyWarOpportunities(game: Game) {
        var rng = game.rng
        defer { game.rng = rng }
        for country in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) {
            guard country.politicalBloc == .nonAligned, country.diplomaticTension > 50 else { continue }
            let flagKey = "proxy_opportunity_\(country.countryId)"
            if let lastFlag = game.variables[flagKey],
               let lastTurn = Int(lastFlag),
               game.turnNumber - lastTurn < Self.proxyOpportunityCooldownTurns {
                continue
            }
            if Int.random(in: 1...BalanceConfig.proxyWarOpportunityDieSize, using: &rng) == 1 {
                game.variables[flagKey] = String(game.turnNumber)
            }
        }
    }

    private func checkDiplomaticCrises(game: Game) {
        var rng = game.rng
        defer { game.rng = rng }
        for country in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) {
            if country.diplomaticTension > 80 {
                let flagKey = "diplomatic_crisis_\(country.countryId)"
                let onCooldown: Bool = {
                    guard let lastFlag = game.variables[flagKey],
                          let lastTurn = Int(lastFlag) else { return false }
                    return game.turnNumber - lastTurn < Self.diplomaticCrisisCooldownTurns
                }()

                if !onCooldown {
                    let crisisRoll = Int.random(in: 1...100, using: &rng)
                    if crisisRoll <= country.diplomaticTension / BalanceConfig.diplomaticCrisisChanceDivisor {
                        game.variables[flagKey] = String(game.turnNumber)
                        game.applyStat("worldTension", change: 10)
                    }
                }
            }

            if let borderingRegionId = country.borderingRegionId {
                if country.diplomaticTension > 60 {
                    if let region = game.regions.first(where: { $0.regionId == borderingRegionId }) {
                        region.militaryPresence = min(100, region.militaryPresence + 5)
                    }
                }
            }
        }
    }

    private func checkAllianceStrains(game: Game) {
        // Check socialist bloc for strains
        let socialistAllies = game.foreignCountries.filter { $0.politicalBloc == .socialist }
        for ally in socialistAllies {
            let strainKey = "alliance_strain_\(ally.countryId)"
            if ally.relationshipScore < 40 {
                // Alliance strain warning
                game.variables[strainKey] = String(game.turnNumber)
            } else if ally.relationshipScore >= 50 {
                // Clear strain flag when relationship has recovered
                game.variables.removeValue(forKey: strainKey)
            }
        }
    }

    // MARK: - Diplomatic Actions

    /// Execute a diplomatic action against a country
    func executeDiplomaticAction(_ action: DiplomaticActionType, target: ForeignCountry, game: Game) -> DiplomaticActionResult {
        var rng = game.rng
        defer { game.rng = rng }

        var result = DiplomaticActionResult(
            success: true,
            actionType: action,
            targetCountry: target.countryId,
            turn: game.turnNumber
        )

        switch action {
        case .sendAid:
            game.applyStat("treasury", change: BalanceConfig.sendAidTreasuryCost)
            target.modifyRelationship(by: action.relationshipEffect)
            result.narrativeOutcome = "Aid package delivered to \(target.name). Relations improve."

        case .culturalExchange:
            game.applyStat("treasury", change: -5)
            target.modifyRelationship(by: action.relationshipEffect)
            result.narrativeOutcome = "Cultural delegation exchanges strengthen ties with \(target.name)."

        case .tradeNegotiation:
            let successRoll = Int.random(in: 1...100, using: &rng)
            if successRoll <= BalanceConfig.tradeNegotiationBaseChance + target.relationshipScore / BalanceConfig.tradeNegotiationRelationshipDivisor {
                target.tradeVolume = min(100, target.tradeVolume + 10)
                target.modifyRelationship(by: action.relationshipEffect)
                result.narrativeOutcome = "Trade negotiations with \(target.name) succeed."
            } else {
                result.success = false
                result.narrativeOutcome = "Trade negotiations with \(target.name) fail to reach agreement."
            }

        case .militaryCooperation:
            if target.politicalBloc == .socialist || target.relationshipScore > 20 {
                target.modifyRelationship(by: action.relationshipEffect)
                target.militaryStrength = min(100, target.militaryStrength + 5)
                // Enemies react
                for enemy in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) where enemy.politicalBloc == .capitalist {
                    enemy.diplomaticTension = min(100, enemy.diplomaticTension + 3)
                }
                result.narrativeOutcome = "Military cooperation agreement with \(target.name) concluded."
            } else {
                result.success = false
                result.narrativeOutcome = "\(target.name) declines military cooperation."
            }

        case .economicSanctions:
            target.tradeVolume = max(0, target.tradeVolume - 20)
            target.modifyRelationship(by: action.relationshipEffect)
            target.diplomaticTension = min(100, target.diplomaticTension + 15)
            game.applyStat("worldTension", change: 5)
            result.narrativeOutcome = "Economic sanctions imposed on \(target.name)."

        case .diplomaticProtest:
            target.modifyRelationship(by: action.relationshipEffect)
            result.narrativeOutcome = "Formal diplomatic protest delivered to \(target.name)."

        case .recallAmbassador:
            target.modifyRelationship(by: action.relationshipEffect)
            target.diplomaticTension = min(100, target.diplomaticTension + 10)
            game.applyStat("worldTension", change: 3)
            result.narrativeOutcome = "Ambassador recalled from \(target.name). Relations deteriorate sharply."

        case .militaryThreat:
            target.modifyRelationship(by: action.relationshipEffect)
            target.diplomaticTension = min(100, target.diplomaticTension + BalanceConfig.militaryThreatTensionIncrease)
            game.applyStat("worldTension", change: 10)
            // Risk of escalation
            if target.hasNuclearWeapons {
                game.applyStat("worldTension", change: 15)
            }
            result.narrativeOutcome = "Military threats issued against \(target.name). Tension rises dangerously."

        case .plantAssets:
            let successRoll = Int.random(in: 1...100, using: &rng)
            let counterIntel = target.espionageActivity
            if successRoll > counterIntel / 2 {
                target.ourIntelligenceAssets = min(100, target.ourIntelligenceAssets + 15)
                result.narrativeOutcome = "Intelligence assets successfully planted in \(target.name)."
            } else {
                result.success = false
                result.discovered = true
                target.modifyRelationship(by: -20)
                target.diplomaticTension = min(100, target.diplomaticTension + 15)
                game.applyStat("reputation", change: -10)
                result.narrativeOutcome = "Intelligence operation in \(target.name) discovered. Diplomatic incident."
            }

        case .supportDissidents:
            let successRoll = Int.random(in: 1...100, using: &rng)
            if successRoll > 40 {
                // Internal pressure on target
                game.variables["dissidents_supported_\(target.countryId)"] = String(game.turnNumber)
                result.narrativeOutcome = "Dissident groups in \(target.name) receive covert support."
            } else {
                result.success = false
                result.discovered = true
                target.modifyRelationship(by: action.relationshipEffect)
                target.diplomaticTension = min(100, target.diplomaticTension + 20)
                game.applyStat("reputation", change: -15)
                game.applyStat("worldTension", change: 5)
                result.narrativeOutcome = "Our support for dissidents in \(target.name) is exposed publicly."
            }

        case .propaganda:
            let effectiveness = Int.random(in: 1...100, using: &rng)
            if effectiveness > 50 {
                target.modifyRelationship(by: -5)
                result.narrativeOutcome = "Propaganda campaign targeting \(target.name) shows some effect."
            } else {
                result.narrativeOutcome = "Propaganda campaign targeting \(target.name) has limited impact."
            }

        case .sabotage:
            let successRoll = Int.random(in: 1...100, using: &rng)
            if successRoll > 60 {
                target.economicPower = max(0, target.economicPower - 5)
                if target.hasOurMilitaryBases {
                    // Can't sabotage allies easily
                    result.success = false
                    result.narrativeOutcome = "Sabotage operation against \(target.name) aborted—too many friendly forces present."
                } else {
                    result.narrativeOutcome = "Sabotage operation damages infrastructure in \(target.name)."
                }
            } else {
                result.success = false
                result.discovered = true
                target.modifyRelationship(by: action.relationshipEffect)
                target.diplomaticTension = min(100, target.diplomaticTension + 30)
                game.applyStat("worldTension", change: 10)
                game.applyStat("reputation", change: BalanceConfig.sabotageExposureReputationPenalty)
                result.narrativeOutcome = "Sabotage operation in \(target.name) catastrophically exposed. International incident."
            }
        }

        // Record the action
        game.flags.append("diplomatic_action_\(action.rawValue)_\(target.countryId)_\(game.turnNumber)")
        game.updatedAt = Date()

        return result
    }

    // MARK: - Treaty Management

    /// Propose a treaty to a foreign country
    func proposeTreaty(_ type: TreatyType, to country: ForeignCountry, game: Game, terms: String = "") -> TreatyProposalResult {
        var rng = game.rng
        defer { game.rng = rng }
        var result = TreatyProposalResult(accepted: false, treatyType: type, countryId: country.countryId)

        // Calculate acceptance chance
        var acceptanceChance = BalanceConfig.treatyBaseAcceptanceChance

        // Relationship affects acceptance
        acceptanceChance += country.relationshipScore / 2

        // Bloc affects willingness
        switch country.politicalBloc {
        case .socialist:
            acceptanceChance += 30 // Allies more willing
        case .capitalist:
            acceptanceChance -= 40 // Enemies unlikely
        case .nonAligned:
            acceptanceChance += 10 // Open to offers
        case .rival:
            acceptanceChance -= 20 // Rivals suspicious
        }

        // Treaty type affects acceptance
        switch type {
        case .mutualDefense:
            if country.politicalBloc != .socialist {
                acceptanceChance -= 30 // Only allies accept defense pacts
            }
        case .tradeAgreement:
            acceptanceChance += 15 // Everyone likes trade
        case .aidPackage:
            if country.economicPower < 40 {
                acceptanceChance += 20 // Poor countries want aid
            }
        case .culturalExchange:
            acceptanceChance += 10 // Low stakes
        case .nonAggression:
            if country.diplomaticTension > 50 {
                acceptanceChance += 15 // Tense situations want peace
            }
        case .nuclearSharing:
            if !country.hasNuclearWeapons && country.politicalBloc == .socialist {
                acceptanceChance += 10
            } else {
                acceptanceChance = 5 // Very unlikely otherwise
            }
        case .espionageAgreement:
            if country.politicalBloc == .socialist {
                acceptanceChance += 20
            } else {
                acceptanceChance = 10
            }
        }

        // Roll for acceptance
        let roll = Int.random(in: 1...100, using: &rng)
        if roll <= acceptanceChance {
            result.accepted = true

            // Create the treaty
            let treaty = ActiveTreaty(
                type: type,
                signedTurn: game.turnNumber,
                expirationTurn: type == .mutualDefense ? nil : game.turnNumber + BalanceConfig.treatyDurationTurns, // 10 years
                terms: terms.isEmpty ? type.displayName : terms,
                isSecret: type == .espionageAgreement || type == .nuclearSharing
            )
            country.addTreaty(treaty)

            // Relationship improvement
            country.modifyRelationship(by: 10)

            result.narrativeOutcome = "\(country.name) accepts the \(type.displayName)."

            // Other effects
            switch type {
            case .mutualDefense:
                game.applyStat("militaryReadiness", change: 5)
            case .tradeAgreement:
                TradeService.shared.treatySigned(treaty, with: country, game: game)
            case .aidPackage:
                game.applyStat("treasury", change: -30) // Initial cost
            default:
                break
            }
        } else {
            result.narrativeOutcome = "\(country.name) declines the proposed \(type.displayName)."
            country.modifyRelationship(by: -3) // Slight insult from rejection
        }

        game.flags.append("treaty_proposal_\(type.rawValue)_\(country.countryId)_\(result.accepted ? "accepted" : "rejected")_\(game.turnNumber)")

        return result
    }

    /// Terminate an existing treaty
    func terminateTreaty(id: String, with country: ForeignCountry, game: Game) {
        guard let treaty = country.treaties.first(where: { $0.id == id }) else { return }

        country.removeTreaty(id: id)

        // Relationship damage
        country.modifyRelationship(by: -15)

        // Specific effects
        switch treaty.type {
        case .mutualDefense:
            country.modifyRelationship(by: -20) // Breaking defense pact is serious
            game.applyStat("reputation", change: -10)
        case .tradeAgreement:
            country.tradeVolume = max(0, country.tradeVolume - 15)
        case .aidPackage:
            country.modifyRelationship(by: -10)
        default:
            break
        }

        game.flags.append("treaty_terminated_\(treaty.type.rawValue)_\(country.countryId)_\(game.turnNumber)")
    }

    // MARK: - Crisis Generation

    /// Generate international crisis events for the turn
    func generateInternationalEvents(for game: Game) -> [InternationalCrisisEvent] {
        var rng = game.rng
        defer { game.rng = rng }
        var events: [InternationalCrisisEvent] = []

        for country in game.foreignCountries.sorted(by: { $0.countryId < $1.countryId }) {
            // Check if crisis conditions exist
            if country.diplomaticTension > 70 {
                var crisisChance = country.diplomaticTension / BalanceConfig.crisisEventChanceDivisor
                // A ready army deters a neighbor (10.5.1 fix 8): 1.0 at
                // readiness 50, 0.85 at 80. Only across a shared border.
                if country.borderingRegionId != nil {
                    let deterrence = BalanceConfig.milDeterrenceBase - Double(game.militaryReadiness) / BalanceConfig.milDeterrenceDivisor
                    crisisChance = Int((Double(crisisChance) * deterrence).rounded())
                }
                if Int.random(in: 1...100, using: &rng) <= crisisChance {
                    if let crisis = generateCrisis(with: country, game: game, using: &rng) {
                        events.append(crisis)
                    }
                }
            }

            // Check for bloc-specific events
            if country.politicalBloc == .socialist && country.relationshipScore < 30 {
                let defectionRisk = 30 - country.relationshipScore
                if Int.random(in: 1...100, using: &rng) <= defectionRisk / BalanceConfig.allyDefectionRiskDivisor {
                    events.append(InternationalCrisisEvent(
                        id: UUID().uuidString,
                        countryId: country.countryId,
                        crisisType: .allianceStrain,
                        severity: 3,
                        turn: game.turnNumber,
                        headline: "Alliance Strain: \(country.name)",
                        description: "\(country.name)'s loyalty to the Compact is wavering. Concord diplomats are making overtures."
                    ))
                }
            }
        }

        // Check for superpower confrontation with the Concord's leading power
        if let superpower = game.foreignCountries.first(where: { $0.countryId == WorldCast.superpowerId }) {
            if superpower.diplomaticTension > 80 && game.worldTension > 60 {
                let confrontationRisk = Int.random(in: 1...100, using: &rng)
                if confrontationRisk <= BalanceConfig.superpowerConfrontationChance {
                    let incidents = [
                        "An undersea cable off Port Selveth has been cut, and each side's navy blames the other's.",
                        "A carrier group of \(superpower.name) is holding station off Port Selveth, and the Ostral Sea is full of warnings.",
                        "\(superpower.name) threatens a full Denial Roll listing: every component license revoked at once."
                    ]
                    let incident = incidents.randomElement(using: &rng)!
                    events.append(InternationalCrisisEvent(
                        id: UUID().uuidString,
                        countryId: superpower.countryId,
                        crisisType: .superpowerConfrontation,
                        severity: 5,
                        turn: game.turnNumber,
                        headline: "CRISIS IN THE OSTRAL SEA",
                        description: "\(incident) A serious incident threatens to escalate into direct confrontation. The world holds its breath."
                    ))
                }
            }
        }

        return events
    }

    private func generateCrisis(with country: ForeignCountry, game: Game, using rng: inout SeededRNG) -> InternationalCrisisEvent? {
        let crisisTypes: [InternationalCrisisType]

        switch country.politicalBloc {
        case .socialist:
            crisisTypes = [.allianceStrain, .ideologicalChallenge, .economicCrisis]
        case .capitalist:
            crisisTypes = [.spyScandal, .borderIncident, .tradeWar, .militaryProvocation]
        case .nonAligned:
            crisisTypes = [.proxyWarOpportunity, .coupAttempt, .economicCrisis]
        case .rival:
            crisisTypes = [.borderIncident, .ideologicalChallenge, .militaryProvocation]
        }

        guard let crisisType = crisisTypes.randomElement(using: &rng) else { return nil }

        return InternationalCrisisEvent(
            id: UUID().uuidString,
            countryId: country.countryId,
            crisisType: crisisType,
            severity: crisisType.baseSeverity,
            turn: game.turnNumber,
            headline: crisisType.generateHeadline(for: country.name),
            description: crisisType.generateDescription(for: country.name)
        )
    }

    // MARK: - Assessment

    /// Get overall international situation assessment
    func internationalAssessment(game: Game) -> InternationalAssessment {
        let totalCountries = game.foreignCountries.count
        let allies = game.foreignCountries.filter { $0.isAlly }
        let enemies = game.foreignCountries.filter { $0.isEnemy }
        let threats = game.foreignCountries.filter { $0.isThreat }

        let avgRelationship = game.foreignCountries.reduce(0) { $0 + $1.relationshipScore } / max(1, totalCountries)
        let maxTension = game.foreignCountries.max(by: { $0.diplomaticTension < $1.diplomaticTension })?.diplomaticTension ?? 0

        return InternationalAssessment(
            allyCount: allies.count,
            enemyCount: enemies.count,
            threatCount: threats.count,
            averageRelationship: avgRelationship,
            maximumTension: maxTension,
            mostDangerousCountry: threats.first,
            weakestAlliance: allies.min(by: { $0.relationshipScore < $1.relationshipScore }),
            recommendations: generateDiplomaticRecommendations(game: game)
        )
    }

    private func generateDiplomaticRecommendations(game: Game) -> [String] {
        var recommendations: [String] = []

        // Check for immediate threats
        for country in game.foreignCountries where country.diplomaticTension > 80 {
            recommendations.append("URGENT: Diplomatic crisis imminent with \(country.name). Consider de-escalation.")
        }

        // Check for weak alliances
        for country in game.foreignCountries where country.politicalBloc == .socialist && country.relationshipScore < 30 {
            recommendations.append("WARNING: \(country.name) alliance unstable. Risk of defection.")
        }

        // Opportunities
        for country in game.foreignCountries where country.politicalBloc == .nonAligned && country.relationshipScore > 20 {
            if !country.hasTreaty(of: .tradeAgreement) {
                recommendations.append("Opportunity: \(country.name) receptive to closer relations. Consider trade agreement.")
            }
        }

        if recommendations.isEmpty {
            recommendations.append("International situation stable. Continue monitoring.")
        }

        return recommendations
    }
}

// MARK: - Supporting Types

struct DiplomaticActionResult {
    var success: Bool
    var actionType: DiplomaticActionType
    var targetCountry: String
    var turn: Int
    var narrativeOutcome: String = ""
    var discovered: Bool = false
}

struct TreatyProposalResult {
    var accepted: Bool
    var treatyType: TreatyType
    var countryId: String
    var narrativeOutcome: String = ""
}

enum InternationalCrisisType: String, Codable, CaseIterable {
    case borderIncident             // Military clash at border
    case spyScandal                 // Espionage discovered
    case tradeWar                   // Economic conflict
    case militaryProvocation        // Naval/air incident
    case allianceStrain             // Ally wavering
    case proxyWarOpportunity        // Chance to intervene
    case coupAttempt                // Regime change opportunity
    case economicCrisis             // Financial collapse
    case ideologicalChallenge       // Challenge to our doctrine
    case superpowerConfrontation    // Direct crisis with main rival

    var baseSeverity: Int {
        switch self {
        case .tradeWar, .economicCrisis: return 2
        case .spyScandal, .allianceStrain, .proxyWarOpportunity: return 3
        case .borderIncident, .coupAttempt, .ideologicalChallenge: return 4
        case .militaryProvocation: return 4
        case .superpowerConfrontation: return 5
        }
    }

    func generateHeadline(for countryName: String) -> String {
        switch self {
        case .borderIncident:
            return "Border Incident with \(countryName)"
        case .spyScandal:
            return "Espionage Scandal: \(countryName)"
        case .tradeWar:
            return "Trade Dispute Escalates with \(countryName)"
        case .militaryProvocation:
            return "Military Provocation by \(countryName)"
        case .allianceStrain:
            return "Alliance Under Strain: \(countryName)"
        case .proxyWarOpportunity:
            return "Civil Conflict in \(countryName)"
        case .coupAttempt:
            return "Political Crisis in \(countryName)"
        case .economicCrisis:
            return "Economic Turmoil in \(countryName)"
        case .ideologicalChallenge:
            return "Ideological Challenge from \(countryName)"
        case .superpowerConfrontation:
            return "SUPERPOWER CRISIS"
        }
    }

    func generateDescription(for countryName: String) -> String {
        switch self {
        case .borderIncident:
            return "Armed clashes have occurred along the border with \(countryName). Casualties reported on both sides. The situation remains tense."

        case .spyScandal:
            return "An espionage operation involving \(countryName) has been exposed. Diplomatic fallout is expected. The intelligence community awaits direction."

        case .tradeWar:
            return "\(countryName) has imposed new trade restrictions against our exports. Economic planners report potential impact on key sectors."

        case .militaryProvocation:
            return "Military forces from \(countryName) have engaged in provocative maneuvers near our territory. The General Staff requests guidance on response."

        case .allianceStrain:
            return "Reports indicate that \(countryName)'s commitment to our alliance is weakening. Concord diplomats have increased their presence in their capital."

        case .proxyWarOpportunity:
            return "Internal conflict in \(countryName) presents an opportunity for intervention. Revolutionary forces seek our support against the current regime."

        case .coupAttempt:
            return "A coup attempt is underway in \(countryName). The outcome is uncertain. Our allies in the country request immediate assistance."

        case .economicCrisis:
            return "Economic collapse threatens \(countryName). They may request emergency aid, or their instability could spread to neighboring states."

        case .ideologicalChallenge:
            return "\(countryName) has issued statements challenging our interpretation of socialist doctrine. The international communist movement awaits our response."

        case .superpowerConfrontation:
            return "A serious incident has brought us to the brink of direct military confrontation. The world watches as both sides weigh their options. Nuclear forces are on alert."
        }
    }
}

struct InternationalCrisisEvent: Identifiable, Codable {
    var id: String
    var countryId: String
    var crisisType: InternationalCrisisType
    var severity: Int
    var turn: Int
    var headline: String
    var description: String
    var resolved: Bool = false
    var resolution: String?
}

struct InternationalAssessment {
    var allyCount: Int
    var enemyCount: Int
    var threatCount: Int
    var averageRelationship: Int
    var maximumTension: Int
    var mostDangerousCountry: ForeignCountry?
    var weakestAlliance: ForeignCountry?
    var recommendations: [String]

    var overallStatusDescription: String {
        if threatCount >= 3 || maximumTension > 85 {
            return "Critical - Multiple serious threats"
        } else if threatCount >= 2 || maximumTension > 70 {
            return "Dangerous - Active tensions with adversaries"
        } else if averageRelationship < -20 {
            return "Strained - International isolation growing"
        } else if averageRelationship > 20 && threatCount == 0 {
            return "Favorable - Strong diplomatic position"
        } else {
            return "Stable - the usual frictions between the blocs"
        }
    }
}

// MARK: - DynamicEvent Integration

extension InternationalEventService {

    /// Convert an international crisis to a DynamicEvent for presentation
    func createDynamicEvent(from crisis: InternationalCrisisEvent, country: ForeignCountry, currentTurn: Int) -> DynamicEvent {
        let responses = generateCrisisResponses(for: crisis, country: country)

        // Convert severity to EventPriority
        let eventPriority: EventPriority
        switch crisis.severity {
        case 0...2: eventPriority = .normal
        case 3: eventPriority = .elevated
        case 4: eventPriority = .urgent
        default: eventPriority = .critical
        }

        return DynamicEvent(
            eventType: crisis.crisisType == .superpowerConfrontation ? .urgentInterruption : .worldNews,
            priority: eventPriority,
            title: crisis.headline,
            briefText: crisis.description,
            detailedText: "Country: \(country.name)\nCrisis Type: \(crisis.crisisType.rawValue)",
            turnGenerated: currentTurn,
            expiresOnTurn: crisis.severity >= 4 ? currentTurn + 1 : currentTurn + 2,
            isUrgent: crisis.severity >= 4,
            responseOptions: responses,
            linkedDecisionId: "crisis_\(crisis.id)",
            callbackFlag: "crisis_\(crisis.id)_resolved",
            iconName: "globe"
        )
    }

    /// Response cards for an international crisis. Each card's id routes it
    /// back to the country that raised the crisis (DynamicEventResponseService),
    /// and its tension change is split: most lands on that country's own
    /// diplomatic tension and relationship — the meters the crisis triggers
    /// read, so de-escalating actually ends the crisis — and the remainder on
    /// world tension.
    private func generateCrisisResponses(for crisis: InternationalCrisisEvent, country: ForeignCountry) -> [EventResponse] {
        func card(
            _ action: String,
            _ text: String,
            _ shortText: String,
            tension: Int = 0,
            worldTensionCap: Int? = nil,
            effects: [String: Int] = [:],
            relationship: Int = 0,
            risk: EventResponse.RiskLevel
        ) -> EventResponse {
            var all = effects.merging(crisisTensionEffects(tension, worldTensionCap: worldTensionCap)) { $0 + $1 }
            if relationship != 0 {
                all[EventResponseRoute.relationshipKey, default: 0] += relationship
            }
            return EventResponse(
                id: EventResponseRoute.international(action: action, countryId: country.countryId)
                    .responseId(suffix: crisis.id),
                text: text,
                shortText: shortText,
                effects: all.filter { $0.value != 0 },
                riskLevel: risk
            )
        }

        switch crisis.crisisType {
        case .borderIncident:
            return [
                card("escalate", "Reinforce the border and demand apology", "Escalate",
                     tension: 10, effects: ["militaryReadiness": 5], risk: .high),
                card("negotiate", "Propose joint investigation", "Negotiate",
                     tension: -12, effects: ["reputation": -3], risk: .low),
                card("protest", "Issue formal diplomatic protest", "Protest",
                     tension: 3, risk: .medium)
            ]

        case .allianceStrain:
            // Strain is a relationship problem (an ally below 30), so these
            // move the ally's relationship directly.
            return [
                card("pressure", "Remind them of their obligations", "Pressure",
                     tension: 4, effects: ["patronFavor": 3], relationship: -4, risk: .medium),
                card("conciliate", "Offer economic concessions", "Conciliate",
                     effects: ["treasury": -15], relationship: 10, risk: .low),
                card("monitor", "Monitor the situation", "Monitor",
                     effects: ["standing": -3], relationship: -2, risk: .medium)
            ]

        case .superpowerConfrontation:
            // Brinkmanship raises tension but cannot by itself cross the
            // nuclear threshold (95): one click used to end the game from 70+.
            let currentTension = country.game?.worldTension ?? 0
            let worldHeadroom = max(0, BalanceConfig.standFirmTensionCeiling - currentTension)
            return [
                card("standFirm", "Stand firm - we will not back down", "Stand Firm",
                     tension: 25, worldTensionCap: worldHeadroom, effects: ["patronFavor": 10], risk: .high),
                card("backChannel", "Open back-channel negotiations", "Negotiate",
                     tension: -14, effects: ["standing": -5], risk: .medium),
                card("partialRetreat", "Make limited concessions to de-escalate", "Concede",
                     tension: -24, effects: ["reputation": -15, "patronFavor": -10], risk: .low)
            ]

        case .proxyWarOpportunity:
            return [
                card("intervene", "Provide military support to revolutionary forces", "Intervene",
                     tension: 15, effects: ["treasury": -25], risk: .high),
                card("covert", "Provide covert assistance only", "Covert Aid",
                     tension: 5, effects: ["treasury": -10], risk: .medium),
                card("abstain", "Stay out of this conflict", "Abstain",
                     effects: ["standing": -5], risk: .low)
            ]

        default:
            return [
                card("respond", "Respond firmly through diplomatic channels", "Respond",
                     tension: 5, risk: .medium),
                card("measured", "Answer proportionally and open talks", "Measured",
                     tension: -8, effects: ["standing": -2], risk: .low),
                card("wait", "Wait and assess the situation", "Wait",
                     effects: ["patronFavor": -3], risk: .low)
            ]
        }
    }

    /// Split a crisis response's tension change between the country that
    /// raised the crisis (its diplomatic tension, and its relationship in the
    /// opposite direction) and world tension.
    func crisisTensionEffects(_ tension: Int, worldTensionCap: Int? = nil) -> [String: Int] {
        guard tension != 0 else { return [:] }
        let countryPart = Int((Double(tension) * BalanceConfig.crisisResponseCountryTensionShare).rounded())
        var worldPart = tension - countryPart
        if let cap = worldTensionCap {
            worldPart = min(worldPart, cap)
        }
        let relationship = -Int((Double(countryPart) * BalanceConfig.crisisResponseRelationshipPerTension).rounded())
        return [
            EventResponseRoute.diplomaticTensionKey: countryPart,
            "worldTension": worldPart,
            EventResponseRoute.relationshipKey: relationship,
        ].filter { $0.value != 0 }
    }
}

// MARK: - Authority-Gated Event Response

extension InternationalEventService {

    /// Check if player has sufficient authority to respond to a world event
    /// Based on player's position level and career track
    func canPlayerRespondToEvent(_ event: WorldEvent, game: Game) -> Bool {
        let positionLevel = game.currentPositionIndex + 1
        let playerTrack = game.currentCommittedTrack

        switch event.eventType {
        // Diplomatic events - Foreign Affairs track OR mid-level position
        case .borderIncident, .ambassadorRecall, .treatyProposal, .summitAnnouncement, .secretNegotiations:
            return playerTrack == .foreignAffairs || positionLevel >= 4

        // Military events - Military track OR senior position
        case .armsBuildUp, .militaryExercise, .proxyConflict:
            return playerTrack == .militaryPolitical || positionLevel >= 5

        // Political upheavals - Senior leadership (level 6+)
        case .revolution, .coup, .leadershipChange:
            return positionLevel >= 6

        // Economic events - Economic track OR mid-level position
        case .economicCrisis, .tradeDispute, .resourceDiscovery, .harvestFailure, .industrialAccident:
            return playerTrack == .economicPlanning || positionLevel >= 4

        // Security events - Security track OR senior position
        case .defection, .purge:
            return playerTrack == .securityServices || positionLevel >= 5

        // Election results - Anyone at mid-level can be informed
        case .electionResult:
            return positionLevel >= 3

        // Treaty violations - Foreign Affairs OR Security OR senior position
        case .treatyViolation:
            return playerTrack == .foreignAffairs || playerTrack == .securityServices || positionLevel >= 5
        }
    }

    /// Generate a position-appropriate document for a world event (if player has authority)
    func generateEventDocument(for event: WorldEvent, game: Game) -> DeskDocument? {
        guard canPlayerRespondToEvent(event, game: game) else {
            return nil
        }

        guard let country = game.country(withId: event.countryId) else {
            return nil
        }

        let positionLevel = game.currentPositionIndex + 1
        let classification = event.isClassified ? "SECRET" : (positionLevel >= 5 ? "CONFIDENTIAL" : nil)

        // Build narrative hint into description if this is a cascade event
        var description = event.description
        if let narrativeHint = event.narrativeHint {
            description = "\(narrativeHint), \(description.prefix(1).lowercased())\(description.dropFirst())"
        }

        let body = """
        INTERNATIONAL SITUATION REPORT
        Country: \(country.name.uppercased())
        Classification: \(classification ?? "ROUTINE")

        HEADLINE: \(event.headline)

        SITUATION:
        \(description)

        ASSESSMENT:
        This development requires your attention and response as \(game.currentPositionName).

        \(generateRecommendedActionsText(for: event, country: country))

        Your response is requested.

        - International Analysis Division
        """

        var builder = DeskDocument.builder()
            .withTemplateId("world_event_\(event.id)")
            .ofType(.report)
            .titled(event.headline)
            .from("International Analysis Division", title: "Foreign Ministry")
            .receivedOnTurn(game.turnNumber)
            .withUrgency(event.severity >= .major ? .priority : .routine)
            .inCategory(.diplomatic)
            .withBody(body)
            .requiresDecision(true)

        if let classification = classification {
            builder = builder.classified(as: classification)
        }

        // Add response options based on event type
        builder = addEventResponseOptions(builder, for: event, country: country)

        return builder.build()
    }

    /// Generate recommended actions text for document body
    private func generateRecommendedActionsText(for event: WorldEvent, country: ForeignCountry) -> String {
        switch event.eventType {
        case .borderIncident:
            return """
            RECOMMENDED OPTIONS:
            - Escalate: Reinforce border positions and demand formal apology
            - Negotiate: Propose joint investigation with \(country.name) authorities
            - Protest: Issue formal diplomatic protest through normal channels
            """

        case .revolution, .coup:
            return """
            RECOMMENDED OPTIONS:
            - Support: Provide material and diplomatic support to favorable factions
            - Monitor: Maintain observation while assessing new leadership
            - Intervene: Consider covert actions to influence outcome
            """

        case .economicCrisis:
            return """
            RECOMMENDED OPTIONS:
            - Aid: Offer emergency economic assistance to maintain influence
            - Exploit: Use crisis to extract favorable concessions
            - Distance: Minimize exposure to avoid contagion effects
            """

        case .treatyViolation:
            return """
            RECOMMENDED OPTIONS:
            - Sanction: Impose diplomatic and economic penalties
            - Arbitrate: Propose third-party mediation
            - Overlook: Quietly accept violation to maintain broader relationship
            """

        default:
            return """
            RECOMMENDED OPTIONS:
            - Engage: Take active diplomatic measures
            - Monitor: Continue observation and analysis
            - Report: Escalate to higher authority for decision
            """
        }
    }

    /// Add response options to document based on event type
    private func addEventResponseOptions(_ builder: DeskDocumentBuilder, for event: WorldEvent, country: ForeignCountry) -> DeskDocumentBuilder {
        var modifiedBuilder = builder

        switch event.eventType {
        case .borderIncident:
            modifiedBuilder = modifiedBuilder
                .addOption(id: "escalate", text: "ESCALATE - Reinforce and demand apology",
                          shortDescription: "Escalated border response",
                          effects: ["worldTension": 10, "militaryReadiness": 5])
                .addOption(id: "negotiate", text: "NEGOTIATE - Propose joint investigation",
                          shortDescription: "Proposed investigation",
                          effects: ["worldTension": -5])
                .addOption(id: "protest", text: "PROTEST - Issue formal diplomatic protest",
                          shortDescription: "Lodged formal protest",
                          effects: ["worldTension": 3])

        case .revolution, .coup:
            modifiedBuilder = modifiedBuilder
                .addOption(id: "support", text: "SUPPORT - Aid favorable factions",
                          shortDescription: "Supported favorable factions",
                          effects: ["treasury": -20, "worldTension": 10])
                .addOption(id: "monitor", text: "MONITOR - Assess new leadership",
                          shortDescription: "Monitored situation",
                          effects: [:])
                .addOption(id: "intervene", text: "INTERVENE - Covert action",
                          shortDescription: "Authorized covert intervention",
                          effects: ["treasury": -30, "security": 10])

        case .economicCrisis:
            modifiedBuilder = modifiedBuilder
                .addOption(id: "aid", text: "AID - Provide emergency assistance",
                          shortDescription: "Provided emergency aid",
                          effects: ["treasury": -25])
                .addOption(id: "exploit", text: "EXPLOIT - Extract concessions",
                          shortDescription: "Extracted concessions",
                          effects: ["treasury": 10, "stability": -5])
                .addOption(id: "distance", text: "DISTANCE - Minimize exposure",
                          shortDescription: "Minimized exposure",
                          effects: [:])

        case .treatyViolation:
            modifiedBuilder = modifiedBuilder
                .addOption(id: "sanction", text: "SANCTION - Impose penalties",
                          shortDescription: "Imposed sanctions",
                          effects: ["worldTension": 15])
                .addOption(id: "arbitrate", text: "ARBITRATE - Seek mediation",
                          shortDescription: "Sought mediation",
                          effects: ["worldTension": -5])
                .addOption(id: "overlook", text: "OVERLOOK - Accept violation quietly",
                          shortDescription: "Accepted violation",
                          effects: ["patronFavor": -10])

        default:
            modifiedBuilder = modifiedBuilder
                .addOption(id: "engage", text: "ENGAGE - Active diplomatic response",
                          shortDescription: "Engaged diplomatically",
                          effects: ["worldTension": 5])
                .addOption(id: "monitor", text: "MONITOR - Continue observation",
                          shortDescription: "Continued monitoring",
                          effects: [:])
                .addOption(id: "escalate_report", text: "ESCALATE - Report to superiors",
                          shortDescription: "Escalated to superiors",
                          effects: ["patronFavor": -3])
        }

        return modifiedBuilder
    }

    /// Filter world events to only those the player can respond to
    func filterEventsForPlayerAuthority(events: [WorldEvent], game: Game) -> [WorldEvent] {
        return events.filter { canPlayerRespondToEvent($0, game: game) }
    }

    /// Get the required position level for an event type
    func requiredPositionLevel(for eventType: WorldEventType) -> Int {
        switch eventType {
        case .revolution, .coup, .leadershipChange:
            return 6  // Senior leadership
        case .armsBuildUp, .militaryExercise, .proxyConflict, .defection, .purge, .treatyViolation:
            return 5  // Senior officials
        case .borderIncident, .ambassadorRecall, .treatyProposal, .summitAnnouncement, .secretNegotiations,
             .economicCrisis, .tradeDispute, .resourceDiscovery, .harvestFailure, .industrialAccident:
            return 4  // Mid-level officials
        case .electionResult:
            return 3  // Junior officials can be informed
        }
    }

    /// Get the preferred track for handling an event type
    func preferredTrack(for eventType: WorldEventType) -> ExpandedCareerTrack? {
        switch eventType {
        case .borderIncident, .ambassadorRecall, .treatyProposal, .summitAnnouncement, .secretNegotiations, .treatyViolation:
            return .foreignAffairs
        case .armsBuildUp, .militaryExercise, .proxyConflict:
            return .militaryPolitical
        case .defection, .purge:
            return .securityServices
        case .economicCrisis, .tradeDispute, .resourceDiscovery, .harvestFailure, .industrialAccident:
            return .economicPlanning
        case .revolution, .coup, .leadershipChange, .electionResult:
            return nil  // Political events go to leadership regardless of track
        }
    }
}
