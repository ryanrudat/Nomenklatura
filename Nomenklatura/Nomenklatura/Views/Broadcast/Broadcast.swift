//
//  Broadcast.swift
//  Nomenklatura
//
//  The "Megacity broadcast" look (CORE_LOOP_REDESIGN.md §11, Look; board F
//  on the "Nomenklatura: three looks for Today" canvas): Today as the
//  state's own channel. Near-black crimson, neon red, Party gold,
//  compressed display type, and a news chyron at the top of the screen.
//
//  `.broadcastTheme()` applies it to the new loop's screens (Today, People,
//  a person's file, their sheets, the tab bar). It swaps the shared theme
//  tokens, so views built on tokens follow without changes. Older screens
//  keep the paper theme until they are restyled. The pieces below are the
//  ones the paper look had nothing for: the chyron, the breaking banner,
//  the skyline, the readouts, the header and the portraits.
//
//  The mockup's web fonts are stood in for by fonts that ship with iOS:
//  Futura Condensed ExtraBold for display, the system's condensed width for
//  labels.
//

import SwiftUI
import UIKit

// MARK: - Theme

struct BroadcastTheme: CampaignTheme {
    static let shared = BroadcastTheme()
    let id = "broadcast"

    // Ground and ink. The red passes 4.5:1 both as text on the ground and
    // under white text; the gold is for figures and the active tab.
    let parchment = Color(hex: "0D0204")
    let parchmentDark = Color(hex: "170507")
    let inkBlack = Color(hex: "F6ECE6")
    let inkGray = Color(hex: "C9AFA9")
    let inkLight = Color(hex: "A08A84")
    let borderTan = Color(hex: "3A0F12")
    let stampRed = Color(hex: "E5281D")
    let schemeDark = Color(hex: "0D0204")
    let schemeCard = Color(hex: "170507")
    let schemeBorder = Color(hex: "3A0F12")
    let schemeText = Color(hex: "F6ECE6")
    let accentGold = Color(hex: "FFC24B")
    let inkOnGold = Color(hex: "0D0204")

    let sovietRed = Color(hex: "E5281D")
    let heroRed = Color(hex: "FF3B30")
    let bronzeGold = Color(hex: "E0A84A")
    let concreteGray = Color(hex: "2A1416")
    let steelBlue = Color(hex: "5FB3FF")

    let paperGray = Color(hex: "2A1416")
    let successGreen = Color(hex: "5BD38A")
    let warningAmber = Color(hex: "FFB020")
    let dangerRed = Color(hex: "FF4D40")

    let agedPaper = Color(hex: "170507")
    let freshPaper = Color(hex: "1A0608")
    let cardstock = Color(hex: "21090B")
    let manillaFolder = Color(hex: "3A2410")
    let carbonCopy = Color(hex: "A08A84")
    let stampRedDark = Color(hex: "B81D14")
    let urgentRed = Color(hex: "FF4D40")
    let approvedGreen = Color(hex: "5BD38A")
    let steelGray = Color(hex: "8C979F")
    let leatherBrown = Color(hex: "E0A84A")

    // Type: compressed black for display, condensed for labels, plain for
    // reading.
    var headerFont: Font { BroadcastType.display(24) }
    var headerFontLarge: Font { BroadcastType.display(32) }
    var heroFont: Font { BroadcastType.display(44) }
    var bodyFont: Font { .system(size: 15) }
    var bodyFontSmall: Font { .system(size: 14) }
    var narrativeFont: Font { .system(size: 17) }
    var narrativeFontLarge: Font { .system(size: 19) }
    var labelFont: Font { BroadcastType.label(13) }
    var tagFont: Font { BroadcastType.label(11) }
    var statFont: Font { .system(size: 14, weight: .bold, design: .monospaced) }
    var stampFont: Font { BroadcastType.display(15) }

    var spacingXS: CGFloat { 2 }
    var spacingSM: CGFloat { 4 }
    var spacingBase: CGFloat { 8 }
    var spacingMD: CGFloat { 12 }
    var spacingLG: CGFloat { 16 }
    var spacingXL: CGFloat { 24 }
    var spacing2XL: CGFloat { 32 }

    var cornerRadiusSmall: CGFloat { 1 }
    var cornerRadiusBase: CGFloat { 2 }
    var cornerRadiusLarge: CGFloat { 4 }

    var borderHairline: CGFloat { 0.5 }
    var borderStandard: CGFloat { 1 }
    var borderHeavy: CGFloat { 2 }

    var shadowSubtle: ShadowToken { ShadowToken(color: .clear, radius: 0, x: 0, y: 0) }
    var shadowDocument: ShadowToken { ShadowToken(color: .black.opacity(0.5), radius: 8, x: 0, y: 4) }
}

extension View {
    /// The broadcast look for a screen and everything it presents.
    func broadcastTheme() -> some View {
        environment(\.theme, BroadcastTheme.shared)
    }

    /// The paper look, for older views shown inside a broadcast screen.
    func paperTheme() -> some View {
        environment(\.theme, RepublicTheme.shared)
    }

    /// The broadcast look in the new loop; the paper look in the classic one.
    @ViewBuilder
    func loopTheme(_ isTodayLoop: Bool) -> some View {
        if isTodayLoop {
            broadcastTheme()
        } else {
            self
        }
    }
}

/// The broadcast's type scale.
enum BroadcastType {
    /// Condensed extra-bold: headlines, figures, the big words. Futura
    /// Condensed ExtraBold ships with iOS; the system's compressed black width
    /// left whole screens blank on the iOS 26.2 simulator.
    static func display(_ size: CGFloat) -> Font {
        .custom("Futura-CondensedExtraBold", size: size)
    }
    /// Condensed bold: labels, kickers, the crawl.
    static func label(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold).width(.condensed)
    }
    /// Monospaced: times, codes, odds.
    static func data(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .monospaced)
    }
}

// MARK: - Portraits

/// A character's portrait, or a plate with their initials when no art is
/// available. Cropped from the top so a square shows the face.
struct PortraitView: View {
    let templateId: String?
    let name: String
    var width: CGFloat
    /// Nil for a square.
    var height: CGFloat? = nil
    /// A stance or role color for the frame; nil for a hairline.
    var ring: Color? = nil
    @Environment(\.theme) var theme

    static func assetName(for templateId: String?) -> String? {
        guard let templateId, !templateId.isEmpty else { return nil }
        return LeaderCandidate.officialPortrait(for: templateId) ?? "portrait_\(templateId)"
    }

    static func image(for templateId: String?) -> UIImage? {
        guard let name = assetName(for: templateId) else { return nil }
        return UIImage(named: name)
    }

    var body: some View {
        let height = self.height ?? width
        ZStack {
            if let image = Self.image(for: templateId) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
            } else {
                Rectangle().fill(theme.cardstock)
                Text(TodayFaceBadge.initials(name))
                    .font(BroadcastType.display(width * 0.4))
                    .foregroundColor(theme.inkGray)
                    .minimumScaleFactor(0.5)
            }
        }
        .frame(width: width, height: height)
        .overlay(Rectangle().stroke(ring ?? theme.borderTan, lineWidth: ring == nil ? 1 : 2))
        .accessibilityLabel("Portrait of \(name)")
    }
}

// MARK: - The chyron

/// The news chyron at the top of Today: a LIVE line with the lead story,
/// and a crawl of the quarter's news between Party slogans.
struct BroadcastChyron: View {
    let lead: String
    let items: [String]
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("LIVE")
                    .font(BroadcastType.display(18))
                    .tracking(1)
                Text(lead)
                    .font(BroadcastType.label(14))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(theme.stampRedDark)

            BroadcastCrawl(items: items)
                .id(items)
                .frame(height: 30)
                .background(Color.black)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live: \(lead). " + items.joined(separator: ". "))
    }
}

/// The crawl: the items scroll right to left, round and round, on one
/// repeating linear animation. With Reduce Motion on, they stand still.
struct BroadcastCrawl: View {
    let items: [String]
    @Environment(\.theme) var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loopWidth: CGFloat = 0
    @State private var running = false
    /// Points per second.
    private let speed: Double = 38

    var body: some View {
        // The crawl lives in overlays so its width (thousands of points)
        // never becomes the layout's: a sized base, a hidden copy to
        // measure, a moving pair on top, all clipped.
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .leading) {
                loop
                    .fixedSize()
                    .hidden()
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { loopWidth = $0 }
            }
            .overlay(alignment: .leading) {
                HStack(spacing: 0) {
                    loop
                    loop
                }
                .fixedSize()
                .offset(x: running ? -loopWidth : 0)
                .animation(running ? .linear(duration: Double(loopWidth) / speed).repeatForever(autoreverses: false) : nil,
                           value: running)
            }
            .clipped()
            .onChange(of: loopWidth) { _, width in
                guard width > 0, !reduceMotion, !running else { return }
                running = true
            }
    }

    private var loop: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Text(item)
                    .font(BroadcastType.label(14))
                    .foregroundColor(theme.accentGold)
                    .padding(.horizontal, 12)
                Text("★")
                    .font(.system(size: 10))
                    .foregroundColor(theme.stampRed)
            }
        }
        .lineLimit(1)
    }
}

// MARK: - The skyline

/// The megacity behind the breaking banner: towers in two layers, drawn to
/// fill the shape's rect.
struct BroadcastSkyline: Shape {
    /// The near layer is lower and darker-edged.
    var near = false

    /// Tower tops as (left edge, top) on a 390 × 250 grid.
    private static let far: [(CGFloat, CGFloat)] = [
        (0, 170), (22, 140), (40, 160), (58, 120), (74, 150), (92, 132), (110, 176), (128, 110),
        (150, 150), (168, 138), (190, 165), (206, 100), (230, 146), (248, 128), (270, 158),
        (288, 118), (306, 150), (326, 136), (348, 172), (366, 146),
    ]
    private static let close: [(CGFloat, CGFloat)] = [
        (0, 200), (30, 184), (52, 206), (80, 178), (96, 196), (124, 172), (140, 204), (170, 188),
        (196, 210), (224, 180), (246, 198), (272, 176), (298, 202), (320, 186), (346, 208), (372, 192),
    ]

    func path(in rect: CGRect) -> Path {
        let towers = near ? Self.close : Self.far
        let sx = rect.width / 390, sy = rect.height / 250
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for (index, tower) in towers.enumerated() {
            let right = index + 1 < towers.count ? towers[index + 1].0 : 390
            let top = rect.minY + tower.1 * sy
            path.addLine(to: CGPoint(x: rect.minX + tower.0 * sx, y: top))
            path.addLine(to: CGPoint(x: rect.minX + right * sx, y: top))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - The breaking banner

/// The quarter's lead threat, in neon over the city.
struct BreakingBanner: View {
    let kicker: String
    let headline: String
    let detail: String
    var figure: String? = nil
    var urgent = true
    var onTap: (() -> Void)? = nil
    @Environment(\.theme) var theme

    var body: some View {
        Button {
            onTap?()
        } label: {
            ZStack(alignment: .topLeading) {
                Color(hex: "1C0507")
                BroadcastSkyline().fill(Color(hex: "26070B"))
                BroadcastSkyline(near: true).fill(Color(hex: "33090E"))

                VStack(alignment: .leading, spacing: 10) {
                    Text(kicker)
                        .font(BroadcastType.label(12))
                        .tracking(2)
                        .foregroundColor(urgent ? .white : Color(hex: "0D0204"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(urgent ? theme.stampRedDark : theme.accentGold)

                    Text(headline.uppercased())
                        .font(BroadcastType.display(48))
                        .foregroundColor(theme.heroRed)
                        .shadow(color: theme.heroRed.opacity(0.55), radius: 12)
                        .lineLimit(3)
                        .minimumScaleFactor(0.55)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)

                    HStack(alignment: .bottom, spacing: 12) {
                        Text(detail)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(theme.inkBlack)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let figure {
                            Text(figure)
                                .font(BroadcastType.display(44))
                                .foregroundColor(theme.accentGold)
                        }
                    }
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.heroRed).frame(height: 3) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(onTap == nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(onTap == nil ? "" : "Shows why")
    }
}

// MARK: - The header

/// Today's masthead: the channel, the day, END THE DAY, and the doors to
/// Congress, the World, the notices and the settings.
struct BroadcastHeader: View {
    let date: String
    let hasNotifications: Bool
    let onEndDay: () -> Void
    var onCongress: (() -> Void)? = nil
    var onWorld: (() -> Void)? = nil
    var onNotifications: (() -> Void)? = nil
    var onSettings: (() -> Void)? = nil
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("CHANNEL 1 · THE PARTY SPEAKS")
                    .font(BroadcastType.label(11))
                    .tracking(2)
                    .foregroundColor(theme.accentGold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if let onCongress { iconButton("building.columns", "Congress", action: onCongress) }
                if let onWorld { iconButton("globe", "The world", action: onWorld) }
                if let onNotifications {
                    iconButton("bell", "Notices", action: onNotifications)
                        .overlay(alignment: .topTrailing) {
                            if hasNotifications {
                                Circle().fill(theme.stampRed).frame(width: 7, height: 7).offset(x: -8, y: 8)
                            }
                        }
                }
                if let onSettings { iconButton("gearshape", "Settings", action: onSettings) }
            }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("TODAY")
                        .font(BroadcastType.display(42))
                        .foregroundColor(theme.inkBlack)
                    Text(date)
                        .font(.system(size: 12))
                        .foregroundColor(theme.inkGray)
                }
                Spacer()
                Button(action: onEndDay) {
                    Text("END THE DAY")
                        .font(BroadcastType.display(19))
                        .tracking(1)
                        .foregroundColor(Color(hex: "0D0204"))
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(theme.accentGold)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(theme.parchment)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.borderTan).frame(height: 1) }
    }

    private func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(theme.inkGray)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - The readouts

/// The five fronts as broadcast readouts: a figure, a label, a danger bar.
/// Each opens its breakdown.
struct BroadcastReadouts: View {
    let fronts: [FrontReading]
    let onSelect: (FrontReading) -> Void
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(fronts.enumerated()), id: \.element.id) { index, reading in
                Button { onSelect(reading) } label: {
                    readout(reading)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(reading.kind.title): \(reading.status)\(reading.clock.map { ", \($0)" } ?? "")")
                .accessibilityHint("Shows why")
                if index < fronts.count - 1 {
                    Rectangle().fill(theme.borderTan).frame(width: 1)
                }
            }
        }
        .frame(height: 82)
        .background(theme.parchment)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.borderTan).frame(height: 1) }
    }

    private func readout(_ reading: FrontReading) -> some View {
        let color = TodayPalette.dangerColor(reading.danger, theme: theme)
        let hot = reading.danger >= 65
        return VStack(alignment: .leading, spacing: 3) {
            Rectangle().fill(color).frame(height: 3)
            if let figure = reading.figure {
                Text(figure)
                    .font(BroadcastType.display(26))
                    .foregroundColor(hot ? theme.heroRed : theme.inkBlack)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .padding(.horizontal, 6)
            } else {
                // A front with no short figure (the Rival's storyline
                // reading) shows its status in words: wrapped small, so
                // "Questioning who vetted you" is not cut to "Questioni…".
                Text(reading.status)
                    .font(BroadcastType.label(12))
                    .foregroundColor(hot ? theme.heroRed : theme.inkBlack)
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
            }
            Text(FrontChip.shortTitle(for: reading.kind).uppercased())
                .font(BroadcastType.label(11))
                .tracking(1)
                .foregroundColor(theme.inkGray)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 6)
            if let clock = reading.clock {
                Text(clock.uppercased())
                    .font(BroadcastType.label(10))
                    .foregroundColor(theme.heroRed)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 6)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
