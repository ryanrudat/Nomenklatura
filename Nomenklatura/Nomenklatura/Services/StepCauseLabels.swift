//
//  StepCauseLabels.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the night's steps as causes a player can read
//  ("The economy", "Society", "Rivals and plots"). Owned by lane A.
//
//  GameEngine runs every night step inside `cause(forStep:game:)`. The 47
//  steps share about a dozen labels; each cause keeps the step's name as its
//  id, so the ledger still tells the steps apart (the Morning can merge them
//  by label: `CausalLedger.topCauses(turn:limit:mergingNight:)`). A change a
//  step's engine makes under a cause of its own (a consequence landing, a
//  rival's move expiring, a storyline beat) is recorded under that cause
//  instead: the innermost wins.
//

import Foundation

enum StepCauseLabels {
    /// The labels the night reads under.
    enum Group: String, CaseIterable {
        case economy = "The economy"
        case society = "Society"
        case world = "The world"
        case rivals = "Rivals and plots"
        case board = "The board"
        case cadres = "The cadres"
        case grid = "The Grid"
        case apparatus = "The apparatus"
        case health = "Health and age"
        case regions = "The regions"
        case family = "Your family"
        case earlierDecisions = "Earlier decisions"
        case chance = "Chance"
        case time = "Time"
    }

    /// Where a step's name is not in the table.
    static let fallback: Group = .apparatus

    /// Every night pipeline step (GameEngine `runStep` / `runStepAsync`),
    /// plus the day's upkeep steps a caller may run under a step cause.
    static let groups: [String: Group] = [
        // Before endTurnUpdates (endTurnUpdatesWithContext).
        "processBureauOperations": .apparatus,

        // endTurnUpdates, in pipeline order.
        "trackTurnsAsLeader": .time,
        "regenerateDecreeCharges": .time,
        "trackHighStatStreak": .time,
        "trackPowerConsolidation": .apparatus,
        "applyStatDrift": .time,
        "processChairmanshipTradeoff": .apparatus,
        "processRivalEmergence": .rivals,
        "processRivalMoves": .rivals,
        "processSuccessionRelationships": .cadres,
        "processFallenReturns": .cadres,
        "simulateNPCActions": .rivals,
        "applyRandomEvents": .chance,
        "processInternationalDynamics": .world,
        "processNPCBehaviorSystem": .cadres,
        "processBureauChiefAgency": .apparatus,
        "processPersonalityDrift": .cadres,
        "processEconomicSystem": .economy,
        "applyEconomicPoliticalFeedback": .economy,
        "recordEconomyTreasuryDelta": .economy,
        "processSurveillance": .grid,
        "processThoughtWork": .society,
        "processSocialCredit": .grid,
        "processTechFirms": .grid,
        "processControlTech": .grid,
        "processSociety": .society,
        "processPoliticalAI": .board,
        "processCommitteeRoster": .board,
        "processNomenklatura": .board,
        "processCorruption": .apparatus,
        "processConspiracy": .rivals,
        "advanceStorylines": .rivals,
        "advanceShowTrials": .apparatus,
        "processFamily": .family,
        "processChairmanHealth": .health,
        "processPositionOffers": .board,
        "simulateWorldEvents": .world,
        "processRegionalDynamics": .regions,
        "processIntelligenceLeaks": .apparatus,
        "generateThreatWarnings": .apparatus,
        "pruneProsecutions": .apparatus,
        "processAchievementChecks": .time,
        "generateGridTexture": .grid,
        "recordAllStatHistory": .time,

        // After endTurnUpdates (endTurnUpdatesWithContext).
        "consequencesAndCodexReactions": .earlierDecisions,
        "codexEventMessages": .cadres,
        "recordStatHistory": .time,

        // The day's upkeep (TodayService.startDay / closeDay), for a caller
        // that runs it under a step cause.
        "startDay": .apparatus,
        "closeDay": .apparatus,
    ]

    /// The label a step reads under; "The apparatus" for an unknown name.
    static func label(forStep name: String) -> String {
        (groups[name] ?? fallback).rawValue
    }

    /// The cause a night pipeline step's changes are recorded under.
    static func cause(forStep name: String, game: Game) -> Cause {
        Cause(kind: .night, id: name, label: label(forStep: name), actorId: nil, turn: game.turnNumber)
    }
}
