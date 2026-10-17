//
//  MinistryViews.swift
//  Nomenklatura
//
//  The board's economic posts on the Gosplan screens: who runs each
//  ministry and what that does to the economy every turn. Every number here
//  comes from MinistryEconomy / EconomyService.sectorOutlook — the same
//  functions the turn applies.
//

import SwiftUI

private func signed(_ value: Int) -> String {
    value > 0 ? "+\(value)" : "\(value)"
}

/// One sector's ministry in a single line, for the sector cards:
/// "COLLINS (HEAVY INDUSTRY) · EFFICIENCY +2/TURN · INVESTMENT 110%".
struct SectorMinistryLine: View {
    let sector: EconomicSector
    let game: Game
    @Environment(\.theme) var theme

    var body: some View {
        if let effect = MinistryEconomy.effect(for: sector, in: game) {
            HStack(spacing: 4) {
                Image(systemName: effect.isVacant ? "person.crop.circle.badge.exclamationmark" : "person.crop.circle")
                    .font(.system(size: 9))
                    .foregroundColor(effect.isVacant ? theme.stampRed : theme.inkGray)
                Text(lineText(effect))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundColor(effect.isVacant ? theme.stampRed : theme.inkGray)
                    .lineLimit(2)
            }
        }
    }

    private func lineText(_ effect: MinistryEffect) -> String {
        let who = effect.holder?.name ?? "VACANT"
        return "\(who) · EFFICIENCY \(signed(effect.efficiencyDrift))/TURN · INVESTMENT \(effect.investmentPercent)%"
    }
}

/// The ministry block of the sector detail sheet: the post, its holder, what
/// they do to the sector each turn, and where the sector is heading.
struct SectorMinistrySection: View {
    let sector: EconomicSector
    let game: Game
    @Environment(\.theme) var theme

    var body: some View {
        let outlook = EconomyService.shared.sectorOutlook(for: sector, game: game)
        VStack(alignment: .leading, spacing: 8) {
            Text("MINISTRY")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            if let effect = MinistryEconomy.effect(for: sector, in: game) {
                Text(effect.postTitle.uppercased())
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.inkBlack)
                if let minister = effect.holder {
                    Text("\(minister.name) — competence \(minister.personalityCompetent), corruption \(minister.personalityCorrupt)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(theme.inkGray)
                } else {
                    Text("VACANT — nobody is answerable for this sector.")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.stampRed)
                }

                effectRow("Efficiency", "\(signed(effect.efficiencyDrift))/turn", bad: effect.efficiencyDrift < 0)
                effectRow("Investment landed", "\(effect.investmentPercent)% of inflow", bad: effect.investmentPercent < 100)
                if !effect.isVacant {
                    let chance = max(0, effect.paddingChance + MinistryEconomy.gosplanPressure(in: game))
                    effectRow("Pads its returns", "\(chance)%/turn", bad: chance >= 20)
                }
                effectRow("Action roll", "×\(String(format: "%.2f", MinistryEconomy.executionModifier(for: sector, in: game)))",
                          bad: MinistryEconomy.executionModifier(for: sector, in: game) < 1)
            } else {
                Text("No ministry is answerable for this sector.")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(theme.inkGray)
            }

            Divider().background(theme.borderTan)

            Text("SETTLING TOWARD")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundColor(theme.inkGray)
            Text("Production \(outlook.productionTarget) · morale \(outlook.moraleTarget) · efficiency \(outlook.efficiencyTarget)\(outlook.ministerEfficiencyDrift != 0 ? " (\(signed(outlook.ministerEfficiencyDrift))/turn from the ministry)" : "")")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(theme.inkBlack)
            Text("Investment: +\(outlook.investmentInflow) inflow, −\(outlook.investmentDepreciation) depreciation a turn")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(theme.inkGray)
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.borderTan, lineWidth: 1))
    }

    private func effectRow(_ label: String, _ value: String, bad: Bool) -> some View {
        HStack {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundColor(theme.inkGray)
            Spacer()
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(bad ? theme.stampRed : theme.inkBlack)
        }
    }
}

/// The Council of Ministers panel on the Sectors tab: the posts whose
/// effects reach beyond one sector.
struct MinistriesCard: View {
    let game: Game
    @Environment(\.theme) var theme

    var body: some View {
        if NomenklaturaService.shared.board(in: game) != nil {
            VStack(alignment: .leading, spacing: 8) {
                Text("THE MINISTRIES")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                row(postId: MinistryEconomy.gosplanPostId,
                    effect: "Padding pressure \(signed(MinistryEconomy.gosplanPressure(in: game)))% on every ministry and region")
                row(postId: MinistryEconomy.financePostId,
                    effect: financeText)
                row(postId: MinistryEconomy.agriculturePostId,
                    effect: "Grain extraction \(MinistryEconomy.agricultureGrainPercent(in: game))%")
                row(postId: MinistryEconomy.internalAffairsPostId,
                    effect: "Regional instability \(signed(MinistryEconomy.internalAffairsInstability(in: game)))")

                AdvisorNote(text: "Every sector answers to a post on the board. A competent, clean minister lifts efficiency every turn and lands the investment you budget; a corrupt one skims it and pads the returns the Plan is judged on. An empty ministry drifts. Appointments are economic policy, Comrade Chairman.")
            }
            .padding(12)
            .background(theme.parchment)
            .overlay(Rectangle().stroke(theme.inkGray.opacity(0.35), lineWidth: 1))
        }
    }

    private var financeText: String {
        let leak = MinistryEconomy.treasuryLeakage(in: game)
        let warning = MinistryEconomy.creditWarningThreshold(in: game).map { "warns at credit \($0)/100" } ?? "no credit warning"
        return "Treasury leakage −\(leak)/turn · \(warning)"
    }

    private func row(postId: String, effect: String) -> some View {
        let holder = MinistryEconomy.occupancy(of: postId, in: game).character
        let title = NomenklaturaCatalog.post(postId)?.title ?? postId
        return VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(theme.inkBlack)
            Text("\(holder?.name ?? "VACANT") — \(effect)")
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(holder == nil ? theme.stampRed : theme.inkGray)
        }
    }
}
