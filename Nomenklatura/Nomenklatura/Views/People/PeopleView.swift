//
//  PeopleView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: People (CORE_LOOP_REDESIGN.md §4, §7): the
//  principals in the cast's order, each with their opinion of the player,
//  their want, and their move if one is under way. Each opens their file.
//  The Board (appointments) and the Removed stay one tap away. Owned by
//  lane B.
//

import SwiftUI

struct PeopleView: View {
    @Bindable var game: Game
    /// Opens the Removed (the memorial of the fallen).
    var onFallenTap: (() -> Void)? = nil
    @Environment(\.theme) var theme
    @State private var showingBoard = false

    var body: some View {
        NavigationStack {
            ZStack {
                theme.parchment.ignoresSafeArea()

                VStack(spacing: 0) {
                    ScreenHeader(title: "People", subtitle: "Who is with you, and why")
                    actionBar

                    let principals = game.todayPrincipals()
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            legend
                            ForEach(principals, id: \.id) { character in
                                NavigationLink {
                                    PersonFileView(game: game, character: character)
                                } label: {
                                    PersonRow(game: game, character: character)
                                }
                                .buttonStyle(.plain)
                            }
                            if principals.isEmpty {
                                Text("No one of consequence remains.")
                                    .font(theme.bodyFontSmall)
                                    .foregroundColor(theme.inkGray)
                                    .padding(.top, 24)
                            }
                        }
                        .padding(15)
                    }
                    .scrollIndicators(.hidden)
                    .safeAreaInset(edge: .bottom) {
                        Color.clear.frame(height: 100)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        // The file's Back control takes its colour from the stack.
        .tint(theme.accentGold)
        .sheet(isPresented: $showingBoard) {
            ScrollView {
                NomenklaturaBoardView(game: game)
                    .padding(.horizontal, 15)
                    .padding(.top, 12)
                    .padding(.bottom, 40)
            }
            .background(theme.parchment.ignoresSafeArea())
            .sheetCloseBar { showingBoard = false }
        }
    }

    // MARK: - Header buttons

    private var actionBar: some View {
        HStack(spacing: 10) {
            barButton("BOARD", systemImage: "rectangle.3.group") { showingBoard = true }
            if let onFallenTap {
                barButton("THE REMOVED", systemImage: "person.crop.rectangle.stack", action: onFallenTap)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 8)
        .background(theme.parchment)
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme.borderTan).frame(height: 1)
        }
    }

    private func barButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(theme.stampFont)
                    .tracking(1.2)
            }
            .foregroundColor(theme.stampRed)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(theme.parchmentDark)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.stampRed.opacity(0.6), lineWidth: 1))
            .cornerRadius(4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var legend: some View {
        HStack(spacing: 6) {
            Text("OPINION OF YOU")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.2)
                .foregroundColor(theme.inkLight)
            Spacer()
            Text("55+ WITH YOU · 45 OR LESS AGAINST")
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.6)
                .foregroundColor(theme.inkLight)
        }
        .padding(.bottom, 2)
    }
}

// MARK: - One principal

private struct PersonRow: View {
    let game: Game
    let character: GameCharacter
    @Environment(\.theme) var theme

    var body: some View {
        let service = OpinionService.shared
        let breakdown = service.breakdown(of: character, game: game)
        let want = service.want(of: character, game: game)
        let move = service.pendingMoves(by: character, game: game).first
        let bandColor = breakdown.band.color(in: theme)

        HStack(alignment: .top, spacing: 12) {
            PortraitView(templateId: character.templateId, name: character.name, width: 52, height: 65, ring: bandColor)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(character.name)
                        .font(theme.labelFont)
                        .fontWeight(.bold)
                        .foregroundColor(theme.inkBlack)
                    ForEach(PersonTags.tags(for: character, game: game), id: \.self) { tag in
                        PersonTagStamp(text: tag)
                    }
                }
                if let title = service.title(of: character, game: game) {
                    Text(title)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                        .lineLimit(2)
                }
                Text(want.text)
                    .font(want.isKnown ? theme.bodyFontSmall : theme.bodyFontSmall.italic())
                    .foregroundColor(want.isKnown ? theme.inkBlack : theme.inkLight)
                    .fixedSize(horizontal: false, vertical: true)
                if let move {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9))
                        Text(move.headline)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(2)
                    }
                    .foregroundColor(theme.stampRed)
                }
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(breakdown.score)")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundColor(bandColor)
                Text(breakdown.band.label.uppercased())
                    .font(.system(size: 8, weight: .bold))
                    .tracking(0.8)
                    .foregroundColor(bandColor)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(theme.inkLight)
                .padding(.top, 8)
        }
        .padding(12)
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.parchmentDark)
        .overlay(alignment: .leading) {
            Rectangle().fill(bandColor).frame(width: 4)
        }
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.borderTan, lineWidth: 1))
        .cornerRadius(4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the file")
    }
}

// MARK: - Shared pieces (People and the person's file)

/// A square badge of initials, ringed in the band's ink.
struct PersonInitialsBadge: View {
    let name: String
    let color: Color
    var size: CGFloat = 42
    @Environment(\.theme) var theme

    private var initials: String {
        let parts = name.split(separator: " ").filter { !$0.isEmpty }
        if parts.count >= 2, let first = parts.first?.first, let last = parts.last?.first {
            return "\(first)\(last)".uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.38, weight: .black).width(.condensed))
            .foregroundColor(theme.parchment)
            .frame(width: size, height: size)
            .background(theme.concreteGray)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(color, lineWidth: 2))
            .cornerRadius(2)
            .accessibilityHidden(true)
    }
}

/// The few words stamped beside a name: rival, patron, client, heir.
enum PersonTags {
    @MainActor
    static func tags(for character: GameCharacter, game: Game) -> [String] {
        var tags: [String] = []
        if character.isRival { tags.append("RIVAL") }
        if character.isPatron { tags.append("PATRON") }
        if let board = NomenklaturaService.shared.board(in: game),
           board.patronOf[character.id.uuidString] == NomenklaturaService.playerPatron {
            tags.append("YOUR CLIENT")
        }
        if NomenklaturaService.shared.heir(in: game)?.id == character.id { tags.append("HEIR") }
        return tags
    }
}

struct PersonTagStamp: View {
    let text: String
    @Environment(\.theme) var theme

    var body: some View {
        Text(text)
            .font(.system(size: 8, weight: .black))
            .tracking(0.8)
            .foregroundColor(theme.stampRed)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(theme.stampRed, lineWidth: 1))
    }
}
