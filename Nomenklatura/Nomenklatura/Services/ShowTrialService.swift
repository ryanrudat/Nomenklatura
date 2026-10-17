//
//  ShowTrialService.swift
//  Nomenklatura
//
//  Manages show trial mechanics - from accusation to sentencing
//  Handles the theatrical nature of Soviet political justice
//

import Foundation

final class ShowTrialService {
    static let shared = ShowTrialService()

    private init() {}

    // MARK: - Trial Initiation

    /// Initiate a show trial against a character
    func initiateTrial(
        against character: GameCharacter,
        charges: [TrialCharge],
        game: Game
    ) -> ShowTrial {
        var trial = ShowTrial(
            defendantId: character.id,
            defendantName: character.name,
            defendantTitle: character.title,
            charges: charges,
            turnInitiated: game.turnNumber
        )

        // Record initial effects
        trial.internationalCondemnation = calculateInternationalCondemnation(for: character, charges: charges)

        // Update character status
        character.status = CharacterStatus.underInvestigation.rawValue
        character.statusChangedTurn = game.turnNumber
        character.fateNarrative = "Arrested on charges of \(formatCharges(charges))."

        // Store the trial
        game.initiateShowTrial(trial)

        // Prosecution pipeline coordination: advance the canonical stage to
        // .trial. If the prosecution wasn't pre-registered (e.g., trial was
        // started directly by NPC AI or a legacy code path), open one
        // retroactively so subsequent entry-point checks see it.
        // A referred hold arrives with its own evidence (up to 100); the
        // charges' sum never lowers it (§10.2.6).
        let existingEvidence = ProsecutionPipelineService.shared.activeProsecution(for: character.id, in: game)?.evidenceLevel ?? 0
        if ProsecutionPipelineService.shared.activeProsecution(for: character.id, in: game) == nil {
            _ = ProsecutionPipelineService.shared.initiate(kind: .deskDocument, target: character, in: game)
        }
        let chargedEvidence = min(100, charges.reduce(0) { $0 + $1.severity * BalanceConfig.trialChargeEvidenceMultiplier })
        ProsecutionPipelineService.shared.updateStage(
            for: character.id,
            stage: .trial,
            evidenceLevel: max(existingEvidence, chargedEvidence),
            in: game
        )

        return trial
    }

    // MARK: - Phase Advancement

    /// Advance a trial to the next phase
    func advanceTrialPhase(trial: inout ShowTrial, game: Game) -> DynamicEvent? {
        var rng = game.rng
        defer { game.rng = rng }
        switch trial.phase {
        case .accusation:
            trial.phase = .confessionExtraction
            logTrialEvent(game, importance: 5, "Show trial of \(trial.defendantName): State Security interrogators are extracting a confession.")
            return generateConfessionExtractionEvent(trial: trial, game: game)

        case .confessionExtraction:
            // Determine if confession was obtained based on character traits
            let defendant = game.characters.first { $0.id == trial.defendantId }
            let confessionResult = determineConfessionOutcome(for: defendant, trial: trial, game: game, using: &rng)
            trial.confessionObtained = confessionResult.obtained
            trial.confessionType = confessionResult.type
            trial.phase = .publicTrial
            logTrialEvent(game, importance: 6, confessionResult.obtained
                ? "Show trial of \(trial.defendantName): a confession has been obtained. The public trial begins."
                : "Show trial of \(trial.defendantName): the defendant refuses to confess. The public trial begins.")
            return generatePublicTrialEvent(trial: trial, confessionResult: confessionResult, game: game, using: &rng)

        case .publicTrial:
            trial.phase = .sentencing
            logTrialEvent(game, importance: 6, "Show trial of \(trial.defendantName): the People's Court delivers its verdict — guilty on all counts.")
            return generateSentencingEvent(trial: trial, game: game, using: &rng)

        case .sentencing:
            // Determine and apply sentence
            trial.sentence = determineSentence(for: trial, game: game)
            trial.phase = .completed
            game.variables.removeValue(forKey: Self.pressFullMarkerKey(for: trial.defendantId))
            applyTrialOutcome(trial: trial, game: game)
            return generateTrialConclusionEvent(trial: trial, game: game)

        case .completed:
            return nil
        }
    }

    /// THE single entry point for trial advancement — called once per turn from
    /// the GameEngine end-of-turn pipeline. Trials must not be advanced from
    /// event-candidate gathering or any other path.
    func advanceTrialsEndOfTurn(game: Game) {
        // Idempotent per turn: a second call in the same turn is a no-op.
        guard game.intVariable("last_trial_advance_turn") != game.turnNumber else { return }
        game.setIntVariable("last_trial_advance_turn", game.turnNumber)

        for trial in game.activeShowTrials where trial.phase != .completed {
            // Trials advance every 1-2 turns depending on phase
            let turnsInPhase = game.turnNumber - trial.turnInitiated
            let shouldAdvance: Bool

            switch trial.phase {
            case .accusation:
                shouldAdvance = turnsInPhase >= 1
            case .confessionExtraction:
                shouldAdvance = turnsInPhase >= BalanceConfig.confessionExtractionPhaseTurns  // Takes longer for "questioning"
            case .publicTrial:
                shouldAdvance = turnsInPhase >= 1
            case .sentencing:
                shouldAdvance = true  // Sentences delivered immediately
            case .completed:
                shouldAdvance = false
            }

            guard shouldAdvance else { continue }

            var mutableTrial = trial
            let event = advanceTrialPhase(trial: &mutableTrial, game: game)

            // applyTrialOutcome (inside advanceTrialPhase, on the sentencing →
            // completed transition) already removed the completed trial from
            // game.activeShowTrials — writing back a pre-advancement snapshot
            // would resurrect it as a phantom active trial. Persist only
            // in-flight trials; re-assert removal of completed ones (covers the
            // defendant-missing path where applyTrialOutcome bails early).
            if mutableTrial.phase == .completed {
                game.completeShowTrial(id: mutableTrial.id)
            } else {
                game.updateShowTrial(mutableTrial)
            }

            // Surface the beat at the next briefing rather than applying silently.
            if let event {
                game.queueDynamicEvent(event)
            }
        }
    }

    // MARK: - Confession Determination

    private struct ConfessionResult {
        let obtained: Bool
        let type: ConfessionType?
        let narrativeDetails: String
    }

    private func determineConfessionOutcome(
        for defendant: GameCharacter?,
        trial: ShowTrial,
        game: Game,
        using rng: inout SeededRNG
    ) -> ConfessionResult {
        guard let defendant = defendant else {
            return ConfessionResult(
                obtained: true,
                type: .scripted,
                narrativeDetails: "The defendant has confessed to all charges."
            )
        }

        // Calculate resistance based on personality
        let resistance = calculateResistance(for: defendant, game: game)
        let roll = Int.random(in: 1...100, using: &rng)

        if roll > resistance {
            // Confession obtained
            let confessionType = determineConfessionType(for: defendant, roll: roll, resistance: resistance)
            return ConfessionResult(
                obtained: true,
                type: confessionType,
                narrativeDetails: generateConfessionNarrative(defendant: defendant, type: confessionType)
            )
        } else {
            // Defendant resisted
            return ConfessionResult(
                obtained: false,
                type: .resisted,
                narrativeDetails: generateResistanceNarrative(defendant: defendant, using: &rng)
            )
        }
    }

    /// The marker `SecurityActionService.referForTrial` writes for a hold that
    /// used Full Pressure and still got no confession; cleared when the trial
    /// completes.
    static func pressFullMarkerKey(for defendantId: UUID) -> String {
        "security_press_full_\(defendantId.uuidString)"
    }

    private func calculateResistance(for character: GameCharacter, game: Game) -> Int {
        // High loyalty + low paranoid + moderate competence = more likely to resist
        var resistance = BalanceConfig.confessionBaseResistance  // Base resistance

        // A defendant hardened by Full Pressure in detention resists the court too (10.2).
        if game.variables[Self.pressFullMarkerKey(for: character.id)] == "1" {
            resistance += BalanceConfig.secPressFullResistance
        }

        // Loyal characters resist betraying principles
        resistance += character.personalityLoyal / BalanceConfig.loyaltyResistanceDivisor

        // Less paranoid = less likely to break under pressure
        resistance += (100 - character.personalityParanoid) / BalanceConfig.paranoiaResistanceDivisor

        // Competent characters may calculate odds better
        if character.personalityCompetent > BalanceConfig.competentSurrenderThreshold {
            resistance -= BalanceConfig.competentResistancePenalty  // Smart enough to know resistance is futile
        }

        // Ruthless characters look out for themselves
        if character.personalityRuthless > BalanceConfig.ruthlessCooperationThreshold {
            resistance -= BalanceConfig.ruthlessResistancePenalty  // More likely to implicate others
        }

        return max(BalanceConfig.resistanceMin, min(BalanceConfig.resistanceMax, resistance))
    }

    private func determineConfessionType(for character: GameCharacter, roll: Int, resistance: Int) -> ConfessionType {
        let margin = roll - resistance

        // Large margin = full cooperation
        if margin > BalanceConfig.implicateOthersMarginThreshold && character.personalityRuthless > BalanceConfig.implicateOthersRuthlessThreshold {
            return .implicatedOthers  // Named others to save themselves
        } else if margin > BalanceConfig.scriptedConfessionMargin {
            return .scripted  // Read prepared confession
        } else if margin > 0 && roll < 80 {
            return .recanted  // Confessed but later tried to withdraw
        }

        return .scripted  // Default
    }

    // MARK: - Sentencing

    private func determineSentence(for trial: ShowTrial, game: Game) -> TrialSentence {
        var severityScore = 0

        // Sum charge severity
        for charge in trial.charges {
            severityScore += charge.severity
        }

        // Confession modifiers
        if let confessionType = trial.confessionType {
            let effects = confessionType.effects
            severityScore += effects.sentence
        }

        // Determine sentence based on total severity
        switch severityScore {
        case ...5:
            return .demotion
        case 6...10:
            return .exile
        case 11...15:
            return .imprisonment10
        case 16...20:
            return .imprisonment15
        case 21...25:
            return .imprisonment25
        default:
            return .execution
        }
    }

    // MARK: - Trial Outcome Application

    private func applyTrialOutcome(trial: ShowTrial, game: Game) {
        guard let defendant = game.characters.first(where: { $0.id == trial.defendantId }) else { return }

        // Apply sentence to character
        switch trial.sentence {
        case .execution:
            defendant.status = CharacterStatus.executed.rawValue
            defendant.fateNarrative = "Executed by firing squad following conviction for \(formatCharges(trial.charges))."
            // vacancy fix: position must clear so successor mechanics see the slot as open
            if defendant.positionIndex != nil {
                defendant.previousPositionIndex = defendant.positionIndex
            }
            defendant.positionIndex = nil
            defendant.positionTrack = nil

        case .imprisonment25, .imprisonment15, .imprisonment10:
            defendant.status = CharacterStatus.imprisoned.rawValue
            let years = trial.sentence == .imprisonment25 ? 25 : (trial.sentence == .imprisonment15 ? 15 : 10)
            defendant.fateNarrative = "Sentenced to \(years) years in labor camp for \(formatCharges(trial.charges))."
            defendant.canReturnFlag = trial.sentence == .imprisonment10  // Only 10-year sentences might return
            defendant.returnProbability = trial.sentence == .imprisonment10 ? BalanceConfig.imprisonedReturnProbability : 0
            // vacancy fix: position must clear so successor mechanics see the slot as open
            if defendant.positionIndex != nil {
                defendant.previousPositionIndex = defendant.positionIndex
            }
            defendant.positionIndex = nil
            defendant.positionTrack = nil

        case .exile:
            defendant.status = CharacterStatus.exiled.rawValue
            defendant.fateNarrative = "Exiled to remote region following conviction for \(formatCharges(trial.charges))."
            defendant.canReturnFlag = true
            defendant.returnProbability = BalanceConfig.exiledReturnProbability
            // vacancy fix: position must clear so successor mechanics see the slot as open
            if defendant.positionIndex != nil {
                defendant.previousPositionIndex = defendant.positionIndex
            }
            defendant.positionIndex = nil
            defendant.positionTrack = nil

        case .demotion:
            defendant.status = CharacterStatus.active.rawValue
            defendant.positionIndex = max(0, (defendant.positionIndex ?? 1) - BalanceConfig.demotionRankDrop)
            defendant.fateNarrative = "Demoted and publicly reprimanded for \(formatCharges(trial.charges))."

        case .none:
            break
        }

        defendant.statusChangedTurn = game.turnNumber

        // Apply effects to game stats
        var trialCopy = trial

        // Intimidation from trial
        trialCopy.intimidationGained = calculateIntimidation(trial: trial)
        // Fear breeds compliance — in the people who vote, not in the elite's mood
        NomenklaturaService.shared.applyRepressionFear(
            intensity: trialCopy.intimidationGained / BalanceConfig.intimidationToEliteLoyaltyDivisor, game: game)

        // The trial on society (design §2.4): visible repression on the
        // urban middle, I = intimidation/10, × 0.7 for each trial concluded in
        // the last 8 turns — the spectacle wears off with repetition.
        let recentTrials = concludedTrialTurns(game: game)
            .filter { game.turnNumber - $0 < BalanceConfig.societyShowTrialWindowTurns }
        let repeatDecay = pow(BalanceConfig.societyShowTrialRepeatDecay, Double(recentTrials.count))
        let intimidationIntensity = Double(trialCopy.intimidationGained) / BalanceConfig.societyShowTrialIntimidationDivisor * repeatDecay
        if intimidationIntensity > 0 {
            ControlHooks.enqueueSocietyImpulse(.on(.urbanMiddle, kind: .visibleRepression,
                                                   intensity: intimidationIntensity, visible: true,
                                                   source: "show_trial"), game: game)
        }
        recordConcludedTrial(turn: game.turnNumber, game: game)

        // Martyr effect: the defiant defendant is talked about. The design's
        // "injustice +4 for urbanMiddle and youth" has no restriction-free
        // impulse kind of its own, so it travels as mobilizing news of I 4 on
        // both segments (see LANE-NOTES) in place of the old popularSupport
        // write, which the public ledger would only have faded.
        if trial.confessionType == .resisted || trial.confessionType == .recanted {
            trialCopy.martyrCreated = true
            ControlHooks.enqueueSocietyImpulse(SocietyImpulse(
                kind: .mobilizingNews,
                segmentWeights: [SegmentId.urbanMiddle.rawValue: 1, SegmentId.youth.rawValue: 1],
                regionId: nil,
                intensity: BalanceConfig.societyMartyrNewsIntensity,
                visible: true,
                source: "show_trial_martyr"
            ), game: game)
        }

        // International condemnation
        game.applyStat("internationalStanding", change: -trialCopy.internationalCondemnation)

        // Journal the outcome so the beat is visible even if the queued
        // dynamic event never surfaces.
        switch trial.sentence {
        case .execution:
            logTrialEvent(game, importance: 9, eventType: .death, "\(defendant.name) executed by firing squad following show trial conviction for \(formatCharges(trial.charges)).")
        case .some(let sentence):
            logTrialEvent(game, importance: 7, "Show trial concluded: \(defendant.name) — \(sentence.displayName).")
        case .none:
            break
        }
        if trialCopy.martyrCreated {
            logTrialEvent(game, importance: 6, "\(defendant.name)'s defiance at trial has made them a martyr. Public sympathy stirs.")
        }

        // Update stored trial
        game.updateShowTrial(trialCopy)

        // Mark trial as completed
        game.completeShowTrial(id: trial.id)

        // Prosecution pipeline: close the canonical record — this prosecution
        // is fully resolved. Future actions against this same character
        // (rehabilitated returnees, exiled returns) can open a fresh one.
        ProsecutionPipelineService.shared.close(target: trial.defendantId, in: game)
    }

    // MARK: - Event Generation

    private func generateConfessionExtractionEvent(trial: ShowTrial, game: Game) -> DynamicEvent {
        let defendant = game.characters.first { $0.id == trial.defendantId }
        let name = defendant?.name ?? trial.defendantName

        return DynamicEvent(
            eventType: .ambientTension,
            priority: .elevated,
            title: "Interrogation Proceeds",
            briefText: "\(name) is being questioned by State Security investigators. Methods of persuasion are being applied to obtain a full confession.",
            detailedText: """
            The interrogation of \(name) continues in the basement of the Lubyanka. \
            Investigators report that the subject has been cooperative following the application \
            of appropriate measures. A full confession is expected within days.

            The charges include \(formatCharges(trial.charges)). \
            State Security has indicated that additional co-conspirators may be named \
            during the questioning process.
            """,
            flavorText: "The wheels of socialist justice turn inexorably.",
            initiatingCharacterId: nil,
            relatedCharacterIds: [trial.defendantId],
            turnGenerated: game.turnNumber,
            expiresOnTurn: nil,
            isUrgent: false,
            responseOptions: [
                EventResponse(
                    id: "press_harder",
                    text: "Demand investigators press harder for names of accomplices.",
                    shortText: "Press Harder",
                    effects: ["network": 5, "reputationRuthless": 5],
                    riskLevel: .medium,
                    followUpHint: "Additional targets may be identified."
                ),
                EventResponse(
                    id: "standard_methods",
                    text: "Allow the investigation to proceed at its normal pace.",
                    shortText: "Standard Methods",
                    effects: [:],
                    riskLevel: .low,
                    followUpHint: "The confession will come in time."
                ),
                EventResponse(
                    id: "observe_legality",
                    text: "Remind investigators to observe socialist legality.",
                    shortText: "Observe Legality",
                    effects: ["internationalStanding": 3, "reputationRuthless": -5],
                    riskLevel: .low,
                    followUpHint: "Foreign observers may note the proper procedures."
                )
            ]
        )
    }

    private func generatePublicTrialEvent(
        trial: ShowTrial,
        confessionResult: ConfessionResult,
        game: Game,
        using rng: inout SeededRNG
    ) -> DynamicEvent {
        let defendant = game.characters.first { $0.id == trial.defendantId }
        let name = defendant?.name ?? trial.defendantName
        let title = defendant?.title ?? trial.defendantTitle ?? "former official"

        let confessionNarrative: String
        if confessionResult.obtained {
            confessionNarrative = """
            In a packed courtroom, \(name) confessed to monstrous crimes against the socialist state. \
            \(confessionResult.narrativeDetails)

            Workers attending the trial demanded the harshest possible punishment. \
            The Prosecutor cited irrefutable evidence of \(formatCharges(trial.charges)).
            """
        } else {
            confessionNarrative = """
            Despite intensive questioning, \(name) has refused to confess. \
            \(confessionResult.narrativeDetails)

            The Prosecutor has presented documentary evidence proving guilt beyond doubt. \
            The court will proceed to judgment based on the overwhelming material evidence.
            """
        }

        return DynamicEvent(
            eventType: .urgentInterruption,
            priority: .urgent,
            title: "Public Trial of \(name)",
            briefText: "The trial of \(name), \(title), has begun in the Hall of Columns. The world watches as socialist justice unfolds.",
            detailedText: confessionNarrative,
            flavorText: "\"The People's Court is in session.\"",
            initiatingCharacterId: nil,
            relatedCharacterIds: [trial.defendantId],
            turnGenerated: game.turnNumber,
            expiresOnTurn: nil,
            isUrgent: true,
            responseOptions: [
                EventResponse(
                    id: "demand_death",
                    text: "Publicly demand the ultimate penalty - death to enemies of the people!",
                    shortText: "Demand Death",
                    effects: ["reputationRuthless": 10, "internationalStanding": -5],
                    riskLevel: .medium,
                    followUpHint: "Your ruthlessness will be remembered."
                ),
                EventResponse(
                    id: "let_court_decide",
                    text: "Allow the court to determine the appropriate sentence.",
                    shortText: "Trust the Court",
                    effects: [:],
                    riskLevel: .low,
                    followUpHint: "Socialist legality will be observed."
                ),
                EventResponse(
                    id: "show_mercy",
                    text: "Privately suggest the court consider a lighter sentence.",
                    shortText: "Suggest Leniency",
                    effects: ["reputationLoyal": 5, "reputationRuthless": -10],
                    riskLevel: .high,
                    followUpHint: "Mercy can be mistaken for weakness."
                )
            ]
        )
    }

    private func generateSentencingEvent(trial: ShowTrial, game: Game, using rng: inout SeededRNG) -> DynamicEvent {
        let defendant = game.characters.first { $0.id == trial.defendantId }
        let name = defendant?.name ?? trial.defendantName

        // Calculate preliminary sentence for the event
        let preliminarySentence = determineSentence(for: trial, game: game)

        return DynamicEvent(
            eventType: .ambientTension,
            priority: .elevated,
            title: "Verdict Delivered",
            briefText: "The People's Court has delivered its verdict against \(name).",
            detailedText: """
            After deliberation lasting \(Int.random(in: 15...45, using: &rng)) minutes, the People's Court \
            has reached its verdict. The defendant was found guilty on all counts.

            Sentence: \(preliminarySentence.displayName)

            The prosecutor praised the vigilance of State Security in uncovering this nest of traitors. \
            Workers' delegations attending the trial expressed satisfaction that socialist justice has prevailed.
            """,
            flavorText: "\"The Revolution defends itself.\"",
            initiatingCharacterId: nil,
            relatedCharacterIds: [trial.defendantId],
            turnGenerated: game.turnNumber,
            expiresOnTurn: nil,
            isUrgent: false,
            responseOptions: [
                EventResponse(
                    id: "acknowledge_justice",
                    text: "Express satisfaction that enemies have been brought to justice.",
                    shortText: "Justice Served",
                    effects: ["eliteLoyalty": 3],
                    riskLevel: .low,
                    followUpHint: nil
                ),
                EventResponse(
                    id: "remain_silent",
                    text: "Make no public comment on the verdict.",
                    shortText: "No Comment",
                    effects: [:],
                    riskLevel: .low,
                    followUpHint: nil
                )
            ]
        )
    }

    private func generateTrialConclusionEvent(trial: ShowTrial, game: Game) -> DynamicEvent {
        let defendant = game.characters.first { $0.id == trial.defendantId }
        let name = defendant?.name ?? trial.defendantName
        let sentence = trial.sentence ?? .imprisonment10

        var conclusionText: String
        switch sentence {
        case .execution:
            conclusionText = """
            The sentence against \(name) has been carried out. At dawn, in the courtyard of \
            the Lubyanka, the traitor faced the consequences of betraying the socialist motherland.

            State media reports that \(name)'s final words were incoherent pleas for mercy. \
            The Revolution has defended itself against another enemy.
            """
        case .imprisonment25, .imprisonment15, .imprisonment10:
            let years = sentence == .imprisonment25 ? 25 : (sentence == .imprisonment15 ? 15 : 10)
            conclusionText = """
            \(name) has been transferred to a labor camp in the northern territories to serve \
            a sentence of \(years) years. The former official will contribute to socialist construction \
            through honest labor - something they failed to do in their previous position.
            """
        case .exile:
            conclusionText = """
            \(name) has been exiled to a remote collective farm in Kazakhstan. Stripped of all \
            honors and privileges, the former official will live out their days far from the centers of power.
            """
        case .demotion:
            conclusionText = """
            In an unusual display of socialist mercy, \(name) has been given the opportunity for \
            rehabilitation through honest work. Demoted and publicly reprimanded, the official \
            must prove their worthiness to serve the people.
            """
        }

        return DynamicEvent(
            eventType: .worldNews,
            priority: .normal,
            title: "Case Concluded",
            briefText: "The case of \(name) has reached its conclusion.",
            detailedText: conclusionText,
            flavorText: "\"Let this serve as a warning to all enemies of the people.\"",
            initiatingCharacterId: nil,
            relatedCharacterIds: [trial.defendantId],
            turnGenerated: game.turnNumber,
            expiresOnTurn: nil,
            isUrgent: false,
            responseOptions: [
                EventResponse(
                    id: "acknowledge_conclusion",
                    text: "Note the conclusion and move on. The Party's justice has been served.",
                    shortText: "Acknowledge",
                    effects: [:],
                    riskLevel: .low,
                    followUpHint: nil
                ),
                EventResponse(
                    id: "express_approval",
                    text: "Publicly praise the verdict as a triumph of socialist justice.",
                    shortText: "Praise Verdict",
                    effects: ["eliteLoyalty": 2, "internationalStanding": -1],
                    riskLevel: .low,
                    followUpHint: nil
                ),
                EventResponse(
                    id: "quietly_reflect",
                    text: "Say nothing. In this system, today's judge could be tomorrow's defendant.",
                    shortText: "Stay Silent",
                    effects: [:],
                    riskLevel: .low,
                    followUpHint: nil
                )
            ]
        )
    }

    // MARK: - Helpers

    private func logTrialEvent(_ game: Game, importance: Int, eventType: EventType = .purge, _ summary: String) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: eventType, summary: summary)
        event.importance = importance
        event.game = game
        game.events.append(event)
    }

    private func formatCharges(_ charges: [TrialCharge]) -> String {
        if charges.count == 1 {
            return charges[0].displayName.lowercased()
        } else if charges.count == 2 {
            return "\(charges[0].displayName.lowercased()) and \(charges[1].displayName.lowercased())"
        } else {
            let allButLast = charges.dropLast().map { $0.displayName.lowercased() }.joined(separator: ", ")
            return "\(allButLast), and \(charges[charges.count - 1].displayName.lowercased())"
        }
    }

    private func calculateInternationalCondemnation(for character: GameCharacter, charges: [TrialCharge]) -> Int {
        var condemnation = 0

        // Higher position = more international attention
        condemnation += (character.positionIndex ?? 0) * BalanceConfig.condemnationPerPositionRank

        // Execution-worthy charges draw more scrutiny
        for charge in charges {
            if charge.severity >= BalanceConfig.severeChargeSeverityThreshold {
                condemnation += BalanceConfig.severeChargeCondemnationBonus
            }
        }

        return min(BalanceConfig.maxInternationalCondemnation, condemnation)
    }

    // MARK: - Concluded trials (for the repetition discount, design §2.4)

    /// Turns on which a trial concluded, kept for the repetition window.
    /// Completed trials leave `activeShowTrials`, so this is the only record.
    static let concludedTrialTurnsKey = "show_trial_concluded_turns"

    private func concludedTrialTurns(game: Game) -> [Int] {
        (game.variables[Self.concludedTrialTurnsKey] ?? "")
            .split(separator: ",")
            .compactMap { Int($0) }
    }

    private func recordConcludedTrial(turn: Int, game: Game) {
        var turns = concludedTrialTurns(game: game)
        turns.append(turn)
        turns = turns.filter { turn - $0 < BalanceConfig.societyShowTrialWindowTurns }
        game.variables[Self.concludedTrialTurnsKey] = turns.map(String.init).joined(separator: ",")
    }

    private func calculateIntimidation(trial: ShowTrial) -> Int {
        var intimidation = 0

        // Sentence severity
        switch trial.sentence {
        case .execution:
            intimidation += BalanceConfig.executionIntimidationScore
        case .imprisonment25:
            intimidation += 20
        case .imprisonment15:
            intimidation += 15
        case .imprisonment10:
            intimidation += 10
        case .exile:
            intimidation += 5
        case .demotion:
            intimidation += 2
        case .none:
            break
        }

        // Confession type affects message
        if trial.confessionObtained {
            intimidation += 10  // Shows the system works
        }
        if trial.confessionType == .implicatedOthers {
            intimidation += 15  // Everyone is watching their backs
        }

        return intimidation
    }

    private func generateConfessionNarrative(defendant: GameCharacter, type: ConfessionType) -> String {
        let name = defendant.name

        switch type {
        case .scripted:
            return """
            With head bowed, \(name) read from a prepared statement, confessing to the crimes \
            in detail. The confession was complete and unreserved.
            """
        case .implicatedOthers:
            return """
            In a desperate bid for leniency, \(name) not only confessed but named additional \
            co-conspirators. State Security is following up on these leads. The defendant \
            pleaded for the court's mercy in exchange for this cooperation.
            """
        case .recanted:
            return """
            \(name) initially confessed during questioning but attempted to recant the confession \
            in open court, claiming it was coerced. The court noted this as evidence of continuing \
            counter-revolutionary attitudes and lack of genuine repentance.
            """
        case .resisted:
            return """
            Despite all efforts, \(name) refused to confess, maintaining innocence throughout. \
            This defiance was noted by the court as evidence of hardened counter-revolutionary \
            character.
            """
        }
    }

    private func generateResistanceNarrative(defendant: GameCharacter, using rng: inout SeededRNG) -> String {
        let name = defendant.name

        let narratives = [
            """
            \(name) maintained an attitude of defiance throughout interrogation, refusing to \
            sign any confession despite intensive questioning. The investigators noted a \
            disturbing commitment to counter-revolutionary principles.
            """,
            """
            Throughout the questioning, \(name) remained silent or gave only name and title. \
            Such resistance, while ultimately futile against the weight of evidence, was noted \
            as evidence of the defendant's hardened criminal character.
            """,
            """
            \(name) attempted to turn the interrogation into a political debate, spouting \
            counter-revolutionary slogans and refusing to acknowledge the legitimacy of the \
            charges. This only deepened the severity of the case against them.
            """
        ]

        return narratives.randomElement(using: &rng)!
    }
}
