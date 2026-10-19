//
//  MoveListView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the moves the player can make on one person,
//  each priced in Hours with its odds and its organ (Move.swift). Embedded in
//  a person's file (lane B) and in threat cards (lane D). Owned by lane C.
//  Skeleton: the list of options.
//

import SwiftUI
import SwiftData

struct MoveListView: View {
    @Bindable var game: Game
    let character: GameCharacter
    @Environment(\.modelContext) private var modelContext
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(MoveService.shared.options(for: character, game: game)) { option in
                Button(option.title) {
                    _ = MoveService.shared.perform(option, game: game, context: modelContext)
                }
                .disabled(!option.isAvailable)
            }
        }
    }
}
