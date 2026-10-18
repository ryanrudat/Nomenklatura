//
//  GridOrdersBlock.swift
//  Nomenklatura
//
//  The GRID ORDERS block of the directive phase (design §7.1.7 "Why
//  drafts"): the agency orders drafted on the Grid, each with its price,
//  signed here through GridOrderService.sign (Grid points first, then the
//  general pool; a refused order refunds) or discarded. An order the owner
//  refuses now shows the owner's reason and cannot be signed. Sits above
//  the bureau list in DirectivePhaseView. Unsigned orders lapse at turn end.
//

import SwiftUI

struct GridOrdersBlock: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    /// The last signature's outcome, by order id, with the owner's reason
    /// when it was refused.
    @State private var outcome: (id: String, signed: Bool, reason: String?)?

    var body: some View {
        let service = GridOrderService.shared
        let orders = service.drafts(in: game)
        let gridPoints = service.gridPoints(in: game)

        VStack(spacing: 0) {
            HStack {
                Rectangle()
                    .fill(theme.accentGold.opacity(0.3))
                    .frame(height: 1)

                Text("GRID ORDERS")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.accentGold)
                    .fixedSize()

                Rectangle()
                    .fill(theme.accentGold.opacity(0.3))
                    .frame(height: 1)
            }
            .padding(.vertical, 8)

            HStack(spacing: 6) {
                ForEach(0..<max(BalanceConfig.gridDirectivePointCap, 1), id: \.self) { index in
                    Image(systemName: index < gridPoints ? "seal.fill" : "seal")
                        .font(.system(size: 11))
                        .foregroundColor(index < gridPoints ? theme.accentGold : theme.carbonCopy.opacity(0.35))
                }
                Text("GRID POINTS \(gridPoints) · SPENT FIRST, THEN DIRECTIVE AUTHORITY")
                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.carbonCopy)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
            }
            .padding(.bottom, 6)

            if orders.isEmpty {
                Text("NO ORDERS DRAFTED ON THE GRID")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.carbonCopy.opacity(0.8))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else {
                ForEach(orders) { order in
                    orderRow(order)
                }

                Text("UNSIGNED ORDERS LAPSE AT TURN END · NO UNDO AFTER SIGNING")
                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.carbonCopy.opacity(0.7))
                    .padding(.vertical, 6)
            }

            if let outcome, !outcome.signed {
                Text("ORDER REFUSED · NOTHING SPENT\(outcome.reason.map { " · \($0.uppercased())" } ?? "")")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.sovietRed)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
            } else if outcome?.signed == true {
                Text("ORDER SIGNED")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.approvedGreen)
                    .padding(.bottom, 6)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .background(theme.cardstock)
        .overlay(
            Rectangle()
                .stroke(theme.accentGold.opacity(0.2), lineWidth: 1)
        )
    }

    private func orderRow(_ order: GridOrder) -> some View {
        let canAfford = GridOrderService.shared.canAfford(order, game: game)
        let locked = GridOrderService.shared.lockReason(for: order, game: game)
        let canSign = canAfford && locked == nil
        let title = order.societyMove.map { GridSocietyLevers.title(for: $0) } ?? order.leverId
        let ownerColor = theme.accentGold

        return HStack(spacing: 10) {
            Image(systemName: "person.3")
                .font(.system(size: 12))
                .foregroundColor(ownerColor)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.inkBlack)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                HStack(spacing: 6) {
                    Text(order.owner.uppercased())
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .foregroundColor(ownerColor)
                    Text("\(order.dp) DP\(order.treasury > 0 ? " + \(order.treasury) TREASURY" : "")")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.carbonCopy)
                        .lineLimit(1)
                        .fixedSize()
                    Text("DRAFTED T\(order.turn)")
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.carbonCopy.opacity(0.8))
                }

                if let locked {
                    Text(locked.uppercased())
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.sovietRed)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !canAfford {
                    Text("NOT ENOUGH DIRECTIVE POINTS")
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.sovietRed)
                }
            }

            Spacer()

            Button {
                GridOrderService.shared.discard(order, game: game)
                outcome = nil
            } label: {
                Text("DISCARD")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.carbonCopy)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(theme.agedPaper)
            }
            .buttonStyle(.plain)

            Button {
                guard canSign else { return }
                let service = GridOrderService.shared
                let signed = service.sign(order, game: game)
                outcome = (order.id, signed, signed ? nil : service.lockReason(for: order, game: game))
            } label: {
                Text("SIGN")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(canSign ? .white : theme.carbonCopy)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(canSign ? theme.sovietRed : theme.agedPaper)
            }
            .buttonStyle(.plain)
            .disabled(!canSign)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
        .background(ownerColor.opacity(0.04))
    }
}
