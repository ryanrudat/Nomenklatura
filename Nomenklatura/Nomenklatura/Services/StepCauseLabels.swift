//
//  StepCauseLabels.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the night's steps as causes a player can read
//  ("The economy", "Society", "Rivals"). Owned by lane A. Skeleton: the
//  step's own name as its label.
//

import Foundation

enum StepCauseLabels {
    /// The cause a night pipeline step's changes are recorded under.
    static func cause(forStep name: String, game: Game) -> Cause {
        Cause(kind: .night, id: name, label: name, actorId: nil, turn: game.turnNumber)
    }
}
