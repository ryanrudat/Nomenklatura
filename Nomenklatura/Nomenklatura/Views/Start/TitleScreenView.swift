//
//  TitleScreenView.swift
//  Nomenklatura
//
//  The first screen: Founders' Square at dusk, the game's name, and the way
//  in. A term already begun is shown as a Party card (PartyCard) with a
//  button to enter the office and a second button to begin a new term;
//  without one there is only the second button. There are no accounts and no
//  password: the card is the saved game on this phone.
//
//  Beginning a new term erases the one on file, so it asks first. Saved
//  games from an earlier edition cannot be opened; they are counted here and
//  can be deleted, after asking.
//
//  The layout follows the approved Unreal title
//  (Renders/Nomenklatura-Startup-Title.png on the Unreal side): the name at
//  the top left, the card and its buttons at the lower right, or along the
//  bottom when the phone is held upright. The square is the Unreal render
//  (Reference/scripts/start_screens_for_swift.py), upright or sideways by
//  the screen's shape. It drifts very slowly unless Reduce Motion is on.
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

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width > geometry.size.height {
                wideLayout
            } else {
                tallLayout
            }
        }
        .background {
            GeometryReader { screen in
                let wide = screen.size.width > screen.size.height
                ZStack {
                    backdrop(size: screen.size, wide: wide)
                    scrims(wide: wide)
                }
            }
            .ignoresSafeArea()
        }
        .background(Color.black.ignoresSafeArea())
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

    /// The square, filling the screen, drifting a little toward the founder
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
            LinearGradient(colors: [.black.opacity(0.66), .clear], startPoint: .top, endPoint: .bottom)
                .frame(maxHeight: .infinity)
            LinearGradient(colors: [.clear, .black.opacity(wide ? 0.66 : 0.82)], startPoint: .top, endPoint: .bottom)
                .frame(maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Layouts

    /// Upright: the name at the top, the way in along the bottom.
    private var tallLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            nameBlock
                .padding(.top, 26)
            Spacer(minLength: 16)
            wayIn
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
        }
        .padding(.horizontal, 22)
    }

    /// Sideways: the name at the top left, the way in at the lower right.
    private var wideLayout: some View {
        HStack(alignment: .bottom, spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                nameBlock
                Spacer(minLength: 0)
            }
            .padding(.top, 22)
            Spacer(minLength: 0)
            wayIn
                .frame(width: 312)
                .padding(.bottom, 10)
        }
        .padding(.horizontal, 16)
    }

    // MARK: - The name

    /// The year the Republic has reached: the term on file's, or the year a
    /// new term opens in.
    private var year: Int {
        card?.year ?? RevolutionaryCalendar.yearFromTurn(1)
    }

    private var nameBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("THE PEOPLE'S SOCIALIST REPUBLIC")
                .font(.system(size: 12, weight: .bold))
                .tracking(1.4)
                .foregroundColor(StartLook.paleBlue)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("NOMENKLATURA")
                .font(.system(size: 44, weight: .black))
                .tracking(1.5)
                .foregroundColor(StartLook.paper)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Rectangle()
                .fill(theme.accentGold.opacity(0.85))
                .frame(width: 150, height: 2)
                .padding(.top, 14)
                .accessibilityHidden(true)
            Text("YEAR \(String(year)) OF THE REVOLUTION")
                .font(.system(size: 12, weight: .bold))
                .tracking(1.2)
                .foregroundColor(StartLook.paper.opacity(0.92))
                .padding(.top, 14)
        }
    }

    // MARK: - The way in

    private var wayIn: some View {
        VStack(spacing: 10) {
            if let card {
                PartyCardView(card: card)
                StartButton(title: "ENTER THE OFFICE", action: onResume)
                    .accessibilityIdentifier("title-resume")
                StartButton(title: "BEGIN A NEW TERM", look: .dark, height: 44) { confirmNewTerm = true }
                    .accessibilityIdentifier("title-new-term")
            } else {
                Text("No Party card on file.")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(StartLook.paper.opacity(0.8))
                    .frame(maxWidth: .infinity, alignment: .leading)
                StartButton(title: "BEGIN A NEW TERM", action: onNewTerm)
                    .accessibilityIdentifier("title-new-term")
            }
            if archivedCount > 0 {
                archivedNotice
            }
        }
    }

    /// Saved games from an earlier edition cannot be opened, only deleted.
    private var archivedNotice: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(archivedCount) archived dossier\(archivedCount == 1 ? "" : "s") from an earlier edition cannot be opened.")
                .font(.system(size: 11))
                .foregroundColor(StartLook.paper.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Delete") { confirmArchiveDelete = true }
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(theme.accentGold)
                .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }
}

// MARK: - The Party card

/// The term on file, drawn as the holder's Party card.
struct PartyCardView: View {
    let card: PartyCard

    private let header = Color(red: 0.53, green: 0.18, blue: 0.16)
    private let cardPaper = Color(red: 0.87, green: 0.82, blue: 0.71)
    private let ink = Color(red: 0.23, green: 0.28, blue: 0.32)
    private let edge = Color(red: 0.13, green: 0.11, blue: 0.10)

    var body: some View {
        VStack(spacing: 0) {
            Text("PARTY CARD")
                .font(.system(size: 11, weight: .bold))
                .tracking(1.2)
                .foregroundColor(Color(red: 0.96, green: 0.92, blue: 0.84))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(header, ignoresSafeAreaEdges: [])

            HStack(alignment: .center, spacing: 14) {
                likeness
                VStack(alignment: .leading, spacing: 3) {
                    Text(card.holder)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(card.office)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(ink.opacity(0.9))
                    if let faction = card.faction {
                        Text(faction.uppercased())
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.8)
                            .foregroundColor(ink)
                            .padding(.top, 5)
                    }
                    Text(card.date)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(ink.opacity(0.9))
                        .padding(.top, 3)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(cardPaper, ignoresSafeAreaEdges: [])
        }
        .overlay(Rectangle().strokeBorder(edge, lineWidth: 2))
        .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Party card: \(card.holder), \(card.office)\(card.faction.map { ", \($0)" } ?? ""), \(card.date)")
    }

    /// The holder's official portrait when they have one, their cast
    /// portrait when they are one of the cast, the Party's star otherwise.
    @ViewBuilder
    private var likeness: some View {
        let frame = Color(red: 0.62, green: 0.56, blue: 0.44)
        if let templateId = card.portraitTemplateId,
           let asset = LeaderCandidate.officialPortrait(for: templateId),
           let official = UIImage(named: asset) {
            Image(uiImage: official)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 60, height: 74, alignment: .top)
                .clipped()
                .padding(3)
                .background(frame, ignoresSafeAreaEdges: [])
        } else if let templateId = card.portraitTemplateId, PortraitView.image(for: templateId) != nil {
            PortraitView(templateId: templateId, name: card.holder, width: 60, height: 74,
                         ring: ink.opacity(0.4))
                .padding(3)
                .background(frame, ignoresSafeAreaEdges: [])
        } else {
            ZStack {
                Rectangle().fill(header)
                Image(systemName: "star.fill")
                    .font(.system(size: 22))
                    .foregroundColor(Color(red: 0.93, green: 0.84, blue: 0.62))
            }
            .frame(width: 60, height: 74)
            .padding(3)
            .background(frame, ignoresSafeAreaEdges: [])
        }
    }
}
