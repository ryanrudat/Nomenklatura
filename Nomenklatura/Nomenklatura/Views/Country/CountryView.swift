//
//  CountryView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the Country tab (CORE_LOOP_REDESIGN.md §7):
//  the Grid's society and the Plan's economy under one tab, one switch on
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
            HStack(spacing: 0) {
                sectionButton("SOCIETY", tag: "society")
                Rectangle().fill(theme.borderTan).frame(width: 1)
                sectionButton("ECONOMY", tag: "economy")
            }
            .frame(height: 44)
            .background(theme.parchment)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.borderTan).frame(height: 1) }
        }
    }

    /// One half of the switch: gold and underlined when it is on screen.
    private func sectionButton(_ title: String, tag: String) -> some View {
        let isOn = section == tag
        return Button {
            section = tag
        } label: {
            Text(title)
                .font(BroadcastType.display(18))
                .tracking(1.5)
                .foregroundColor(isOn ? theme.accentGold : theme.inkLight)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(isOn ? theme.accentGold : .clear).frame(height: 2)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
