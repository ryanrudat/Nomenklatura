//
//  CountryView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the Country tab (CORE_LOOP_REDESIGN.md §7):
//  the Grid's society and the Plan's economy under one tab, one picker on
//  top. In the slice the Grid is read for its readings; its orders and the
//  bureau portals wait for step 2 (moves replace them).
//

import SwiftUI

struct CountryView: View {
    @Bindable var game: Game
    var onWorldTap: (() -> Void)? = nil
    var onCongressTap: (() -> Void)? = nil
    @Environment(\.theme) var theme
    @AppStorage("country.section") private var section: String = "society"

    var body: some View {
        Group {
            if section == "economy" {
                EconomicHubView(game: game)
            } else {
                GridView(game: game, onWorldTap: onWorldTap, onCongressTap: onCongressTap)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Country", selection: $section) {
                Text("SOCIETY").tag("society")
                Text("ECONOMY").tag("economy")
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(theme.schemeCard)
        }
    }
}
