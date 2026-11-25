//
//  LawDeskPreview.swift
//  Nomenklatura
//
//  The law desk's read of a change before it is filed: the sitting that
//  will hear it, the count with you voting for it, and everything passing
//  it does. All of it comes from LawDeskService, which the sitting and the
//  night follow.
//

import SwiftUI

struct LawDeskPreview: View {
    let law: Law
    let newState: LawState
    let game: Game
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            committeeCard
            effectsCard
        }
    }

    // MARK: At the Committee

    private var committeeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("AT THE COMMITTEE")
            if let sitting = LawDeskService.sittingText(game: game) {
                Text("Heard \(sitting).")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(theme.inkBlack)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let projection = LawDeskService.projectedVote(law: law, newState: newState, game: game) {
                Text(LawDeskService.countText(projection))
                    .font(.system(size: 12))
                    .foregroundColor(projection.projectedPassed == false ? theme.stampRed : theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
                // Your own votes, weighted by your tier, are part of the count.
                if projection.playerVoteWeight > 0 {
                    HStack(spacing: 8) {
                        Text("You · \(projection.playerVoteWeight) vote\(projection.playerVoteWeight == 1 ? "" : "s")")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(theme.inkBlack)
                        Spacer()
                        Text(stanceText(.likelyFor))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(stanceColor(.likelyFor))
                    }
                    .accessibilityElement(children: .combine)
                }
                ForEach(projection.members.filter(\.countsInTally), id: \.characterId) { member in
                    HStack(spacing: 8) {
                        Text(member.characterName + (member.isChair ? " · chair" : ""))
                            .font(.system(size: 12))
                            .foregroundColor(theme.inkBlack)
                        Spacer()
                        Text(stanceText(member.stance))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(stanceColor(member.stance))
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("A reading, not a promise: members can move before the sitting.")
                    .font(.system(size: 10))
                    .italic()
                    .foregroundColor(theme.inkLight)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    // MARK: If it passes

    private var effectsCard: some View {
        let effects = LawDeskService.effects(law: law, newState: newState, game: game)
        return VStack(alignment: .leading, spacing: 8) {
            header("IF IT PASSES")
            if effects.isEmpty {
                Text("Nothing is scheduled.")
                    .font(.system(size: 12))
                    .foregroundColor(theme.inkGray)
            }
            ForEach(Array(effects.enumerated()), id: \.offset) { _, effect in
                VStack(alignment: .leading, spacing: 4) {
                    Text(effect.text)
                        .font(.system(size: 12))
                        .foregroundColor(theme.inkBlack)
                        .fixedSize(horizontal: false, vertical: true)
                    if !effect.changes.isEmpty {
                        TodayStatChips(changes: effect.changes)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    // MARK: Pieces

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .bold))
            .tracking(1)
            .foregroundColor(theme.inkGray)
    }

    private func stanceText(_ stance: VoteProjection.Stance) -> String {
        switch stance {
        case .likelyFor: return "FOR"
        case .likelyAgainst: return "AGAINST"
        case .abstains: return "ABSTAINS"
        case .uncertain: return "UNCERTAIN"
        }
    }

    private func stanceColor(_ stance: VoteProjection.Stance) -> Color {
        switch stance {
        case .likelyFor: return theme.accentGold
        case .likelyAgainst: return theme.stampRed
        case .abstains, .uncertain: return theme.inkLight
        }
    }
}
