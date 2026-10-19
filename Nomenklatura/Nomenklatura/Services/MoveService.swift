//
//  MoveService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the Chairman's moves (Move.swift). Owned by
//  lane C. Skeleton: signatures only.
//

import Foundation
import SwiftData

@MainActor
final class MoveService {
    static let shared = MoveService()
    private init() {}

    /// The moves the player could make on this character now, priced, with
    /// odds. Draws no RNG.
    func options(for character: GameCharacter, game: Game) -> [MoveOption] {
        // Lane C implements.
        []
    }

    /// Make a move: spend its Hour, run it inside its cause, return what happened.
    func perform(_ option: MoveOption, game: Game, context: ModelContext?) -> MoveResult? {
        // Lane C implements.
        nil
    }
}
