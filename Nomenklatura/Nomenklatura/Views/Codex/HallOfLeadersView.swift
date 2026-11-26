//
//  HallOfLeadersView.swift
//  Nomenklatura
//
//  The Great Hall's wall of the line's rulers: each closed reign's portrait,
//  the monument that bears the name and the Thought cadres study, as the
//  Party granted them (LegacyService). A reign struck from the record keeps
//  its place on the wall as an empty frame. Opened from the Record.
//

import SwiftUI

struct HallOfLeadersView: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                HallOfLeadersWall(game: game)
                    .padding(16)
            }
            .background(theme.parchment.ignoresSafeArea())
            .navigationTitle("Hall of Leaders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// The wall itself: every closed reign, then the ruler whose portrait waits.
struct HallOfLeadersWall: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private var record: DynastyRecord { SuccessionHandoverService.shared.record(in: game) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("The Central Committee hangs a ruler's portrait when the reign closes, and decides what else the name is given.")
                .font(theme.tagFont)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)

            if record.chapters.isEmpty {
                Text("No portrait hangs here yet.")
                    .font(theme.bodyFont)
                    .foregroundColor(theme.inkGray)
                    .padding(.vertical, 20)
            }
            ForEach(Array(record.chapters.enumerated()), id: \.offset) { _, chapter in
                ruler(chapter)
            }
            current
        }
    }

    // MARK: - A ruler

    private func ruler(_ chapter: DynastyChapter) -> some View {
        let honors = chapter.honors
        let struck = honors?.tier == .struck
        return HStack(alignment: .top, spacing: 12) {
            frame(for: chapter, struck: struck)
            VStack(alignment: .leading, spacing: 4) {
                Text(chapter.name)
                    .font(theme.headerFont)
                    .strikethrough(struck, color: theme.stampRed)
                    .foregroundColor(struck ? theme.inkLight : theme.inkBlack)
                Text(years(chapter))
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
                Text(chapter.ending)
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
                if let honors {
                    Text(honors.tier.title.uppercased())
                        .font(theme.tagFont)
                        .tracking(1)
                        .foregroundColor(struck ? theme.stampRed : theme.accentGold)
                    if let monument = honors.monument {
                        label("building.2.fill", monument.prefix(1).uppercased() + monument.dropFirst())
                    }
                    if let thought = honors.thought {
                        label("book.closed.fill", thought)
                        ForEach(honors.teachings, id: \.self) { teaching in
                            Text("· \(teaching)")
                                .font(theme.bodyFontSmall)
                                .italic()
                                .foregroundColor(theme.inkBlack)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if struck {
                        Text("The portraits came down, and the name left the textbooks.")
                            .font(theme.bodyFontSmall)
                            .foregroundColor(theme.inkGray)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// The portrait, or the empty frame of a struck reign.
    @ViewBuilder
    private func frame(for chapter: DynastyChapter, struck: Bool) -> some View {
        if struck {
            Rectangle()
                .stroke(theme.inkLight, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .frame(width: 64, height: 80)
                .overlay(Text("—").font(theme.headerFont).foregroundColor(theme.inkLight))
                .accessibilityLabel("An empty frame")
        } else {
            PortraitView(templateId: templateId(for: chapter.name), name: chapter.name, width: 64, height: 80,
                         ring: chapter.honors?.tier == .revered ? theme.accentGold : nil)
        }
    }

    /// The current ruler, whose portrait is not hung until the reign closes.
    private var current: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(theme.parchmentDark)
                .frame(width: 64, height: 80)
                .overlay(Rectangle().stroke(theme.borderTan, style: StrokeStyle(lineWidth: 1, dash: [2, 3])))
            VStack(alignment: .leading, spacing: 4) {
                Text(record.currentRulerName)
                    .font(theme.headerFont)
                    .foregroundColor(theme.inkBlack)
                Text("Ruling since the \(RevolutionaryCalendar.formatTurnWithQuarter(record.currentRulerStartTurn)). The wall is waiting.")
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
    }

    // MARK: - Pieces

    private func label(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(theme.accentGold)
            Text(text)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkBlack)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func years(_ chapter: DynastyChapter) -> String {
        let start = RevolutionaryCalendar.yearFromTurn(chapter.startTurn)
        let end = RevolutionaryCalendar.yearFromTurn(chapter.endTurn)
        let span = start == end ? RevolutionaryCalendar.format(start) : RevolutionaryCalendar.formatRange(start, end)
        return "\(span) · \(chapter.turnsRuled) quarter\(chapter.turnsRuled == 1 ? "" : "s")"
    }

    /// A ruler who was a character (an heir) has their portrait.
    private func templateId(for name: String) -> String? {
        game.characters.first { $0.name == name && !$0.templateId.hasPrefix("dynasty_predecessor") }?.templateId
    }
}
