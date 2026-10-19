//
//  PersonFileView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: one person's file: their opinion of the player
//  with every reason, their want, their move if known, and the moves the
//  player can make on them (MoveListView, lane C). Owned by lane B.
//  Skeleton: name, title and the moves.
//

import SwiftUI

struct PersonFileView: View {
    @Bindable var game: Game
    let character: GameCharacter
    @Environment(\.theme) var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(character.name).font(.title2.bold())
                if let title = character.title { Text(title) }
                MoveListView(game: game, character: character)
            }
            .padding(16)
        }
    }
}
