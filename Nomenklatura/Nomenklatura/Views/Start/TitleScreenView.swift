//
//  TitleScreenView.swift
//  Nomenklatura
//
//  The first screen: Founders' Square at dusk, the game's name, and the way
//  in. A term already begun is shown as a Party card (PartyCard) with a
//  button to enter the office; without one the only way in is to stand for
//  General Secretary. There are no accounts and no password: the card is
//  the saved game on this phone.
//
//  Beginning a new term erases the one on file, so it asks first. Saved
//  games from an earlier edition cannot be opened; they are counted here and
//  can be deleted, after asking.
//
//  The square is the Unreal render (Reference/scripts/start_screens_for_swift.py
//  on the Unreal side), upright or sideways by the frame's shape. It drifts
//  very slowly unless Reduce Motion is on.
//

import SwiftUI
import UIKit

struct TitleScreenView: View {
    /// The term on file; nil when there is none to resume.
    let card: PartyCard?
    /// Saved games from an earlier edition, which cannot be opened.
    var archivedCount: Int = 0
    let onResume: () -> Void
    let onNewTerm: () -> Void
    var onDeleteArchived: () -> Void = {}
    /// A fixed moment for still renders; nil runs the square live.
    var time: Double? = nil

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmNewTerm = false
    @State private var confirmArchiveDelete = false

    private let paper = Color(red: 0.93, green: 0.89, blue: 0.80)

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width > geometry.size.height
            ZStack {
                backdrop(size: geometry.size, wide: wide)
                scrims(wide: wide)
                if wide {
                    wideLayout
                } else {
                    tallLayout
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(Color.black)
        .ignoresSafeArea(edges: .all)
        .alert("Begin a new term?", isPresented: $confirmNewTerm) {
            Button("Erase and begin", role: .destructive, action: onNewTerm)
            Button("Keep my term", role: .cancel) {}
        } message: {
            Text(card.map { "The term on file — \($0.holder), \($0.date) — will be erased. This cannot be undone." }
                 ?? "This cannot be undone.")
        }
        .alert("Delete the archived dossier?", isPresented: $confirmArchiveDelete) {
            Button("Delete", role: .destructive, action: onDeleteArchived)
            Button("Keep", role: .cancel) {}
        } message: {
            Text("\(archivedCount) saved game\(archivedCount == 1 ? "" : "s") from an earlier edition will be removed. This cannot be undone.")
        }
    }

    // MARK: - The square

    private func backdrop(size: CGSize, wide: Bool) -> some View {
        Group {
            if let time {
                square(size: size, wide: wide, time: time)
            } else if reduceMotion {
                square(size: size, wide: wide, time: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    square(size: size, wide: wide, time: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// The square, filling the frame, drifting a little toward the founder
    /// and back over most of a minute.
    private func square(size: CGSize, wide: Bool, time: Double) -> some View {
        let drift = sin(time * 2 * .pi / 52)
        return Image(wide ? "title_square_wide" : "title_square_tall")
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: size.width, height: size.height)
            .scaleEffect(1.035 + 0.02 * drift, anchor: UnitPoint(x: 0.5, y: wide ? 0.48 : 0.42))
            .clipped()
    }

    /// Dark at the top for the name and at the bottom for the card.
    private func scrims(wide: Bool) -> some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.62), .clear], startPoint: .top, endPoint: .bottom)
                .frame(maxHeight: .infinity)
            LinearGradient(colors: [.clear, .black.opacity(wide ? 0.72 : 0.86)], startPoint: .top, endPoint: .bottom)
                .frame(maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Layouts

    private var tallLayout: some View {
        VStack(spacing: 0) {
            nameBlock(alignment: .center)
                .padding(.top, 76)
            Spacer(minLength: 20)
            wayIn
                .frame(maxWidth: 360)
                .padding(.horizontal, 22)
                .padding(.bottom, 44)
        }
    }

    private var wideLayout: some View {
        HStack(alignment: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                nameBlock(alignment: .leading)
                Spacer(minLength: 0)
            }
            .padding(.top, 30)
            Spacer(minLength: 16)
            wayIn
                .frame(width: 330)
                .padding(.bottom, 26)
        }
        .padding(.horizontal, 64)
    }

    // MARK: - The name

    private func nameBlock(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 8) {
            Text("THE PEOPLE'S SOCIALIST REPUBLIC")
                .font(.system(size: 11, weight: .semibold))
                .tracking(3)
                .foregroundColor(theme.accentGold)
            Text("NOMENKLATURA")
                .font(.system(size: 42, weight: .black))
                .tracking(2)
                .foregroundColor(paper)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                Rectangle().fill(theme.accentGold.opacity(0.7)).frame(width: 44, height: 1)
                Image(systemName: "star.fill")
                    .font(.system(size: 9))
                    .foregroundColor(theme.accentGold)
                Rectangle().fill(theme.accentGold.opacity(0.7)).frame(width: 44, height: 1)
            }
            .accessibilityHidden(true)
            Text("Keep power. Run the machine.\nDecide what it is for.")
                .font(.custom("AmericanTypewriter", size: 14))
                .foregroundColor(paper.opacity(0.82))
                .multilineTextAlignment(alignment == .center ? .center : .leading)
                .lineSpacing(3)
        }
        .padding(.horizontal, alignment == .center ? 24 : 0)
    }

    // MARK: - The way in

    private var wayIn: some View {
        VStack(spacing: 12) {
            if let card {
                PartyCardView(card: card)
                primaryButton("ENTER THE OFFICE", identifier: "title-resume", action: onResume)
                Button("Begin a new term") { confirmNewTerm = true }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(paper.opacity(0.85))
                    .padding(.vertical, 6)
                    .accessibilityIdentifier("title-new-term")
            } else {
                Text("No Party card on file.")
                    .font(.custom("AmericanTypewriter", size: 13))
                    .foregroundColor(paper.opacity(0.75))
                primaryButton("STAND FOR GENERAL SECRETARY", identifier: "title-new-term", action: onNewTerm)
            }
            if archivedCount > 0 {
                archivedNotice
            }
        }
        .buttonStyle(.plain)
    }

    private func primaryButton(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .tracking(2)
                .foregroundColor(theme.inkOnGold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(theme.accentGold)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(identifier)
    }

    /// Saved games from an earlier edition cannot be opened, only deleted.
    private var archivedNotice: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(archivedCount) archived dossier\(archivedCount == 1 ? "" : "s") from an earlier edition cannot be opened.")
                .font(.system(size: 11))
                .foregroundColor(paper.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Delete") { confirmArchiveDelete = true }
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(theme.accentGold)
        }
        .padding(.top, 2)
    }
}

// MARK: - The Party card

/// The term on file, drawn as the holder's Party card.
struct PartyCardView: View {
    let card: PartyCard
    @Environment(\.theme) private var theme

    private let ink = Color(red: 0.13, green: 0.12, blue: 0.11)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "star.fill")
                    .font(.system(size: 9))
                Text("PARTY CARD")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(2)
                Spacer(minLength: 8)
                Text("No. \(card.serial)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
            }
            .foregroundColor(Color(red: 0.96, green: 0.92, blue: 0.84))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(theme.stampRedDark)

            HStack(alignment: .center, spacing: 12) {
                likeness
                VStack(alignment: .leading, spacing: 3) {
                    Text(card.holder)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(card.office)
                        .font(.custom("AmericanTypewriter", size: 13))
                        .foregroundColor(ink.opacity(0.8))
                    if let faction = card.faction {
                        Text(faction.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundColor(theme.stampRedDark)
                    }
                    Text(card.date)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(ink.opacity(0.62))
                        .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(
                LinearGradient(colors: [Color(red: 0.95, green: 0.91, blue: 0.82), Color(red: 0.88, green: 0.83, blue: 0.72)],
                               startPoint: .top, endPoint: .bottom)
            )
        }
        .overlay(Rectangle().stroke(Color.black.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Party card: \(card.holder), \(card.office)\(card.faction.map { ", \($0)" } ?? ""), \(card.date)")
    }

    /// The holder's portrait when they are one of the cast; the Party's star
    /// otherwise.
    @ViewBuilder
    private var likeness: some View {
        if let templateId = card.portraitTemplateId,
           let officialPortrait = UIImage(named: "startup_portrait_\(templateId)") {
            Image(uiImage: officialPortrait)
                .resizable()
                .scaledToFit()
                .frame(width: 56, height: 70)
                .background(Color(red: 0.10, green: 0.105, blue: 0.10))
                .overlay(Rectangle().strokeBorder(ink.opacity(0.4), lineWidth: 1))
        } else if let templateId = card.portraitTemplateId, PortraitView.image(for: templateId) != nil {
            PortraitView(templateId: templateId, name: card.holder, width: 56, height: 70,
                         ring: ink.opacity(0.4))
        } else {
            ZStack {
                Rectangle().fill(theme.stampRedDark)
                Image(systemName: "star.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color(red: 0.93, green: 0.84, blue: 0.62))
            }
            .frame(width: 56, height: 70)
            .overlay(Rectangle().stroke(ink.opacity(0.4), lineWidth: 1))
        }
    }
}
