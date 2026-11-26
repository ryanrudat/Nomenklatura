//
//  AgendaSection.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): the day's decisions
//  (CORE_LOOP_REDESIGN.md §2 beat 2). An open issue is a person bringing a
//  problem; tapping it opens the issue with its answers. An answered issue
//  stays on the page as an answered card: what happened and what it changed
//  (the outcome screen is gone).
//

import SwiftUI

struct AgendaSection: View {
    let game: Game
    let issues: [AgendaIssue]
    let answered: [TodayAnsweredIssue]
    let isLoading: Bool
    let onOpen: (AgendaIssue) -> Void
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TodaySectionHeader(title: "ON YOUR DESK", trailing: issues.isEmpty ? nil : "\(issues.count) OPEN")

            ForEach(issues) { issue in
                Button {
                    onOpen(issue)
                } label: {
                    AgendaIssueCard(game: game, issue: issue)
                }
                .buttonStyle(.plain)
            }

            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Sasha is preparing the day's briefing…")
                        .font(.system(size: 12))
                        .italic()
                        .foregroundColor(theme.inkGray)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(TodayPaper())
            }

            ForEach(answered) { record in
                AgendaAnsweredCard(game: game, record: record)
            }

            if issues.isEmpty && answered.isEmpty && !isLoading {
                Text("Nothing waits on the Chairman's signature today.")
                    .font(.system(size: 12))
                    .italic()
                    .foregroundColor(theme.inkGray)
            }
        }
    }
}

/// An open issue on the page.
struct AgendaIssueCard: View {
    let game: Game
    let issue: AgendaIssue
    @Environment(\.theme) var theme

    var body: some View {
        // Everyone the answers move, losers first: the stakes at a glance.
        let movers = Self.movers(issue)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TodayFaceBadge(game: game, characterId: issue.presenterId, label: issue.presenterName, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(issue.presenterName)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(theme.inkBlack)
                    if let title = issue.presenterTitle {
                        Text(title)
                            .font(.system(size: 10))
                            .foregroundColor(theme.inkGray)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text(Self.sourceTag(issue.source))
                    .font(BroadcastType.label(11))
                    .tracking(1.5)
                    .foregroundColor(issue.source.isStaged ? .white : Color(hex: "0D0204"))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(issue.source.isStaged ? theme.stampRedDark : theme.accentGold)
            }

            Text(issue.title.uppercased())
                .font(BroadcastType.display(24))
                .foregroundColor(theme.inkBlack)
                .fixedSize(horizontal: false, vertical: true)

            if let followUp = issue.followUpTo {
                Text("Follow-up to “\(followUp)”")
                    .font(.system(size: 10, weight: .semibold))
                    .italic()
                    .foregroundColor(theme.leatherBrown)
            }

            Text(issue.body)
                .font(.system(size: 12))
                .foregroundColor(theme.inkGray)
                .lineLimit(3)

            if let costs = issue.ifUnanswered {
                AgendaLapseLine(costs: costs)
            }

            HStack(spacing: 6) {
                Text("\(issue.options.count) ANSWERS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.inkBlack)
                if !movers.isEmpty {
                    Text("· AT STAKE:")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.inkGray)
                    HStack(spacing: -6) {
                        ForEach(movers.prefix(5), id: \.self) { id in
                            TodayFaceBadge(game: game, characterId: id, label: id, size: 20)
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(theme.leatherBrown)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(issue.source.isStaged ? theme.heroRed.opacity(0.7) : theme.borderTan, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the matter and its answers")
    }

    static func sourceTag(_ source: AgendaSource) -> String {
        switch source {
        case .storyline: return "THE RIVAL"
        case .scenario: return "BRIEFING"
        case .document: return "DOCUMENT"
        case .congress: return "THE CONGRESS"
        }
    }

    /// The characters any answer moves, in first-seen order.
    static func movers(_ issue: AgendaIssue) -> [String] {
        var seen: [String] = []
        for option in issue.options {
            for stakeholder in option.stakeholders where !seen.contains(stakeholder.characterId) {
                seen.append(stakeholder.characterId)
            }
        }
        return seen
    }
}

/// An answered issue: the answer, what happened, and what it changed.
struct AgendaAnsweredCard: View {
    let game: Game
    let record: TodayAnsweredIssue
    @Environment(\.theme) var theme
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.title)
                        .font(.system(size: 15, weight: .bold).width(.condensed))
                        .foregroundColor(theme.inkBlack)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(record.optionLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(theme.leatherBrown)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text("ANSWERED")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .tracking(1.5)
                    .foregroundColor(theme.approvedGreen)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(theme.approvedGreen, lineWidth: 1.5))
                    .rotationEffect(.degrees(-4))
            }

            if !record.outcomeText.isEmpty {
                Text(record.outcomeText)
                    .font(.system(size: 13))
                    .foregroundColor(theme.inkBlack)
                    .lineLimit(expanded ? nil : 4)
                    .fixedSize(horizontal: false, vertical: true)
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() } }
            }

            TodayStatChips(changes: record.statChanges)

            let stances = record.stanceChanges.filter { $0.value != 0 }
            if !stances.isEmpty {
                TodayFlowLayout(spacing: 4) {
                    ForEach(TodayPalette.castOrdered(Array(stances.keys), game: game), id: \.self) { id in
                        TodayStanceChip(game: game, characterId: id, delta: stances[id] ?? 0)
                    }
                }
            }

            if record.statChanges.isEmpty && stances.isEmpty {
                Text("No change on the record yet.")
                    .font(.system(size: 10))
                    .italic()
                    .foregroundColor(theme.inkGray)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TodayPaper(accent: theme.approvedGreen))
    }
}

/// What an open issue costs if the day ends with it unanswered: the charge
/// `TodayService.closeDay` makes, named before it lands (pillar 4).
struct AgendaLapseLine: View {
    let costs: [String: Int]
    @Environment(\.theme) var theme

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Text("IF UNANSWERED")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundColor(theme.stampRed)
                .fixedSize()
            TodayStatChips(changes: costs)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("If unanswered: \(StatDescriptions.changeList(costs))")
    }
}
