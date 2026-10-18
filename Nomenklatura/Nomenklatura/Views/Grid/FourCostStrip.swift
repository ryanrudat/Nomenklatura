//
//  FourCostStrip.swift
//  Nomenklatura
//
//  Four labeled meters, one per cost every control tool states (design
//  §7.1.7 "The lever contract"): FISCAL, INFORMATIONAL, AGENT, BACKLASH,
//  each in the owner's words, with the "if overused" line beneath. Reused
//  by every confirmation sheet and detail sheet on the Grid. A meter's
//  pips (0–3) are the Grid's reading of how heavy that cost is; the
//  sentence is the owner's.
//

import SwiftUI

/// How heavy each of the four costs is, 0 (none) to 3 (heavy), for the
/// strip's meters. Presentation only: the owner's sentences are the price.
struct FourCostLevels: Equatable {
    var fiscal: Int
    var informational: Int
    var agent: Int
    var backlash: Int

    static let maxLevel = 3
}

struct FourCostStrip: View {
    let costs: FourCosts
    var levels: FourCostLevels? = nil
    var compact: Bool = false
    @Environment(\.theme) var theme

    private var cells: [(label: String, icon: String, color: Color, text: String, level: Int?)] {
        [
            ("FISCAL", "banknote", Color(hex: "4A7C59"), costs.fiscal, levels?.fiscal),
            ("INFORMATIONAL", "eye.trianglebadge.exclamationmark", Color(hex: "1565C0"), costs.informational, levels?.informational),
            ("AGENT", "person.badge.key", Color(hex: "5D4037"), costs.agent, levels?.agent),
            ("BACKLASH", "flame", theme.sovietRed, costs.backlash, levels?.backlash),
        ]
    }

    /// The meter: a pip per level, filled to the cost's weight; a plain rule
    /// when no level is given.
    @ViewBuilder
    private func meter(level: Int?, color: Color) -> some View {
        if let level {
            HStack(spacing: 2) {
                ForEach(0..<FourCostLevels.maxLevel, id: \.self) { index in
                    Rectangle()
                        .fill(index < level ? color : color.opacity(0.15))
                        .frame(height: 3)
                }
            }
        } else {
            Rectangle()
                .fill(color.opacity(0.6))
                .frame(height: 2)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: cell.icon)
                                .font(.system(size: 8, weight: .bold))
                            Text(cell.label)
                                .font(.system(size: 7, weight: .heavy, design: .monospaced))
                                .tracking(1)
                            Spacer(minLength: 0)
                        }
                        .foregroundColor(cell.color)

                        meter(level: cell.level, color: cell.color)

                        Text(cell.text)
                            .font(.system(size: compact ? 8 : 9, design: .serif))
                            .foregroundColor(theme.inkBlack)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineLimit(compact ? 3 : nil)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.parchmentDark)
                    .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 0.5))
                }
            }

            HStack(alignment: .top, spacing: 6) {
                Text("IF OVERUSED")
                    .font(.system(size: 7, weight: .heavy, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.stampRed)
                    .fixedSize()
                Text(costs.overused)
                    .font(.system(size: compact ? 8 : 9, design: .serif))
                    .italic()
                    .foregroundColor(theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 2)
        }
    }
}
