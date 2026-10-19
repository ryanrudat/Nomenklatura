//
//  OpinionBreakdownView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: why a person sees the player as they do. Every
//  line of their opinion (OpinionService.breakdown), summing to the score:
//  what they owe by their standing, what they remember, and older history.
//  Owned by lane B.
//

import SwiftUI

extension OpinionBand {
    /// The band's ink: green with you, red against, grey undecided.
    func color(in theme: CampaignTheme) -> Color {
        switch self {
        case .with: return theme.approvedGreen
        case .undecided: return theme.inkGray
        case .against: return theme.stampRed
        }
    }
}

struct OpinionBreakdownView: View {
    let breakdown: OpinionBreakdown
    @Environment(\.theme) var theme

    /// A signed stance value: "+10", "−4", "0" (a true minus sign).
    static func signed(_ value: Int) -> String {
        if value > 0 { return "+\(value)" }
        if value < 0 { return "\u{2212}\(-value)" }
        return "0"
    }

    /// A signed memory value: whole points, or one decimal under a point.
    static func signed(_ value: Double) -> String {
        let rounded = value.rounded()
        if abs(value - rounded) < 0.05 || abs(value) >= 1 { return signed(Int(rounded)) }
        let text = String(format: "%.1f", abs(value))
        return value < 0 ? "\u{2212}\(text)" : "+\(text)"
    }

    private var standing: [OpinionLine] { breakdown.lines.filter { $0.kind == .structural } }
    private var remembered: [OpinionLine] { breakdown.lines.filter { $0.kind == .memory } }
    private var older: [OpinionLine] { breakdown.lines.filter { $0.kind == .remainder } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionLabel("STANDING")
            ForEach(standing) { line in row(line, isFirst: line.id == standing.first?.id) }

            if !remembered.isEmpty {
                sectionLabel("REMEMBERED")
                ForEach(remembered) { line in row(line, isFirst: false) }
            }

            if !older.isEmpty {
                sectionLabel("BEFORE THE RECORD")
                ForEach(older) { line in row(line, isFirst: false) }
            }

            Rectangle()
                .fill(theme.inkBlack)
                .frame(height: 1.5)
                .padding(.top, 8)

            HStack(alignment: .firstTextBaseline) {
                Text("OPINION OF YOU")
                    .font(theme.stampFont)
                    .tracking(1.5)
                    .foregroundColor(theme.inkBlack)
                Spacer()
                Text(breakdown.band.label.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1)
                    .foregroundColor(breakdown.band.color(in: theme))
                Text("\(breakdown.score)")
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                    .foregroundColor(breakdown.band.color(in: theme))
            }
            .padding(.top, 8)
            .accessibilityElement(children: .combine)
        }
        .padding(12)
        .background(theme.parchmentDark)
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.borderTan, lineWidth: 1))
        .cornerRadius(4)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .tracking(1.5)
            .foregroundColor(theme.inkLight)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    private func row(_ line: OpinionLine, isFirst: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(line.label)
                    .font(line.kind == .remainder ? theme.bodyFontSmall.italic() : theme.bodyFontSmall)
                    .foregroundColor(line.kind == .remainder ? theme.inkGray : theme.inkBlack)
                    .fixedSize(horizontal: false, vertical: true)
                if let turn = line.turn {
                    Text(RevolutionaryCalendar.formatTurnShort(turn))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(theme.inkLight)
                }
            }
            Spacer(minLength: 8)
            Text(line.id == "baseline" ? "\(line.value)" : Self.signed(line.value))
                .font(theme.statFont)
                .foregroundColor(valueColor(line))
        }
        .padding(.vertical, 5)
        .overlay(alignment: .top) {
            if !isFirst { Rectangle().fill(theme.borderTan).frame(height: 0.5) }
        }
        .accessibilityElement(children: .combine)
    }

    private func valueColor(_ line: OpinionLine) -> Color {
        if line.id == "baseline" || line.value == 0 { return theme.inkGray }
        return line.value > 0 ? theme.approvedGreen : theme.stampRed
    }
}
