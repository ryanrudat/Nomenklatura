//
//  PersistentStatBar.swift
//  Nomenklatura
//
//  Phase 2.6: always-visible critical stats banner. The audit's
//  #4 UX issue was that treasury/stability/popular support live
//  buried in the Ledger tab — the player has to leave the active
//  Desk view to check them, breaking decision flow. This bar sticks
//  to the top of the Desk so the Chairman can always read the room.
//

import SwiftUI

struct PersistentStatBar: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                statCell(label: "TRES", value: game.treasury, icon: "dollarsign.circle.fill", critical: 25, low: 40)
                divider
                statCell(label: "STAB", value: game.stability, icon: "shield.fill", critical: 25, low: 40)
                divider
                statCell(label: "POP", value: game.popularSupport, icon: "person.3.fill", critical: 30, low: 50)
                divider
                statCell(label: "MIL", value: game.militaryLoyalty, icon: "shield.checkered", critical: 30, low: 50)
                divider
                apCell
            }
            .padding(.vertical, 8)

            // Your own position: the stats three of the losses are decided
            // on (core-loop redesign, step 0). Rival threat reads the other
            // way: high is bad.
            HStack(spacing: 0) {
                positionCell(label: "STANDING", value: game.standing,
                             danger: game.standing <= BalanceConfig.standingDismissalThreshold + 10,
                             warn: game.standing <= 30)
                divider
                positionCell(label: "PATRON", value: game.patronFavor,
                             danger: game.patronFavor <= BalanceConfig.patronPurgeLossThreshold + 10,
                             warn: game.patronFavor <= 35)
                divider
                positionCell(label: "RIVAL", value: game.rivalThreat,
                             danger: game.rivalThreat >= BalanceConfig.assassinationRivalThreat - 15,
                             warn: game.rivalThreat >= 60)
                divider
                positionCell(label: "NETWORK", value: game.network,
                             danger: game.network <= BalanceConfig.assassinationNetworkThreshold,
                             warn: game.network <= 30)
            }
            .padding(.vertical, 5)
            .background(theme.schemeText.opacity(0.04))

            if let warning = lossWarning {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                    Text(warning)
                        .font(.system(size: 11, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .foregroundColor(theme.sovietRed)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(theme.sovietRed.opacity(0.10))
            }
        }
        .background(theme.schemeCard)
        .overlay(
            Rectangle()
                .fill(theme.sovietRed)
                .frame(height: 2),
            alignment: .top
        )
    }

    private func statCell(label: String, value: Int, icon: String, critical: Int, low: Int) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9))
                    .foregroundColor(color(for: value, critical: critical, low: low))
                Text(label)
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .tracking(1.2)
                    .foregroundColor(theme.schemeText.opacity(0.6))
            }
            Text("\(value)")
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(color(for: value, critical: critical, low: low))
        }
        .frame(maxWidth: .infinity)
    }

    private var apCell: some View {
        VStack(spacing: 2) {
            Text("AP")
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .tracking(1.2)
                .foregroundColor(theme.accentGold.opacity(0.7))
            Text("\(game.actionPoints)")
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(theme.accentGold)
        }
        .frame(maxWidth: .infinity)
    }

    private func positionCell(label: String, value: Int, danger: Bool, warn: Bool) -> some View {
        let tint = danger ? theme.sovietRed : (warn ? theme.warningAmber : theme.schemeText.opacity(0.75))
        return HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .tracking(1)
                .foregroundColor(theme.schemeText.opacity(0.55))
            Text("\(value)")
                .font(.system(size: 12, weight: .black, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(tint)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// The nearest personal loss, in plain words, when one is close; nil otherwise.
    private var lossWarning: String? {
        if game.patronFavor <= BalanceConfig.patronPurgeLossThreshold + 10 {
            return "Your patron's favor is \(game.patronFavor). Below \(BalanceConfig.patronPurgeLossThreshold), the patron turns on you."
        }
        if game.standing <= BalanceConfig.standingDismissalThreshold + 10 {
            return "Your standing is \(game.standing). Below \(BalanceConfig.standingDismissalThreshold), you are quietly removed."
        }
        if game.rivalThreat >= BalanceConfig.assassinationRivalThreat - 15 {
            let unprotected = game.network <= BalanceConfig.assassinationNetworkThreshold
            return "Rival threat is \(game.rivalThreat). At \(BalanceConfig.assassinationRivalThreat), your rivals can bring you down"
                + (unprotected ? ", and your network (\(game.network)) is too thin to stop them."
                               : " if your network falls to \(BalanceConfig.assassinationNetworkThreshold) or below.")
        }
        return nil
    }

    private var divider: some View {
        Rectangle()
            .fill(theme.schemeBorder)
            .frame(width: 1, height: 24)
    }

    private func color(for value: Int, critical: Int, low: Int) -> Color {
        if value <= critical { return theme.sovietRed }
        if value <= low      { return theme.warningAmber }
        return theme.successGreen
    }
}
