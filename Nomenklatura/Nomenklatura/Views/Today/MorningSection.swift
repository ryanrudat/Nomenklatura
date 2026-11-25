//
//  MorningSection.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): "Since last quarter"
//  (CORE_LOOP_REDESIGN.md §2 beat 1). Each card: a face, what changed, and
//  its because line.
//

import SwiftUI

struct MorningSection: View {
    let game: Game
    let cards: [MorningCard]
    /// Whether a card leads somewhere (it shows a chevron and can be tapped).
    var opens: (MorningCard) -> Bool = { _ in false }
    /// A tapped card: its front's breakdown, or the answers to a rival's move.
    var onOpen: (MorningCard) -> Void = { _ in }
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TodaySectionHeader(title: game.turnNumber <= 1 ? "YOUR FIRST BULLETIN" : "TONIGHT'S BULLETIN",
                               trailing: cards.isEmpty ? nil : "\(cards.count) STOR\(cards.count == 1 ? "Y" : "IES")")

            if cards.isEmpty {
                Text("A quiet quarter. Nothing on the record moved overnight.")
                    .font(.system(size: 12))
                    .italic()
                    .foregroundColor(theme.inkGray)
                    .padding(.vertical, 4)
            } else {
                ForEach(cards) { card in
                    if opens(card) {
                        Button {
                            onOpen(card)
                        } label: {
                            MorningCardView(game: game, card: card, opens: true)
                        }
                        .buttonStyle(.plain)
                    } else {
                        MorningCardView(game: game, card: card)
                    }
                }
            }
        }
    }
}

struct MorningCardView: View {
    let game: Game
    let card: MorningCard
    /// Shows the chevron of a card that leads somewhere.
    var opens = false
    @Environment(\.theme) var theme

    var body: some View {
        let accent = card.importance >= 8 ? theme.heroRed : theme.accentGold
        HStack(alignment: .top, spacing: 12) {
            Rectangle().fill(accent).frame(width: 4)

            TodayFaceBadge(game: game, characterId: card.faceId, label: card.faceLabel, size: 40)

            VStack(alignment: .leading, spacing: 4) {
                Text(card.faceLabel.uppercased())
                    .font(BroadcastType.label(11))
                    .tracking(1.2)
                    .foregroundColor(accent)
                    .lineLimit(1)
                Text(card.headline)
                    .font(.system(size: 16, weight: .bold).width(.condensed))
                    .foregroundColor(theme.inkBlack)
                    .fixedSize(horizontal: false, vertical: true)
                if let because = card.because, !because.isEmpty {
                    Text(because)
                        .font(.system(size: 13))
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // The ledger's cards already say their changes in the headline.
                if !card.changes.isEmpty, !card.headline.contains(StatDescriptions.changeList(card.changes)) {
                    TodayStatChips(changes: card.changes)
                }
            }
            Spacer(minLength: 0)
            if opens {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(accent)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 12)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.parchmentDark)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
