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
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TodaySectionHeader(title: game.turnNumber <= 1 ? "THE FIRST MORNING" : "SINCE LAST QUARTER")

            if cards.isEmpty {
                Text("A quiet quarter. Nothing on the record moved overnight.")
                    .font(.system(size: 12))
                    .italic()
                    .foregroundColor(theme.inkGray)
                    .padding(.vertical, 4)
            } else {
                ForEach(cards) { card in
                    MorningCardView(game: game, card: card)
                }
            }
        }
    }
}

struct MorningCardView: View {
    let game: Game
    let card: MorningCard
    @Environment(\.theme) var theme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            TodayFaceBadge(game: game, characterId: card.faceId, label: card.faceLabel, size: 32)

            VStack(alignment: .leading, spacing: 5) {
                Text(card.faceLabel.uppercased())
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .tracking(1.2)
                    .foregroundColor(theme.inkGray)
                    .lineLimit(1)
                Text(card.headline)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(theme.inkBlack)
                    .fixedSize(horizontal: false, vertical: true)
                if let because = card.because, !because.isEmpty {
                    Text(because)
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundColor(theme.leatherBrown)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // The ledger's cards already say their changes in the headline.
                if !card.changes.isEmpty, !card.headline.contains(StatDescriptions.changeList(card.changes)) {
                    TodayStatChips(changes: card.changes)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TodayPaper(accent: card.importance >= 8 ? theme.stampRed : nil))
        .accessibilityElement(children: .combine)
    }
}
