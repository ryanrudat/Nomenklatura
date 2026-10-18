//
//  EstimateBar.swift
//  Nomenklatura
//
//  The one component that draws every reading on a 0–100 track (design
//  §7.1.2). A public game stat is a solid tick with no band; an estimate is
//  a hatched, tinted band from v − h to v + h with a hairline at v, its
//  text "51 ±11" and a source chip; the regime's own figures are plain
//  numbers with the OWN LISTS or AS REPORTED label. Bands stack, so two
//  sources for one field can be compared at a glance.
//

import SwiftUI

struct EstimateBar: View {
    /// A public game stat drawn as a solid tick across every row.
    var tick: Double? = nil
    var tickLabel: String? = nil
    /// Estimate bands, drawn top to bottom in the order given.
    var bands: [GridBand] = []
    /// A figure AS REPORTED: a plain tick with the label.
    var reported: Double? = nil
    /// Dim a band's row (a stale survey) by band id.
    var dimmed: Set<String> = []
    var rowHeight: CGFloat = 12
    var showChips: Bool = true

    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 3) {
            ForEach(bands) { band in
                HStack(spacing: 6) {
                    if showChips {
                        SourceChip(kind: band.source)
                            .frame(width: 78, alignment: .leading)
                    }
                    track(for: band)
                        .frame(height: rowHeight)
                    Text(band.text)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.inkBlack)
                        .frame(width: 46, alignment: .trailing)
                }
                .opacity(dimmed.contains(band.id) ? 0.45 : 1)
            }

            if bands.isEmpty {
                HStack(spacing: 6) {
                    if showChips {
                        Color.clear.frame(width: 78, height: 1)
                    }
                    track(for: nil)
                        .frame(height: rowHeight)
                    Color.clear.frame(width: 46, height: 1)
                }
            }

            if tick != nil || reported != nil {
                HStack(spacing: 6) {
                    if showChips {
                        Color.clear.frame(width: 78, height: 1)
                    }
                    HStack(spacing: 8) {
                        if let tick {
                            legend(color: theme.inkBlack, text: "\(tickLabel ?? "PUBLIC") \(Int(tick.rounded()))")
                        }
                        if let reported {
                            legend(color: theme.inkGray, text: "AS REPORTED \(Int(reported.rounded()))")
                        }
                        Spacer(minLength: 0)
                    }
                    Color.clear.frame(width: 46, height: 1)
                }
            }
        }
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 3) {
            Rectangle().fill(color).frame(width: 2, height: 8)
            Text(text)
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .tracking(0.5)
                .foregroundColor(color)
        }
    }

    private func track(for band: GridBand?) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(theme.parchmentDark)
                Rectangle()
                    .stroke(theme.borderTan, lineWidth: 0.5)

                // The 30 marker the Ledger's bars share.
                Rectangle()
                    .fill(Color.statLow.opacity(0.25))
                    .frame(width: 1)
                    .offset(x: width * 0.3)

                if let band {
                    let x0 = width * CGFloat(band.low / 100)
                    let x1 = width * CGFloat(band.high / 100)
                    let bandWidth = max(1, x1 - x0)
                    let tint = tintColor(for: band.source)

                    Rectangle()
                        .fill(tint.opacity(0.18))
                        .frame(width: bandWidth)
                        .offset(x: x0)
                    HatchShape(spacing: 4)
                        .stroke(tint.opacity(0.55), lineWidth: 0.6)
                        .frame(width: bandWidth)
                        .clipped()
                        .offset(x: x0)
                    Rectangle()
                        .fill(tint)
                        .frame(width: 1)
                        .offset(x: width * CGFloat(min(100, max(0, band.value)) / 100))
                }

                if let tick {
                    Rectangle()
                        .fill(theme.inkBlack)
                        .frame(width: 2)
                        .offset(x: width * CGFloat(min(100, max(0, tick)) / 100) - 1)
                }

                if let reported {
                    Rectangle()
                        .fill(theme.inkGray)
                        .frame(width: 2)
                        .offset(x: width * CGFloat(min(100, max(0, reported)) / 100) - 1)
                }
            }
        }
    }

    private func tintColor(for source: SourceChipKind) -> Color {
        SourceChip.color(for: source, theme: theme)
    }
}

/// Diagonal hatching for an estimate band.
struct HatchShape: Shape {
    var spacing: CGFloat = 4

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0, rect.height > 0 else { return path }
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += spacing
        }
        return path
    }
}

// MARK: - Source chip (§7.1.2)

struct SourceChip: View {
    let kind: SourceChipKind
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: kind.icon)
                .font(.system(size: 7, weight: .bold))
            Text(kind.label)
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .tracking(0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundColor(Self.color(for: kind, theme: theme))
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .overlay(Rectangle().stroke(Self.color(for: kind, theme: theme).opacity(0.6), lineWidth: 0.5))
    }

    static func color(for kind: SourceChipKind, theme: any CampaignTheme) -> Color {
        switch kind {
        case .reported: return theme.inkGray
        case .engine: return Color(hex: "1565C0")
        case .portal: return Color(hex: "4A7C59")
        case .dataAdmin: return Color(hex: "5D4037")
        case .survey: return theme.sovietRed
        case .ownLists: return theme.inkBlack
        }
    }
}

/// The amber chip for two sources whose bands do not overlap.
struct SourcesDisagreeChip: View {
    var body: some View {
        Text("SOURCES DISAGREE")
            .font(.system(size: 7, weight: .heavy, design: .monospaced))
            .tracking(0.5)
            .foregroundColor(Color(hex: "8A5A00"))
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(Color(hex: "FFC107").opacity(0.25))
            .overlay(Rectangle().stroke(Color(hex: "8A5A00").opacity(0.6), lineWidth: 0.5))
    }
}

/// The AS REPORTED label for governor figures and reported status.
struct ReportedLabel: View {
    @Environment(\.theme) var theme

    var body: some View {
        Text("AS REPORTED")
            .font(.system(size: 7, weight: .bold, design: .monospaced))
            .tracking(0.5)
            .foregroundColor(theme.inkGray)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .overlay(Rectangle().stroke(theme.inkGray.opacity(0.5), lineWidth: 0.5))
    }
}

/// A band word chip: FIRM / FAIR / POOR / BLIND.
struct BandWordChip: View {
    let halfWidth: Double
    @Environment(\.theme) var theme

    private var word: String { GridBandWord.word(forHalfWidth: halfWidth) }

    private var color: Color {
        switch word {
        case "FIRM": return .statHigh
        case "FAIR": return Color(hex: "689F38")
        case "POOR": return .statMedium
        default: return .statLow
        }
    }

    var body: some View {
        Text(word)
            .font(.system(size: 7, weight: .heavy, design: .monospaced))
            .tracking(0.5)
            .foregroundColor(color)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
    }
}
