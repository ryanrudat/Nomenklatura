//
//  ConsequenceEngine.swift
//  Nomenklatura
//
//  Engine for processing delayed consequences from law changes and other actions
//

import Foundation

// MARK: - Consequence Engine

class ConsequenceEngine {

    static let shared = ConsequenceEngine()

    private init() {}

    // MARK: - Consequence Generation

    /// Generate consequences when a law is modified
    func generateConsequences(for law: Law, newState: LawState, game: Game, wasForced: Bool) -> [ScheduledConsequence] {
        var rng = game.rng
        defer { game.rng = rng }
        var consequences: [ScheduledConsequence] = []
        let currentTurn = game.turnNumber

        // Base delay for consequences (2-8 turns in the future)
        let baseDelay = Int.random(in: 2...5, using: &rng)

        // Forced changes generate more severe consequences
        let severityMultiplier = wasForced ? 1.5 : 1.0

        // Generate consequences based on law category
        switch law.lawCategory {
        case .institutional:
            consequences.append(contentsOf: generateInstitutionalConsequences(
                law: law, newState: newState, currentTurn: currentTurn,
                baseDelay: baseDelay, severity: severityMultiplier
            ))

        case .political:
            consequences.append(contentsOf: generatePoliticalConsequences(
                law: law, newState: newState, currentTurn: currentTurn,
                baseDelay: baseDelay, severity: severityMultiplier
            ))

        case .economic:
            consequences.append(contentsOf: generateEconomicConsequences(
                law: law, newState: newState, currentTurn: currentTurn,
                baseDelay: baseDelay, severity: severityMultiplier, using: &rng
            ))

        case .social:
            consequences.append(contentsOf: generateSocialConsequences(
                law: law, newState: newState, currentTurn: currentTurn,
                baseDelay: baseDelay, severity: severityMultiplier
            ))
        }

        // Add faction-specific consequences based on beneficiaries/losers
        consequences.append(contentsOf: generateFactionConsequences(
            law: law, newState: newState, currentTurn: currentTurn,
            baseDelay: baseDelay, game: game
        ))

        // Special case: abolishing term limits
        if law.lawId == "term_limits" && newState == .abolished {
            consequences.append(contentsOf: generateTermLimitConsequences(
                currentTurn: currentTurn, game: game
            ))
        }

        return consequences
    }

    // MARK: - Category-Specific Consequences

    private func generateInstitutionalConsequences(
        law: Law,
        newState: LawState,
        currentTurn: Int,
        baseDelay: Int,
        severity: Double
    ) -> [ScheduledConsequence] {
        var consequences: [ScheduledConsequence] = []

        // Institutional changes always trigger elite backlash
        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + baseDelay,
            type: .eliteBacklash,
            magnitude: Int(Double(30) * severity),
            description: "Senior Party members express concern about changes to \(law.name). Whispered conversations in the corridors of power.",
            relatedLawId: law.lawId,
            statEffects: ["eliteLoyalty": -5, "coalitionStrength": 10]
        ))

        // May trigger coalition formation
        if severity > 1.0 || newState == .abolished {
            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + baseDelay + 2,
                type: .coalitionForms,
                magnitude: Int(Double(40) * severity),
                description: "A group of concerned officials begins meeting privately to discuss the direction of Party policy.",
                relatedLawId: law.lawId,
                statEffects: ["coalitionStrength": 15, "network": -5]
            ))
        }

        return consequences
    }

    private func generatePoliticalConsequences(
        law: Law,
        newState: LawState,
        currentTurn: Int,
        baseDelay: Int,
        severity: Double
    ) -> [ScheduledConsequence] {
        var consequences: [ScheduledConsequence] = []

        // Political changes may trigger popular unrest. For assembly_rights
        // the public reaction is society's own (design §2.9's law terms), so
        // only the stability cost stays here (§2.5, §8.2.5 rule 2); every
        // other law keeps its popularSupport term as a fading public shock.
        if newState == .strengthened || newState == .abolished {
            let effects: [String: Int] = Self.societyModelsPublicReaction(to: law)
                ? ["stability": -3]
                : ["popularSupport": -8, "stability": -3]
            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + baseDelay + 1,
                type: .popularUnrest,
                magnitude: Int(Double(25) * severity),
                description: "Discontent simmers among the population regarding changes to \(law.name).",
                relatedLawId: law.lawId,
                statEffects: effects
            ))
        }

        // International observers take note
        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + baseDelay,
            type: .internationalPressure,
            magnitude: Int(Double(20) * severity),
            description: "Foreign newspapers report on policy changes. The capitalist press finds new material for criticism.",
            relatedLawId: law.lawId,
            statEffects: ["internationalStanding": -5]
        ))

        return consequences
    }

    private func generateEconomicConsequences(
        law: Law,
        newState: LawState,
        currentTurn: Int,
        baseDelay: Int,
        severity: Double,
        using rng: inout SeededRNG
    ) -> [ScheduledConsequence] {
        var consequences: [ScheduledConsequence] = []

        // Economic changes have delayed economic effects
        let economicDelay = baseDelay + Int.random(in: 2...4, using: &rng) // Longer delay for economic effects

        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + economicDelay,
            type: .economicEffect,
            magnitude: Int(Double(35) * severity),
            description: "The effects of changes to \(law.name) begin to ripple through the economy.",
            relatedLawId: law.lawId,
            statEffects: newState == .abolished ?
                ["industrialOutput": -10, "treasury": -5] :
                ["industrialOutput": -3, "treasury": -2]
        ))

        // Industrial ministries react
        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + baseDelay,
            type: .factionRebellion,
            magnitude: Int(Double(20) * severity),
            description: "Industrial managers express concern about the new policies. Production targets may be affected.",
            relatedLawId: law.lawId,
            relatedCharacterId: nil,
            statEffects: nil
        ))

        return consequences
    }

    private func generateSocialConsequences(
        law: Law,
        newState: LawState,
        currentTurn: Int,
        baseDelay: Int,
        severity: Double
    ) -> [ScheduledConsequence] {
        var consequences: [ScheduledConsequence] = []

        // Social changes affect regional stability
        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + baseDelay + 1,
            type: .regionalTension,
            magnitude: Int(Double(25) * severity),
            description: "Changes to \(law.name) create tension in the republics and autonomous regions.",
            relatedLawId: law.lawId,
            statEffects: ["stability": -5]
        ))

        // May trigger popular reaction. religious_tolerance's public reaction
        // is society's own (design §2.9), so only its stability cost stays
        // (§2.5); internal_passport (§3's law) keeps both terms, its
        // popularSupport write fading through the public ledger.
        if law.lawId == "religious_tolerance" || law.lawId == "internal_passport" {
            let effects: [String: Int] = Self.societyModelsPublicReaction(to: law)
                ? ["stability": -5]
                : ["popularSupport": -10, "stability": -5]
            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + baseDelay,
                type: .popularUnrest,
                magnitude: Int(Double(30) * severity),
                description: "The people react to changes in their daily lives. Not everyone welcomes the new order.",
                relatedLawId: law.lawId,
                statEffects: effects
            ))
        }

        return consequences
    }

    /// The laws whose public reaction the society model carries (design
    /// §2.9: `assembly_rights`, `religious_tolerance`). Their scheduled
    /// consequences keep every stability and standing term and drop the
    /// popularSupport one (§2.5).
    static func societyModelsPublicReaction(to law: Law) -> Bool {
        law.lawId == "assembly_rights" || law.lawId == "religious_tolerance"
    }

    private func generateFactionConsequences(
        law: Law,
        newState: LawState,
        currentTurn: Int,
        baseDelay: Int,
        game: Game
    ) -> [ScheduledConsequence] {
        var consequences: [ScheduledConsequence] = []

        // Losers from the law change react
        for factionId in law.losers {
            if let faction = game.factions.first(where: { $0.factionId == factionId }) {
                consequences.append(ScheduledConsequence(
                    triggerTurn: currentTurn + baseDelay,
                    type: .factionRebellion,
                    magnitude: 25,
                    description: "The \(faction.name) expresses displeasure with changes to \(law.name). Their support becomes less reliable.",
                    relatedLawId: law.lawId,
                    statEffects: nil
                ))
            }
        }

        return consequences
    }

    private func generateTermLimitConsequences(currentTurn: Int, game: Game) -> [ScheduledConsequence] {
        var rng = game.rng
        defer { game.rng = rng }
        var consequences: [ScheduledConsequence] = []

        // Immediate elite concern
        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + 1,
            type: .eliteBacklash,
            magnitude: 50,
            description: "The abolition of term limits sends shockwaves through the Party. Those who dreamed of succession find their hopes dashed.",
            relatedLawId: "term_limits",
            statEffects: ["eliteLoyalty": -15, "coalitionStrength": 20]
        ))

        // Coalition will definitely form
        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + 3,
            type: .coalitionForms,
            magnitude: 60,
            description: "A shadow coalition of concerned Party members begins to take shape. They meet in private, speak in code, and wait.",
            relatedLawId: "term_limits",
            statEffects: ["coalitionStrength": 25, "rivalThreat": 15]
        ))

        // Military takes notice
        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + 4,
            type: .militaryUnrest,
            magnitude: 40,
            description: "Senior military officers discuss the implications among themselves. The army has historically been the arbiter of succession.",
            relatedLawId: "term_limits",
            statEffects: ["militaryLoyalty": -10]
        ))

        // International condemnation
        consequences.append(ScheduledConsequence(
            triggerTurn: currentTurn + 2,
            type: .internationalPressure,
            magnitude: 45,
            description: "The capitalist press denounces the 'descent into dictatorship.' Even socialist allies express private concern.",
            relatedLawId: "term_limits",
            statEffects: ["internationalStanding": -15]
        ))

        // Character reactions - rivals become more dangerous
        for rival in game.characters.filter({ $0.isRival && $0.status == CharacterStatus.active.rawValue }) {
            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + Int.random(in: 2...5, using: &rng),
                type: .characterAction,
                magnitude: 35,
                description: "\(rival.name) begins making quiet overtures to potential allies. Your consolidation of power has made enemies.",
                relatedLawId: "term_limits",
                relatedCharacterId: rival.id.uuidString,
                statEffects: ["rivalThreat": 10]
            ))
        }

        return consequences
    }

    // MARK: - Diplomatic Consequence Generation

    /// Generate delayed consequences for diplomatic actions.
    /// Batches all consequences before writing to avoid repeated encode/decode cycles.
    /// - Parameter openedTradeTreaty: the action signed a trade agreement, which
    ///   is the only non-hostile outcome that pays a treasury feedback (10.6
    ///   item 4; a summit's goodwill alone pays nothing).
    func generateDiplomaticConsequences(
        wasHostile: Bool,
        targetCountryName: String,
        relationshipChange: Int,
        tensionChange: Int,
        openedTradeTreaty: Bool = false,
        game: Game
    ) {
        var rng = game.rng
        defer { game.rng = rng }
        var consequences: [ScheduledConsequence] = []
        let currentTurn = game.turnNumber

        // Every stat effect scales with the size of the move (10.6 item 4):
        // a protest's +5 tension schedules about a sixth of the package an
        // intervention does. The draws are made as before so the stream is
        // unchanged; only the magnitudes shrink.
        let s = min(1.0, Double(abs(relationshipChange) + max(0, tensionChange)) / Double(BalanceConfig.dipConsequenceScale))
        func scaled(_ draw: Int) -> Int { Int((Double(draw) * s).rounded()) }

        if wasHostile {
            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + Int.random(in: 2...3, using: &rng),
                type: .diplomaticRetaliation,
                magnitude: abs(relationshipChange),
                description: "\(targetCountryName) retaliates against PSR diplomatic actions",
                statEffects: [
                    "internationalStanding": scaled(Int.random(in: -10 ... -5, using: &rng)),
                    "treasury": scaled(Int.random(in: -8 ... -3, using: &rng))
                ]
            ))

            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + Int.random(in: 1...2, using: &rng),
                type: .allianceResponse,
                magnitude: abs(relationshipChange) / 2,
                description: "\(targetCountryName)'s allies express concern over PSR aggression",
                statEffects: [
                    "internationalStanding": scaled(Int.random(in: -5 ... -3, using: &rng))
                ]
            ))

            // Severe hostility triggers military buildup
            if tensionChange >= 15 || relationshipChange <= -15 {
                consequences.append(ScheduledConsequence(
                    triggerTurn: currentTurn + Int.random(in: 3...5, using: &rng),
                    type: .militaryBuildupResponse,
                    magnitude: tensionChange,
                    description: "\(targetCountryName) begins military buildup along PSR borders",
                    statEffects: [
                        "militaryReadiness": scaled(-5),
                        "stability": scaled(Int.random(in: -5 ... -3, using: &rng))
                    ]
                ))
            }
        } else {
            // The treasury feedback is drawn either way (stream parity) but
            // scheduled only when a trade agreement was actually opened.
            let tradeFeedback = Int.random(in: 5...10, using: &rng)
            if openedTradeTreaty {
                consequences.append(ScheduledConsequence(
                    triggerTurn: currentTurn + 1,
                    type: .tradeAdjustmentFeedback,
                    magnitude: relationshipChange,
                    description: "Trade benefits from improved relations with \(targetCountryName) begin flowing",
                    statEffects: [
                        "treasury": tradeFeedback
                    ]
                ))
            }

            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + Int.random(in: 1...2, using: &rng),
                type: .allianceResponse,
                magnitude: relationshipChange / 2,
                description: "Relations warm across the \(targetCountryName) political bloc",
                statEffects: [
                    "internationalStanding": Int.random(in: 2...3, using: &rng)
                ]
            ))
        }

        // Batch-write all consequences in a single encode cycle
        var current = game.documentConsequences
        current.append(contentsOf: consequences)
        game.documentConsequences = current
    }

    // MARK: - Consequence Processing

    /// Process all due consequences for a turn (both law-based and document-based)
    func processConsequences(game: Game) -> [ProcessedConsequence] {
        var processed: [ProcessedConsequence] = []

        // Process law-based consequences
        let dueConsequences = game.consequencesDueThisTurn()

        for (law, consequence) in dueConsequences {
            // Recorded under the change that caused it (Cause.swift).
            game.pushCause(.consequence(consequence, law: law, game: game))
            defer { game.popCause() }

            // Apply the consequence
            let result = applyConsequence(consequence, law: law, game: game)
            processed.append(result)
            logConsequence(result, game: game)

            // Mark as triggered
            law.markConsequenceTriggered(id: consequence.id)
        }

        // Process document-based consequences (NEW)
        let dueDocConsequences = game.documentConsequencesDueThisTurn()

        for consequence in dueDocConsequences {
            // Recorded under the decision that caused it (Cause.swift).
            game.pushCause(.consequence(consequence, law: nil, game: game))
            defer { game.popCause() }

            let result = applyDocumentConsequence(consequence, game: game)
            processed.append(result)
            logConsequence(result, game: game)

            // Mark as triggered
            game.markDocumentConsequenceTriggered(id: consequence.id)

            #if DEBUG
            print("[ConsequenceEngine] Document consequence fired: \(consequence.type.displayName)")
            #endif
        }

        game.updatedAt = Date()
        return processed
    }

    /// Make a fired consequence visible: a GameEvent that names its cause
    /// and what it changed, linked to the decision that caused it, so the
    /// overnight digest and the journal's decision card show it (core-loop
    /// redesign, step 0: "you see the chain"). Before this, a consequence
    /// moved stats and said nothing.
    private func logConsequence(_ processed: ProcessedConsequence, game: Game) {
        let consequence = processed.consequence
        var decision: GameEvent?
        let lead: String
        if let law = processed.law {
            lead = "Because of the change to \(law.name): "
        } else if let documentId = consequence.relatedDocumentId,
                  let source = game.events.last(where: {
                      $0.currentEventType == .decision && $0.details["documentId"] == documentId
                  }) {
            // The description already names the document; say when.
            decision = source
            let quarters = max(1, game.turnNumber - source.turnNumber)
            lead = (quarters == 1 ? "A quarter" : "\(quarters) quarters") + " after your decision: "
        } else {
            lead = "Because of an earlier decision: "
        }

        let changes = StatDescriptions.changeList(consequence.statEffects ?? [:])
        let summary = lead + consequence.description + (changes.isEmpty ? "" : " (\(changes))")
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .narrative, summary: summary)
        event.isConsequence = true
        event.consequenceNote = consequence.type.displayName
        event.importance = max(5, min(9, 4 + consequence.magnitude / 20))
        event.details["consequenceType"] = consequence.type.rawValue
        if let decision {
            event.sourceDecisionId = decision.id.uuidString
            decision.linkedEventIds.append(event.id.uuidString)
        }
        event.game = game
        game.events.append(event)
    }

    /// Apply a document-originated consequence to the game
    private func applyDocumentConsequence(_ consequence: ScheduledConsequence, game: Game) -> ProcessedConsequence {
        // Apply stat effects if any
        if let effects = consequence.statEffects {
            for (stat, change) in effects.sorted(by: { $0.key < $1.key }) {
                game.applyStat(stat, change: change)
            }
        }

        // Generate narrative
        let narrative = generateDocumentConsequenceNarrative(consequence, game: game)

        return ProcessedConsequence(
            consequence: consequence,
            law: nil,  // No associated law for document consequences
            narrative: narrative,
            turn: game.turnNumber
        )
    }

    /// Generate narrative text for a document-originated consequence
    private func generateDocumentConsequenceNarrative(_ consequence: ScheduledConsequence, game: Game) -> String {
        switch consequence.type {
        case .operationalSuccess:
            return """
                OPERATIONAL SUCCESS

                \(consequence.description)

                The operation has achieved its objectives. Your judgment in authorizing this course of action has been validated.
                """

        case .operationalFailure:
            return """
                OPERATIONAL SETBACK

                \(consequence.description)

                Results have fallen short of expectations. Questions may arise about the decision to proceed.
                """

        case .bureaucraticBlowback:
            return """
                ADMINISTRATIVE REVIEW

                \(consequence.description)

                Your previous decisions are being scrutinized. The bureaucratic machinery grinds slowly but thoroughly.
                """

        case .investigationOpened:
            return """
                INQUIRY INITIATED

                \(consequence.description)

                Someone has taken an interest in your activities. Discretion is advised.
                """

        case .gratitude:
            return """
                DEBT OF GRATITUDE

                \(consequence.description)

                Loyalty earned today may prove valuable tomorrow. In the Party, such debts are rarely forgotten.
                """

        case .resentment:
            return """
                GRUDGE HELD

                \(consequence.description)

                Some wounds do not heal quickly. Watch for signs of retribution.
                """

        case .resourceShortage:
            return """
                RESOURCE STRAIN

                \(consequence.description)

                The treasury feels the weight of previous commitments. Hard choices may be necessary.
                """

        case .politicalFavor:
            return """
                POLITICAL CAPITAL EARNED

                \(consequence.description)

                Your star rises. Use this momentum wisely.
                """

        case .politicalEnmity:
            return """
                ENEMIES MADE

                \(consequence.description)

                Not all battles are won on the front lines. Some are fought in corridors and committee rooms.
                """

        case .diplomaticRetaliation:
            return """
                DIPLOMATIC RETALIATION

                \(consequence.description)

                Our adversaries have responded in kind. The cost of confrontation continues to mount.
                """

        case .allianceResponse:
            return """
                ALLIANCE RESPONSE

                \(consequence.description)

                The ripples of our diplomatic actions spread through the blocs. Allies and enemies alike take notice.
                """

        case .tradeAdjustmentFeedback:
            return """
                TRADE ADJUSTMENT

                \(consequence.description)

                The economic machinery responds to improved diplomatic ties. New channels of commerce open.
                """

        case .militaryBuildupResponse:
            return """
                MILITARY BUILDUP DETECTED

                \(consequence.description)

                Intelligence reports increased military activity near our borders. Our provocations have not gone unanswered.
                """

        default:
            // Fall through to the general consequence description
            return """
                CONSEQUENCE OF PAST DECISIONS

                \(consequence.description)

                The wheels of bureaucracy turn, and past decisions bear fruit—bitter or sweet.
                """
        }
    }

    /// Apply a single consequence to the game
    private func applyConsequence(_ consequence: ScheduledConsequence, law: Law, game: Game) -> ProcessedConsequence {
        // Apply stat effects if any
        if let effects = consequence.statEffects {
            for (stat, change) in effects.sorted(by: { $0.key < $1.key }) {
                game.applyStat(stat, change: change)
            }
        }

        // Generate narrative event based on type
        let narrative = generateConsequenceNarrative(consequence, law: law, game: game)

        // Track resistance
        law.resistanceGenerated += consequence.magnitude / 4

        return ProcessedConsequence(
            consequence: consequence,
            law: law,
            narrative: narrative,
            turn: game.turnNumber
        )
    }

    /// Generate narrative text for a consequence
    private func generateConsequenceNarrative(_ consequence: ScheduledConsequence, law: Law, game: Game) -> String {
        switch consequence.type {
        case .coalitionForms:
            return """
                COALITION ACTIVITY DETECTED

                \(consequence.description)

                Intelligence reports suggest that dissatisfied elements within the Party are coordinating their opposition. \
                Their numbers and intentions remain unclear, but their existence cannot be ignored.
                """

        case .eliteBacklash:
            return """
                ELITE CONCERNS

                \(consequence.description)

                The inner circle of power grows more cautious. Support that once seemed solid now comes with conditions. \
                Every smile hides calculation; every pledge of loyalty sounds hollow.
                """

        case .popularUnrest:
            return """
                POPULAR DISCONTENT

                \(consequence.description)

                Reports from the regions indicate growing unease among the masses. The Party's grip remains firm, \
                but the people's enthusiasm wanes. Whispered complaints grow louder.
                """

        case .factionRebellion:
            return """
                FACTION DISPLEASURE

                \(consequence.description)

                Those who lose from policy changes do not forget. They may accept their fate—or they may bide their time, \
                waiting for an opportunity to reverse their fortunes.
                """

        case .internationalPressure:
            return """
                INTERNATIONAL REACTION

                \(consequence.description)

                The eyes of the world observe our internal affairs with varying degrees of interest and concern. \
                Our enemies find ammunition; our friends grow silent.
                """

        case .economicEffect:
            return """
                ECONOMIC CONSEQUENCES

                \(consequence.description)

                The planned economy responds to policy changes—sometimes in unexpected ways. \
                Numbers on reports begin to tell a story that planners did not anticipate.
                """

        case .characterAction:
            if let characterId = consequence.relatedCharacterId,
               let character = game.characters.first(where: { $0.id.uuidString == characterId }) {
                return """
                    \(character.name.uppercased()) ACTS

                    \(consequence.description)

                    Your actions have not gone unnoticed by \(character.name). They are making moves of their own.
                    """
            }
            return consequence.description

        case .militaryUnrest:
            return """
                MILITARY CONCERNS

                \(consequence.description)

                The army watches politics with the careful attention of those who know they may be called upon \
                to enforce—or overturn—the current order.
                """

        case .regionalTension:
            return """
                REGIONAL INSTABILITY

                \(consequence.description)

                The distant zones and territories feel the effects of decisions made in Kestrane. \
                Not all of them appreciate the attention.
                """

        // Document and diplomatic consequence types (handled by generateDocumentConsequenceNarrative)
        case .bureaucraticBlowback, .investigationOpened, .gratitude, .resentment,
             .resourceShortage, .operationalSuccess, .operationalFailure,
             .politicalFavor, .politicalEnmity,
             .diplomaticRetaliation, .allianceResponse,
             .tradeAdjustmentFeedback, .militaryBuildupResponse:
            return consequence.description
        }
    }

    // MARK: - Consequence Events

    /// Create a DynamicEvent for a processed consequence
    func createConsequenceEvent(_ processed: ProcessedConsequence) -> DynamicEvent {
        let iconName: String
        let priority: Int

        switch processed.consequence.type {
        case .coalitionForms:
            iconName = "person.3.fill"
            priority = 8
        case .eliteBacklash:
            iconName = "exclamationmark.triangle.fill"
            priority = 7
        case .popularUnrest:
            iconName = "figure.wave"
            priority = 7
        case .factionRebellion:
            iconName = "flag.fill"
            priority = 6
        case .internationalPressure:
            iconName = "globe"
            priority = 5
        case .economicEffect:
            iconName = "chart.line.downtrend.xyaxis"
            priority = 6
        case .characterAction:
            iconName = "person.fill.questionmark"
            priority = 7
        case .militaryUnrest:
            iconName = "shield.fill"
            priority = 8
        case .regionalTension:
            iconName = "map.fill"
            priority = 6
        // Document consequence types
        case .bureaucraticBlowback:
            iconName = "doc.badge.gearshape.fill"
            priority = 6
        case .investigationOpened:
            iconName = "magnifyingglass"
            priority = 7
        case .gratitude:
            iconName = "hand.thumbsup.fill"
            priority = 5
        case .resentment:
            iconName = "hand.thumbsdown.fill"
            priority = 6
        case .resourceShortage:
            iconName = "exclamationmark.triangle.fill"
            priority = 6
        case .operationalSuccess:
            iconName = "checkmark.seal.fill"
            priority = 5
        case .operationalFailure:
            iconName = "xmark.seal.fill"
            priority = 7
        case .politicalFavor:
            iconName = "star.fill"
            priority = 5
        case .politicalEnmity:
            iconName = "bolt.fill"
            priority = 7
        // Diplomatic consequence types
        case .diplomaticRetaliation:
            iconName = "arrow.uturn.left.circle.fill"
            priority = 7
        case .allianceResponse:
            iconName = "person.3.sequence.fill"
            priority = 6
        case .tradeAdjustmentFeedback:
            iconName = "shippingbox.fill"
            priority = 5
        case .militaryBuildupResponse:
            iconName = "shield.lefthalf.filled"
            priority = 8
        }

        // Convert priority Int to EventPriority
        let eventPriority: EventPriority
        switch priority {
        case 0...1: eventPriority = .background
        case 2...3: eventPriority = .normal
        case 4...5: eventPriority = .elevated
        case 6...7: eventPriority = .urgent
        default: eventPriority = .critical
        }

        // Build response options
        let responses = [
            EventResponse(
                id: "acknowledge_\(processed.consequence.id)",
                text: "Acknowledge the situation",
                shortText: "Noted",
                effects: [:]
            )
        ]

        // Convert character ID if present
        let relatedIds: [UUID]?
        if let charIdString = processed.consequence.relatedCharacterId,
           let uuid = UUID(uuidString: charIdString) {
            relatedIds = [uuid]
        } else {
            relatedIds = nil
        }

        // Determine linked decision ID (law ID or document ID)
        let linkedId = processed.law?.lawId ?? processed.consequence.relatedDocumentId ?? "consequence_\(processed.consequence.id)"

        return DynamicEvent(
            eventType: .consequenceCallback,
            priority: eventPriority,
            title: processed.consequence.type.displayName,
            briefText: processed.narrative,
            detailedText: nil,
            relatedCharacterIds: relatedIds,
            turnGenerated: processed.turn,
            isUrgent: eventPriority >= .urgent,
            responseOptions: responses,
            linkedDecisionId: linkedId,
            callbackFlag: "consequence_\(processed.consequence.id)_resolved",
            iconName: iconName
        )
    }
}

// MARK: - Processed Consequence

struct ProcessedConsequence {
    let consequence: ScheduledConsequence
    let law: Law?  // Optional for document-based consequences
    let narrative: String
    let turn: Int
}

// MARK: - Law Modification Service

extension ConsequenceEngine {

    /// Process a law modification request
    func modifyLaw(
        _ law: Law,
        to newState: LawState,
        by characterName: String,
        forced: Bool,
        game: Game
    ) -> LawModificationResult {

        // Check if player has enough power
        let requirements = LawChangeRequirement.requirements(for: law, toState: newState)
        let currentPower = game.calculatePowerConsolidation()

        if forced {
            guard game.canForceLawChange(law, to: newState) else {
                return LawModificationResult(
                    success: false,
                    message: "Insufficient power to force this change. Required: \(requirements.forcePowerRequired), Current: \(currentPower)",
                    consequences: []
                )
            }
        } else {
            guard game.canModifyLaw(law, to: newState) else {
                return LawModificationResult(
                    success: false,
                    message: "Insufficient power to modify this law. Required: \(requirements.powerRequired), Current: \(currentPower)",
                    consequences: []
                )
            }
        }

        // Apply the change
        law.modify(to: newState, by: characterName, forced: forced, turn: game.turnNumber)

        // Generate consequences
        let consequences = generateConsequences(for: law, newState: newState, game: game, wasForced: forced)

        // Add consequences to the law
        for consequence in consequences {
            law.addConsequence(consequence)
        }

        // Update game state
        game.lawsModifiedCount += 1
        if law.lawId == "term_limits" && newState == .abolished {
            game.termLimitsAbolished = true
        }

        // Immediate effects of forcing
        if forced {
            game.applyStat("resistanceAccumulation", change: 15)
            game.applyStat("eliteLoyalty", change: -10)
            game.policiesForced += 1
        }

        game.updatedAt = Date()

        return LawModificationResult(
            success: true,
            message: "Law successfully \(forced ? "decreed" : "modified"). \(consequences.count) delayed consequences scheduled.",
            consequences: consequences
        )
    }
}

// MARK: - Law Modification Result

struct LawModificationResult {
    let success: Bool
    let message: String
    let consequences: [ScheduledConsequence]
}
