//
//  PersonFileView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: one person's file: their opinion of the player
//  with every reason, what they remember, their want, their move or scheme if
//  known, and the moves the player can make on them (MoveListView, lane C).
//  Owned by lane B.
//

import SwiftUI

struct PersonFileView: View {
    @Bindable var game: Game
    let character: GameCharacter
    @Environment(\.theme) var theme

    var body: some View {
        let service = OpinionService.shared
        let breakdown = service.breakdown(of: character, game: game)
        let memories = service.memories(of: character, game: game)
        let want = service.want(of: character, game: game)
        let moves = service.pendingMoves(by: character, game: game)
        let scheme = service.schemeLine(of: character, game: game)
        let bandColor = breakdown.band.color(in: theme)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(bandColor: bandColor)
                opinion(breakdown, bandColor: bandColor)
                OpinionBreakdownView(breakdown: breakdown)
                memoriesSection(memories)
                wantSection(want)
                doingSection(moves: moves, scheme: scheme)
                movesSection
            }
            .padding(15)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            Color.clear.frame(height: 100)
        }
        .background(theme.parchment.ignoresSafeArea())
        .navigationTitle("File")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(theme.parchmentDark, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        // The bar is near-black: a light title and light controls on it.
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("FILE")
                    .font(BroadcastType.display(18))
                    .tracking(1.5)
                    .foregroundColor(theme.inkBlack)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .tint(theme.accentGold)
    }

    // MARK: - Header

    private func header(bandColor: Color) -> some View {
        HStack(alignment: .top, spacing: 14) {
            PortraitView(templateId: character.templateId, name: character.name, width: 96, height: 120, ring: bandColor)
            VStack(alignment: .leading, spacing: 4) {
                Text(character.name)
                    .font(theme.headerFont)
                    .foregroundColor(theme.inkBlack)
                if let title = OpinionService.shared.title(of: character, game: game) {
                    Text(title)
                        .font(theme.labelFont)
                        .foregroundColor(theme.inkGray)
                }
                if let faction = factionName {
                    Text(faction.uppercased())
                        .font(theme.tagFont)
                        .tracking(1)
                        .foregroundColor(theme.inkLight)
                }
                let tags = PersonTags.tags(for: character, game: game)
                if !tags.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(tags, id: \.self) { PersonTagStamp(text: $0) }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var factionName: String? {
        guard let factionId = character.factionId else { return nil }
        return game.factions.first { $0.factionId == factionId }?.name
    }

    // MARK: - Opinion

    private func opinion(_ breakdown: OpinionBreakdown, bandColor: Color) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text("\(breakdown.score)")
                .font(.system(size: 44, weight: .black, design: .monospaced))
                .foregroundColor(bandColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(breakdown.band.label.uppercased())
                    .font(theme.stampFont)
                    .tracking(1.5)
                    .foregroundColor(bandColor)
                Text("Opinion of you. 55 or more votes with you; 45 or less votes against.")
                    .font(.system(size: 10))
                    .foregroundColor(theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(theme.parchmentDark)
        .overlay(alignment: .leading) {
            Rectangle().fill(bandColor).frame(width: 4)
        }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.borderTan, lineWidth: 1))
        .cornerRadius(4)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Memories

    private func memoriesSection(_ memories: [OpinionMemory]) -> some View {
        section("MEMORIES") {
            if memories.isEmpty {
                quiet("Nothing on record yet.")
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(memories.enumerated()), id: \.element.id) { index, memory in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(RevolutionaryCalendar.formatTurnShort(memory.turn))
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundColor(theme.inkLight)
                                .frame(width: 72, alignment: .leading)
                            Text(memory.cause.label)
                                .font(theme.bodyFontSmall)
                                .foregroundColor(theme.inkBlack)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Text(OpinionBreakdownView.signed(memory.stanceDelta))
                                .font(theme.statFont)
                                .foregroundColor(memory.stanceDelta >= 0 ? theme.approvedGreen : theme.stampRed)
                        }
                        .padding(.vertical, 5)
                        .overlay(alignment: .top) {
                            if index > 0 { Rectangle().fill(theme.borderTan).frame(height: 0.5) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    // MARK: - Want

    private func wantSection(_ want: PersonWant) -> some View {
        section("WANTS") {
            Text(want.text)
                .font(want.isKnown ? theme.bodyFont : theme.bodyFont.italic())
                .foregroundColor(want.isKnown ? theme.inkBlack : theme.inkLight)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Move or scheme

    private func doingSection(moves: [RivalMove], scheme: String?) -> some View {
        section("UNDER WAY") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(moves) { move in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(move.headline)
                            .font(theme.labelFont)
                            .fontWeight(.bold)
                            .foregroundColor(theme.stampRed)
                        Text(move.body)
                            .font(theme.bodyFontSmall)
                            .foregroundColor(theme.inkBlack)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(deadline(move))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(theme.inkGray)
                    }
                }
                if let scheme {
                    Text(scheme)
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkBlack)
                }
                if moves.isEmpty && scheme == nil {
                    quiet("Schemes unknown. Pull the file or put under watch.")
                }
            }
        }
    }

    private func deadline(_ move: RivalMove) -> String {
        let left = move.deadlineTurn - game.turnNumber
        if left <= 0 { return "Answer due this quarter." }
        return "Answer due by \(RevolutionaryCalendar.formatTurnShort(move.deadlineTurn))."
    }

    // MARK: - Moves (lane C)

    private var movesSection: some View {
        section("YOUR MOVES", trailing: "HOURS LEFT: \(max(0, game.actionPoints))") {
            MoveListView(game: game, character: character, showsHeader: false)
        }
    }

    // MARK: - Pieces

    private func section<Content: View>(_ title: String, trailing: String? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(theme.stampFont)
                    .tracking(1.5)
                    .foregroundColor(theme.inkBlack)
                Spacer()
                if let trailing {
                    Text(trailing)
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1)
                        .foregroundColor(theme.stampRed)
                }
            }
            Rectangle().fill(theme.inkBlack).frame(height: 1)
            content()
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text)
            .font(theme.bodyFontSmall.italic())
            .foregroundColor(theme.inkLight)
    }
}
