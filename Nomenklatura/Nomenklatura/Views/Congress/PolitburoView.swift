//
//  PolitburoView.swift
//  Nomenklatura
//
//  The Politburo: its room with everyone seated, what this quarter's sitting
//  takes up, how many are with you, and who holds each seat and why
//  (PolitburoService). Opened from the Committee tab. Everything here is read
//  from the game as it stands, so a change of membership shows at once.
//

import SwiftUI
import SwiftData

struct PolitburoView: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @Environment(\.dismiss) var dismiss
    @Environment(\.verticalSizeClass) var verticalSizeClass

    private var members: [PolitburoService.Member] { PolitburoService.members(game: game) }
    private var seats: [PolitburoRoomStage.Seat] { PolitburoRoomStage.seats(game: game) }
    private var layout: CommitteeRoomStage.Layout { verticalSizeClass == .compact ? .wide : .tall }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PolitburoRoomStage(seats: seats, layout: layout)
                        .aspectRatio(PolitburoRoomStage.aspectRatio(seats: seats, layout: layout), contentMode: .fit)
                        .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 14) {
                        sittingCard
                        standingCard
                        roster(title: "THE STANDING COMMITTEE", members: members.filter(\.isOnStandingCommittee))
                        roster(title: "MEMBERS BY OFFICE", members: members.filter { !$0.isOnStandingCommittee })
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 30)
                }
            }
            .background(theme.parchment.ignoresSafeArea())
            .navigationTitle("The Politburo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Cards

    private var sittingCard: some View {
        let sitting = PolitburoService.sitting(at: game.turnNumber, game: game)
        return card {
            header("THIS QUARTER'S SITTING")
            Text("\(sitting.title) · \(RevolutionaryCalendar.formatTurnWithQuarter(game.turnNumber))")
                .font(theme.labelFont)
                .foregroundColor(theme.inkBlack)
            Text(sitting.business)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)
            Text("It sits every quarter. The First Quarter's sitting is collective study; the other three turn on the economy.")
                .font(theme.tagFont)
                .foregroundColor(theme.inkLight)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var standingCard: some View {
        let standing = PolitburoService.standing(game: game)
        let vacant = PolitburoService.vacantSeats(game: game)
        return card {
            header("WHERE IT STANDS")
            Text("\(standing.withYou) of \(standing.total) with you · \(standing.against) against")
                .font(theme.labelFont)
                .foregroundColor(theme.inkBlack)
            Text("\(PolitburoService.size) seats: yours, the Standing Committee's seven, and the sixteen most senior offices outside it. A seat follows its office: appoint or dismiss the holder and the Politburo changes with them."
                 + (vacant > 0 ? " \(vacant) seat\(vacant == 1 ? " stands" : "s stand") vacant." : ""))
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func roster(title: String, members: [PolitburoService.Member]) -> some View {
        card {
            header("\(title) · \(members.count)")
            ForEach(members) { member in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(member.name)
                            .font(theme.bodyFont)
                            .fontWeight(.medium)
                            .foregroundColor(theme.inkBlack)
                        if let post = member.postTitle {
                            Text(post)
                                .font(theme.tagFont)
                                .foregroundColor(theme.inkGray)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                    if member.role == .standingCandidate {
                        Text("CANDIDATE")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.8)
                            .foregroundColor(theme.inkLight)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - Pieces

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6, content: content)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.parchmentDark)
            .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .bold))
            .tracking(1)
            .foregroundColor(theme.inkGray)
    }
}

/// The Committee tab's door to the Politburo.
struct PolitburoCard: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var showingPolitburo = false

    var body: some View {
        let standing = PolitburoService.standing(game: game)
        let sitting = PolitburoService.sitting(at: game.turnNumber, game: game)
        return Button {
            showingPolitburo = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.3.sequence.fill")
                    .font(.system(size: 20))
                    .foregroundColor(theme.accentGold)
                VStack(alignment: .leading, spacing: 3) {
                    Text("THE POLITBURO")
                        .font(.system(size: 12, weight: .bold))
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)
                    Text("\(standing.withYou) of \(standing.total) with you · this quarter: \(sitting.title.lowercased())")
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("The Standing Committee is its inner core.")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkLight)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundColor(theme.inkGray)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.parchmentDark)
            .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingPolitburo) {
            PolitburoView(game: game)
        }
    }
}
