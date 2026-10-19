//
//  RivalStoryline.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the rival's challenge (plan "the playable
//  slice" §6). Owned by lane E. The skeleton fixes the state's name and the
//  storage key; lane E shapes the acts, beats and endings.
//
//  The rival is whoever the game designates (user decision 2026-10-19), so the
//  beats are keyed by the rival's office. Pacing fits an eight-turn playtest:
//  Act 1 turns 1–2, courting nights 2–4, plenum called night 5, on the Agenda
//  turn 6, the vote night 7, the ending on Morning 8.
//

import Foundation

/// The rival's challenge, stored as JSON in `variables[RivalStorylineState.key]`.
struct RivalStorylineState: Codable, Equatable {
    static let key = "storyline_rival_challenge"

    /// The rival's templateId when the storyline began.
    var rivalId: String
    /// The turn it began.
    var startedTurn: Int
}
