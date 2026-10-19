//
//  TurnCoordinator+Today.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: how the new loop's day ends (plan "the
//  playable slice" §5 "Phases"). The day is one screen: the Morning, the
//  Agenda, the Moves. Ending it checks for a loss, holds the Standing
//  Committee's meeting if one is due (its own screen, unchanged), and then
//  hands over to the night: the existing end-of-turn pipeline, with its
//  recovery, loss and heir checks. The classic phases (outcome, directives,
//  personal actions) are never entered. `PhaseAdvance` and the classic
//  transitions are untouched.
//

import Foundation

enum TodayAdvance {
    /// The game is over; the caller routes to succession or the end.
    case gameEnded(GameEndCheck)
    /// The Standing Committee meets first; its screen hands over to the night.
    case enteredStandingCommittee
    /// Run the night.
    case readyForNight
}

extension TurnCoordinator {
    /// End the day: file what the day did not show, check for a loss, then
    /// the Committee if one is due and has not met today, else the night.
    func endDay(game: Game, ladder: [LadderPosition]) -> TodayAdvance {
        TodayService.shared.closeDay(game: game)

        let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
        if endCheck.gameOver {
            return .gameEnded(endCheck)
        }

        if game.intVariable(TodayLoop.committeeTurnKey) != game.turnNumber,
           StandingCommitteeMeetingService.shared.shouldHaveMeeting(game: game) {
            game.setIntVariable(TodayLoop.committeeTurnKey, game.turnNumber)
            game.phase = GamePhase.standingCommittee.rawValue
            return .enteredStandingCommittee
        }

        game.phase = GamePhase.briefing.rawValue
        return .readyForNight
    }
}
