//
//  AgendaIssueSheet.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): one Agenda issue and its answers
//  (CORE_LOOP_REDESIGN.md §2 beat 2). Every answer shows who gains and who
//  loses (faces with their opinion change), what it costs and gains, its
//  other costs in words, and its odds when it can fail. CONFIRM is pinned
//  at the bottom once an answer is chosen, so it never scrolls under the
//  tab bar (the tab bar hides while this is up).
//

import SwiftUI

struct AgendaIssueSheet: View {
    let game: Game
    let issue: AgendaIssue
    let onConfirm: (String) -> Void
    let onClose: () -> Void
    @Environment(\.theme) var theme
    @State private var selectedOptionId: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .accessibilityLabel("Close")
                    .padding(.horizontal)
                    .padding(.vertical, 6)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header
                        Text(issue.body)
                            .font(theme.narrativeFont)
                            .foregroundColor(theme.inkBlack)
                            .fixedSize(horizontal: false, vertical: true)

                        if let costs = issue.ifUnanswered {
                            AgendaLapseLine(costs: costs)
                        }

                        TodaySectionHeader(title: "YOUR ANSWER")
                        ForEach(issue.options) { option in
                            AgendaOptionCard(game: game, option: option, isSelected: selectedOptionId == option.id) {
                                withAnimation(.easeInOut(duration: 0.15)) { selectedOptionId = option.id }
                            }
                        }
                    }
                    .padding(16)
                }
                .safeAreaInset(edge: .bottom) {
                    if let selectedOptionId {
                        Button {
                            onConfirm(selectedOptionId)
                        } label: {
                            Text("CONFIRM")
                                .font(.system(size: 14, weight: .heavy))
                                .tracking(3)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(RoundedRectangle(cornerRadius: 4).fill(theme.stampRed))
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(theme.parchment.shadow(.drop(radius: 6)))
                    }
                }
                .background(theme.parchment)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TodayFaceBadge(game: game, characterId: issue.presenterId, label: issue.presenterName, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(issue.presenterName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(theme.inkBlack)
                    if let title = issue.presenterTitle {
                        Text(title)
                            .font(.system(size: 11))
                            .foregroundColor(theme.inkGray)
                    }
                }
                Spacer()
                Text(AgendaIssueCard.sourceTag(issue.source))
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.stampRed)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(theme.stampRed, lineWidth: 1.5))
                    .rotationEffect(.degrees(-3))
            }
            Text(issue.title)
                .font(.system(size: 19, weight: .bold).width(.condensed))
                .foregroundColor(theme.inkBlack)
                .fixedSize(horizontal: false, vertical: true)
            if let followUp = issue.followUpTo {
                Text("Follow-up to “\(followUp)”")
                    .font(.system(size: 11, weight: .semibold))
                    .italic()
                    .foregroundColor(theme.leatherBrown)
            }
        }
    }
}

/// One answer: its label, who gains and loses, its costs and gains, its odds.
struct AgendaOptionCard: View {
    let game: Game
    let option: AgendaOption
    let isSelected: Bool
    let onSelect: () -> Void
    @Environment(\.theme) var theme

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 16))
                        .foregroundColor(isSelected ? theme.stampRed : theme.leatherBrown)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(option.label)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(theme.inkBlack)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if let detail = option.detail {
                            Text(detail)
                                .font(.system(size: 11))
                                .foregroundColor(theme.inkGray)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                    if let odds = option.odds {
                        Text("\(odds)%")
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                            .foregroundColor(odds >= 60 ? theme.approvedGreen : odds >= 40 ? theme.bronzeGold : theme.urgentRed)
                            .accessibilityLabel("Odds \(odds) percent")
                    }
                }

                if !option.stakeholders.isEmpty {
                    let ordered = option.stakeholders.sorted { lhs, rhs in
                        // Losers first: the cost is the point.
                        if (lhs.stanceDelta < 0) != (rhs.stanceDelta < 0) { return lhs.stanceDelta < 0 }
                        return abs(lhs.stanceDelta) > abs(rhs.stanceDelta)
                    }
                    TodayFlowLayout(spacing: 4) {
                        ForEach(ordered) { stakeholder in
                            TodayStanceChip(game: game, characterId: stakeholder.characterId,
                                            delta: stakeholder.stanceDelta, note: stakeholder.note)
                        }
                    }
                    let notes = ordered.compactMap { stakeholder -> String? in
                        guard let note = stakeholder.note, !note.isEmpty else { return nil }
                        let name = game.characters.first { $0.templateId == stakeholder.characterId }?.name ?? "?"
                        return "\(name): \(note)"
                    }
                    if !notes.isEmpty {
                        Text(notes.joined(separator: " · "))
                            .font(.system(size: 10))
                            .italic()
                            .foregroundColor(theme.inkGray)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                TodayStatChips(changes: option.statEffects)

                ForEach(option.costLines, id: \.self) { line in
                    HStack(alignment: .top, spacing: 5) {
                        Text("—")
                        Text(line)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.system(size: 11))
                    .foregroundColor(theme.leatherBrown)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isSelected ? theme.cardstock : theme.agedPaper)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? theme.stampRed : theme.leatherBrown.opacity(0.25), lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
