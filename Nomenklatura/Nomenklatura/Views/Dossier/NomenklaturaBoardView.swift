//
//  NomenklaturaBoardView.swift
//  Nomenklatura
//
//  The BOARD tab of the Dossier: every named post, who holds it, whom
//  they owe, and how the Central Committee would vote today. Tapping a
//  post opens its file — appoint, rotate, sideline or dismiss from there.
//  The Congress slate (whom you endorse for the Standing Committee) is
//  set from the meter.
//

import SwiftData
import SwiftUI

struct NomenklaturaBoardView: View {
    @Bindable var game: Game
    @State private var selectedPost: PostDefinition?
    @State private var showingSlate = false
    @State private var hallRehearsalError = false
    @Environment(\.theme) var theme
    @Environment(\.modelContext) private var modelContext

    private let service = NomenklaturaService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let board = service.board(in: game) {
                if HallSessionPresentation.rehearsalEnabled,
                   game.playerCharacterTemplateId != nil,
                   game.currentStatus == .active {
                    hallRehearsalCallout
                }

                CentralCommitteeMeter(
                    projection: service.projection(board: board, game: game),
                    nextCongressTurn: nextCongressTurn,
                    turnNumber: game.turnNumber,
                    lastPlenum: board.lastPlenum
                )

                if let plan = board.scheduledPlenum, plan.leaked {
                    plenumCallout(plan)
                }

                congressCallout(board: board)

                if let postID = game.playerFormerPostId,
                   let post = NomenklaturaCatalog.post(postID) {
                    formerPostCallout(post, board: board)
                }

                let vacancies = service.vacantPosts(in: game)
                if !vacancies.isEmpty {
                    vacancyCallout(vacancies)
                }

                ForEach(PostGroup.allCases, id: \.self) { group in
                    groupSection(group, board: board)
                }
            } else {
                EmptyStateView(message: "The nomenklatura register is being compiled.")
            }
        }
        .onAppear {
            // Saves that predate the board are seated on first look.
            service.ensureBoard(game: game)
        }
        .sheet(item: $selectedPost) { post in
            PostFileSheet(game: game, post: post)
        }
        .sheet(isPresented: $showingSlate) {
            CongressSlateSheet(game: game)
        }
    }

    private var hallRehearsalCallout: some View {
        let session = HallSessionPresentation.snapshot(for: game)
        let action: (label: String, id: String, phase: HallSessionPresentation.Phase, status: String)
        switch session.phase {
        case .idle:
            action = ("Call Hall Rehearsal", "hall-rehearsal-call", .called, "Hall empty")
        case .called:
            action = ("Convene Hall Rehearsal", "hall-rehearsal-convene", .inSession, "Rehearsal called")
        case .inSession:
            action = ("Adjourn Hall Rehearsal", "hall-rehearsal-adjourn", .concluded, "Rehearsal in session")
        case .concluded:
            action = ("Call Hall Rehearsal", "hall-rehearsal-call", .called, "Rehearsal adjourned")
        }
        return VStack(alignment: .leading, spacing: 5) {
            Text("HALL OF THE PEOPLE")
                .font(theme.labelFont)
                .tracking(1)
                .foregroundColor(theme.inkBlack)
            Text(action.status)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .accessibilityIdentifier("hall-rehearsal-status")
            Button(action.label) {
                let changed = HallSessionPresentation.setRehearsalPhase(action.phase, in: game)
                hallRehearsalError = !changed || !CastPrototypeRoster.publishCommitted(for: game, context: modelContext)
            }
            .font(theme.labelFont)
            .accessibilityIdentifier(action.id)
            if session.phase == .inSession {
                hallDelegateRegister
            }
            if hallRehearsalError {
                Text("The Hall preview could not be saved.")
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.stampRed)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    private var hallDelegateRegister: some View {
        DisclosureGroup("Delegates in attendance") {
            LazyVStack(alignment: .leading, spacing: 7) {
                ForEach(HallDelegateCatalog.attendees(for: game), id: \.seatID) { attendee in
                    let character = attendee.character
                    let faction = character.factionId.flatMap { id in
                        game.factions.first(where: { $0.factionId == id })?.name
                    } ?? "Unaffiliated"
                    VStack(alignment: .leading, spacing: 1) {
                        Text(character.name)
                            .font(theme.labelFont)
                            .foregroundColor(theme.inkBlack)
                        Text("\(faction) · \(attendee.postTitle)")
                            .font(theme.bodyFontSmall)
                            .foregroundColor(theme.inkGray)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(theme.bodyFontSmall)
        .accessibilityIdentifier("hall-rehearsal-delegates")
    }

    private func congressCallout(board: NomenklaturaBoard) -> some View {
        let projection = service.projectCongress(board: board, game: game)
        return Button {
            showingSlate = true
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "person.3.sequence.fill")
                    .foregroundColor(theme.inkBlack)
                VStack(alignment: .leading, spacing: 2) {
                    Text("STANDING COMMITTEE SLATE")
                        .font(theme.labelFont)
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)
                    Text("At the Congress in the \(RevolutionaryCalendar.formatTurnWithQuarter(nextCongressTurn)) the new Central Committee's 1st plenum elects the Standing Committee seat by seat. On today's count your slate carries \(projection.slateSeats) of \(projection.seats.count) seats. Tap to choose whom you endorse.")
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10))
                    .foregroundColor(theme.inkLight)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// A challenger's extraordinary plenum that your network has uncovered.
    private func plenumCallout(_ plan: PlenumGambit) -> some View {
        let lead = plan.organizerIds.first.flatMap { id in game.characters.first { $0.id.uuidString == id } }
        let count = service.scheduledPlenumCount(game: game) ?? plan.projectedAgainst
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: "building.columns.fill")
                .foregroundColor(theme.stampRed)
            VStack(alignment: .leading, spacing: 2) {
                Text("EXTRAORDINARY PLENUM: TURN \(plan.convenesTurn)")
                    .font(theme.labelFont)
                    .tracking(1)
                    .foregroundColor(theme.stampRed)
                Text("\(lead?.name ?? "A challenger") is canvassing the delegations to remove you. Their count today: \(count) votes against you; \(NomenklaturaCatalog.majority) removes you. Every delegation you win back is one they cannot count.")
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.stampRed.opacity(0.06))
        .overlay(Rectangle().stroke(theme.stampRed.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var nextCongressTurn: Int {
        PartyCalendar.congressTurn(onOrAfter: game.turnNumber)
    }

    private func formerPostCallout(_ post: PostDefinition, board: NomenklaturaBoard) -> some View {
        let holder: String
        switch service.occupancy(of: post.id, board: board, game: game) {
        case .vacant: holder = "Vacant"
        case .suspended(let character): holder = "\(character.name) · Suspended"
        case .held(let character): holder = character.name
        }
        return Button {
            selectedPost = post
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("YOUR FORMER POST")
                        .font(theme.tagFont)
                        .tracking(1)
                        .foregroundColor(theme.stampRed)
                    Text(post.title)
                        .font(theme.labelFont)
                        .foregroundColor(theme.inkBlack)
                    Text(holder)
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(theme.inkGray)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.parchmentDark)
            .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("castPrototypeFormerPost")
    }

    private func vacancyCallout(_ vacancies: [PostDefinition]) -> some View {
        let votes = vacancies.reduce(0) { $0 + $1.ccVotes }
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundColor(theme.stampRed)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(vacancies.count) POST\(vacancies.count == 1 ? "" : "S") VACANT")
                    .font(theme.labelFont)
                    .tracking(1)
                    .foregroundColor(theme.stampRed)
                Text("\(votes) Central Committee votes have no one to follow, so they drift with the elite's mood. Fill a post and its delegation starts following your appointee.")
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.stampRed.opacity(0.06))
        .overlay(Rectangle().stroke(theme.stampRed.opacity(0.35), lineWidth: 1))
    }

    private func groupSection(_ group: PostGroup, board: NomenklaturaBoard) -> some View {
        let posts = NomenklaturaCatalog.posts(in: group)
        let votes = posts.reduce(0) { $0 + $1.ccVotes }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(group.displayName)
                    .font(theme.labelFont)
                    .tracking(1.5)
                    .foregroundColor(theme.inkBlack)
                Spacer()
                if votes > 0 {
                    Text("\(votes) VOTES")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                }
            }
            Text(group.blurb)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 8)], spacing: 8) {
                ForEach(posts) { post in
                    Button {
                        selectedPost = post
                    } label: {
                        PostCard(game: game, post: post, board: board)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 6)
    }
}

// MARK: - Central Committee Meter

struct CentralCommitteeMeter: View {
    let projection: CCProjection
    let nextCongressTurn: Int
    let turnNumber: Int
    var lastPlenum: PlenumRecord? = nil
    @Environment(\.theme) var theme

    private var total: Double { Double(NomenklaturaCatalog.totalVotes) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("CENTRAL COMMITTEE")
                    .font(theme.labelFont)
                    .tracking(1.5)
                    .foregroundColor(theme.inkBlack)
                Spacer()
                Text(projection.band.displayName)
                    .font(theme.tagFont)
                    .tracking(1)
                    .foregroundColor(bandColor)
            }

            Text("\(projection.withYou) of \(NomenklaturaCatalog.totalVotes) with you")
                .font(theme.headerFont)
                .foregroundColor(theme.inkBlack)

            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        Rectangle().fill(Color.statHigh)
                            .frame(width: width * Double(projection.withYou) / total)
                        Rectangle().fill(Color.statMedium.opacity(0.6))
                            .frame(width: width * Double(projection.undecided) / total)
                        Rectangle().fill(Color.statLow)
                    }
                    Rectangle()
                        .fill(theme.inkBlack)
                        .frame(width: 2, height: 22)
                        .offset(x: width * Double(NomenklaturaCatalog.majority) / total - 1)
                }
            }
            .frame(height: 16)

            HStack(spacing: 12) {
                legend(color: .statHigh, label: "With you \(projection.withYou)")
                legend(color: .statMedium, label: "Undecided \(projection.undecided)")
                legend(color: .statLow, label: "Against \(projection.against)")
            }

            Text("A majority is \(NomenklaturaCatalog.majority). Each post's delegation follows its holder more closely the longer they serve; the rest drift with the elite's mood. Next Party Congress: \(RevolutionaryCalendar.formatTurnWithQuarter(nextCongressTurn)) (\(nextCongressTurn <= turnNumber ? "tonight" : "in " + LawDeskService.quartersText(nextCongressTurn - turnNumber))).")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)

            if let lastPlenum {
                Text("Last plenum (turn \(lastPlenum.turn)): \(lastPlenum.title) — \(lastPlenum.carried ? "you prevailed" : "you were defeated"), \(lastPlenum.withYou) to \(lastPlenum.against).")
                    .font(theme.tagFont)
                    .foregroundColor(lastPlenum.carried ? theme.inkGray : theme.stampRed)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var bandColor: Color {
        switch projection.band {
        case .secure, .working: return .statHigh
        case .contested: return .statMedium
        case .lost: return .statLow
        }
    }

    private func legend(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Rectangle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(theme.tagFont)
                .foregroundColor(theme.inkGray)
        }
    }
}

// MARK: - Post Card

private struct PostCard: View {
    let game: Game
    let post: PostDefinition
    let board: NomenklaturaBoard
    @Environment(\.theme) var theme

    private let service = NomenklaturaService.shared

    var body: some View {
        let occupancy = service.occupancy(of: post.id, board: board, game: game)
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top) {
                Text(post.title.uppercased())
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if post.ccVotes > 0 {
                    Text("\(post.ccVotes)")
                        .font(theme.statFont)
                        .foregroundColor(theme.inkBlack)
                        .accessibilityLabel("\(post.ccVotes) votes")
                }
            }

            switch occupancy {
            case .vacant:
                Text("VACANT")
                    .font(theme.labelFont)
                    .tracking(2)
                    .foregroundColor(post.isSidelining ? theme.inkLight : theme.stampRed)
            case .suspended(let holder):
                Text(holder.name)
                    .font(theme.labelFont)
                    .foregroundColor(theme.inkGray)
                    .strikethrough()
                Text(holder.currentStatus == .detained ? "DETAINED" : "SUSPENDED")
                    .font(theme.tagFont)
                    .foregroundColor(theme.stampRed)
            case .held(let holder):
                Text(holder.name)
                    .font(theme.labelFont)
                    .foregroundColor(theme.inkBlack)
                    .lineLimit(1)
                allegianceLine(holder)
                badges(holder)
                if post.ccVotes > 0 {
                    alignmentBar
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(theme.parchment)
        .overlay(Rectangle().stroke(borderColor(occupancy), lineWidth: 1))
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func badges(_ holder: GameCharacter) -> some View {
        let isBaron = service.isBaron(postId: post.id, board: board, game: game)
        let isActing = service.isActing(postId: post.id, board: board)
        let isHeir = post.id == NomenklaturaService.heirPostId && service.heir(in: game)?.id == holder.id
        if isBaron || isActing || isHeir {
            HStack(spacing: 4) {
                if isHeir { badge("HEIR", color: theme.inkBlack) }
                if isActing { badge("ACTING", color: theme.stampRed) }
                if isBaron { badge("BARON", color: theme.stampRed) }
            }
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(theme.tagFont)
            .tracking(1)
            .foregroundColor(color)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .overlay(Rectangle().stroke(color.opacity(0.6), lineWidth: 1))
    }

    private func allegianceLine(_ holder: GameCharacter) -> some View {
        let stance = service.stance(forScore: service.stanceScore(of: holder, board: board, game: game))
        return HStack(spacing: 4) {
            Circle().fill(stanceColor(stance)).frame(width: 7, height: 7)
            Text(allegianceLabel(holder))
                .font(theme.tagFont)
                .foregroundColor(theme.inkGray)
                .lineLimit(1)
        }
    }

    private func allegianceLabel(_ holder: GameCharacter) -> String {
        if holder.isRival { return "YOUR RIVAL" }
        guard let patronId = service.patronId(of: holder, board: board) else { return "NO PATRON" }
        if patronId == NomenklaturaService.playerPatron { return "YOUR APPOINTEE" }
        guard let patron = game.characters.first(where: { $0.id.uuidString == patronId }) else { return "PATRON FALLEN" }
        if patron.templateId == NomenklaturaCatalog.predecessorTemplateId { return "PREDECESSOR'S CLIENT" }
        if patron.isRival { return "RIVAL'S CLIENT" }
        return "OWES \(patron.name.uppercased())"
    }

    private var alignmentBar: some View {
        let alignment = board.assignments[post.id]?.alignment ?? 0
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(theme.borderTan.opacity(0.5))
                Rectangle().fill(theme.inkGray).frame(width: proxy.size.width * alignment)
            }
        }
        .frame(height: 3)
        .accessibilityLabel("Delegation alignment \(Int(alignment * 100)) percent")
    }

    private func borderColor(_ occupancy: PostOccupancy) -> Color {
        switch occupancy {
        case .vacant: return post.isSidelining ? theme.borderTan : theme.stampRed.opacity(0.6)
        case .suspended: return theme.stampRed.opacity(0.6)
        case .held: return theme.borderTan
        }
    }

    private func stanceColor(_ stance: CCStance) -> Color {
        switch stance {
        case .withYou: return .statHigh
        case .undecided: return .statMedium
        case .against: return .statLow
        }
    }
}

// MARK: - Post File Sheet

struct PostFileSheet: View {
    @Bindable var game: Game
    let post: PostDefinition
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var resultMessage: String?
    @State private var resultSucceeded = true
    @State private var pendingConfirmation: PendingMove?
    @State private var showingHallCandidates = false
    @State private var hallCandidateQuery = ""

    private let service = NomenklaturaService.shared

    private struct PendingMove: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
        let perform: () -> NomenklaturaMoveResult
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if let resultMessage {
                        resultBanner(resultMessage)
                    }
                    if let board = service.board(in: game) {
                        switch service.occupancy(of: post.id, board: board, game: game) {
                        case .held(let holder):
                            holderFile(holder, board: board)
                            if service.isActing(postId: post.id, board: board) {
                                actingNote(holder)
                                candidateList()
                            } else if !post.isHonorary && holder.currentRole != .leader {
                                holderMoves(holder)
                            }
                        case .suspended(let holder):
                            suspendedNote(holder)
                            candidateList()
                        case .vacant:
                            if post.isSidelining {
                                sideliningNote
                            } else {
                                candidateList()
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(theme.parchment)
            .onAppear {
                // A thin candidate list draws on the cadre reserve.
                service.prepareCandidates(for: post.id, game: game)
            }
            .navigationTitle(post.group.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Text(game.isTodayLoop ? MoveOption.hoursLeftText(game.actionPoints) : "AP \(game.actionPoints)")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                }
            }
            .confirmationDialog(
                pendingConfirmation?.title ?? "",
                isPresented: Binding(
                    get: { pendingConfirmation != nil },
                    set: { if !$0 { pendingConfirmation = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingConfirmation
            ) { move in
                Button("Confirm") {
                    let result = move.perform()
                    var message = result.message
                    if result.success, !CastPrototypeRoster.publishCommitted(for: game, context: modelContext) {
                        message += " The cast appearances could not be saved."
                    }
                    withAnimation(.easeOut(duration: 0.2)) {
                        resultSucceeded = result.success
                        resultMessage = message
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { move in
                Text(move.detail)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(post.title.uppercased())
                .font(theme.headerFont)
                .tracking(1)
                .foregroundColor(theme.inkBlack)
                .fixedSize(horizontal: false, vertical: true)
            Text(post.summary)
                .font(theme.bodyFont)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                chip(post.ccVotes > 0 ? "\(post.ccVotes) CC VOTES" : "NO CC VOTES")
                ForEach(post.powers, id: \.self) { power in
                    chip(power.displayName.uppercased())
                }
            }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(theme.tagFont)
            .foregroundColor(theme.inkBlack)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    private func resultBanner(_ message: String) -> some View {
        Text(message)
            .font(theme.bodyFontSmall)
            .foregroundColor(resultSucceeded ? theme.inkBlack : theme.stampRed)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((resultSucceeded ? Color.statHigh : theme.stampRed).opacity(0.08))
            .overlay(Rectangle().stroke((resultSucceeded ? Color.statHigh : theme.stampRed).opacity(0.4), lineWidth: 1))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Holder

    private func holderFile(_ holder: GameCharacter, board: NomenklaturaBoard) -> some View {
        let score = service.stanceScore(of: holder, board: board, game: game)
        let stance = service.stance(forScore: score)
        let assignment = board.assignments[post.id]
        let share = service.voteShare(for: post, board: board, game: game)
        return VStack(alignment: .leading, spacing: 8) {
            sectionTitle("HOLDER")
            Text(holder.name)
                .font(theme.headerFont)
                .foregroundColor(theme.inkBlack)
            factRow("Stance toward you", "\(stance.displayName) (\(score))")
            factRow("Owes their post to", service.patronName(of: holder, in: game))
            factRow("Faction", factionName(holder.factionId))
            factRow("Competence", "\(holder.personalityCompetent)")
            factRow("Ambition", "\(holder.personalityAmbitious)")
            factRow("Appointment debt", holder.gratitudeLevel > 0 ? "\(holder.gratitudeLevel)" : "Spent")
            if let assignment {
                factRow("In post", "\(max(0, game.turnNumber - assignment.appointedTurn)) turns")
                if post.ccVotes > 0 {
                    factRow("Delegation follows them", "\(Int((assignment.alignment * 100).rounded()))%")
                }
            }
            if service.isBaron(postId: post.id, board: board, game: game) {
                Text("A baron: \(BalanceConfig.boardBaronTenureTurns)+ turns in this post. The machine is theirs, the delegation follows them almost to a man, and their hands are in the till\(post.regionId != nil ? " — and in the region's figures" : ""). Moving them will unsettle every other boss.")
                    .font(theme.tagFont)
                    .foregroundColor(theme.stampRed)
                    .fixedSize(horizontal: false, vertical: true)
            }
            let tail = service.tailVotes(of: holder, board: board, game: game)
            factRow("Their clients' votes", tail > 0 ? "\(tail)" : "None")
            if post.ccVotes > 0 {
                factRow("This post's votes today", String(format: "%.0f with you · %.0f undecided · %.0f against",
                                                         share.withYou, share.undecided, share.against))
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    private func holderMoves(_ holder: GameCharacter) -> some View {
        let vacantWorking = service.vacantPosts(in: game).filter { $0.id != post.id }
        let vacantSidelining = service.vacantPosts(in: game, includeSidelining: true).filter { $0.isSidelining }
        let cost = BalanceConfig.boardMoveAPCost
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle("MOVES")
            if !post.isSidelining && !vacantWorking.isEmpty {
                Menu {
                    ForEach(vacantWorking) { target in
                        Button("\(target.title) (\(target.ccVotes) votes)") {
                            pendingConfirmation = PendingMove(
                                title: "Transfer \(holder.name)?",
                                detail: "To \(target.title). Breaks their grip on their old delegation; a step down will be resented. Costs \(costText(cost)).",
                                perform: { service.rotate(holder, to: target.id, game: game) }
                            )
                        }
                    }
                } label: {
                    moveLabel("ROTATE TO ANOTHER POST", "Break up a machine before it forms. \(costText(cost)).")
                }
            } else if post.group == .embassies && !vacantWorking.isEmpty {
                Menu {
                    ForEach(vacantWorking) { target in
                        Button("\(target.title) (\(target.ccVotes) votes)") {
                            pendingConfirmation = PendingMove(
                                title: "Recall \(holder.name)?",
                                detail: "Back from abroad to serve as \(target.title). Costs \(costText(cost)).",
                                perform: { service.rotate(holder, to: target.id, game: game) }
                            )
                        }
                    }
                } label: {
                    moveLabel("RECALL TO A WORKING POST", "Bring them home. \(costText(cost)).")
                }
            }
            if !post.isSidelining && !vacantSidelining.isEmpty {
                Menu {
                    ForEach(vacantSidelining) { target in
                        Button(target.title) {
                            pendingConfirmation = PendingMove(
                                title: "Sideline \(holder.name)?",
                                detail: "To \(target.title). Removes their votes and powers without a purge. Costs \(costText(cost)) and \(-BalanceConfig.boardSidelineNetworkCost) network.",
                                perform: { service.kickUpstairs(holder, to: target.id, game: game) }
                            )
                        }
                    }
                } label: {
                    moveLabel("KICK UPSTAIRS", "An honorary post or an embassy. \(costText(cost)), \(-BalanceConfig.boardSidelineNetworkCost) network.")
                }
            }
            if !post.isHonorary {
                Button {
                    pendingConfirmation = PendingMove(
                        title: "Dismiss \(holder.name)?",
                        detail: "They lose the post and join the cadre reserve, with a grudge.\(post.rank >= 5 ? " Dismissing a senior official adds to elite resentment." : "") Costs \(costText(cost)).",
                        perform: { service.dismiss(holder, game: game) }
                    )
                } label: {
                    moveLabel("DISMISS", "Relieve them of duties. They will remember. \(costText(cost)).")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func moveLabel(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(theme.labelFont)
                .tracking(1)
                .foregroundColor(theme.inkBlack)
            Text(detail)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
        .contentShape(Rectangle())
    }

    private func actingNote(_ holder: GameCharacter) -> some View {
        Text("\(holder.name) is only acting in this post, installed by the Organization Department while it sat vacant. They owe it to \(service.patronName(of: holder, in: game)), not to you. Appoint your own candidate and they step aside.")
            .font(theme.bodyFontSmall)
            .foregroundColor(theme.inkGray)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func suspendedNote(_ holder: GameCharacter) -> some View {
        Text("\(holder.name) is \(holder.currentStatus == .detained ? "in detention" : "suspended pending investigation"). Their delegation has no one to follow. Appointing a replacement ends their claim on the post.")
            .font(theme.bodyFontSmall)
            .foregroundColor(theme.inkGray)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var sideliningNote: some View {
        Text("This post carries no votes. It is filled by sidelining a serving official: open their post and choose Kick Upstairs.")
            .font(theme.bodyFontSmall)
            .foregroundColor(theme.inkGray)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Candidates

    private func candidateList() -> some View {
        let candidates = service.candidates(for: post.id, game: game)
        let cost = service.apCost(forAppointingTo: post)
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle("CANDIDATES")
            Text(candidateCostNote(cost: cost))
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
                .fixedSize(horizontal: false, vertical: true)
            if candidates.isEmpty {
                Text("The cadre reserve has no one suitable.")
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.inkLight)
            }
            ForEach(candidates) { candidate in
                candidateCard(candidate, cost: cost)
            }
            if game.playerCharacterTemplateId != nil {
                hallCandidatePicker(cost: cost)
            }
        }
    }

    private func hallCandidatePicker(cost: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                showingHallCandidates.toggle()
            } label: {
                HStack {
                    Text("Find a Hall delegate")
                    Spacer()
                    Image(systemName: showingHallCandidates ? "chevron.down" : "chevron.right")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("hall-candidate-picker")
            .accessibilityValue(showingHallCandidates ? "Expanded" : "Collapsed")

            if showingHallCandidates, let board = service.board(in: game) {
                let members = Set(HallDelegateCatalog.attendees(for: game).map { $0.character.id })
                let query = hallCandidateQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                let matches = service.candidatePool(for: post, board: board, game: game).filter {
                    members.contains($0.id) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query))
                }
                TextField("Search Hall delegates", text: $hallCandidateQuery)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("hall-candidate-search")
                    .padding(.vertical, 6)
                if matches.isEmpty {
                    Text("No eligible Hall delegates match.")
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                }
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(matches, id: \.id) { character in
                        Button {
                            confirmAppointment(character, cost: cost)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(character.name)
                                    .font(theme.labelFont)
                                Text("\(factionName(character.factionId)) · \(character.title ?? "Party Delegate")")
                                    .font(theme.bodyFontSmall)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityIdentifier("hall-candidate-\(character.templateId)")
                        .disabled(game.actionPoints < cost)
                    }
                }
            }
        }
        .font(theme.bodyFontSmall)
    }

    private func candidateCard(_ candidate: AppointmentCandidate, cost: Int) -> some View {
        let character = candidate.character
        let stance = service.stance(forScore: candidate.stanceAfter)
        let leaving = candidate.currentPostId.flatMap { NomenklaturaCatalog.post($0) }
        return VStack(alignment: .leading, spacing: 6) {
            Text(candidate.kind.displayName)
                .font(theme.tagFont)
                .tracking(1)
                .foregroundColor(theme.stampRed)
            Text(character.name)
                .font(theme.labelFont)
                .foregroundColor(theme.inkBlack)
            if !candidate.kind.explanation.isEmpty {
                Text(candidate.kind.explanation)
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.inkGray)
                    .fixedSize(horizontal: false, vertical: true)
            }
            factRow("Now", character.title ?? "Cadre reserve")
            factRow("Faction", factionName(character.factionId))
            factRow("Owes their career to", service.patronName(of: character, in: game))
            factRow("Competence", "\(character.personalityCompetent)")
            factRow("Stance once appointed", "\(stance.displayName) (\(candidate.stanceAfter))")
            factRow("Votes with you", "\(signed(candidate.deltaNow)) now · \(signed(candidate.deltaAfterCongress)) after the Congress")
            if let leaving, !leaving.isSidelining {
                Text("Leaves \(leaving.title) vacant.")
                    .font(theme.tagFont)
                    .foregroundColor(theme.stampRed)
            }
            Button {
                confirmAppointment(character, cost: cost)
            } label: {
                Text("APPOINT · \(costText(cost).uppercased())")
                    .font(theme.labelFont)
                    .tracking(1)
                    .foregroundColor(game.actionPoints >= cost ? theme.parchment : theme.inkLight)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(game.actionPoints >= cost ? theme.stampRed : theme.borderTan)
            }
            .buttonStyle(.plain)
            .disabled(game.actionPoints < cost)
        }
        .padding(12)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }

    private func confirmAppointment(_ character: GameCharacter, cost: Int) {
        pendingConfirmation = PendingMove(
            title: "Appoint \(character.name)?",
            detail: "As \(post.title). Costs \(costText(cost)).\(service.appointmentBypassesCommittee(post, game: game) ? " Proceeds without Standing Committee approval" + (LawDeskService.bypassText(game: game).map { ": \($0)." } ?? ".") : "")",
            perform: { service.appoint(character, to: post.id, game: game) }
        )
    }

    private func candidateCostNote(cost: Int) -> String {
        let heirNote = post.id == NomenklaturaService.heirPostId
            ? "Naming the heir settles the elite (+\(BalanceConfig.boardHeirEliteGain) mood) and gives everyone an obvious alternative to you. "
            : ""
        return heirNote + costNote(cost: cost)
    }

    private func costNote(cost: Int) -> String {
        if service.appointmentBypassesCommittee(post, game: game) {
            let price = LawDeskService.bypassText(game: game).map { " (\($0))" } ?? ""
            return "A senior appointment costs \(costText(cost)). The Appointment Confirmation Process says the Standing Committee must approve it; you sign it anyway, and the committee will note it\(price). Abolish the law at the law desk and that cost goes away."
        }
        if post.isSenior {
            let when = game.laws.first { $0.lawId == LawDeskService.appointmentLawId }?.turnEnacted
                .map { " in the \(RevolutionaryCalendar.formatTurnWithQuarter($0))" } ?? ""
            return "A senior appointment costs \(costText(cost)). The confirmation process was abolished\(when): the Standing Committee is not consulted, and nothing extra is charged."
        }
        return "An appointment costs \(costText(cost)). Your appointee's delegation follows them more closely each turn they serve."
    }

    // MARK: Helpers

    /// A cost in the loop's words: "1 Hour" in the new loop, "1 AP" in the
    /// classic one (Hours are action points; TurnLoop.swift).
    private func costText(_ cost: Int) -> String {
        game.isTodayLoop ? TodayLoop.hoursText(cost) : "\(cost) AP"
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(theme.labelFont)
            .tracking(1.5)
            .foregroundColor(theme.inkGray)
    }

    private func factRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
            Spacer(minLength: 8)
            Text(value)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkBlack)
                .multilineTextAlignment(.trailing)
        }
    }

    private func factionName(_ factionId: String?) -> String {
        guard let factionId else { return "None" }
        return game.factions.first { $0.factionId == factionId }?.name ?? factionId
    }

    private func signed(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }
}

// MARK: - Congress Slate Sheet

/// Whom you endorse for the Standing Committee at the next Party Congress,
/// and how each seat would go on today's Central Committee count.
struct CongressSlateSheet: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss

    private let service = NomenklaturaService.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let board = service.board(in: game) {
                        content(board: board)
                    }
                }
                .padding(16)
            }
            .background(theme.parchment)
            .navigationTitle("CONGRESS SLATE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func content(board: NomenklaturaBoard) -> some View {
        let candidates = service.congressCandidates(board: board, game: game)
        let slate = Set(service.congressSlate(board: board, game: game).map(\.id))
        let projection = service.projectCongress(board: board, game: game)

        Text("The Central Committee elects \(BalanceConfig.congressSeats) members of the Standing Committee, one seat at a time: your strongest endorsed candidate against the strongest candidate you did not endorse. Delegations that are with you vote your slate; those against you vote against it; each holder's own clients vote for their patron. Endorse up to \(BalanceConfig.congressSeats).")
            .font(theme.bodyFontSmall)
            .foregroundColor(theme.inkGray)
            .fixedSize(horizontal: false, vertical: true)

        Text("ON TODAY'S COUNT")
            .font(theme.labelFont)
            .tracking(1.5)
            .foregroundColor(theme.inkGray)
        ForEach(projection.seats) { seat in
            HStack(alignment: .firstTextBaseline) {
                Text("Seat \(seat.seat)")
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
                    .frame(width: 44, alignment: .leading)
                Text(seat.winner.name)
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.inkBlack)
                Spacer(minLength: 8)
                Text(seatLabel(seat))
                    .font(theme.tagFont)
                    .foregroundColor(seat.wonBySlate ? Color.statHigh : theme.stampRed)
                    .multilineTextAlignment(.trailing)
            }
        }
        if projection.seats.isEmpty {
            Text("No official currently meets the Standing Committee's requirements.")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkLight)
        }

        Text("CANDIDATES")
            .font(theme.labelFont)
            .tracking(1.5)
            .foregroundColor(theme.inkGray)
            .padding(.top, 4)
        ForEach(candidates, id: \.id) { candidate in
            candidateRow(candidate, endorsed: slate.contains(candidate.id), slateFull: slate.count >= BalanceConfig.congressSeats, board: board)
        }
    }

    private func seatLabel(_ seat: CongressSeat) -> String {
        guard let votes = seat.slateVotes, let challenger = seat.challenger, let candidate = seat.slateCandidate else {
            return seat.wonBySlate ? "YOUR SLATE · UNOPPOSED" : "OFF YOUR SLATE · UNOPPOSED"
        }
        let rest = NomenklaturaCatalog.totalVotes - votes
        return seat.wonBySlate
            ? "YOUR SLATE \(votes)–\(rest) over \(challenger.name)"
            : "BEATS \(candidate.name) \(rest)–\(votes)"
    }

    private func candidateRow(_ candidate: GameCharacter, endorsed: Bool, slateFull: Bool, board: NomenklaturaBoard) -> some View {
        let score = service.stanceScore(of: candidate, board: board, game: game)
        let stance = service.stance(forScore: score)
        let postTitle = service.post(heldBy: candidate, in: game)?.title ?? "No post"
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(candidate.name)
                    .font(theme.labelFont)
                    .foregroundColor(theme.inkBlack)
                Text(postTitle)
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
                    .lineLimit(2)
                Text("\(stance.displayName) (\(score)) · \(service.tailVotes(of: candidate, board: board, game: game)) votes in their tail")
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
            }
            Spacer(minLength: 8)
            Button {
                service.setEndorsement(candidate, endorsed: !endorsed, game: game)
            } label: {
                Text(endorsed ? "ENDORSED" : "ENDORSE")
                    .font(theme.tagFont)
                    .tracking(1)
                    .foregroundColor(endorsed ? theme.parchment : theme.inkBlack)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(endorsed ? theme.stampRed : Color.clear)
                    .overlay(Rectangle().stroke(endorsed ? theme.stampRed : theme.borderTan, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!endorsed && slateFull)
            .accessibilityLabel(endorsed ? "Withdraw endorsement of \(candidate.name)" : "Endorse \(candidate.name)")
        }
        .padding(10)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
    }
}
