//
//  SimulationHarness+Today.swift
//  NomenklaturaTests
//
//  Core-loop redesign, step 1: the harness for the new loop. A TodayStrategy
//  plays the day through TodayService (the Today screen's own entry points),
//  in the screen's order: start the day, answer the Agenda, spend the Hours on
//  moves, end the day (the Committee if due), the night, the next turn.
//  Owned by lane E. Skeleton: the protocol and a runner stub.
//

import Foundation
import SwiftData
@testable import Nomenklatura

/// A strategy for the new loop.
@MainActor
protocol TodayStrategy: PlayerStrategy {
    /// The option to answer an Agenda issue with, or nil to leave it.
    func chooseAgendaOption(_ issue: AgendaIssue, game: Game, rng: inout SeededRNG) -> AgendaOption?
    /// The next move to spend an Hour on, or nil to end the day.
    func nextMove(available: [MoveOption], game: Game, rng: inout SeededRNG) -> MoveOption?
}

extension SimulationRunner {
    /// Play the new loop headlessly. Lane E implements the day; the skeleton
    /// only ends each day and runs the night.
    func runTodayLoop(
        game: Game,
        ladder: [LadderPosition],
        strategy: TodayStrategy,
        seed: UInt64,
        maxTurns: Int,
        trace: Bool,
        observe: ((Game) -> Void)?
    ) async -> SimulationResult {
        var result = SimulationResult(strategyName: strategy.name, seed: seed)
        defer { GameEngine.shared.completeTurnPipeline(game: game) }
        while game.turnNumber <= maxTurns {
            TodayService.shared.startDay(game: game)
            if case .gameEnded(let end) = TurnCoordinator.shared.endDay(game: game, ladder: ladder) {
                result.endReason = end.reason
                result.endStatus = end.result.map { "\($0)" }
                break
            }
            await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: ladder, context: context)
            let end = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
            result.turnsPlayed = game.turnNumber
            observe?(game)
            if end.gameOver {
                result.endReason = end.reason
                result.endStatus = end.result.map { "\($0)" }
                break
            }
            _ = TurnCoordinator.shared.advanceToNextTurn(game: game, ladder: ladder)
        }
        return result
    }
}
