//
//  OpinionService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: opinions built on memories (Opinion.swift).
//  Owned by lane B. Skeleton: signatures only.
//

import Foundation

@MainActor
final class OpinionService {
    static let shared = OpinionService()
    private init() {}

    /// A character's opinion of the player (their stanceScore) with every
    /// reason, the lines summing exactly to the score.
    func breakdown(of character: GameCharacter, game: Game) -> OpinionBreakdown {
        // Lane B implements the lines.
        let score = NomenklaturaService.shared.board(in: game).map {
            NomenklaturaService.shared.stanceScore(of: character, board: $0, game: game)
        } ?? 50
        return OpinionBreakdown(characterId: character.templateId, score: score,
                                band: OpinionBand(score: score), lines: [])
    }

    /// The character's remembered changes, newest first.
    func memories(of character: GameCharacter, game: Game) -> [OpinionMemory] {
        // Lane B implements.
        []
    }

    /// The opinion changes recorded under one cause (templateId → stance
    /// points, rounded), for an answered card.
    func stanceChanges(cause: Cause, game: Game) -> [String: Int] {
        // Lane B implements.
        [:]
    }
}
