//
//  HeirHandoverSheet.swift
//  Nomenklatura
//
//  The handover decision: your heir, the projected confirmation count, and
//  what each verdict means — then the plenum (SuccessionHandoverService).
//

import SwiftUI

struct HeirHandoverSheet: View {
    @Bindable var game: Game
    let onDecision: (HandoverOutcome) -> Void
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss

    private let service = SuccessionHandoverService.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let heir = service.handoverHeir(game: game) {
                        heirFile(heir)
                        if let projection = service.projectedConfirmation(game: game) {
                            confirmationOdds(projection)
                        }
                        consequences(heir)
                        actions
                    } else {
                        Text("You have no confirmed heir in the Deputy General Secretary's chair.")
                            .font(theme.bodyFont)
                            .foregroundColor(theme.inkGray)
                    }
                }
                .padding(16)
            }
            .background(theme.parchment)
            .navigationTitle("THE SUCCESSION")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Not Yet") { dismiss() }
                }
            }
        }
    }

    private func heirFile(_ heir: GameCharacter) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("YOUR HEIR")
                .font(theme.labelFont)
                .tracking(1.5)
                .foregroundColor(theme.inkGray)
            Text(heir.name)
                .font(theme.headerFont)
                .foregroundColor(theme.inkBlack)
            Text(heir.title ?? "Deputy General Secretary")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
            HStack(spacing: 16) {
                fact("Competence", "\(heir.personalityCompetent)")
                fact("Ambition", "\(heir.personalityAmbitious)")
                fact("Faction", game.factions.first { $0.factionId == heir.factionId }?.name ?? "None")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    private func confirmationOdds(_ projection: (votes: Int, carryChance: Int)) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("THE CONFIRMATION PLENUM")
                .font(theme.labelFont)
                .tracking(1.5)
                .foregroundColor(theme.inkGray)
            Text("\(projection.votes) of \(NomenklaturaCatalog.totalVotes) projected for your heir")
                .font(theme.headerFont)
                .foregroundColor(theme.inkBlack)
            Text("A majority is \(NomenklaturaCatalog.majority). Chance the plenum confirms: \(projection.carryChance)%.")
                .font(theme.bodyFontSmall)
                .foregroundColor(projection.carryChance >= 50 ? theme.inkBlack : theme.stampRed)
            Text("Your endorsement carries part of every official's loyalty to you. The heir's own clients and faction add to it; the rival's people count against.")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func consequences(_ heir: GameCharacter) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("IF CONFIRMED")
                .font(theme.labelFont)
                .tracking(1)
                .foregroundColor(theme.inkBlack)
            Text("You retire to the Central Advisory Council, and the officials you appointed still owe their posts to you. You carry on as \(heir.name): a new reign, a new rival, standing and network carried over at \(Int(BalanceConfig.handoverInheritanceMultiplier * 100))%, and the Central Committee to win over again.")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)
            honorsPreview(exit: .handedOver)
            Text("IF REFUSED")
                .font(theme.labelFont)
                .tracking(1)
                .foregroundColor(theme.inkBlack)
            Text("Your retirement stands as a Survival victory, but the line ends with you.")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)
            honorsPreview(exit: .retired)
        }
    }

    /// What the Party would grant your reign if it closed this way, and what
    /// that does to the heir's start (LegacyService).
    private func honorsPreview(exit: ReignExit) -> some View {
        let honors = LegacyService.preview(game: game, exit: exit)
        let name = SuccessionHandoverService.shared.record(in: game).currentRulerName
        return VStack(alignment: .leading, spacing: 4) {
            Text("THE PARTY'S HONORS · \(honors.tier.title.uppercased())")
                .font(theme.tagFont)
                .tracking(1)
                .foregroundColor(honors.tier == .struck ? theme.stampRed : theme.accentGold)
            Text(LegacyService.resolution(name: name, honors: honors))
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkBlack)
                .fixedSize(horizontal: false, vertical: true)
            if exit == .handedOver, !honors.heirEffects.isEmpty {
                if let line = LegacyService.heirLine(name: name, honors: honors) {
                    Text(line)
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TodayStatChips(changes: honors.heirEffects)
            }
        }
        .padding(.leading, 8)
        .overlay(Rectangle().fill(theme.borderTan).frame(width: 2), alignment: .leading)
    }

    private var actions: some View {
        Button {
            onDecision(service.performHandover(game: game))
        } label: {
            Text("CONVENE THE PLENUM")
                .font(theme.labelFont)
                .tracking(1)
                .foregroundColor(theme.parchment)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(theme.stampRed)
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(theme.tagFont)
                .foregroundColor(theme.inkGray)
            Text(value)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkBlack)
        }
    }
}
