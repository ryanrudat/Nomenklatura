//
//  TodayService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the one entry point for each day action in the
//  new loop, shared by the Today screen and the simulation harness, so the two
//  can never play the day in different orders (plan "the playable slice" §5).
//  Owned by lane D. Skeleton: signatures only.
//

import Foundation
import SwiftData

@MainActor
final class TodayService {
    static let shared = TodayService()
    private init() {}

    /// Start the day once a turn: the turn's upkeep (`TurnCoordinator.startTurn`),
    /// the documents, the Hours, the phase back to the day.
    func startDay(game: Game) {
        // Lane D implements.
    }

    /// The five pressures.
    func fronts(game: Game) -> [FrontReading] {
        // Lane D implements.
        []
    }

    /// "Since last quarter".
    func morning(game: Game) -> [MorningCard] {
        // Lane D implements.
        []
    }

    /// Today's 2–4 decisions, still open.
    func agenda(game: Game) -> [AgendaIssue] {
        // Lane D implements.
        []
    }

    /// Answer an Agenda issue.
    func answer(issueId: String, optionId: String, game: Game, context: ModelContext?) -> AgendaAnswer? {
        // Lane D implements.
        nil
    }

    /// Before the night: file the documents the day did not show, so no
    /// hidden expiry or neglect penalty lands.
    func closeDay(game: Game) {
        // Lane D implements.
    }
}
