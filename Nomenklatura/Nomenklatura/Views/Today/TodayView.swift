//
//  TodayView.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the day on one screen (CORE_LOOP_REDESIGN.md
//  §2): the five pressures, the Morning, the Agenda, the Moves, End Turn.
//  Owned by lane D.
//
//  Top to bottom: the status bar (date, Congress, World, TURN, settings),
//  the fronts strip, "Since last quarter", the Agenda, the Moves (Hours,
//  the rival's open moves with their counters, threat cards with the moves
//  on each person), END TURN. An Agenda issue opens over the screen with
//  its CONFIRM pinned at the bottom; the day's one dynamic event opens the
//  way the Desk opens it. Full-screen overlays hide the tab bar.
//
//  Every day action goes through TodayService, the harness's entry point
//  too. Nothing here draws RNG.
//

import SwiftUI
import SwiftData

struct TodayView: View {
    @Bindable var game: Game
    let onEndDay: () -> Void
    var onWorldTap: (() -> Void)? = nil
    var onCongressTap: (() -> Void)? = nil
    var onRestart: (() -> Void)? = nil
    var onMainMenu: (() -> Void)? = nil
    var onDeleteAllData: (() -> Void)? = nil
    /// Opens the People tab (the integrator wires it from ContentView).
    var onPeopleTap: (() -> Void)? = nil

    @Environment(\.theme) var theme
    @Environment(\.modelContext) private var modelContext

    @State private var openIssueId: String?
    @State private var selectedFront: FrontReading?
    @State private var showSettings = false
    @State private var showMemoPanel = false
    @State private var showEndTurnConfirm = false
    @State private var presentedCounter: RivalCounterPresentation?
    /// The move chosen on a threat card, confirmed in the sheet this screen presents.
    @State private var selectedMove: MoveOption?

    private var service: TodayService { TodayService.shared }

    var body: some View {
        let fronts = service.fronts(game: game)
        let morning = service.morning(game: game)
        let agenda = service.agenda(game: game)
        let answered = service.answered(game: game)
        let event = service.pendingEvent(game: game)
        let openIssue = openIssueId.flatMap { id in agenda.first { $0.id == id } }

        ZStack {
            theme.parchment.ignoresSafeArea()

            VStack(spacing: 0) {
                let lead = Self.lead(of: fronts)
                // A loss no front owns (the world, the Chairman's health)
                // leads the broadcast when it is nearer than any front's.
                let alert = LossWatch.reported(game: game).first { $0.front == nil && $0.danger > (lead?.danger ?? 0) }
                BroadcastChyron(lead: alert.map { "\($0.faceLabel): \($0.short)" } ?? Self.chyronLead(lead),
                                items: Self.chyronItems(morning: morning, game: game))

                BroadcastHeader(
                    date: RevolutionaryCalendar.formatTurnWithQuarter(game.turnNumber),
                    hasNotifications: game.unreadJournalCount > 0,
                    onEndDay: { requestEndDay(openCount: agenda.count) },
                    onCongress: onCongressTap,
                    onWorld: onWorldTap,
                    onNotifications: { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { showMemoPanel = true } },
                    onSettings: { showSettings = true }
                )

                BroadcastReadouts(fronts: fronts) { selectedFront = $0 }

                TodayStandingLine(
                    standing: game.standing,
                    network: game.network,
                    hours: max(0, game.actionPoints),
                    onStanding: { selectedFront = fronts.first { $0.kind == .committee } },
                    onNetwork: { selectedFront = fronts.first { $0.kind == .rival } }
                )

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            if let alert {
                                BreakingBanner(
                                    kicker: "BREAKING",
                                    headline: alert.short,
                                    detail: alert.faceLabel,
                                    figure: nil,
                                    urgent: true,
                                    onTap: { withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("todayMorning", anchor: .top) } }
                                )
                                .padding(.horizontal, -16)
                                .id("todayTop")
                            } else if let lead {
                                BreakingBanner(
                                    kicker: lead.danger >= 65 ? "BREAKING" : "TOP STORY",
                                    headline: lead.clock ?? lead.status,
                                    detail: lead.clock != nil ? lead.status : Self.leadSubject(lead, game: game),
                                    figure: lead.figure,
                                    urgent: lead.danger >= 65,
                                    onTap: { selectedFront = lead }
                                )
                                .padding(.horizontal, -16)
                                .id("todayTop")
                            }

                            MorningSection(game: game, cards: morning, opens: { Self.destination(of: $0, fronts: fronts) != nil }) { card in
                                switch Self.destination(of: card, fronts: fronts) {
                                case .front(let front): selectedFront = front
                                case .moves: withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("todayMoves", anchor: .top) }
                                case nil: break
                                }
                            }
                            .id("todayMorning")

                            AgendaSection(
                                game: game,
                                issues: agenda,
                                answered: answered,
                                isLoading: service.isScenarioPending(game: game),
                                onOpen: { issue in
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { openIssueId = issue.id }
                                }
                            )

                            movesSection
                                .id("todayMoves")

                            endTurnButton(openCount: agenda.count)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 120)
                    }
                    .onChange(of: game.turnNumber) { _, _ in
                        withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("todayTop", anchor: .top) }
                    }
                }
            }

            if let issue = openIssue {
                AgendaIssueSheet(
                    game: game,
                    issue: issue,
                    onConfirm: { optionId in
                        _ = service.answer(issueId: issue.id, optionId: optionId, game: game, context: modelContext)
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { openIssueId = nil }
                    },
                    onClose: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { openIssueId = nil }
                    }
                )
                .id(issue.id)
                .transition(.opacity)
                .zIndex(2)
            }

            if let event {
                // The events are paper documents laid over the broadcast.
                eventOverlay(event)
                    .paperTheme()
                    .zIndex(3)
            }

            if service.isDayClosed(game: game) {
                nightOverlay(running: GameEngine.shared.hasInterruptedTurnPipeline(game: game))
                    .zIndex(5)
            }

            if showMemoPanel {
                MemoSlideOutPanel(
                    game: game,
                    isOpen: showMemoPanel,
                    onClose: { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { showMemoPanel = false } },
                    onViewAll: {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { showMemoPanel = false }
                        onPeopleTap?()
                    }
                )
                .zIndex(4)
            }
        }
        .preference(key: HidesBottomNavKey.self, value: openIssue != nil || event != nil)
        .task(id: game.turnNumber) {
            openIssueId = nil
            service.startDay(game: game)
            await service.loadScenario(game: game)
        }
        .sheet(item: $selectedFront) { reading in
            FrontBreakdownSheet(game: game, reading: reading)
                .sheetCloseBar { selectedFront = nil }
                .presentationDetents([.medium, .large])
                .broadcastTheme()
        }
        .sheet(item: $presentedCounter) { context in
            RivalMoveCounterSheet(game: game, move: context.move, option: context.option,
                                  onDismiss: { presentedCounter = nil })
                .presentationDetents([.large])
                .broadcastTheme()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(onRestart: onRestart, onMainMenu: onMainMenu, onDeleteAllData: onDeleteAllData)
                .paperTheme()
        }
        .sheet(item: $selectedMove) { option in
            if let character = game.characters.first(where: { $0.templateId == option.targetId }) {
                MoveSheet(game: game, character: character, option: option, onResult: nil)
                    .broadcastTheme()
            }
        }
        .alert("End the day?", isPresented: $showEndTurnConfirm) {
            Button("End the day", role: .destructive) { onEndDay() }
            Button("Back to the Agenda", role: .cancel) {}
        } message: {
            let open = service.openIssueCount(game: game)
            let cost = StatDescriptions.changeList(service.unansweredCost(game: game))
            Text("\(open) decision\(open == 1 ? " is" : "s are") still open."
                 + (cost.isEmpty
                    ? " A matter left unanswered costs you, and the apparatus notices."
                    : " Left unanswered, \(open == 1 ? "it costs" : "they cost") \(cost)."))
        }
    }

    // MARK: - The broadcast's lead and chyron

    /// The quarter's lead story: the front in most danger (FrontKind order
    /// breaks ties).
    static func lead(of fronts: [FrontReading]) -> FrontReading? {
        fronts.enumerated()
            .max { lhs, rhs in
                if lhs.element.danger != rhs.element.danger { return lhs.element.danger < rhs.element.danger }
                return lhs.offset > rhs.offset
            }?
            .element
    }

    /// Where a bulletin card leads when tapped.
    enum MorningDestination {
        /// The front that owns the story: its breakdown says why.
        case front(FrontReading)
        /// The answers, under Your Moves.
        case moves
    }

    /// A rival's move leads to its answers; a warning, a storyline beat and
    /// a night's change lead to the front that owns them (for a change, the
    /// front of its biggest stat). Nil when nothing owns the card.
    static func destination(of card: MorningCard, fronts: [FrontReading]) -> MorningDestination? {
        func front(_ kind: FrontKind) -> MorningDestination? {
            fronts.first { $0.kind == kind }.map { .front($0) }
        }
        if card.id.hasPrefix("rivalmove:") { return .moves }
        if card.id.hasPrefix("storyline.rival.") { return front(.rival) }
        if card.id.hasPrefix("loss:") {
            let id = String(card.id.dropFirst("loss:".count))
            let owner = fronts.first { reading in reading.lines.contains { $0.id == "loss:\(id)" } }
            return owner.map { .front($0) }
        }
        let biggest = card.changes
            .sorted { lhs, rhs in
                if abs(lhs.value) != abs(rhs.value) { return abs(lhs.value) > abs(rhs.value) }
                return lhs.key < rhs.key
            }
            .map(\.key)
        for stat in biggest {
            let key = Game.statKeyAliases[stat] ?? stat
            if let kind = FrontKind.allCases.first(where: { FrontsService.stats(for: $0).contains(key) }) {
                return front(kind)
            }
        }
        return nil
    }

    /// Who the lead is about: the front, and its face by name when it has
    /// one ("The Patron · Edrik Valesk").
    static func leadSubject(_ lead: FrontReading, game: Game) -> String {
        guard let faceId = lead.faceId,
              let face = game.characters.first(where: { $0.templateId == faceId }) else { return lead.kind.title }
        return "\(lead.kind.title) · \(face.name)"
    }

    /// The chyron's LIVE line.
    static func chyronLead(_ lead: FrontReading?) -> String {
        guard let lead else { return "The Party is in session" }
        return "\(lead.kind.title): \(lead.clock ?? lead.status)"
    }

    /// The Party's slogans, between the news.
    static let slogans = [
        "UNITY IS SECURITY",
        "THE PARTY THANKS ITS PACESETTERS",
        "THE GRID KEEPS YOU SAFE",
        "REPORT IRREGULARITIES TO YOUR WARDEN",
        "THE PLAN IS THE PEOPLE'S WILL",
    ]

    /// The crawl: the quarter's news, a slogan after every two stories.
    static func chyronItems(morning: [MorningCard], game: Game) -> [String] {
        var news = morning.prefix(5).map { card -> String in
            let line = "\(card.faceLabel): \(card.headline)".uppercased()
            return line.count > 90 ? String(line.prefix(88)) + "…" : line
        }
        news.append("TREASURY RESERVES AT \(game.treasury)")
        var items: [String] = []
        var slogan = game.turnNumber
        for (index, story) in news.enumerated() {
            items.append(story)
            if index % 2 == 1 {
                items.append(slogans[slogan % slogans.count])
                slogan += 1
            }
        }
        if items.count < 3 { items.append(slogans[slogan % slogans.count]) }
        return items
    }

    // MARK: - End of the day

    /// The day is closed and the night runs: nothing on the page can be
    /// touched. If the night never started (the app was stopped between the
    /// two), the button starts it.
    private func nightOverlay(running: Bool) -> some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("NIGHT")
                    .font(.system(size: 22, weight: .black, design: .monospaced))
                    .tracking(6)
                    .foregroundColor(theme.stampRed)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(theme.stampRed, lineWidth: 2))
                    .rotationEffect(.degrees(-4))
                Text("The apparatus works through the night. The Morning will report what it did.")
                    .font(.system(size: 13).width(.condensed))
                    .foregroundColor(theme.inkBlack)
                    .multilineTextAlignment(.center)
                if running {
                    ProgressView()
                } else {
                    Button(action: onEndDay) {
                        Text("CONTINUE TO THE NIGHT")
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                            .tracking(1.5)
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 4).fill(theme.stampRed))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
            .frame(maxWidth: 320)
            .background(TodayPaper())
        }
        .transition(.opacity)
    }

    private func requestEndDay(openCount: Int) {
        if openCount > 0 {
            showEndTurnConfirm = true
        } else {
            onEndDay()
        }
    }

    private func endTurnButton(openCount: Int) -> some View {
        Button {
            requestEndDay(openCount: openCount)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 14))
                Text("END THE DAY")
                    .font(BroadcastType.display(22))
                    .tracking(1)
            }
            .foregroundColor(Color(hex: "0D0204"))
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(theme.accentGold)
        }
        .buttonStyle(.plain)
        .accessibilityHint(openCount > 0 ? "\(openCount) decisions are still open" : "Ends the day")
    }

    // MARK: - Moves

    private var pendingRivalMoves: [RivalMove] {
        game.activeRivalMoves
            .filter { !$0.resolution.isResolved }
            .sorted { lhs, rhs in
                if lhs.deadlineTurn != rhs.deadlineTurn { return lhs.deadlineTurn < rhs.deadlineTurn }
                return lhs.createdTurn < rhs.createdTurn
            }
    }

    /// Rival moves answered today, with the counter chosen and how it went:
    /// the answer shows on the spot, as an Agenda answer does.
    private var counteredToday: [(move: RivalMove, option: RivalCounterOption, success: Bool)] {
        game.activeRivalMoves.compactMap { move in
            guard case .countered(let optionId, let success, let turn) = move.resolution,
                  turn == game.turnNumber,
                  let option = move.counterOptions.first(where: { $0.id == optionId }) else { return nil }
            return (move, option, success)
        }
    }

    /// The people the day's threats run through: the rival, then whoever
    /// the storyline says is being courted (once the storyline can say).
    private var threatPeople: [GameCharacter] {
        var people: [GameCharacter] = []
        if let rival = game.primaryRival, rival.isAlive, rival.isActive { people.append(rival) }
        return people
    }

    private var movesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            TodaySectionHeader(title: "YOUR MOVES",
                               trailing: "\(max(0, game.actionPoints)) OF \(TodayLoop.hoursPerTurn) HOURS")

            ForEach(counteredToday, id: \.move.id) { answered in
                RivalCounterAnsweredCard(move: answered.move, option: answered.option, success: answered.success)
            }

            ForEach(pendingRivalMoves) { move in
                RivalMoveCard(
                    game: game,
                    move: move,
                    onSelectCounter: { option in
                        presentedCounter = RivalCounterPresentation(move: move, option: option)
                    },
                    onTakeNoAction: { service.ignoreRivalMove(move, game: game) }
                )
            }

            ForEach(threatPeople, id: \.id) { person in
                TodayThreatCard(game: game, character: person,
                                role: person.isRival ? "Your rival" : "Being courted",
                                onSelectMove: { selectedMove = $0 })
            }

            Button {
                onPeopleTap?()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 11))
                    Text("Everyone else: open their file in People.")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    if onPeopleTap != nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                }
                .foregroundColor(theme.inkGray)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .disabled(onPeopleTap == nil)
        }
    }

    // MARK: - The day's event

    @ViewBuilder
    private func eventOverlay(_ event: DynamicEvent) -> some View {
        if event.eventType == .ambientTension {
            VStack {
                AmbientTensionView(event: event, game: game) {
                    service.resolveEvent(nil, game: game)
                }
                .padding(.top, 100)
                Spacer()
            }
        } else if event.eventType == .characterSummons || event.priority >= .urgent {
            SummonsOverlayView(event: event, game: game) {
                // One button: a climax's default answer, else the first option.
                service.resolveEvent(DynamicEventResponseService.shared.defaultResponse(for: event) ?? event.responseOptions?.first,
                                     game: game)
            }
        } else {
            DynamicEventView(event: event, game: game) { response in
                service.resolveEvent(response, game: game)
            }
        }
    }
}

// MARK: - Threat card

/// A person a threat runs through, with the moves the Chairman can make on them.
struct TodayThreatCard: View {
    @Bindable var game: Game
    let character: GameCharacter
    let role: String
    /// Hands a tapped move to TodayView, which presents the confirm sheet.
    var onSelectMove: ((MoveOption) -> Void)? = nil
    @Environment(\.theme) var theme

    var body: some View {
        let score = NomenklaturaService.shared.board(in: game).map {
            NomenklaturaService.shared.stanceScore(of: character, board: $0, game: game)
        }
        let hasMoves = !MoveService.shared.options(for: character, game: game).isEmpty

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TodayFaceBadge(game: game, characterId: character.templateId, label: character.name, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(role.uppercased())
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .tracking(1.5)
                        .foregroundColor(theme.stampRed)
                    Text(character.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(theme.inkBlack)
                    if let title = character.title {
                        Text(title)
                            .font(.system(size: 11))
                            .foregroundColor(theme.inkGray)
                            .lineLimit(2)
                    }
                }
                Spacer()
                if let score {
                    VStack(spacing: 1) {
                        Text("\(score)")
                            .font(.system(size: 18, weight: .bold, design: .monospaced))
                            .foregroundColor(TodayPalette.bandColor(OpinionBand(score: score), theme: theme))
                        Text(OpinionBand(score: score).label.uppercased())
                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                            .foregroundColor(theme.inkGray)
                    }
                }
            }

            if hasMoves {
                MoveListView(game: game, character: character, onSelect: onSelectMove)
            } else {
                Text("No move on \(character.name) is open now.")
                    .font(.system(size: 11))
                    .italic()
                    .foregroundColor(theme.inkGray)
            }
        }
        .padding(12)
        .background(TodayPaper())
    }
}

// MARK: - Shared pieces

/// Colors the Today screen shares.
enum TodayPalette {
    static func dangerColor(_ danger: Int, theme: CampaignTheme) -> Color {
        if danger >= 65 { return theme.stampRed }
        if danger >= 35 { return theme.warningAmber }
        return theme.approvedGreen
    }

    static func deltaColor(stat: String, value: Int, theme: CampaignTheme) -> Color {
        guard value != 0 else { return theme.inkGray }
        return StakeholderTable.isCost(stat: stat, delta: value) ? theme.urgentRed : theme.approvedGreen
    }

    static func stanceColor(_ value: Int, theme: CampaignTheme) -> Color {
        if value > 0 { return theme.approvedGreen }
        if value < 0 { return theme.urgentRed }
        return theme.inkGray
    }

    static func bandColor(_ band: OpinionBand, theme: CampaignTheme) -> Color {
        switch band {
        case .with: return theme.approvedGreen
        case .undecided: return theme.bronzeGold
        case .against: return theme.urgentRed
        }
    }

    static func signed(_ value: Int) -> String {
        value > 0 ? "+\(value)" : value < 0 ? "−\(abs(value))" : "0"
    }

    /// Character templateIds in the cast's order (never templateId order).
    @MainActor
    static func castOrdered(_ ids: [String], game: Game) -> [String] {
        let order = NomenklaturaService.shared.castOrder(game)
        func rank(_ id: String) -> Int {
            game.characters.first { $0.templateId == id }.flatMap { order[$0.id] } ?? .max
        }
        return ids.enumerated()
            .sorted { lhs, rhs in
                let left = rank(lhs.element), right = rank(rhs.element)
                if left != right { return left < right }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}

/// A card's paper: aged stock with a thin ink rule.
struct TodayPaper: View {
    var accent: Color? = nil
    @Environment(\.theme) var theme

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(theme.agedPaper)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke((accent ?? theme.leatherBrown).opacity(accent == nil ? 0.22 : 0.6), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.06), radius: 2, x: 0, y: 1)
    }
}

/// The Chairman's own three numbers, under the fronts: standing (below the
/// dismissal line the Party removes you, and no front showed it), network
/// (what an answer to a rival's move spends) and the day's Hours. Standing
/// opens the Committee's breakdown, network the Rival's.
struct TodayStandingLine: View {
    let standing: Int
    let network: Int
    let hours: Int
    let onStanding: () -> Void
    let onNetwork: () -> Void
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onStanding) {
                figure("STANDING", "\(standing)",
                       low: standing < BalanceConfig.standingDismissalThreshold + 12)
            }
            .buttonStyle(.plain)
            divider
            Button(action: onNetwork) {
                figure("NETWORK", "\(network)", low: network <= BalanceConfig.assassinationNetworkThreshold)
            }
            .buttonStyle(.plain)
            divider
            figure("HOURS", "\(hours) OF \(TodayLoop.hoursPerTurn)", low: false)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(theme.parchmentDark)
        .overlay(Rectangle().fill(theme.borderTan).frame(height: 1), alignment: .bottom)
    }

    private var divider: some View {
        Rectangle().fill(theme.borderTan).frame(width: 1, height: 14)
    }

    private func figure(_ label: String, _ value: String, low: Bool) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(BroadcastType.label(11))
                .tracking(1.2)
                .foregroundColor(theme.inkLight)
            Text(value)
                .font(BroadcastType.data(13))
                .foregroundColor(low ? theme.heroRed : theme.inkBlack)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A section's header: a stamped label, a rule, and an optional count.
struct TodaySectionHeader: View {
    let title: String
    var trailing: String? = nil
    @Environment(\.theme) var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(BroadcastType.display(26))
                .tracking(0.5)
                .foregroundColor(theme.accentGold)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(BroadcastType.label(12))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)
                    .fixedSize()
            }
        }
    }
}

/// A face: the character's initials on a seal, or a group's.
struct TodayFaceBadge: View {
    let game: Game
    let characterId: String?
    let label: String
    var symbol: String? = nil
    var size: CGFloat = 30
    @Environment(\.theme) var theme

    private var character: GameCharacter? {
        characterId.flatMap { id in game.characters.first { $0.templateId == id } }
    }

    static func initials(_ name: String) -> String {
        let words = name.split(separator: " ").filter { $0.lowercased() != "the" }
        guard let first = words.first?.first else { return "?" }
        if words.count > 1, let last = words.last?.first {
            return String(first).uppercased() + String(last).uppercased()
        }
        return String(first).uppercased()
    }

    var body: some View {
        if let character, PortraitView.image(for: character.templateId) != nil {
            PortraitView(templateId: character.templateId, name: character.name, width: size)
        } else {
            seal
        }
    }

    private var seal: some View {
        let isCharacter = character != nil
        return ZStack {
            Circle()
                .fill(isCharacter ? theme.manillaFolder : theme.cardstock)
            Circle()
                .stroke(theme.leatherBrown.opacity(0.45), lineWidth: 1)
            if !isCharacter, let symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundColor(theme.leatherBrown)
            } else {
                Text(Self.initials(character?.name ?? label))
                    .font(.system(size: size * 0.38, weight: .bold).width(.condensed))
                    .foregroundColor(theme.inkBlack)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(character?.name ?? label)
    }
}

/// A stat change as a chip ("Treasury −3"), red when it costs you.
struct TodayStatChip: View {
    let stat: String
    let value: Int
    @Environment(\.theme) var theme

    var body: some View {
        let color = TodayPalette.deltaColor(stat: stat, value: value, theme: theme)
        Text("\(StatDescriptions.displayName(for: stat)) \(TodayPalette.signed(value))")
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 3).fill(color.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(color.opacity(0.35), lineWidth: 0.5))
    }
}

/// A row of stat chips that wraps.
/// A rival move answered today: the counter you chose, whether it held,
/// and what it changed.
struct RivalCounterAnsweredCard: View {
    let move: RivalMove
    let option: RivalCounterOption
    let success: Bool
    @Environment(\.theme) var theme

    var body: some View {
        let accent = success ? theme.approvedGreen : theme.stampRed
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(move.headline)
                        .font(.system(size: 15, weight: .bold).width(.condensed))
                        .foregroundColor(theme.inkBlack)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("You answered: \(Self.plainLabel(option.label))")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(theme.leatherBrown)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text(success ? "SUCCEEDED" : "FAILED")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .tracking(1.5)
                    .foregroundColor(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(accent, lineWidth: 1.5))
                    .rotationEffect(.degrees(-4))
            }
            TodayStatChips(changes: changes)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TodayPaper(accent: accent))
        .accessibilityElement(children: .combine)
    }

    /// What the counter changed, under canonical stat keys.
    private var changes: [String: Int] {
        var result: [String: Int] = [:]
        for delta in success ? option.outcome.onSuccess : option.outcome.onFailure {
            result[StakeholderTable.canonical(delta.stat), default: 0] += Int(delta.delta.rounded())
        }
        return result
    }

    /// "[LET EDRIK VALESK SPEAK]" as "Let Edrik Valesk Speak" (Title Case
    /// keeps the names right).
    static func plainLabel(_ label: String) -> String {
        label.trimmingCharacters(in: CharacterSet(charactersIn: "[] ")).lowercased().capitalized
    }
}

struct TodayStatChips: View {
    let changes: [String: Int]

    var body: some View {
        let keys = changes.keys.sorted().filter { changes[$0] != 0 }
        if !keys.isEmpty {
            TodayFlowLayout(spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    TodayStatChip(stat: key, value: changes[key] ?? 0)
                }
            }
        }
    }
}

/// A person's opinion change: face, name, ±n.
struct TodayStanceChip: View {
    let game: Game
    let characterId: String
    let delta: Int
    var note: String? = nil
    @Environment(\.theme) var theme

    var body: some View {
        let character = game.characters.first { $0.templateId == characterId }
        let color = TodayPalette.stanceColor(delta, theme: theme)
        HStack(spacing: 5) {
            TodayFaceBadge(game: game, characterId: characterId, label: character?.name ?? "?", size: 20)
            Text(character?.name ?? "Unknown")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(theme.inkBlack)
                .lineLimit(1)
            Text(TodayPalette.signed(delta))
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundColor(color)
        }
        .padding(.leading, 2)
        .padding(.trailing, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(color.opacity(0.09)))
        .overlay(Capsule().stroke(color.opacity(0.35), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
        .accessibilityHint(note ?? "")
    }
}

/// Lays children out in rows, wrapping at the container's width.
struct TodayFlowLayout: Layout {
    var spacing: CGFloat = 4
    /// Measuring and placing must wrap alike: the bounds a row was measured
    /// for can come back a fraction of a point narrower after pixel rounding,
    /// and a chip wrapped only when placed overlaps whatever comes next.
    private let tolerance: CGFloat = 1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width + tolerance {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX + tolerance {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
