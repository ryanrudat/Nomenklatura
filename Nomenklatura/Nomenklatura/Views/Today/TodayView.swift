//
//  TodayView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the day on one screen (CORE_LOOP_REDESIGN.md
//  §2): the five pressures, the Morning, the Agenda, the Moves, End Turn.
//  Owned by lane D. Skeleton: a placeholder with End Turn, so the loop runs.
//

import SwiftUI

struct TodayView: View {
    @Bindable var game: Game
    let onEndDay: () -> Void
    var onWorldTap: (() -> Void)? = nil
    var onCongressTap: (() -> Void)? = nil
    var onRestart: (() -> Void)? = nil
    var onMainMenu: (() -> Void)? = nil
    var onDeleteAllData: (() -> Void)? = nil
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 16) {
            Text("TODAY")
                .font(.system(size: 22, weight: .black))
                .tracking(3)
            Text(RevolutionaryCalendar.formatTurnWithQuarter(game.turnNumber))
            Button("END TURN", action: onEndDay)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.parchment)
        .onAppear { TodayService.shared.startDay(game: game) }
    }
}
