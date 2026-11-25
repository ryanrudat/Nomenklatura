//
//  MoveListView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the moves the player can make on one person,
//  each priced in Hours with its odds and its organ (Move.swift). Embedded in
//  a person's file (lane B) and in threat cards (lane D), so it is a plain
//  stack that sits inside the host's ScrollView. Owned by lane C.
//
//  Each card shows the move, what it does, the organ that carries it out and
//  that organ's head, the odds and the cost. Unavailable cards are greyed
//  with their reason. Tapping a card opens MoveSheet: confirm, then the
//  result. The Hours on the header update as moves are made.
//

import SwiftUI
import SwiftData

struct MoveListView: View {
    @Bindable var game: Game
    let character: GameCharacter
    /// Only these moves (a threat card's answers), or all of them.
    var kinds: Set<MoveKind>? = nil
    /// Show the "MOVES · 2 Hours left" header.
    var showsHeader: Bool = true
    /// Called after a move is made, with what happened.
    var onMove: ((MoveResult) -> Void)? = nil
    /// When set, a tapped move is handed to the host, which presents the
    /// confirm sheet itself (a screen that already presents several sheets,
    /// like Today, cannot present one from inside its scroll view).
    var onSelect: ((MoveOption) -> Void)? = nil

    @State private var selected: MoveOption?
    @Environment(\.theme) var theme

    var body: some View {
        let options = MoveService.shared.options(for: character, game: game)
            .filter { kinds?.contains($0.kind) ?? true }
        VStack(alignment: .leading, spacing: 8) {
            if showsHeader {
                HStack(alignment: .firstTextBaseline) {
                    Text("MOVES")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(2)
                        .foregroundColor(theme.inkGray)
                    Spacer()
                    Text(MoveOption.hoursLeftText(game.actionPoints))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(game.actionPoints > 0 ? theme.inkBlack : theme.stampRed)
                }
            }
            ForEach(options) { option in
                Button {
                    if let onSelect { onSelect(option) } else { selected = option }
                } label: {
                    MoveCard(option: option, headName: option.organHeadName(in: game))
                }
                .buttonStyle(.plain)
                .disabled(!option.isAvailable)
                .accessibilityHint(option.isAvailable ? "Opens the move to confirm" : (option.unavailableReason ?? ""))
            }
        }
        .sheet(item: $selected) { option in
            MoveSheet(game: game, character: character, option: option, onResult: onMove)
        }
    }
}

// MARK: - Card

/// One move, compact: title and cost, what it does, organ and head, odds.
struct MoveCard: View {
    let option: MoveOption
    let headName: String?
    @Environment(\.theme) var theme

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(MoveService.isHostile(option.kind) ? theme.stampRed : theme.leatherBrown)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(option.title)
                        .font(.system(size: 14, weight: .bold).width(.condensed))
                        .foregroundColor(theme.inkBlack)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(option.hoursText.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(theme.stampRed)
                        if let treasury = option.treasuryText {
                            Text(treasury)
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundColor(theme.inkGray)
                        }
                    }
                }

                Text(option.detail)
                    .font(.system(size: 11).width(.condensed))
                    .foregroundColor(theme.inkBlack.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let organ = option.organ {
                        Text(organLine(organ))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundColor(theme.inkGray)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 4)
                    if let odds = option.oddsText {
                        Text(odds)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(theme.inkBlack)
                    }
                }

                if !option.isAvailable, let reason = option.unavailableReason {
                    Text(reason)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.stampRed)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.agedPaper)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
        .opacity(option.isAvailable ? 1 : 0.55)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func organLine(_ organ: String) -> String {
        guard let headName else { return organ.uppercased() }
        return "\(organ.uppercased()) · \(headName)"
    }
}

// MARK: - Display text (shared by the card and the sheet)

extension MoveOption {
    /// "1 Hour".
    var hoursText: String { hours == 1 ? "1 Hour" : "\(hours) Hours" }

    /// "and 3 treasury", when the move costs treasury: it follows the Hours,
    /// so it reads as part of the price (a plus sign read as a gain).
    var treasuryText: String? { treasury > 0 ? "and \(treasury) treasury" : nil }

    /// "Odds 64%"; for a watch, the chance it goes unnoticed.
    var oddsText: String? {
        guard let odds else { return nil }
        return kind == .watch ? "Unnoticed \(odds)%" : "Odds \(odds)%"
    }

    /// The organ head's name, looked up by templateId.
    func organHeadName(in game: Game) -> String? {
        guard let organHeadId else { return nil }
        return game.characters.first { $0.templateId == organHeadId }?.name
    }

    static func hoursLeftText(_ hours: Int) -> String {
        switch hours {
        case ..<1: return "No Hours left"
        case 1: return "1 Hour left"
        default: return "\(hours) Hours left"
        }
    }
}
