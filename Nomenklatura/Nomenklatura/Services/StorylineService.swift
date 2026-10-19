//
//  StorylineService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: authored storylines on the existing engines
//  (plan "the playable slice" §6). Owned by lane E. Skeleton: signatures only.
//
//  The night step `advanceStorylines` (GameEngine, layout "4") calls
//  `advanceNight`; it does nothing in the classic loop. Day-side, the Today
//  screen asks for the storyline's Agenda issues, its Morning cards and its
//  reading of the Rival front.
//

import Foundation

@MainActor
final class StorylineService: AgendaIssueProvider {
    static let shared = StorylineService()
    private init() {}

    /// The night's beat: advance the rival's challenge one turn.
    func advanceNight(game: Game) {
        guard game.isTodayLoop else { return }
        // Lane E implements.
    }

    /// The storyline's issues for today's Agenda.
    func agendaIssues(game: Game) -> [AgendaIssue] {
        // Lane E implements.
        []
    }

    /// Answer a storyline issue inside its cause; return the outcome text.
    func answer(issue: AgendaIssue, option: AgendaOption, game: Game) -> String {
        // Lane E implements.
        ""
    }

    /// The storyline's cards for this Morning.
    func morningCards(game: Game) -> [MorningCard] {
        // Lane E implements.
        []
    }

    /// The Rival front's reading, or nil to let FrontsService read the rival
    /// from the board alone.
    func rivalFront(game: Game) -> FrontReading? {
        // Lane E implements.
        nil
    }
}
