//
//  DynamicEventTriggerService.swift
//  Nomenklatura
//
//  Evaluates game state to trigger dynamic events contextually
//

import Foundation

// MARK: - Dynamic Event Trigger Service

class DynamicEventTriggerService {
    static let shared = DynamicEventTriggerService()

    // Cooldown tracking to prevent event fatigue
    private var lastEventTurnByType: [DynamicEventType: Int] = [:]
    private var eventsThisTurn: Int = 0
    private var consecutiveEventTurns: Int = 0

    /// Reset all cross-game mutable state when a new game is created.
    func resetForNewGame() {
        lastEventTurnByType = [:]
        eventsThisTurn = 0
        consecutiveEventTurns = 0
    }

    // MARK: - Main Evaluation

    /// Called at turn start to check for triggered events
    /// Returns the highest priority event that should fire, or nil for quiet turn
    func evaluateTriggers(game: Game, phase: GamePhase) -> DynamicEvent? {
        // Reset turn counter at briefing phase
        if phase == .briefing {
            eventsThisTurn = 0
        }

        // Check if we should have a quiet turn (natural pacing)
        if shouldBeQuietTurn(game: game) {
            return nil
        }

        // Prevent event fatigue - max events per turn based on situation
        let maxEvents = getMaxEventsForTurn(game: game)
        guard eventsThisTurn < maxEvents else { return nil }

        // Gather all candidate events
        var candidates: [DynamicEvent] = []

        // Check each trigger category
        candidates.append(contentsOf: checkPatronEvents(game: game))
        candidates.append(contentsOf: checkRivalEvents(game: game))
        candidates.append(contentsOf: checkAllyEvents(game: game))
        candidates.append(contentsOf: checkConsequenceCallbacks(game: game))
        candidates.append(contentsOf: checkUrgentInterruptions(game: game))
        candidates.append(contentsOf: checkAmbientTension(game: game))
        candidates.append(contentsOf: checkNetworkIntel(game: game))

        // New political systems
        candidates.append(contentsOf: checkNPCAutonomousActions(game: game))
        candidates.append(contentsOf: checkAssassinationRisks(game: game))
        candidates.append(contentsOf: checkPeoplesCongressEvents(game: game))
        candidates.append(contentsOf: checkShowTrialEvents(game: game))
        candidates.append(contentsOf: checkCorruptionEvents(game: game))

        // International events
        candidates.append(contentsOf: checkInternationalEvents(game: game))

        // Filter by player position - ensure events are appropriate for their rank
        let positionFiltered = candidates.filter { event in
            event.eventType.isAppropriate(forPositionIndex: game.currentPositionIndex)
        }

        // Filter by cooldowns
        let filtered = filterByCooldowns(positionFiltered, game: game)

        // Select highest priority event
        guard let selected = selectEvent(from: filtered, game: game) else {
            return nil
        }

        // Update tracking
        eventsThisTurn += 1
        lastEventTurnByType[selected.eventType] = game.turnNumber
        consecutiveEventTurns += 1

        return selected
    }

    /// Reset tracking for new turn
    func resetForNewTurn(game: Game, hadEventLastTurn: Bool) {
        eventsThisTurn = 0
        if !hadEventLastTurn {
            consecutiveEventTurns = 0
        }
    }

    // MARK: - Patron Events

    private func checkPatronEvents(game: Game) -> [DynamicEvent] {
        guard let patron = game.patron, patron.isActive else { return [] }

        var events: [DynamicEvent] = []
        let eventService = EventGenerationService.shared

        // Use centralized EventGenerationService and GameplayConstants for consistency
        // Priority order: summons > directive > warning > opportunity (most severe first)
        // Using else-if to prevent multiple patron events in same turn
        if eventService.shouldTriggerPatronEvent(game: game, eventType: .summons) {
            // Urgent summons when favor is critically low (highest priority)
            events.append(eventService.generatePatronSummons(patron: patron, game: game))
        } else if eventService.shouldTriggerPatronEvent(game: game, eventType: .directive) {
            // Patron directive when stability is critical
            events.append(eventService.generatePatronDirective(patron: patron, game: game))
        } else if eventService.shouldTriggerPatronEvent(game: game, eventType: .warning) {
            // Patron warning when favor is low
            events.append(eventService.generatePatronWarning(patron: patron, game: game))
        } else if eventService.shouldTriggerPatronEvent(game: game, eventType: .opportunity) {
            // Patron opportunity when favor is high
            events.append(eventService.generatePatronOpportunity(patron: patron, game: game))
        }

        return events
    }

    private func generatePatronWarning(patron: GameCharacter, game: Game) -> DynamicEvent {
        var rng = game.rng
        defer { game.rng = rng }

        let titles = [
            "A Word of Caution",
            "Private Communication",
            "A Warning",
            "Confidential Message"
        ]

        let texts = [
            "\(patron.name) sends word through back channels. The tone is concerned:\n\n\"Comrade General Secretary, I have heard whispers. Questions are being asked about your recent decisions. Our coalition needs reinforcement before the next plenum.\"",
            "A note arrives, written in \(patron.name)'s distinctive hand:\n\n\"Certain parties on the Standing Committee have taken notice of your recent moves. The balance of power is shifting. We should coordinate our response.\"",
            "\(patron.name) catches your eye across the corridor and gestures toward a private office.\n\n\"Be careful,\" they say quietly. \"There is opposition building. I am doing what I can, but our alliance needs to show strength.\""
        ]

        return DynamicEvent(
            eventType: .patronDirective,
            priority: .elevated,
            title: titles.randomElement(using: &rng) ?? titles[0],
            briefText: texts.randomElement(using: &rng) ?? texts[0],
            initiatingCharacterId: patron.id,
            initiatingCharacterName: patron.name,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "acknowledge", text: "Acknowledge the intelligence", shortText: "Acknowledge", effects: [:]),
                EventResponse(id: "ask_advice", text: "Ask for their assessment", shortText: "Seek Guidance", effects: ["patronFavor": 3]),
                EventResponse(id: "dismiss", text: "Assure them you have everything under control", shortText: "Dismiss Concerns", effects: ["patronFavor": -5])
            ],
            iconName: "hand.raised.fill",
            accentColor: "accentGold"
        )
    }

    private func generatePatronOpportunity(patron: GameCharacter, game: Game) -> DynamicEvent {
        var rng = game.rng
        defer { game.rng = rng }

        let titles = [
            "An Ally's Proposal",
            "A Political Opening",
            "Coalition Intelligence"
        ]

        let texts = [
            "\(patron.name) requests a private meeting.\n\n\"Comrade General Secretary, I've identified an opportunity. The foreign affairs portfolio needs restructuring. With your support, I can ensure loyal personnel fill the vacancies.\"",
            "A message from \(patron.name): \"The Standing Committee session went well. Several members have signaled support for your economic program. I've been consolidating votes.\"",
            "\(patron.name) catches you after the morning briefing.\n\n\"Director Kovarn is retiring. I can ensure his replacement is someone loyal to us. The Security Directorate is too important to leave to chance.\""
        ]

        return DynamicEvent(
            eventType: .patronDirective,
            priority: .normal,
            title: titles.randomElement(using: &rng) ?? titles[0],
            briefText: texts.randomElement(using: &rng) ?? texts[0],
            initiatingCharacterId: patron.id,
            initiatingCharacterName: patron.name,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "accept_eager", text: "Approve and acknowledge their support", shortText: "Approve", effects: ["standing": 5, "patronFavor": 5]),
                EventResponse(id: "accept_cautious", text: "Consider the proposal carefully", shortText: "Consider", effects: ["standing": 3]),
                EventResponse(id: "defer", text: "Postpone the decision", shortText: "Defer", effects: ["patronFavor": -3])
            ],
            iconName: "star.fill",
            accentColor: "accentGold"
        )
    }

    private func generatePatronDirective(patron: GameCharacter, game: Game) -> DynamicEvent {
        let crisisArea = game.stability < 30 ? "stability" : (game.popularSupport < 30 ? "popular discontent" : "the current crisis")

        return DynamicEvent(
            eventType: .patronDirective,
            priority: .elevated,
            title: "Orders from Above",
            briefText: "\(patron.name) is direct:\n\n\"The situation with \(crisisArea) is unacceptable. The General Secretary expects results. I am assigning you to handle this personally. Failure is not an option.\"",
            initiatingCharacterId: patron.id,
            initiatingCharacterName: patron.name,
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: [
                EventResponse(id: "accept", text: "Accept the responsibility", shortText: "Accept", effects: ["patronFavor": 5], followUpHint: "You will be held accountable for the outcome"),
                EventResponse(id: "negotiate", text: "Request additional resources", shortText: "Request Resources", effects: ["patronFavor": -2, "network": 5]),
                EventResponse(id: "deflect", text: "Suggest someone else is better suited", shortText: "Deflect", effects: ["patronFavor": -10])
            ],
            iconName: "exclamationmark.circle.fill",
            accentColor: "sovietRed"
        )
    }

    private func generatePatronSummons(patron: GameCharacter, game: Game) -> DynamicEvent {
        return DynamicEvent(
            eventType: .characterSummons,
            priority: .urgent,
            title: "URGENT SUMMONS",
            briefText: "A secretary appears at your door, pale-faced.\n\n\"\(patron.name) demands your presence. Immediately.\"\n\nThis is not a request. Something has happened.",
            initiatingCharacterId: patron.id,
            initiatingCharacterName: patron.name,
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: [
                EventResponse(id: "go_immediately", text: "Go immediately", shortText: "Proceed", effects: [:])
            ],
            iconName: "bell.fill",
            accentColor: "stampRed"
        )
    }

    // MARK: - Rival Events

    private func checkRivalEvents(game: Game) -> [DynamicEvent] {
        guard let rival = game.primaryRival, rival.isActive else { return [] }

        var rng = game.rng
        defer { game.rng = rng }

        var events: [DynamicEvent] = []

        // Rival acts based on threat level and player vulnerability
        let actionChance = calculateRivalActionChance(rival: rival, game: game)

        if Double.random(in: 0...1, using: &rng) < actionChance {
            if game.rivalThreat > BalanceConfig.rivalAttackThreatThreshold {
                events.append(generateRivalAttack(rival: rival, game: game, rng: &rng))
            } else if game.rivalThreat > BalanceConfig.rivalSchemeThreatThreshold {
                events.append(generateRivalScheme(rival: rival, game: game))
            } else {
                events.append(generateRivalProbe(rival: rival, game: game))
            }
        }

        return events
    }

    private func calculateRivalActionChance(rival: GameCharacter, game: Game) -> Double {
        var chance = BalanceConfig.rivalActionBaseChance  // Base 5% (configurable)

        // Higher threat = more aggressive
        chance += Double(game.rivalThreat) / BalanceConfig.rivalThreatChanceDivisor  // Up to +25% (reduced from +50%)

        // Player vulnerability invites attack (only when severe)
        if game.standing < BalanceConfig.rivalLowStandingThreshold { chance += BalanceConfig.rivalLowStandingBonus }  // Reduced threshold and bonus
        if game.patronFavor < BalanceConfig.rivalLowPatronFavorThreshold { chance += BalanceConfig.rivalLowPatronFavorBonus }  // Reduced threshold and bonus

        // Ambitious rivals act more
        chance += Double(rival.personalityAmbitious) / BalanceConfig.rivalAmbitionChanceDivisor  // Up to +12% (reduced)

        // Paranoid rivals act less
        chance -= Double(rival.personalityParanoid) / BalanceConfig.rivalParanoiaChanceDivisor  // Up to -20%

        return min(BalanceConfig.rivalActionMaxChance, chance)  // Cap at 35% (configurable)
    }

    private func generateRivalAttack(rival: GameCharacter, game: Game, rng: inout SeededRNG) -> DynamicEvent {
        let titles = [
            "A Move Against You",
            "Your Rival Strikes",
            "Political Attack"
        ]

        let texts = [
            "\(rival.name) has not been idle. Word reaches you that they have been meeting privately with members of the Central Committee, spreading doubts about your competence.\n\nThree officials who once supported you have grown distant.",
            "At this morning's briefing, \(rival.name) publicly questions a decision you made last week. The General Secretary's expression is unreadable.\n\nThis was no accident.",
            "An anonymous complaint about your department has appeared on the General Secretary's desk. The handwriting looks familiar.\n\n\(rival.name) is making their move."
        ]

        return DynamicEvent(
            eventType: .rivalAction,
            priority: .elevated,
            title: titles.randomElement(using: &rng) ?? titles[0],
            briefText: texts.randomElement(using: &rng) ?? texts[0],
            initiatingCharacterId: rival.id,
            initiatingCharacterName: rival.name,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "confront", text: "Confront them publicly at the next meeting", shortText: "Confront", effects: ["standing": -5, "rivalThreat": -15], riskLevel: .high, followUpHint: "High risk, but could decisively weaken them"),
                EventResponse(id: "counter", text: "Begin gathering evidence against them", shortText: "Gather Evidence", effects: ["network": -3], setsFlag: "gathering_rival_evidence"),
                EventResponse(id: "patron", text: "Appeal to your patron for protection", shortText: "Seek Protection", effects: ["patronFavor": -8], followUpHint: "Uses political capital but provides cover")
            ],
            iconName: "bolt.fill",
            accentColor: "stampRed"
        )
    }

    private func generateRivalScheme(rival: GameCharacter, game: Game) -> DynamicEvent {
        return DynamicEvent(
            eventType: .rivalAction,
            priority: .normal,
            title: "Rumors Spread",
            briefText: "Whispers reach you through your network. \(rival.name) has been talking to officials in your ministry, asking questions about your methods, your loyalties.\n\n\"Just gathering information,\" they claim. But you know better.",
            initiatingCharacterId: rival.id,
            initiatingCharacterName: rival.name,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "ignore", text: "Ignore it—showing concern gives them power", shortText: "Ignore", effects: ["rivalThreat": 5]),
                EventResponse(id: "counter_rumors", text: "Spread your own rumors about them", shortText: "Counter-Rumors", effects: ["rivalThreat": -5, "reputationCunning": 5]),
                EventResponse(id: "confront_private", text: "Arrange a private meeting to warn them off", shortText: "Private Warning", effects: ["rivalThreat": -3])
            ],
            iconName: "ear.fill",
            accentColor: "inkGray"
        )
    }

    private func generateRivalProbe(rival: GameCharacter, game: Game) -> DynamicEvent {
        return DynamicEvent(
            eventType: .rivalAction,
            priority: .background,
            title: "Testing the Waters",
            briefText: "\(rival.name) approaches you after the morning briefing, their tone carefully neutral.\n\n\"Comrade, perhaps we have more in common than we thought. The General Secretary's latest policies are... ambitious. What do you think?\"\n\nThey are fishing for something.",
            initiatingCharacterId: rival.id,
            initiatingCharacterName: rival.name,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "agree", text: "Agree cautiously, see what they want", shortText: "Agree", effects: ["rivalThreat": -5, "reputationLoyal": -3]),
                EventResponse(id: "deflect", text: "Give a non-committal response", shortText: "Deflect", effects: ["reputationCunning": 3]),
                EventResponse(id: "loyal", text: "Express firm support for the General Secretary", shortText: "Show Loyalty", effects: ["reputationLoyal": 5, "rivalThreat": 3])
            ],
            iconName: "questionmark.circle.fill",
            accentColor: "inkGray"
        )
    }

    // MARK: - Ally Events

    private func checkAllyEvents(game: Game) -> [DynamicEvent] {
        var rng = game.rng
        defer { game.rng = rng }

        var events: [DynamicEvent] = []

        // Check non-patron, non-rival characters with high disposition
        let allies = game.characters.filter { char in
            char.isActive && !char.isPatron && !char.isRival && char.disposition >= BalanceConfig.allyEventDispositionThreshold
        }

        for ally in allies {
            let chance = Double(ally.disposition - BalanceConfig.allyEventDispositionOffset) / BalanceConfig.allyEventChanceDivisor + BalanceConfig.allyEventChanceBase  // 5-25%
            if Double.random(in: 0...1, using: &rng) < chance {
                if ally.disposition > BalanceConfig.allyIntelUpgradeDispositionThreshold {
                    events.append(generateAllyIntel(ally: ally, game: game))
                } else {
                    events.append(generateAllyRequest(ally: ally, game: game, rng: &rng))
                }
                break  // Only one ally event per check
            }
        }

        return events
    }

    private func generateAllyIntel(ally: GameCharacter, game: Game) -> DynamicEvent {
        return DynamicEvent(
            eventType: .characterMessage,
            priority: .normal,
            title: "Friendly Intelligence",
            briefText: "\(ally.name) finds a moment to speak with you privately.\n\n\"I thought you should know—I overheard something in the canteen. Your rival has been asking about the foreign delegation visit. They may be planning something.\"",
            initiatingCharacterId: ally.id,
            initiatingCharacterName: ally.name,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "thank", text: "Thank them warmly", shortText: "Thank Them", effects: [:], followUpHint: "Strengthens the friendship"),
                EventResponse(id: "investigate", text: "Ask them to find out more", shortText: "Investigate", effects: ["network": 3])
            ],
            iconName: "person.fill.checkmark",
            accentColor: "statHigh"
        )
    }

    private func generateAllyRequest(ally: GameCharacter, game: Game, rng: inout SeededRNG) -> DynamicEvent {
        // Variety in request types
        let requests: [(title: String, text: String, helpEffect: [String: Int])] = [
            (
                title: "A Request from a Friend",
                text: "\(ally.name) approaches you, looking troubled.\n\n\"Comrade, I need a favor. My brother-in-law has gotten into difficulty with the local party committee. A word from you could help resolve things quietly. I would not forget such a kindness.\"",
                helpEffect: ["network": 5, "patronFavor": -3]
            ),
            (
                title: "Helping a Colleague",
                text: "\(ally.name) corners you in the canteen.\n\n\"A position is opening in the trade ministry. My cousin would be perfect for it. You know people there, don't you? I'd owe you one.\"",
                helpEffect: ["network": 4, "standing": 2]
            ),
            (
                title: "A Small Favor",
                text: "\(ally.name) slips into step beside you.\n\n\"I hear you have contacts at the printing office. There's a report that needs to be... adjusted before it reaches the Standing Committee. Nothing major. Just smoothing out some unfortunate statistics.\"",
                helpEffect: ["network": 6, "corruptionEvidence": 3]
            ),
            (
                title: "A Quiet Request",
                text: "\(ally.name) checks that no one is listening.\n\n\"My sister needs an exit visa. For medical treatment, you understand. The official channels have been... uncooperative. But someone with your connections...\"",
                helpEffect: ["network": 7, "patronFavor": -4]
            )
        ]

        guard let request = requests.randomElement(using: &rng) else {
            return DynamicEvent(
                eventType: .allyRequest,
                priority: .normal,
                title: "A Request from a Friend",
                briefText: "\(ally.name) approaches you with a favor to ask.",
                initiatingCharacterId: ally.id,
                initiatingCharacterName: ally.name,
                turnGenerated: game.turnNumber,
                isUrgent: false,
                responseOptions: [
                    EventResponse(id: "help", text: "Agree to help—building alliances is valuable", shortText: "Help Them", effects: ["network": 5, "patronFavor": -3]),
                    EventResponse(id: "delay", text: "Promise to look into it (noncommittal)", shortText: "Delay", effects: [:]),
                    EventResponse(id: "refuse", text: "Decline—you can't afford the risk", shortText: "Decline", effects: ["network": -3])
                ],
                iconName: "person.fill.questionmark",
                accentColor: "statHigh"
            )
        }

        return DynamicEvent(
            eventType: .allyRequest,
            priority: .normal,
            title: request.title,
            briefText: request.text,
            initiatingCharacterId: ally.id,
            initiatingCharacterName: ally.name,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "help", text: "Agree to help—building alliances is valuable", shortText: "Help Them", effects: request.helpEffect),
                EventResponse(id: "delay", text: "Promise to look into it (noncommittal)", shortText: "Delay", effects: [:]),
                EventResponse(id: "refuse", text: "Decline—you can't afford the risk", shortText: "Decline", effects: ["network": -3])
            ],
            iconName: "person.fill.questionmark",
            accentColor: "inkGray"
        )
    }

    // MARK: - Consequence Callbacks

    private func checkConsequenceCallbacks(game: Game) -> [DynamicEvent] {
        var rng = game.rng
        defer { game.rng = rng }

        var events: [DynamicEvent] = []

        // Look for past decisions with followUpHooks
        for event in game.events where event.currentEventType == .decision {
            guard let followUpHook = event.details["followUpHook"],
                  !followUpHook.isEmpty else { continue }

            // Calculate turns since decision
            let turnsSince = game.turnNumber - event.turnNumber
            guard turnsSince >= BalanceConfig.callbackWindowMinTurns && turnsSince <= BalanceConfig.callbackWindowMaxTurns else { continue }

            // Check if already called back
            let callbackFlag = "callback_\(event.id.uuidString.prefix(8))"
            guard !game.flags.contains(callbackFlag) else { continue }

            // Probability increases with time
            let callbackChance = Double(turnsSince - 1) * BalanceConfig.callbackChancePerTurnGrowth + BalanceConfig.callbackChanceBase

            if Double.random(in: 0...1, using: &rng) < callbackChance {
                if let callback = generateCallback(originalEvent: event, followUpHook: followUpHook, game: game) {
                    events.append(callback)
                    break  // Only one callback per turn
                }
            }
        }

        return events
    }

    private func generateCallback(originalEvent: GameEvent, followUpHook: String, game: Game) -> DynamicEvent? {
        let callbackFlag = "callback_\(originalEvent.id.uuidString.prefix(8))"

        // Generate an immersive follow-up based on the hook and original decision
        let (title, expandedText, responses) = expandFollowUpHook(
            hook: followUpHook,
            originalEvent: originalEvent,
            game: game,
            callbackFlag: callbackFlag
        )

        return DynamicEvent(
            eventType: .consequenceCallback,
            priority: .elevated,
            title: title,
            briefText: expandedText,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: responses,
            linkedDecisionId: originalEvent.details["decisionId"],
            linkedTurnNumber: originalEvent.turnNumber,
            callbackFlag: callbackFlag,
            iconName: "arrow.uturn.backward.circle.fill",
            accentColor: "inkGray"
        )
    }

    /// Expand a follow-up hook into a full immersive event with meaningful choices
    private func expandFollowUpHook(
        hook: String,
        originalEvent: GameEvent,
        game: Game,
        callbackFlag: String
    ) -> (String, String, [EventResponse]) {
        let hookLower = hook.lowercased()
        let turnsSince = game.turnNumber - originalEvent.turnNumber

        // Categorize the hook and generate appropriate response
        if hookLower.contains("remember") || hookLower.contains("forget") || hookLower.contains("student") {
            return generateStudentRememberCallback(hook: hook, turnsSince: turnsSince, callbackFlag: callbackFlag)
        } else if hookLower.contains("request") || hookLower.contains("ask") || hookLower.contains("expect") {
            return generateRequestFulfillmentCallback(hook: hook, originalEvent: originalEvent, game: game, callbackFlag: callbackFlag)
        } else if hookLower.contains("promis") || hookLower.contains("commit") || hookLower.contains("agree") {
            return generatePromiseCallback(hook: hook, originalEvent: originalEvent, game: game, callbackFlag: callbackFlag)
        } else if hookLower.contains("favor") || hookLower.contains("debt") || hookLower.contains("owe") {
            return generateFavorCallback(hook: hook, turnsSince: turnsSince, callbackFlag: callbackFlag)
        } else if hookLower.contains("watch") || hookLower.contains("eye") || hookLower.contains("observe") {
            return generateWatchingCallback(hook: hook, turnsSince: turnsSince, callbackFlag: callbackFlag)
        } else if hookLower.contains("enemy") || hookLower.contains("rival") || hookLower.contains("opponent") {
            return generateEnemyCallback(hook: hook, game: game, callbackFlag: callbackFlag)
        } else if hookLower.contains("wait") || hookLower.contains("time") || hookLower.contains("patient") {
            return generateTimingCallback(hook: hook, turnsSince: turnsSince, callbackFlag: callbackFlag)
        } else {
            // Default: Create a contextual follow-up based on the original decision
            return generateGenericCallback(hook: hook, originalEvent: originalEvent, turnsSince: turnsSince, callbackFlag: callbackFlag)
        }
    }

    private func generateStudentRememberCallback(hook: String, turnsSince: Int, callbackFlag: String) -> (String, String, [EventResponse]) {
        let title = "Echoes of Suppression"
        let text = """
        A report crosses your desk. The students you dealt with \(turnsSince) months ago have not forgotten.

        Those who were arrested have completed their 'reeducation.' Some have returned to their studies—silent, compliant. But intelligence reports suggest others have gone underground, forming cells that spread seditious literature.

        Your name appears in their underground feed pamphlets. Not prominently—not yet. But the seeds of resentment have been planted.

        The security services await your instructions.
        """

        let responses = [
            EventResponse(
                id: "monitor",
                text: "Increase surveillance on suspected cells",
                shortText: "Monitor",
                effects: ["stability": 5, "network": -5],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "rehabilitate",
                text: "Offer amnesty to those who inform",
                shortText: "Offer Amnesty",
                effects: ["popularSupport": 5, "reputationCunning": 5],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "ignore",
                text: "Students pose no real threat. Focus elsewhere.",
                shortText: "Ignore",
                effects: [:],
                setsFlag: callbackFlag
            )
        ]

        return (title, text, responses)
    }

    private func generateRequestFulfillmentCallback(hook: String, originalEvent: GameEvent, game: Game, callbackFlag: String) -> (String, String, [EventResponse]) {
        let title = "Request Fulfilled"
        let originalDecision = originalEvent.details["optionChosen"] ?? "your request"

        let text = """
        Your earlier request has finally worked its way through the bureaucracy.

        The matter regarding \(originalDecision) has been processed. The relevant departments have allocated resources, forms have been filed in triplicate, and the wheels of the state apparatus have turned—slowly, as always, but inexorably.

        A courier arrives with documentation confirming the outcome. However, nothing in the Party comes without strings attached.

        The officials who expedited this matter may expect... reciprocity.
        """

        let responses = [
            EventResponse(
                id: "acknowledge_favor",
                text: "Note who helped. Favors must be repaid.",
                shortText: "Remember Debt",
                effects: ["network": 5],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "claim_credit",
                text: "Ensure others know this was your initiative",
                shortText: "Claim Credit",
                effects: ["standing": 5, "reputationCompetent": 3],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "move_on",
                text: "File it away. There's always more work.",
                shortText: "Move On",
                effects: [:],
                setsFlag: callbackFlag
            )
        ]

        return (title, text, responses)
    }

    private func generatePromiseCallback(hook: String, originalEvent: GameEvent, game: Game, callbackFlag: String) -> (String, String, [EventResponse]) {
        let title = "A Promise Comes Due"

        let text = """
        They have not forgotten your words.

        When you made your commitment, it seemed expedient—perhaps even sincere. Now, months later, those who heard your promise have returned to collect.

        \"You said you would help us,\" the delegation's leader states flatly. \"We believed you. Our people believed you. Now we ask: will you honor your word?\"

        The cost of fulfillment has grown since you made the promise. But the cost of breaking it may be higher still.
        """

        let responses = [
            EventResponse(
                id: "honor_promise",
                text: "A man's word is his bond. Fulfill the commitment.",
                shortText: "Honor Promise",
                effects: ["reputationLoyal": 10, "treasury": -10, "popularSupport": 5],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "delay",
                text: "Circumstances have changed. Request patience.",
                shortText: "Delay",
                effects: ["reputationCunning": 5, "popularSupport": -3],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "break_promise",
                text: "Promises made under duress are not binding.",
                shortText: "Break Promise",
                effects: ["reputationLoyal": -15, "standing": 5],
                setsFlag: callbackFlag
            )
        ]

        return (title, text, responses)
    }

    private func generateFavorCallback(hook: String, turnsSince: Int, callbackFlag: String) -> (String, String, [EventResponse]) {
        let title = "Debts and Favors"

        let text = """
        The favor you called upon \(turnsSince) months ago has not been forgotten.

        A familiar face appears at your office door—one you recognize from that earlier arrangement. They do not smile. In the economy of power, every transaction must eventually balance.

        \"I helped you once,\" they say simply. \"Now I require assistance with a... delicate matter.\"

        The request, when explained, is not unreasonable. But neither is it entirely comfortable.
        """

        let responses = [
            EventResponse(
                id: "repay",
                text: "Debts must be honored. Help them.",
                shortText: "Repay Favor",
                effects: ["network": 8, "standing": -3],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "negotiate",
                text: "Discuss terms. Perhaps a smaller repayment.",
                shortText: "Negotiate",
                effects: ["reputationCunning": 5, "network": 3],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "refuse",
                text: "Circumstances change. Refuse politely.",
                shortText: "Refuse",
                effects: ["network": -10, "standing": 5],
                setsFlag: callbackFlag
            )
        ]

        return (title, text, responses)
    }

    private func generateWatchingCallback(hook: String, turnsSince: Int, callbackFlag: String) -> (String, String, [EventResponse]) {
        let title = "Eyes Upon You"

        let text = """
        You sense it now—the attention you attracted with your earlier actions has not faded.

        In the corridors of the Central Committee, conversations pause when you approach. In meetings, certain eyes follow you more closely than before. Whether this scrutiny is born of admiration, suspicion, or simply calculation, you cannot yet determine.

        But you have learned enough to know: in this world, being watched is never neutral. Every observer is also a potential witness—or accuser.

        How will you respond to this heightened visibility?
        """

        let responses = [
            EventResponse(
                id: "embrace",
                text: "Use the attention. Visibility can be power.",
                shortText: "Embrace It",
                effects: ["standing": 8, "rivalThreat": 5],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "deflect",
                text: "Redirect attention elsewhere. Cultivate obscurity.",
                shortText: "Deflect",
                effects: ["reputationCunning": 8, "standing": -3],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "investigate",
                text: "Identify who's watching and why.",
                shortText: "Investigate",
                effects: ["network": 5],
                setsFlag: callbackFlag
            )
        ]

        return (title, text, responses)
    }

    private func generateEnemyCallback(hook: String, game: Game, callbackFlag: String) -> (String, String, [EventResponse]) {
        let rivalName = game.characters.first(where: { $0.isRival })?.name ?? "your rival"
        let title = "Old Wounds"

        let text = """
        The enmity you created has festered.

        Word reaches you through back channels: \(rivalName) has not forgotten your earlier slight. They have been patient—too patient, perhaps, for someone of their temperament. This suggests they are waiting for something. An opportunity, a moment of weakness, an opening.

        Your informants report increased activity among their faction. Documents are being gathered. Meetings are being held. The machinery of political warfare is being assembled.

        The question is not whether they will strike, but when—and whether you will be ready.
        """

        let responses = [
            EventResponse(
                id: "preempt",
                text: "Strike first. Begin gathering evidence against them.",
                shortText: "Preemptive Strike",
                effects: ["rivalThreat": -10, "reputationRuthless": 8],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "fortify",
                text: "Shore up defenses. Strengthen alliances.",
                shortText: "Fortify",
                effects: ["network": 10, "patronFavor": 5],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "reconcile",
                text: "Attempt reconciliation. Some enemies can become allies.",
                shortText: "Reconcile",
                effects: ["rivalThreat": -5, "reputationCunning": 5, "standing": -3],
                setsFlag: callbackFlag
            )
        ]

        return (title, text, responses)
    }

    private func generateTimingCallback(hook: String, turnsSince: Int, callbackFlag: String) -> (String, String, [EventResponse]) {
        let title = "The Time Has Come"

        let text = """
        You have waited \(turnsSince) months. Now, the moment you anticipated has arrived.

        The conditions you foresaw have materialized. The pieces have moved into position. What seemed like patience to others was, in truth, preparation—and now that preparation bears fruit.

        But timing is everything. Act too soon and you waste the opportunity. Wait too long and the window closes. The question is: has the moment truly arrived, or is this merely its shadow?
        """

        let responses = [
            EventResponse(
                id: "act_now",
                text: "The time is now. Execute the plan.",
                shortText: "Act Now",
                effects: ["standing": 10, "reputationCompetent": 8],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "wait_more",
                text: "Not yet. Continue waiting for the perfect moment.",
                shortText: "Wait",
                effects: ["reputationCunning": 5],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "reassess",
                text: "Circumstances have changed. Abandon the plan.",
                shortText: "Abandon",
                effects: ["standing": -5],
                setsFlag: callbackFlag
            )
        ]

        return (title, text, responses)
    }

    private func generateGenericCallback(hook: String, originalEvent: GameEvent, turnsSince: Int, callbackFlag: String) -> (String, String, [EventResponse]) {
        let title = "Consequences"
        let originalTitle = originalEvent.details["title"] ?? "your decision"

        let text = """
        \(hook)

        It has been \(turnsSince) months since you made your choice regarding \(originalTitle). The ripples of that decision have spread through the apparatus of state, touching lives and departments you never anticipated.

        Now those ripples return as waves. The outcome—predictable in hindsight, perhaps—demands your attention once more. History, it seems, does not release its grip so easily.

        What will you do with this inheritance from your past self?
        """

        let responses = [
            EventResponse(
                id: "address",
                text: "Address the consequences directly",
                shortText: "Address",
                effects: ["standing": 5, "reputationCompetent": 3],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "delegate",
                text: "Delegate this to subordinates",
                shortText: "Delegate",
                effects: ["network": 3],
                setsFlag: callbackFlag
            ),
            EventResponse(
                id: "acknowledge",
                text: "Acknowledge and move forward",
                shortText: "Acknowledge",
                effects: [:],
                setsFlag: callbackFlag
            )
        ]

        return (title, text, responses)
    }

    // MARK: - Urgent Interruptions

    private func checkUrgentInterruptions(game: Game) -> [DynamicEvent] {
        // Skip if a crisis document was already generated this turn (avoid double-crisis)
        if DocumentQueueService.shared.didGenerateCrisisDocumentThisTurn() {
            return []
        }

        var rng = game.rng
        defer { game.rng = rng }

        var events: [DynamicEvent] = []

        // Critical stat thresholds - only one per turn (else-if chain)
        if game.stability < BalanceConfig.stabilityCrisisInterruptThreshold && Double.random(in: 0...1, using: &rng) < BalanceConfig.stabilityCrisisInterruptChance {
            events.append(generateStatCrisis(stat: "stability", value: game.stability, game: game))
        } else if game.foodSupply < BalanceConfig.foodCrisisInterruptThreshold && Double.random(in: 0...1, using: &rng) < BalanceConfig.foodCrisisInterruptChance {
            events.append(generateStatCrisis(stat: "food", value: game.foodSupply, game: game))
        } else if game.militaryLoyalty < BalanceConfig.militaryCrisisInterruptThreshold && Double.random(in: 0...1, using: &rng) < BalanceConfig.militaryCrisisInterruptChance {
            events.append(generateStatCrisis(stat: "military", value: game.militaryLoyalty, game: game))
        }

        return events
    }

    private func generateStatCrisis(stat: String, value: Int, game: Game) -> DynamicEvent {
        let (title, text) = getStatCrisisContent(stat: stat, value: value)

        return DynamicEvent(
            eventType: .urgentInterruption,
            priority: .urgent,
            title: title,
            briefText: text,
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: [
                EventResponse(id: "handle", text: "This requires immediate attention", shortText: "Address It", effects: [:])
            ],
            iconName: "exclamationmark.triangle.fill",
            accentColor: "stampRed"
        )
    }

    private func getStatCrisisContent(stat: String, value: Int) -> (String, String) {
        switch stat {
        case "stability":
            return ("UNREST SPREADING", "Reports flood in from across the republic. Protests in the industrial districts. Workers refusing to meet quotas. The security services are stretched thin.\n\nThe General Secretary is watching. Action is required.")
        case "food":
            return ("FOOD CRISIS DEEPENING", "The harvest reports are grim. Bread lines grow longer by the day. There have been incidents—scuffles, even looting.\n\nThe people's patience is running out.")
        case "military":
            return ("MILITARY DISCONTENT", "Troubling reports from the barracks. Officers grumbling about civilian interference. Talk of \"restoring order.\"\n\nMarshal Andresk has requested an urgent meeting.")
        default:
            return ("CRISIS DEVELOPING", "The situation is deteriorating. Immediate action is required.")
        }
    }

    // MARK: - Ambient Tension

    private func checkAmbientTension(game: Game) -> [DynamicEvent] {
        // Only generate tension when things are building but not critical
        guard game.turnNumber > 3 else { return [] }

        var rng = game.rng
        defer { game.rng = rng }

        var events: [DynamicEvent] = []

        // Rising rival threat
        if game.rivalThreat > 50 && game.rivalThreat < 80 && Double.random(in: 0...1, using: &rng) < 0.15 {
            events.append(generateTensionEvent(type: .rivalPlotting, game: game))
        }

        // Fading patron favor
        if game.patronFavor > 30 && game.patronFavor < 50 && Double.random(in: 0...1, using: &rng) < 0.12 {
            events.append(generateTensionEvent(type: .patronDistant, game: game))
        }

        // General unease
        if game.stability > 30 && game.stability < 50 && Double.random(in: 0...1, using: &rng) < 0.10 {
            events.append(generateTensionEvent(type: .generalUnease, game: game))
        }

        return events
    }

    private enum TensionType {
        case rivalPlotting
        case patronDistant
        case generalUnease
    }

    private func generateTensionEvent(type: TensionType, game: Game) -> DynamicEvent {
        let rivalName = game.primaryRival?.name ?? "Your rival"
        let patronName = game.patron?.name ?? "Your patron"

        let (title, text): (String, String)

        switch type {
        case .rivalPlotting:
            title = "Whispers in the Corridor"
            text = "You pass \(rivalName) speaking quietly with Marshal Andresk. They fall silent as you approach.\n\n\"Comrade,\" \(rivalName) nods. Their smile doesn't reach their eyes.\n\nYou continue walking, but you can feel their gaze on your back."
        case .patronDistant:
            title = "A Cooling Wind"
            text = "\(patronName) passes you in the ministry hallway without a word. Not even a nod of acknowledgment.\n\nPerhaps they were distracted. Perhaps not."
        case .generalUnease:
            title = "Something in the Air"
            text = "The ministry feels different today. Conversations stop when you enter rooms. Eyes follow you down corridors.\n\nOr perhaps you're imagining things."
        }

        return DynamicEvent(
            eventType: .ambientTension,
            priority: .background,
            title: title,
            briefText: text,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: nil,  // No response needed
            iconName: "eye.fill",
            accentColor: "inkLight"
        )
    }

    // MARK: - Network Intel (Enhanced with IntelligenceLeakService)

    private func checkNetworkIntel(game: Game) -> [DynamicEvent] {
        guard game.network >= BalanceConfig.networkIntelMinNetwork else { return [] }

        var events: [DynamicEvent] = []

        // Try to generate a leak using IntelligenceLeakService
        if let leak = IntelligenceLeakService.shared.tryGenerateLeakEvent(for: game) {
            events.append(generateNetworkIntelFromLeak(leak: leak, game: game))
        }

        return events
    }

    private func generateNetworkIntelFromLeak(leak: IntelligenceLeak, game: Game) -> DynamicEvent {
        let priority: EventPriority
        let iconName: String

        switch leak.quality {
        case .low:
            priority = .background
            iconName = "ear.fill"
        case .medium:
            priority = .normal
            iconName = "doc.text.fill"
        case .high:
            priority = .elevated
            iconName = "eye.fill"
        }

        return DynamicEvent(
            eventType: .networkIntel,
            priority: priority,
            title: leak.title,
            briefText: leak.content,
            initiatingCharacterId: leak.relatedCharacterId.flatMap { UUID(uuidString: $0) },
            initiatingCharacterName: nil,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(
                    id: "journal",
                    text: "Record this in your personal journal",
                    shortText: "Add to Journal",
                    effects: [:]
                ),
                EventResponse(
                    id: "investigate",
                    text: "Have your contacts dig deeper",
                    shortText: "Investigate",
                    effects: ["network": -2],
                    setsFlag: "investigating_\(leak.relatedCharacterId ?? "intel")"
                ),
                EventResponse(
                    id: "share",
                    text: "Share this with a trusted colleague",
                    shortText: "Share Intel",
                    effects: ["network": 1],
                    setsFlag: "shared_intelligence"
                )
            ],
            iconName: iconName,
            accentColor: leak.quality == .high ? "sovietRed" : "accentGold"
        )
    }

    // Fallback for basic network intel
    private func generateNetworkIntel(game: Game) -> DynamicEvent {
        var rng = game.rng
        defer { game.rng = rng }

        let rivalName = game.primaryRival?.name ?? "a rival"

        let intels = [
            ("Network Report", "Your contacts have gathered intelligence:\n\n\"\(rivalName) has been meeting with foreign diplomats. The conversations appear... unofficial.\""),
            ("Whispered Warning", "Word reaches you through back channels: State Security is conducting a review of ministry expenditures. Your department is on the list."),
            ("Useful Information", "A contact in the records office sends word: someone has been requesting your personnel file. They wouldn't say who.")
        ]

        guard let (title, text) = intels.randomElement(using: &rng) else {
            return DynamicEvent(
                eventType: .networkIntel,
                priority: .normal,
                title: "Network Report",
                briefText: "Your contacts have gathered intelligence.",
                turnGenerated: game.turnNumber,
                isUrgent: false,
                responseOptions: [
                    EventResponse(id: "note", text: "File this away for later", shortText: "Note It", effects: [:]),
                    EventResponse(id: "investigate", text: "Have your contacts dig deeper", shortText: "Investigate", effects: ["network": -2], setsFlag: "investigating_intel")
                ],
                iconName: "antenna.radiowaves.left.and.right",
                accentColor: "statNeutral"
            )
        }

        return DynamicEvent(
            eventType: .networkIntel,
            priority: .normal,
            title: title,
            briefText: text,
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "note", text: "File this away for later", shortText: "Note It", effects: [:]),
                EventResponse(id: "investigate", text: "Have your contacts dig deeper", shortText: "Investigate", effects: ["network": -2], setsFlag: "investigating_intel")
            ],
            iconName: "antenna.radiowaves.left.and.right",
            accentColor: "accentGold"
        )
    }

    // MARK: - Pacing Logic

    private func shouldBeQuietTurn(game: Game) -> Bool {
        // Force quiet turn after too many consecutive event turns
        if consecutiveEventTurns >= BalanceConfig.forceQuietAfterEventTurns {
            consecutiveEventTurns = 0
            return true
        }

        var rng = game.rng
        defer { game.rng = rng }

        // Early game: more quiet turns to establish rhythm
        if game.turnNumber <= 3 {
            return Double.random(in: 0...1, using: &rng) < (BalanceConfig.quietTurnChance + BalanceConfig.earlyGameQuietBonus)
        }

        // Base quiet probability (from BalanceConfig)
        var quietChance = BalanceConfig.quietTurnChance

        // More quiet turns after events
        quietChance += Double(consecutiveEventTurns) * BalanceConfig.quietChancePerConsecutiveEventTurn

        // Less quiet when situation is tense
        if game.stability < 40 { quietChance -= BalanceConfig.crisisQuietPenalty }
        if game.rivalThreat > 60 { quietChance -= 0.10 }
        if game.patronFavor < 40 { quietChance -= 0.10 }

        return Double.random(in: 0...1, using: &rng) < quietChance
    }

    private func getMaxEventsForTurn(game: Game) -> Int {
        // Normally 2, critical situations allow 3 for a livelier political world
        if game.stability < BalanceConfig.crisisEventCapStabilityThreshold || game.rivalThreat > BalanceConfig.crisisEventCapRivalThreatThreshold || game.patronFavor < BalanceConfig.patronCriticalThreshold {
            return 3
        }
        return 2
    }

    private func filterByCooldowns(_ events: [DynamicEvent], game: Game) -> [DynamicEvent] {
        return events.filter { event in
            // Use Game model's persisted cooldown tracking (survives app restart)
            if game.isEventTypeOnCooldown(event.eventType) {
                // Urgent events get reduced cooldown (1 turn) but don't fully bypass
                // This prevents "urgent event every turn" during crises
                if event.priority >= .urgent {
                    return game.isEventTypeOnReducedCooldown(event.eventType)
                }
                return false
            }
            return true
        }
    }

    private func selectEvent(from events: [DynamicEvent], game: Game) -> DynamicEvent? {
        guard !events.isEmpty else { return nil }

        // Sort by priority (highest first)
        let sorted = events.sorted { $0.priority > $1.priority }

        // Critical/urgent events always fire
        if let urgent = sorted.first(where: { $0.priority >= .urgent }) {
            return urgent
        }

        // Otherwise, weighted random from top priority tier
        let topPriority = sorted[0].priority
        let topCandidates = sorted.filter { $0.priority == topPriority }

        var rng = game.rng
        defer { game.rng = rng }

        return topCandidates.randomElement(using: &rng)
    }

    // MARK: - NPC Autonomous Actions

    private func checkNPCAutonomousActions(game: Game) -> [DynamicEvent] {
        // Check for NPC-to-NPC political actions
        if let event = CharacterAgencyService.shared.evaluateNPCvsNPCActions(game: game) {
            return [event]
        }
        return []
    }

    // MARK: - Assassination Risk

    private func checkAssassinationRisks(game: Game) -> [DynamicEvent] {
        var events: [DynamicEvent] = []

        // Check for assassination attempts (player or NPC)
        if let attemptEvent = GameEngine.shared.checkAssassinationRisks(game: game) {
            events.append(attemptEvent)
        }

        // If no attempt this turn, check for warning signs (foreshadowing)
        if events.isEmpty {
            if let warningEvent = GameEngine.shared.checkForAssassinationWarnings(game: game) {
                events.append(warningEvent)
            }
        }

        return events
    }

    // MARK: - People's Congress Events

    private func checkPeoplesCongressEvents(game: Game) -> [DynamicEvent] {
        // Check if it's time for a Congress session
        guard game.shouldConveneCongress else { return [] }

        // Check if there's already an active or recent session
        if let lastSession = game.congressSessions.last {
            if lastSession.isInSession {
                // Progress existing session
                return [generateCongressProgressEvent(session: lastSession, game: game)]
            }
            // Don't convene again too soon
            let turnsSinceLast = game.turnNumber - lastSession.turnConvened
            if turnsSinceLast < CongressSessionType.sessionInterval {
                return []
            }
        }

        // Convene new session
        let session = game.conveneCongressSession(type: .annual)
        session.game = game
        game.congressSessions.append(session)

        return [generateCongressConveneEvent(session: session, game: game)]
    }

    private func generateCongressConveneEvent(session: CongressSession, game: Game) -> DynamicEvent {
        // Newspaper coverage happens at generation time now: NewspaperGenerator's
        // domestic-drama branch picks up sessions convened last turn.
        return DynamicEvent(
            eventType: .worldNews,
            priority: .elevated,
            title: session.newspaperHeadline,
            briefText: "The People's Congress has convened in Kestrane. \(session.delegatesPresent) delegates have assembled from all zones to affirm Party policies and demonstrate the unity of the socialist state.\n\nThe delegates await the Chairman's address.",
            turnGenerated: game.turnNumber,
            isUrgent: false,
            responseOptions: [
                EventResponse(id: "attend", text: "Attend the Congress session", shortText: "Attend", effects: ["standing": 3]),
                EventResponse(id: "observe", text: "Observe from a distance", shortText: "Observe", effects: [:]),
                EventResponse(id: "excuse", text: "Find an excuse to be elsewhere", shortText: "Avoid", effects: ["standing": -2])
            ],
            iconName: "building.columns.fill",
            accentColor: "sovietRed"
        )
    }

    private func generateCongressProgressEvent(session: CongressSession, game: Game) -> DynamicEvent {
        // Progress the session
        switch session.currentStatus {
        case .convening:
            session.status = CongressStatus.deliberating.rawValue
            return DynamicEvent(
                eventType: .worldNews,
                priority: .normal,
                title: "Congress Deliberations Begin",
                briefText: "The People's Congress has begun deliberations on the national agenda. Speeches extol the wisdom of Party leadership and the achievements of socialist construction.",
                turnGenerated: game.turnNumber,
                isUrgent: false,
                responseOptions: nil,
                iconName: "building.columns.fill",
                accentColor: "sovietRed"
            )

        case .deliberating:
            session.status = CongressStatus.voting.rawValue
            // Congress is ceremonial — generate the broadcast payload, not a vote tally.
            session.generateCeremonialBroadcast(game: game)
            return DynamicEvent(
                eventType: .worldNews,
                priority: .normal,
                title: "Congress In Session",
                briefText: "The People's Congress convenes in the Great Hall. Speeches extol the Plan and the Party's leadership.",
                turnGenerated: game.turnNumber,
                isUrgent: false,
                responseOptions: nil,
                iconName: "building.columns.fill",
                accentColor: "sovietRed"
            )

        case .voting:
            session.conclude(turn: game.turnNumber)
            return DynamicEvent(
                eventType: .worldNews,
                priority: .elevated,
                title: session.conclusionHeadline,
                briefText: "The People's Congress has concluded its ceremonial session. The proceedings have been broadcast and recorded in the Politburo archives.",
                turnGenerated: game.turnNumber,
                isUrgent: false,
                responseOptions: nil,
                iconName: "checkmark.seal.fill",
                accentColor: "statHigh"
            )

        default:
            return DynamicEvent(
                eventType: .worldNews,
                priority: .background,
                title: "Congress News",
                briefText: "The People's Congress session continues.",
                turnGenerated: game.turnNumber,
                isUrgent: false,
                responseOptions: nil,
                iconName: "building.columns.fill",
                accentColor: "sovietRed"
            )
        }
    }

    // MARK: - Show Trial Events

    private func checkShowTrialEvents(game: Game) -> [DynamicEvent] {
        // Trial advancement lives in ShowTrialService.advanceTrialsEndOfTurn
        // (GameEngine end-of-turn pipeline); candidate gathering must not
        // mutate trial state. Phase/outcome beats arrive via the pending
        // dynamic-event queue instead.

        var rng = game.rng
        defer { game.rng = rng }

        var events: [DynamicEvent] = []

        // Check if powerful NPCs might initiate trials against rivals (rare)
        if game.activeShowTrials.isEmpty && game.turnNumber > 10 {
            // Small chance of NPC-initiated purge event
            if Double.random(in: 0...1, using: &rng) < BalanceConfig.npcPurgeInitiationChance {  // 3% per turn
                if let purgeEvent = generateNPCPurgeInitiationEvent(game: game, rng: &rng) {
                    events.append(purgeEvent)
                }
            }
        }

        return events
    }

    /// Generate an event where a powerful NPC initiates action against a rival
    private func generateNPCPurgeInitiationEvent(game: Game, rng: inout SeededRNG) -> DynamicEvent? {
        // Find a high-ranking ambitious character who might move against a rival
        let potentialInstigators = game.characters.filter { char in
            guard char.isAlive,
                  let positionIndex = char.positionIndex,
                  positionIndex >= 5,  // High ranking
                  char.personalityAmbitious > 60,
                  char.personalityRuthless > 50 else { return false }
            return true
        }

        guard let instigator = potentialInstigators.randomElement(using: &rng) else { return nil }

        // Find a potential target (rival or competitor)
        let potentialTargets = game.characters.filter { char in
            guard char.isAlive,
                  char.id != instigator.id,
                  let targetIndex = char.positionIndex,
                  let instigatorIndex = instigator.positionIndex,
                  targetIndex >= instigatorIndex - 1,  // Similar or higher position
                  targetIndex <= instigatorIndex + 1 else { return false }

            // Check if there's rivalry between them
            if let relationship = game.npcRelationships.first(where: {
                ($0.sourceCharacterId == instigator.templateId && $0.targetCharacterId == char.templateId) ||
                ($0.targetCharacterId == instigator.templateId && $0.sourceCharacterId == char.templateId)
            }) {
                return relationship.isRival || relationship.disposition < -20
            }
            return false
        }

        guard let target = potentialTargets.randomElement(using: &rng) else { return nil }

        return DynamicEvent(
            eventType: .networkIntel,
            priority: .elevated,
            title: "Whispers of Accusation",
            briefText: "Your network reports that \(instigator.name) is gathering evidence against \(target.name).",
            detailedText: """
            Reliable sources indicate that \(instigator.name) has been making inquiries with \
            State Security about \(target.name). Documents are being collected, and former \
            associates questioned.

            The charges being assembled appear to involve \((TrialCharge.allCases.randomElement(using: &rng) ?? TrialCharge.allCases[0]).displayName.lowercased()). \
            Your informants suggest the case could be brought to the Procurator within weeks.

            This may be an opportunity - or a warning. Such investigations have a way of expanding.
            """,
            flavorText: "\"In this system, everyone has a file.\"",
            initiatingCharacterId: instigator.id,
            relatedCharacterIds: [target.id],
            turnGenerated: game.turnNumber,
            expiresOnTurn: game.turnNumber + 3,
            isUrgent: false,
            responseOptions: [
                EventResponse(
                    id: "support_investigation",
                    text: "Quietly support the investigation with your own information.",
                    shortText: "Support",
                    effects: ["network": 5, "reputationCunning": 5],
                    riskLevel: .medium,
                    followUpHint: "\(instigator.name) may remember this favor."
                ),
                EventResponse(
                    id: "warn_target",
                    text: "Discreetly warn \(target.name) of the danger.",
                    shortText: "Warn Target",
                    effects: ["reputationLoyal": 5],
                    riskLevel: .high,
                    followUpHint: "Loyalty can be repaid - or exploited."
                ),
                EventResponse(
                    id: "stay_uninvolved",
                    text: "Keep your distance from this factional struggle.",
                    shortText: "Stay Out",
                    effects: [:],
                    riskLevel: .low,
                    followUpHint: "Sometimes the best move is no move."
                ),
                EventResponse(
                    id: "report_to_patron",
                    text: "Report this maneuvering to your ally.",
                    shortText: "Report Up",
                    effects: ["patronFavor": 5, "reputationLoyal": 3],
                    riskLevel: .low,
                    followUpHint: "The leadership appreciates being informed."
                )
            ]
        )
    }

    // MARK: - Corruption Events

    private func checkCorruptionEvents(game: Game) -> [DynamicEvent] {
        var events: [DynamicEvent] = []

        // Check if player should face corruption investigation. The service's
        // risk-band roll (5/15/30% by exposure tier) is the whole gate — the
        // old extra 15% roll made investigations near-nonexistent.
        if CorruptionService.shared.shouldTriggerInvestigation(for: game) {
            events.append(generateCorruptionInvestigationEvent(game: game))
        }

        return events
    }

    private func generateCorruptionInvestigationEvent(game: Game) -> DynamicEvent {
        return DynamicEvent(
            eventType: .urgentInterruption,
            priority: .elevated,
            title: "Party Discipline Commission Inquires",
            briefText: "A knock at your office door. Two men in dark suits enter without waiting for permission.\n\n\"Comrade, the Central Discipline Inspectorate has some questions regarding certain... irregularities in your department's accounts. This is merely routine, of course.\"\n\nTheir smiles don't reach their eyes.",
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: [
                // Each stance sets a flag GameEngine's processCorruption step
                // resolves at end of turn via CorruptionService.handleInvestigation.
                EventResponse(
                    id: "cooperate",
                    text: "Cooperate fully - you have nothing to hide",
                    shortText: "Cooperate",
                    effects: ["standing": -5],
                    setsFlag: "corruption_inv_cooperate"
                ),
                EventResponse(
                    id: "lawyer",
                    text: "Request time to prepare your records",
                    shortText: "Delay",
                    effects: ["network": -3, "corruptionEvidence": -8],
                    followUpHint: "Doctored ledgers — but stonewalling looks guilty",
                    setsFlag: "corruption_inv_delay"
                ),
                EventResponse(
                    id: "patron",
                    text: "Contact your ally immediately",
                    shortText: "Call Patron",
                    effects: ["patronFavor": -10],
                    followUpHint: "Uses significant political capital",
                    setsFlag: "corruption_inv_patron"
                )
            ],
            iconName: "exclamationmark.shield.fill",
            accentColor: "stampRed"
        )
    }

    // MARK: - International Events

    /// Check if enough turns have passed since the last flag with the given prefix.
    /// Returns a cooldown flag to set if the check passes, or nil if still on cooldown.
    private func internationalCooldownFlag(prefix: String, interval: Int, game: Game) -> String? {
        let alignedTurn = game.turnNumber / interval * interval
        let flag = "\(prefix)\(alignedTurn)"
        let lastTurn = game.flags
            .filter { $0.hasPrefix(prefix) }
            .compactMap { Int($0.dropFirst(prefix.count)) }
            .max() ?? 0
        guard game.turnNumber - lastTurn >= interval else { return nil }
        return flag
    }

    private func checkInternationalEvents(game: Game) -> [DynamicEvent] {
        var events: [DynamicEvent] = []

        let worldTension = game.worldTension

        // World tension crisis (cooldown: every 3 turns minimum)
        if worldTension > BalanceConfig.worldTensionCrisisThreshold,
           let cooldownFlag = internationalCooldownFlag(prefix: "international_crisis_warned_turn_", interval: 3, game: game) {
                events.append(DynamicEvent(
                    eventType: .urgentInterruption,
                    priority: .urgent,
                    title: "DIPLOMATIC CRISIS: World tension at critical levels",
                    briefText: "An urgent briefing arrives from the Foreign Ministry. World tension has reached \(worldTension)/100 — the international situation is extremely dangerous.\n\nMilitary attaches report increased troop movements along borders. Broadcast intercepts suggest Concord powers are raising their readiness levels. The Zimograd ambassador has requested an emergency consultation.\n\nThe People's Congress expects a response to the deteriorating situation.",
                    turnGenerated: game.turnNumber,
                    isUrgent: true,
                    responseOptions: [
                        EventResponse(
                            id: "diplomatic_outreach",
                            text: "Launch diplomatic offensive to reduce tensions",
                            shortText: "Diplomacy",
                            effects: ["internationalStanding": 5],
                            setsFlag: cooldownFlag
                        ),
                        EventResponse(
                            id: "military_readiness",
                            text: "Raise military readiness and fortify borders",
                            shortText: "Fortify",
                            effects: ["militaryLoyalty": 5, "treasury": -5],
                            setsFlag: cooldownFlag
                        ),
                        EventResponse(
                            id: "internal_focus",
                            text: "Focus inward — strengthen domestic stability first",
                            shortText: "Stabilize",
                            effects: ["stability": 3],
                            setsFlag: cooldownFlag
                        )
                    ],
                    iconName: "globe.americas.fill",
                    accentColor: "stampRed"
                ))
        }

        // Border flashpoints with specific countries (cooldown: every 3 turns)
        let flashpointCountries = game.foreignCountries.filter { $0.diplomaticTension > 80 }
        for country in flashpointCountries {
            guard let cooldownFlag = internationalCooldownFlag(
                prefix: "border_alert_\(country.countryId)_turn_", interval: 3, game: game
            ) else { continue }

            events.append(DynamicEvent(
                eventType: .urgentInterruption,
                priority: .elevated,
                title: "BORDER ALERT: Tensions with \(country.name) approaching flashpoint",
                briefText: "Intelligence reports that diplomatic tensions with \(country.name) have reached \(country.diplomaticTension)/100 — dangerously close to a breaking point.\n\n\(country.name)'s military has been conducting exercises near our border. Their state media has escalated rhetoric against the PSR. Our ambassador reports being summoned for increasingly hostile meetings.",
                turnGenerated: game.turnNumber,
                isUrgent: false,
                responseOptions: [
                    EventResponse(
                        id: "engage_diplomacy",
                        text: "Open back-channel negotiations with \(country.name)",
                        shortText: "Negotiate",
                        effects: ["internationalStanding": 3],
                        setsFlag: cooldownFlag
                    ),
                    EventResponse(
                        id: "show_strength",
                        text: "Conduct military exercises of our own as deterrence",
                        shortText: "Show Strength",
                        effects: ["militaryLoyalty": 3, "internationalStanding": -3],
                        setsFlag: cooldownFlag
                    ),
                    EventResponse(
                        id: "seek_allies",
                        text: "Request Zimograd mediation in the dispute",
                        shortText: "Seek Mediation",
                        effects: ["internationalStanding": 2],
                        setsFlag: cooldownFlag
                    )
                ],
                iconName: "shield.lefthalf.filled",
                accentColor: "accentGold"
            ))
            break  // Only one border alert per evaluation
        }

        // Alliance crisis with socialist allies (cooldown: every 5 turns)
        let strainingAllies = game.foreignCountries.filter {
            $0.politicalBloc == .socialist && $0.relationshipScore < 20
        }
        for ally in strainingAllies {
            guard let cooldownFlag = internationalCooldownFlag(
                prefix: "alliance_crisis_\(ally.countryId)_turn_", interval: 5, game: game
            ) else { continue }

            events.append(DynamicEvent(
                eventType: .worldNews,
                priority: .elevated,
                title: "ALLIANCE CRISIS: \(ally.name) questioning solidarity",
                briefText: "Reports from our embassy in \(ally.name) paint a troubling picture. Relations have deteriorated to \(ally.relationshipScore)/100.\n\n\(ally.name)'s leadership has begun questioning the value of socialist solidarity with the PSR. Trade delegations have been postponed. Cultural exchanges cancelled. Their state newspaper ran an editorial criticizing our \"revisionist tendencies.\"\n\nIf this continues, a key alliance may fracture.",
                turnGenerated: game.turnNumber,
                isUrgent: false,
                responseOptions: [
                    EventResponse(
                        id: "send_envoy",
                        text: "Send a high-level envoy to repair relations",
                        shortText: "Send Envoy",
                        effects: ["internationalStanding": 3, "treasury": -3],
                        setsFlag: cooldownFlag
                    ),
                    EventResponse(
                        id: "trade_concessions",
                        text: "Offer trade concessions to demonstrate goodwill",
                        shortText: "Trade Offer",
                        effects: ["treasury": -5, "internationalStanding": 5],
                        setsFlag: cooldownFlag
                    ),
                    EventResponse(
                        id: "accept_distance",
                        text: "Accept the growing distance — focus on other allies",
                        shortText: "Accept",
                        effects: ["internationalStanding": -3],
                        setsFlag: cooldownFlag
                    )
                ],
                iconName: "person.2.slash.fill",
                accentColor: "accentGold"
            ))
            break  // Only one alliance crisis per evaluation
        }

        // Trade disruption (2+ countries with tradeVolume < 5)
        let tradeCollapseCountries = game.foreignCountries.filter { $0.tradeVolume < 5 }
        if tradeCollapseCountries.count >= 2,
           let cooldownFlag = internationalCooldownFlag(prefix: "trade_disruption_turn_", interval: 3, game: game) {
                let affectedNames = tradeCollapseCountries.prefix(3).map { $0.name }.joined(separator: ", ")
                events.append(DynamicEvent(
                    eventType: .worldNews,
                    priority: .normal,
                    title: "TRADE DISRUPTION: Multiple trade partners near collapse",
                    briefText: "The Economic Planning Committee reports alarming figures. Trade volumes with \(affectedNames) have collapsed to near-zero levels.\n\nFactories are reporting raw material shortages. The container terminals at Port Selveth sit increasingly empty. Without trade, the Five-Year Plan targets are unreachable.\n\nThe Treasury Minister requests emergency consultation.",
                    turnGenerated: game.turnNumber,
                    isUrgent: false,
                    responseOptions: [
                        EventResponse(
                            id: "emergency_trade",
                            text: "Pursue emergency trade negotiations with all partners",
                            shortText: "Negotiate",
                            effects: ["treasury": -3, "internationalStanding": 3],
                            setsFlag: cooldownFlag
                        ),
                        EventResponse(
                            id: "self_sufficiency",
                            text: "Accelerate domestic self-sufficiency programs",
                            shortText: "Self-Sufficiency",
                            effects: ["industrialOutput": 3, "treasury": -5],
                            setsFlag: cooldownFlag
                        ),
                        EventResponse(
                            id: "new_partners",
                            text: "Seek new trading partners among non-aligned nations",
                            shortText: "New Partners",
                            effects: ["internationalStanding": 2],
                            setsFlag: cooldownFlag
                        )
                    ],
                    iconName: "shippingbox.fill",
                    accentColor: "inkGray"
                ))
        }

        return events
    }

}
