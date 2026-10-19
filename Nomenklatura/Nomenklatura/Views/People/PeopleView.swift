//
//  PeopleView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: People (CORE_LOOP_REDESIGN.md §4, §7): the
//  principals, each with their opinion of the player and why. Owned by lane B.
//  Skeleton: the list, with each person's file.
//

import SwiftUI

struct PeopleView: View {
    @Bindable var game: Game
    /// Opens the Removed (the memorial of the fallen).
    var onFallenTap: (() -> Void)? = nil
    @Environment(\.theme) var theme

    var body: some View {
        NavigationStack {
            List(game.todayPrincipals(), id: \.id) { character in
                NavigationLink(character.name) {
                    PersonFileView(game: game, character: character)
                }
            }
            .navigationTitle("People")
        }
    }
}
