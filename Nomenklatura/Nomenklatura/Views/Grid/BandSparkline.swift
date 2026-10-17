//
//  BandSparkline.swift
//  Nomenklatura
//
//  A Path-based history of a reading's band over the last twelve turns
//  (design §7.1.2): the band as a filled area, the value as a line, the
//  latest point marked. Sits beside VintageSparklineView and
//  SparklineStatWidget; nothing imports Swift Charts. Shown only in detail
//  sheets; rows carry a trend arrow instead.
//

import SwiftUI

struct BandSparkline: View {
    let points: [BandPoint]
    /// The turn at the right edge; the left edge is `turns` turns earlier.
    let currentTurn: Int
    var turns: Int = BalanceConfig.gridSparklineTurns
    var tint: Color = Color(hex: "5D4037")
    var height: CGFloat = 44

    @Environment(\.theme) var theme

    private var firstTurn: Int { currentTurn - turns + 1 }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(theme.parchmentDark)
                Rectangle()
                    .stroke(theme.borderTan, lineWidth: 0.5)

                // The 50 line
                Path { path in
                    path.move(to: CGPoint(x: 0, y: y(50, in: size)))
                    path.addLine(to: CGPoint(x: size.width, y: y(50, in: size)))
                }
                .stroke(theme.borderTan, style: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))

                if points.count >= 2 {
                    bandArea(in: size)
                        .fill(tint.opacity(0.18))
                    valueLine(in: size)
                        .stroke(tint, lineWidth: 1.2)
                }

                if let last = points.last {
                    Circle()
                        .fill(tint)
                        .frame(width: 4, height: 4)
                        .position(x: x(last.turn, in: size), y: y(last.value, in: size))
                    if points.count < 2 {
                        Rectangle()
                            .fill(tint.opacity(0.35))
                            .frame(width: 2, height: max(1, y(last.value - last.halfWidth, in: size) - y(last.value + last.halfWidth, in: size)))
                            .position(x: x(last.turn, in: size), y: y(last.value, in: size))
                    }
                }

                if points.isEmpty {
                    Text("NO READINGS YET")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .tracking(0.5)
                        .foregroundColor(theme.inkLight)
                        .frame(width: size.width, height: size.height)
                }
            }
        }
        .frame(height: height)
    }

    private func x(_ turn: Int, in size: CGSize) -> CGFloat {
        let span = CGFloat(max(1, turns - 1))
        let offset = CGFloat(min(turns - 1, max(0, turn - firstTurn)))
        return 4 + (size.width - 8) * offset / span
    }

    private func y(_ value: Double, in size: CGSize) -> CGFloat {
        let clamped = min(100, max(0, value))
        return size.height - CGFloat(clamped / 100) * (size.height - 4) - 2
    }

    private func bandArea(in size: CGSize) -> Path {
        var path = Path()
        let visible = points.filter { $0.turn >= firstTurn }
        guard let first = visible.first else { return path }
        path.move(to: CGPoint(x: x(first.turn, in: size), y: y(first.value + first.halfWidth, in: size)))
        for point in visible.dropFirst() {
            path.addLine(to: CGPoint(x: x(point.turn, in: size), y: y(point.value + point.halfWidth, in: size)))
        }
        for point in visible.reversed() {
            path.addLine(to: CGPoint(x: x(point.turn, in: size), y: y(point.value - point.halfWidth, in: size)))
        }
        path.closeSubpath()
        return path
    }

    private func valueLine(in size: CGSize) -> Path {
        var path = Path()
        let visible = points.filter { $0.turn >= firstTurn }
        guard let first = visible.first else { return path }
        path.move(to: CGPoint(x: x(first.turn, in: size), y: y(first.value, in: size)))
        for point in visible.dropFirst() {
            path.addLine(to: CGPoint(x: x(point.turn, in: size), y: y(point.value, in: size)))
        }
        return path
    }
}

/// The trend arrow a row shows in place of a sparkline.
struct GridTrendArrow: View {
    let points: [BandPoint]
    @Environment(\.theme) var theme

    private var delta: Double? {
        guard points.count >= 2, let last = points.last else { return nil }
        return last.value - points[points.count - 2].value
    }

    var body: some View {
        if let delta {
            Image(systemName: delta > 1 ? "arrow.up.right" : (delta < -1 ? "arrow.down.right" : "arrow.right"))
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(theme.inkGray)
        }
    }
}
