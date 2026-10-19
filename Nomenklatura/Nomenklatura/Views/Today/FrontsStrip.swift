//
//  FrontsStrip.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): the five pressures across the top
//  of Today (CORE_LOOP_REDESIGN.md §3), replacing the stat bar. Each chip is
//  a face, a short status and a danger color; a clock shows when something
//  is coming. Tapping a chip opens its breakdown.
//

import SwiftUI

struct FrontsStrip: View {
    let game: Game
    let fronts: [FrontReading]
    let onTap: (FrontReading) -> Void
    @Environment(\.theme) var theme

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(fronts) { reading in
                Button {
                    onTap(reading)
                } label: {
                    FrontChip(game: game, reading: reading)
                }
                .buttonStyle(.plain)
            }
        }
        // The strip is as tall as its tallest chip, and every chip matches it.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(theme.cardstock)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.leatherBrown.opacity(0.25))
                .frame(height: 1)
        }
    }
}

struct FrontChip: View {
    let game: Game
    let reading: FrontReading
    @Environment(\.theme) var theme

    static func symbol(for kind: FrontKind) -> String {
        switch kind {
        case .committee: return "building.columns.fill"
        case .rival: return "person.fill.questionmark"
        case .street: return "person.3.fill"
        case .purse: return "banknote.fill"
        case .patron: return "hand.raised.fill"
        }
    }

    static func shortTitle(for kind: FrontKind) -> String {
        switch kind {
        case .committee: return "COMMITTEE"
        case .rival: return "RIVAL"
        case .street: return "STREET"
        case .purse: return "PURSE"
        case .patron: return "PATRON"
        }
    }

    var body: some View {
        let color = TodayPalette.dangerColor(reading.danger, theme: theme)
        VStack(spacing: 3) {
            TodayFaceBadge(game: game, characterId: reading.faceId, label: reading.kind.title,
                           symbol: Self.symbol(for: reading.kind), size: 26)
            Text(Self.shortTitle(for: reading.kind))
                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                .tracking(0.5)
                .foregroundColor(theme.inkBlack)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(reading.status)
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(theme.inkGray)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            if let clock = reading.clock {
                Text(clock.uppercased())
                    .font(.system(size: 7, weight: .heavy, design: .monospaced))
                    .foregroundColor(theme.stampRed)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Capsule()
                .fill(color)
                .frame(height: 3)
        }
        .padding(.horizontal, 3)
        .padding(.top, 5)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .frame(maxWidth: .infinity, minHeight: 92, maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 4).fill(theme.agedPaper))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(color.opacity(0.55), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(reading.kind.title): \(reading.status)\(reading.clock.map { ", \($0)" } ?? "")")
        .accessibilityHint("Shows why it stands there")
    }
}
