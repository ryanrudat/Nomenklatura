//
//  StartLook.swift
//  Nomenklatura
//
//  What the two start screens share: the colours of the approved Unreal
//  startup preview (Renders/Nomenklatura-Startup-*.png on the Unreal side),
//  the button both screens use, and the frame an official portrait hangs in.
//

import SwiftUI
import UIKit

/// The start screens' colours, taken from the approved Unreal renders.
enum StartLook {
    /// The council room's dark brown.
    static let room = Color(red: 0.165, green: 0.137, blue: 0.122)
    /// The darker band behind the header and the button at the bottom.
    static let band = Color(red: 0.125, green: 0.104, blue: 0.094)
    /// A button that is not chosen.
    static let chip = Color(red: 0.235, green: 0.204, blue: 0.176)
    /// The gold-brown of borders and rules.
    static let line = Color(red: 0.400, green: 0.337, blue: 0.247)
    /// The dark mat a portrait sits on inside its frame.
    static let mat = Color(red: 0.110, green: 0.094, blue: 0.086)
    /// Lettering on the dark room.
    static let paper = Color(red: 0.93, green: 0.90, blue: 0.83)
    /// The pale blue of the small labels.
    static let paleBlue = Color(red: 0.655, green: 0.859, blue: 0.961)
}

/// A full-width button in the start screens' style.
struct StartButton: View {
    enum Look {
        /// The way forward.
        case gold
        /// A second choice beside the gold one.
        case dark
        /// Not yet available.
        case idle
    }

    let title: String
    var look: Look = .gold
    var height: CGFloat = 50
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .tracking(1.3)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundColor(ink)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(fill, ignoresSafeAreaEdges: [])
                .overlay(Rectangle().strokeBorder(border, lineWidth: 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(look == .idle)
    }

    private var ink: Color {
        switch look {
        case .gold: return theme.inkOnGold
        case .dark: return StartLook.paper
        case .idle: return StartLook.paper.opacity(0.45)
        }
    }

    private var fill: Color {
        look == .gold ? theme.accentGold : StartLook.chip
    }

    private var border: Color {
        look == .gold ? theme.accentGold : StartLook.line
    }
}

/// An official portrait in its frame. Without a portrait the frame shows the
/// portrait's backdrop with nobody sitting for it.
struct OfficialPortraitFrame: View {
    /// The portrait's name in the asset catalog.
    let asset: String?
    /// true: the frame is the size of the portrait. false: the frame fills
    /// the space it is given and the portrait stands in the middle of the mat.
    var hugsPortrait = true

    var body: some View {
        picture
            .padding(hugsPortrait ? 4 : 8)
            .frame(maxWidth: hugsPortrait ? nil : .infinity, maxHeight: hugsPortrait ? nil : .infinity)
            .background(StartLook.mat, ignoresSafeAreaEdges: [])
            .overlay(Rectangle().strokeBorder(StartLook.line, lineWidth: 3))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var picture: some View {
        if let asset, UIImage(named: asset) != nil {
            Image(asset)
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            EmptySitting()
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
        }
    }
}

/// The official portraits' backdrop — the red curtain with the Party's
/// single star, the dark green wall — with nobody in front of it.
private struct EmptySitting: View {
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let star = width * 0.23
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Color(red: 0.42, green: 0.11, blue: 0.10))
                        .frame(width: width * 0.34)
                    Rectangle()
                        .fill(Color(red: 0.17, green: 0.27, blue: 0.28))
                }
                ZStack {
                    Circle().fill(Color(red: 0.36, green: 0.09, blue: 0.09))
                    Circle().strokeBorder(StartLook.paper.opacity(0.85), lineWidth: max(1, star * 0.035))
                    Image(systemName: "star.fill")
                        .font(.system(size: star * 0.56))
                        .foregroundColor(StartLook.paper.opacity(0.85))
                }
                .frame(width: star, height: star)
                .position(x: width * 0.156, y: geometry.size.height * 0.251)
            }
            .opacity(0.72)
        }
    }
}
