//
//  SessionsView.swift
//  Nomenklatura
//
//  Sessions sub-tab showing legislative sessions and voting history
//

import SwiftUI
import SwiftData

struct SessionsView: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedSegment: SessionSegment = .upcoming

    // The Party's calendar (PartyCalendar); a session due tonight counts.
    private var nextPartyCongressTurn: Int {
        PartyCalendar.congressTurn(onOrAfter: game.turnNumber)
    }

    private var nextAnnualSessionTurn: Int {
        PartyCalendar.peoplesCongressTurn(onOrAfter: game.turnNumber)
    }

    private var committeeMeetings: [CommitteeMeeting] {
        game.standingCommittee?.meetingMinutes ?? []
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Segment control
                SessionSegmentControl(selected: $selectedSegment)
                    .padding(.horizontal, 15)
                    .padding(.top, 10)

                switch selectedSegment {
                case .upcoming:
                    UpcomingSessionsContent(
                        game: game,
                        nextPartyCongress: nextPartyCongressTurn,
                        nextAnnualSession: nextAnnualSessionTurn
                    )
                    .padding(.horizontal, 15)

                case .history:
                    SessionHistoryContent(
                        game: game,
                        committeeMeetings: committeeMeetings
                    )
                    .padding(.horizontal, 15)

                case .archives:
                    HistoricalArchivesContent(game: game)
                        .padding(.horizontal, 15)
                }

                Spacer(minLength: 100)
            }
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Session Segment

enum SessionSegment: String, CaseIterable {
    case upcoming = "Upcoming"
    case history = "History"
    case archives = "Archives"
}

struct SessionSegmentControl: View {
    @Binding var selected: SessionSegment
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SessionSegment.allCases, id: \.self) { segment in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selected = segment
                    }
                } label: {
                    Text(segment.rawValue.uppercased())
                        .font(.system(size: 12, weight: .bold))
                        .tracking(1)
                        .foregroundColor(selected == segment ? .white : theme.inkGray)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(selected == segment ? theme.sovietRed : Color.clear)
                }
                .buttonStyle(.plain)
            }
        }
        .background(theme.parchmentDark)
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

// MARK: - Upcoming Sessions Content

struct UpcomingSessionsContent: View {
    @Bindable var game: Game
    let nextPartyCongress: Int
    let nextAnnualSession: Int
    @Environment(\.theme) var theme
    @State private var showingBroadcast = false

    /// The most recent People's Congress session that has been broadcast.
    /// Used to expose the ceremonial "open the broadcast" tap target.
    private var latestBroadcastSession: CongressSession? {
        game.congressSessions
            .filter { !$0.broadcastText.isEmpty }
            .max(by: { $0.sessionNumber < $1.sessionNumber })
    }

    /// The challenge's plenum, once it has leaked (NomenklaturaService+Gambit).
    private var extraordinaryPlenum: PlenumGambit? {
        guard let plenum = NomenklaturaService.shared.board(in: game)?.scheduledPlenum, plenum.leaked else { return nil }
        return plenum
    }

    private func organizerName(_ plenum: PlenumGambit) -> String {
        plenum.organizerIds.first.flatMap { id in game.characters.first { $0.id.uuidString == id }?.name } ?? "a hostile bloc"
    }

    var body: some View {
        VStack(spacing: 12) {
            // The next plenum of the Central Committee (seven a term, at least one a year)
            if let plenum = PartyCalendar.nextPlenum(from: game.turnNumber) {
                UpcomingSessionCard(
                    title: "\(RevolutionaryCalendar.ordinal(plenum.number).uppercased()) PLENUM",
                    description: plenum.purpose,
                    icon: "person.2.fill",
                    accentColor: theme.stampRed,
                    turnsUntil: plenum.turn - game.turnNumber,
                    turnNumber: plenum.turn,
                    isHighPriority: plenum.turn - game.turnNumber <= 1
                )
            }

            // An extraordinary plenum, once the challenge is known
            if let plenum = extraordinaryPlenum, plenum.convenesTurn >= game.turnNumber {
                UpcomingSessionCard(
                    title: "EXTRAORDINARY PLENUM",
                    description: "Called by \(organizerName(plenum)) outside the calendar, to vote on your leadership.",
                    icon: "exclamationmark.triangle.fill",
                    accentColor: theme.stampRed,
                    turnsUntil: plenum.convenesTurn - game.turnNumber,
                    turnNumber: plenum.convenesTurn,
                    isHighPriority: true
                )
            }

            // Party Congress (every 20 turns = 5 years)
            UpcomingSessionCard(
                title: "PARTY CONGRESS",
                description: "The supreme organ of the Communist Party convenes to elect the Central Committee and set major policy direction.",
                icon: "star.circle.fill",
                accentColor: theme.accentGold,
                turnsUntil: nextPartyCongress - game.turnNumber,
                turnNumber: nextPartyCongress,
                isHighPriority: (nextPartyCongress - game.turnNumber) <= 2
            )

            // People's Congress — ceremonial broadcast, every First Quarter
            UpcomingSessionCard(
                title: "PEOPLE'S CONGRESS",
                description: PartyCalendar.sessions(at: nextAnnualSession).first { $0.kind == .peoplesCongress }?.purpose
                    ?? "Ceremonial state-of-the-nation broadcast. Speeches, ovations, and the Party line — no vote is taken.",
                icon: "person.3.fill",
                accentColor: theme.sovietRed,
                turnsUntil: nextAnnualSession - game.turnNumber,
                turnNumber: nextAnnualSession,
                isHighPriority: (nextAnnualSession - game.turnNumber) <= 1
            )

            // If a session has already produced a broadcast, surface it.
            if let session = latestBroadcastSession {
                Button {
                    showingBroadcast = true
                } label: {
                    LatestBroadcastCard(session: session)
                }
                .buttonStyle(.plain)
            }

            // Standing Committee sitting (the campaign's cadence; LawDeskService)
            let turnsUntilCommittee = max(0, (LawDeskService.nextSittingTurn(game: game) ?? game.turnNumber) - game.turnNumber)
            UpcomingSessionCard(
                title: "STANDING COMMITTEE",
                description: "The inner circle convenes to vote on pending agenda items and make key decisions.",
                icon: "person.2.circle.fill",
                accentColor: Color(hex: "6A1B9A"),
                turnsUntil: turnsUntilCommittee,
                turnNumber: game.turnNumber + turnsUntilCommittee,
                isHighPriority: turnsUntilCommittee == 0
            )

            // The term on the calendar: its Committee's seven plenums and the Congress that ends it
            TermCalendarCard(game: game)

            // Current turn info
            CurrentTurnCard(game: game)
        }
        .sheet(isPresented: $showingBroadcast) {
            if let session = latestBroadcastSession {
                CongressBroadcastSheet(session: session)
            }
        }
    }
}

// MARK: - Term Calendar Card

/// The term in office on the Party's calendar (PartyCalendar.term): the
/// Central Committee's seven plenums and the Congress that ends it, each
/// held, tonight, or to come, with its in-game date.
struct TermCalendarCard: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private var sessions: [PartyCalendar.Session] { PartyCalendar.term(during: game.turnNumber) }

    private var committee: Int {
        PartyCalendar.congressNumber(meetingAt: PartyCalendar.termStart(during: game.turnNumber))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("THE \(RevolutionaryCalendar.ordinal(committee).uppercased()) CENTRAL COMMITTEE'S TERM")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.5)
                .foregroundColor(theme.inkLight)
            ForEach(sessions) { session in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(label(session))
                        .font(.system(size: 12, weight: session.kind == .partyCongress ? .bold : .regular))
                        .foregroundColor(session.turn < game.turnNumber ? theme.inkLight : theme.inkBlack)
                    Spacer()
                    Text(status(session))
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(session.turn == game.turnNumber ? theme.stampRed : theme.inkLight)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    private func label(_ session: PartyCalendar.Session) -> String {
        session.kind == .plenum ? "\(RevolutionaryCalendar.ordinal(session.number)) Plenum" : session.title
    }

    private func status(_ session: PartyCalendar.Session) -> String {
        if session.turn < game.turnNumber { return "HELD · \(RevolutionaryCalendar.formatTurnShort(session.turn))" }
        if session.turn == game.turnNumber { return "TONIGHT" }
        return RevolutionaryCalendar.formatTurnShort(session.turn)
    }
}

// MARK: - Latest Broadcast Card (tap target)

/// Compact card surfaced when a Congress session has been broadcast.
/// Tapping opens the full ceremonial read-out.
struct LatestBroadcastCard: View {
    let session: CongressSession
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(theme.sovietRed.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: "radio.fill")
                    .font(.system(size: 20))
                    .foregroundColor(theme.sovietRed)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("LATEST BROADCAST")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.5)
                    .foregroundColor(theme.inkLight)

                Text("\(session.sessionNumber.ordinalString) Session — Turn \(session.turnConvened)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(theme.inkBlack)

                Text("Tap to read the proceedings")
                    .font(.system(size: 10))
                    .foregroundColor(theme.inkGray)
                    .italic()
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundColor(theme.inkLight)
        }
        .padding(12)
        .background(theme.parchmentDark)
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

// MARK: - Congress Broadcast Sheet

/// Ceremonial broadcast read-out. Replaces the old fake-vote view.
/// No tallies, no agency — a propaganda spectacle with a "RECORDED IN
/// POLITBURO ARCHIVES" stamp and a single FILE action.
struct CongressBroadcastSheet: View {
    let session: CongressSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) var theme

    var body: some View {
        ZStack {
            theme.parchment.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Masthead
                    VStack(alignment: .leading, spacing: 6) {
                        Text("STATE BROADCAST")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(2)
                            .foregroundColor(theme.inkLight)

                        Text("THE PEOPLE'S CONGRESS")
                            .font(.system(size: 22, weight: .black))
                            .tracking(2)
                            .foregroundColor(theme.inkBlack)

                        HStack(spacing: 6) {
                            Text("\(session.sessionNumber.ordinalString) SESSION")
                            Text("•")
                            Text("TURN \(session.turnConvened)")
                            Text("•")
                            Text(session.currentType.displayName.uppercased())
                        }
                        .font(.system(size: 10, weight: .medium))
                        .tracking(0.5)
                        .foregroundColor(theme.inkGray)
                    }

                    Rectangle()
                        .fill(theme.inkBlack.opacity(0.4))
                        .frame(height: 1)

                    // Broadcast body — the narrative payload generated at session time.
                    Text(session.broadcastText.isEmpty
                         ? "The session was held. The proceedings have been filed."
                         : session.broadcastText)
                        .font(.system(size: 14))
                        .foregroundColor(theme.inkBlack)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)

                    // Archive stamp — rubber-stamp aesthetic, no real mechanic.
                    HStack {
                        Spacer()
                        ArchiveStamp()
                        Spacer()
                    }
                    .padding(.top, 10)

                    Spacer(minLength: 20)

                    // Single dismissive action — "FILE" the broadcast.
                    Button {
                        dismiss()
                    } label: {
                        Text("FILE")
                            .font(.system(size: 14, weight: .bold))
                            .tracking(2)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(theme.sovietRed)
                            .overlay(
                                Rectangle()
                                    .stroke(theme.inkBlack.opacity(0.4), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(20)
            }
        }
    }
}

/// Rotated rubber-stamp aesthetic for "RECORDED IN POLITBURO ARCHIVES".
struct ArchiveStamp: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 4) {
            Text("RECORDED IN")
                .font(.system(size: 10, weight: .black))
                .tracking(1.5)
            Text("POLITBURO ARCHIVES")
                .font(.system(size: 14, weight: .black))
                .tracking(2)
        }
        .foregroundColor(theme.sovietRed.opacity(0.75))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .overlay(
            Rectangle()
                .stroke(theme.sovietRed.opacity(0.7), lineWidth: 2.5)
        )
        .rotationEffect(.degrees(-7))
    }
}

struct UpcomingSessionCard: View {
    let title: String
    let description: String
    let icon: String
    let accentColor: Color
    let turnsUntil: Int
    let turnNumber: Int
    let isHighPriority: Bool
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 12) {
            // Icon
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(accentColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                        .font(.system(size: 12, weight: .bold))
                        .tracking(0.5)
                        .foregroundColor(theme.inkBlack)

                    if isHighPriority {
                        Text("SOON")
                            .font(.system(size: 8, weight: .bold))
                            .tracking(0.3)
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(accentColor)
                            .cornerRadius(2)
                    }
                }

                Text(description)
                    .font(.system(size: 10))
                    .foregroundColor(theme.inkGray)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if turnsUntil == 0 {
                    Text("THIS TURN")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(accentColor)
                } else {
                    Text("In \(turnsUntil)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(theme.inkBlack)
                    Text(turnsUntil == 1 ? "turn" : "turns")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkLight)
                }

                Text(RevolutionaryCalendar.formatTurnShort(turnNumber))
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkLight)
            }
        }
        .padding(12)
        .background(isHighPriority ? accentColor.opacity(0.08) : theme.parchmentDark)
        .overlay(
            Rectangle()
                .stroke(isHighPriority ? accentColor.opacity(0.5) : theme.borderTan, lineWidth: isHighPriority ? 2 : 1)
        )
    }
}

struct CurrentTurnCard: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private var year: Int {
        RevolutionaryCalendar.yearFromTurn(game.turnNumber)  // Each turn is a quarter
    }

    private var quarter: String {
        "Q\(RevolutionaryCalendar.quarterFromTurn(game.turnNumber))"
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar")
                .font(.system(size: 20))
                .foregroundColor(theme.inkGray)

            VStack(alignment: .leading, spacing: 2) {
                Text("CURRENT PERIOD")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.5)
                    .foregroundColor(theme.inkLight)

                Text("Turn \(game.turnNumber) (\(quarter) \(year))")
                    .font(theme.bodyFont)
                    .fontWeight(.medium)
                    .foregroundColor(theme.inkBlack)
            }

            Spacer()
        }
        .padding(12)
        .background(theme.parchment)
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

// MARK: - Session History Content

struct SessionHistoryContent: View {
    @Bindable var game: Game
    let committeeMeetings: [CommitteeMeeting]
    @Environment(\.theme) var theme

    private var sortedMeetings: [CommitteeMeeting] {
        committeeMeetings.sorted { $0.turnHeld > $1.turnHeld }
    }

    var body: some View {
        VStack(spacing: 12) {
            if sortedMeetings.isEmpty {
                EmptyHistoryCard()
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(sortedMeetings) { meeting in
                        MeetingHistoryCard(meeting: meeting, game: game)
                    }
                }
            }
        }
    }
}

struct EmptyHistoryCard: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 15) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(theme.inkLight)

            Text("No Session History")
                .font(theme.headerFont)
                .foregroundColor(theme.inkGray)

            Text("Past legislative sessions and committee meetings will appear here as they occur.")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkLight)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity)
        .padding(40)
        .background(theme.parchmentDark)
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct MeetingHistoryCard: View {
    let meeting: CommitteeMeeting
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var isExpanded = false

    private var atmosphereColor: Color {
        switch meeting.atmosphere {
        case .harmonious: return .statHigh
        case .tense: return .statMedium
        case .confrontational: return .statLow
        case .performative: return theme.inkGray
        }
    }

    private var atmosphereIcon: String {
        switch meeting.atmosphere {
        case .harmonious: return "checkmark.seal.fill"
        case .tense: return "exclamationmark.triangle"
        case .confrontational: return "bolt.fill"
        case .performative: return "doc.on.doc"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    // Atmosphere indicator
                    ZStack {
                        Circle()
                            .fill(atmosphereColor.opacity(0.15))
                            .frame(width: 36, height: 36)
                        Image(systemName: atmosphereIcon)
                            .font(.system(size: 14))
                            .foregroundColor(atmosphereColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Standing Committee Meeting")
                            .font(theme.bodyFont)
                            .fontWeight(.medium)
                            .foregroundColor(theme.inkBlack)

                        HStack(spacing: 8) {
                            Text("Turn \(meeting.turnHeld)")
                                .font(theme.tagFont)
                                .foregroundColor(theme.inkGray)

                            Text("•")
                                .foregroundColor(theme.inkLight)

                            Text(meeting.atmosphere.rawValue.capitalized)
                                .font(theme.tagFont)
                                .foregroundColor(atmosphereColor)
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(meeting.decisionsReached.count)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(theme.inkBlack)
                        Text("decisions")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkLight)
                    }

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12))
                        .foregroundColor(theme.inkLight)
                }
                .padding(12)
                .background(theme.parchmentDark)
            }
            .buttonStyle(.plain)

            // Expanded content
            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    // Decisions
                    if !meeting.decisionsReached.isEmpty {
                        Text("DECISIONS")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(theme.inkLight)

                        ForEach(meeting.decisionsReached) { decision in
                            DecisionRow(decision: decision, game: game)
                        }
                    }

                    // Attendance
                    HStack(spacing: 4) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 10))
                        Text("\(meeting.attendeeIds.count) members attended")
                            .font(.system(size: 11))
                    }
                    .foregroundColor(theme.inkGray)
                }
                .padding(12)
                .background(theme.parchment)
            }
        }
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct DecisionRow: View {
    let decision: CommitteeDecision
    let game: Game
    @Environment(\.theme) var theme

    private var outcomeColor: Color {
        switch decision.outcome {
        case .approved, .amendedAndApproved: return .statHigh
        case .rejected: return .statLow
        case .deferred, .referredToSubcommittee: return .statMedium
        }
    }

    private var outcomeIcon: String {
        switch decision.outcome {
        case .approved, .amendedAndApproved: return "checkmark.circle.fill"
        case .rejected: return "xmark.circle.fill"
        case .deferred: return "clock.fill"
        case .referredToSubcommittee: return "arrow.right.circle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: outcomeIcon)
                .font(.system(size: 12))
                .foregroundColor(outcomeColor)

            ClickableNarrativeText(
                text: decision.narrativeSummary,
                game: game,
                font: .system(size: 11),
                color: theme.inkGray
            )
            .lineLimit(2)

            Spacer()

            // Voting record
            HStack(spacing: 4) {
                Text("\(decision.votingRecord.votesFor)")
                    .foregroundColor(.statHigh)
                Text("/")
                    .foregroundColor(theme.inkLight)
                Text("\(decision.votingRecord.votesAgainst)")
                    .foregroundColor(.statLow)
            }
            .font(.system(size: 10, weight: .bold))
        }
        .padding(8)
        .background(outcomeColor.opacity(0.05))
        .cornerRadius(4)
    }
}

// MARK: - Historical Archives Content

struct HistoricalArchivesContent: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedEra: RevolutionaryCalendar.HistoricalEra?
    @State private var selectedType: HistoricalSessionType?

    private var playerPosition: Int {
        game.currentPositionIndex
    }

    private var isOnCommittee: Bool {
        game.standingCommittee?.playerIsOnCommittee ?? false
    }

    private var filteredSessions: [HistoricalSession] {
        var sessions = game.historicalSessions

        if let era = selectedEra {
            sessions = sessions.filter { $0.era == era.rawValue }
        }

        if let type = selectedType {
            sessions = sessions.filter { $0.sessionType == type.rawValue }
        }

        return sessions.sorted { $0.revolutionaryYear > $1.revolutionaryYear }
    }

    var body: some View {
        VStack(spacing: 12) {
            // Header
            ArchivesHeaderCard()

            // Filter controls
            ArchivesFilterControls(selectedEra: $selectedEra, selectedType: $selectedType)

            // Content
            if filteredSessions.isEmpty {
                EmptyArchivesCard()
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(filteredSessions) { session in
                        HistoricalSessionCard(
                            session: session,
                            playerPosition: playerPosition,
                            isOnCommittee: isOnCommittee
                        )
                    }
                }
            }

            // Access level legend
            AccessLevelLegend(playerPosition: playerPosition)
        }
    }
}

struct ArchivesHeaderCard: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 24))
                    .foregroundColor(theme.accentGold)

                VStack(alignment: .leading, spacing: 2) {
                    Text("HISTORICAL ARCHIVES")
                        .font(.system(size: 14, weight: .bold))
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)

                    Text("Records from \(RevolutionaryCalendar.formatLong(1))")
                        .font(.system(size: 11))
                        .foregroundColor(theme.inkGray)
                }

                Spacer()
            }

            Text("Access to classified materials depends on your position within the Party hierarchy.")
                .font(.system(size: 10))
                .foregroundColor(theme.inkLight)
                .italic()
        }
        .padding(12)
        .background(theme.parchmentDark)
        .overlay(
            Rectangle()
                .stroke(theme.accentGold.opacity(0.5), lineWidth: 1)
        )
    }
}

struct ArchivesFilterControls: View {
    @Binding var selectedEra: RevolutionaryCalendar.HistoricalEra?
    @Binding var selectedType: HistoricalSessionType?
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 8) {
            // Era filter
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    FilterChip(label: "All Eras", isSelected: selectedEra == nil) {
                        selectedEra = nil
                    }

                    ForEach(RevolutionaryCalendar.HistoricalEra.allCases, id: \.self) { era in
                        FilterChip(
                            label: era.displayName,
                            isSelected: selectedEra == era
                        ) {
                            selectedEra = selectedEra == era ? nil : era
                        }
                    }
                }
            }

            // Type filter
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    FilterChip(label: "All Types", isSelected: selectedType == nil) {
                        selectedType = nil
                    }

                    ForEach(HistoricalSessionType.allCases, id: \.self) { type in
                        FilterChip(
                            label: type.displayName,
                            isSelected: selectedType == type
                        ) {
                            selectedType = selectedType == type ? nil : type
                        }
                    }
                }
            }
        }
    }
}

struct FilterChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.theme) var theme

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(isSelected ? .white : theme.inkGray)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? theme.sovietRed : theme.parchmentDark)
                .cornerRadius(4)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(isSelected ? theme.sovietRed : theme.borderTan, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct HistoricalSessionCard: View {
    let session: HistoricalSession
    let playerPosition: Int
    let isOnCommittee: Bool
    @Environment(\.theme) var theme
    @State private var isExpanded = false

    private var isRedacted: Bool {
        session.shouldRedact(forPosition: playerPosition, isOnCommittee: isOnCommittee)
    }

    private var founder: CodexEntry? {
        // The first Congress records Kest's report; the second records his memorial.
        guard !isRedacted,
              session.sessionType == HistoricalSessionType.partyCongress.rawValue,
              (1...2).contains(session.sessionNumber) else { return nil }
        return CodexDatabase.shared.entry(for: CodexEntry.republicFounderID)
    }

    private var typeColor: Color {
        switch session.historicalSessionType {
        case .partyCongress: return theme.accentGold
        case .peoplesCongress: return theme.sovietRed
        case .standingCommittee: return Color(hex: "6A1B9A")
        case .centralCommittee: return Color(hex: "1565C0")
        case .emergencySession: return Color(hex: "E65100")
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header (always visible)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    // Type icon
                    ZStack {
                        Circle()
                            .fill(typeColor.opacity(0.15))
                            .frame(width: 36, height: 36)
                        Image(systemName: session.historicalSessionType.iconName)
                            .font(.system(size: 14))
                            .foregroundColor(typeColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(session.title)
                                .font(theme.bodyFont)
                                .fontWeight(.medium)
                                .foregroundColor(theme.inkBlack)

                            if isRedacted {
                                Text("CLASSIFIED")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(theme.sovietRed)
                                    .cornerRadius(2)
                            }
                        }

                        HStack(spacing: 6) {
                            Text(session.formattedDate)
                                .font(theme.tagFont)
                                .foregroundColor(theme.inkGray)

                            Text("•")
                                .foregroundColor(theme.inkLight)

                            Text(session.historicalEra.displayName)
                                .font(theme.tagFont)
                                .foregroundColor(typeColor)
                        }
                    }

                    Spacer()

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12))
                        .foregroundColor(theme.inkLight)
                }
                .padding(12)
                .background(theme.parchmentDark)
            }
            .buttonStyle(.plain)

            // Expanded content
            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    if let founder, let portraitId = founder.portraitTemplateId {
                        HStack(spacing: 10) {
                            PortraitView(templateId: portraitId, name: founder.term, width: 64, height: 80)
                            Text(founder.term)
                                .font(theme.bodyFont)
                                .fontWeight(.medium)
                                .foregroundColor(theme.inkBlack)
                        }
                    }

                    // Summary
                    Text("SUMMARY")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.5)
                        .foregroundColor(theme.inkLight)

                    Text(session.displaySummary(forPosition: playerPosition, isOnCommittee: isOnCommittee))
                        .font(.system(size: 12))
                        .foregroundColor(isRedacted ? theme.inkLight : theme.inkGray)
                        .italic(isRedacted)

                    // Key decisions (if accessible)
                    if !session.keyDecisions.isEmpty {
                        Text("KEY DECISIONS")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(theme.inkLight)
                            .padding(.top, 4)

                        ForEach(session.displayKeyDecisions(forPosition: playerPosition, isOnCommittee: isOnCommittee), id: \.self) { decision in
                            HStack(alignment: .top, spacing: 6) {
                                Circle()
                                    .fill(isRedacted ? theme.inkLight : typeColor)
                                    .frame(width: 4, height: 4)
                                    .padding(.top, 5)

                                Text(decision)
                                    .font(.system(size: 11))
                                    .foregroundColor(isRedacted ? theme.inkLight : theme.inkGray)
                                    .italic(isRedacted)
                            }
                        }
                    }

                    // Secret summary (if accessible)
                    if let secretSummary = session.displaySecretSummary(forPosition: playerPosition, isOnCommittee: isOnCommittee) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Image(systemName: "eye.fill")
                                    .font(.system(size: 9))
                                Text("RESTRICTED INFORMATION")
                                    .font(.system(size: 9, weight: .bold))
                                    .tracking(0.5)
                            }
                            .foregroundColor(theme.sovietRed)
                            .padding(.top, 6)

                            Text(secretSummary)
                                .font(.system(size: 11))
                                .foregroundColor(theme.inkGray)
                                .italic()
                        }
                    }

                    // Member changes (if any)
                    if !session.memberChanges.isEmpty && !isRedacted {
                        Text("PERSONNEL CHANGES")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(theme.inkLight)
                            .padding(.top, 4)

                        ForEach(session.memberChanges, id: \.self) { change in
                            Text("• \(change)")
                                .font(.system(size: 11))
                                .foregroundColor(theme.inkGray)
                        }
                    }
                }
                .padding(12)
                .background(theme.parchment)
            }
        }
        .overlay(
            Rectangle()
                .stroke(isRedacted ? theme.sovietRed.opacity(0.3) : theme.borderTan, lineWidth: 1)
        )
    }
}

struct EmptyArchivesCard: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 30))
                .foregroundColor(theme.inkLight)

            Text("No Matching Records")
                .font(theme.bodyFont)
                .foregroundColor(theme.inkGray)

            Text("Adjust filters to view historical sessions.")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkLight)
        }
        .frame(maxWidth: .infinity)
        .padding(30)
        .background(theme.parchmentDark)
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct AccessLevelLegend: View {
    let playerPosition: Int
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("ACCESS CLEARANCE")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.5)
                .foregroundColor(theme.inkLight)

            HStack(spacing: 12) {
                AccessLegendItem(label: "Public", level: 0, playerPosition: playerPosition)
                AccessLegendItem(label: "Restricted", level: 5, playerPosition: playerPosition)
                AccessLegendItem(label: "Secret", level: 7, playerPosition: playerPosition)
            }

            Text("Your current position: Level \(playerPosition)")
                .font(.system(size: 10))
                .foregroundColor(theme.inkGray)
                .padding(.top, 2)
        }
        .padding(12)
        .background(theme.parchment)
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct AccessLegendItem: View {
    let label: String
    let level: Int
    let playerPosition: Int
    @Environment(\.theme) var theme

    private var hasAccess: Bool {
        playerPosition >= level
    }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(hasAccess ? Color.statHigh : theme.sovietRed)
                .frame(width: 8, height: 8)

            Text(label)
                .font(.system(size: 10))
                .foregroundColor(hasAccess ? theme.inkGray : theme.inkLight)
        }
    }
}
