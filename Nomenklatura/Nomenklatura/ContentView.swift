//
//  ContentView.swift
//  Nomenklatura
//
//  Main content view with navigation
//

import SwiftUI
import SwiftData

// MARK: - Game Setup State

enum GameSetupState {
    /// The title screen: enter the term on file, or begin a new one.
    case title
    /// The menu for a new term: who takes the chair, and for which faction.
    case chairSelect(campaignId: String)
    case preparing(campaignId: String, factionId: String, chair: PlayableChair?)
    case playing
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var games: [Game]
    @StateObject private var themeManager = ThemeManager.shared

    @State private var setupState: GameSetupState = .title
    @State private var selectedTab: NavTab = .desk

    /// The game to resume: active, and of the current content edition. An
    /// archived dossier from an earlier edition is never resumed.
    private var activeGame: Game? {
        games.first { $0.currentStatus == .active && RepublicContent.isCurrent($0) }
    }

    var body: some View {
        Group {
            switch setupState {
            case .title:
                TitleScreenView(
                    card: activeGame.map { PartyCard(game: $0, campaign: CampaignLoader.shared.currentCampaign()) },
                    archivedCount: archivedGames.count,
                    onResume: resumeGame,
                    onNewTerm: beginNewTerm,
                    onDeleteArchived: deleteArchivedGames
                )

            case .chairSelect(let campaignId):
                let config = CampaignLoader.shared.currentCampaign()
                let factions = config.playerFactions ?? PlayerFactionConfig.allFactions
                LeaderSelectView(
                    candidates: LeaderCandidate.candidates(PlayableChair.allCases.map(\.rawValue),
                                                           in: config, factions: factions),
                    factions: factions,
                    onConfirm: { choice in
                        withAnimation {
                            setupState = .preparing(campaignId: campaignId, factionId: choice.factionId,
                                                    chair: choice.templateId.flatMap(PlayableChair.init(rawValue:)))
                        }
                    },
                    onBack: {
                        withAnimation {
                            setupState = .title
                        }
                    }
                )

            case .preparing(let campaignId, let factionId, let chair):
                GamePreparationView(
                    onGameReady: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            setupState = .playing
                        }
                    },
                    onCreateGame: {
                        startNewGame(campaignId: campaignId, factionId: factionId, chair: chair)
                    }
                )

            case .playing:
                if let game = activeGame {
                    GameView(
                        game: game,
                        selectedTab: $selectedTab,
                        onReturnToMenu: {
                            setupState = .title
                        },
                        onRestartWithSameFaction: {
                            // Capture current game's campaign and faction before restarting.
                            // Unmount GameView FIRST (setupState change) so no descendant
                            // view holds a stale @Bindable reference to the soon-to-be-
                            // deleted Game when its `variables` attribute is read during
                            // re-render. The preparation screen then creates the new game.
                            let campaignId = game.campaignId
                            let factionId = game.playerFactionId ?? "youth_league"
                            let chair = game.startingPlayerCharacterTemplateId.flatMap(PlayableChair.init(rawValue:))
                            setupState = .preparing(campaignId: campaignId, factionId: factionId, chair: chair)
                        },
                        onDeleteAllData: {
                            // Order matters: setupState change unmounts GameView before
                            // modelContext.delete(game) marks the Game faulted. Without
                            // this ordering, a descendant view (Ledger / BureauOperations)
                            // can re-render with a deleted Game and crash on the next
                            // `game.variables[...]` read with a detached-fault error.
                            setupState = .title
                            DispatchQueue.main.async {
                                deleteAllGameData()
                            }
                        }
                    )
                } else {
                    // No term on file (shouldn't happen): the title screen
                    // offers a new one.
                    TitleScreenView(card: nil, archivedCount: archivedGames.count,
                                    onResume: {}, onNewTerm: beginNewTerm,
                                    onDeleteArchived: deleteArchivedGames)
                }
            }
        }
        .environment(\.theme, themeManager.currentTheme)
    }

    /// Saves from an earlier content edition. They are not migrated.
    private var archivedGames: [Game] {
        games.filter { !RepublicContent.isCurrent($0) }
    }

    /// Enter the office with the term on file.
    private func resumeGame() {
        guard let game = activeGame else { return }
        // Repair any save state inconsistencies from older versions
        let config = CampaignLoader.shared.currentCampaign()
        game.repairExpandedTrackIfNeeded(ladder: config.ladder)

        themeManager.setTheme(for: game.campaignId)
        CastPrototypeRoster.publishCommitted(for: game, context: modelContext)

        withAnimation(.easeInOut(duration: 0.3)) {
            setupState = .playing
        }
    }

    /// Open the menu for a new term. The term on file, if any, is erased
    /// only when the new one is created (`startNewGame`).
    private func beginNewTerm() {
        let campaignId = RepublicContent.campaignId
        themeManager.setTheme(for: campaignId)
        withAnimation {
            setupState = .chairSelect(campaignId: campaignId)
        }
    }

    /// An archived dossier from an earlier edition cannot be opened; it can
    /// only be deleted, after the title screen has asked.
    private func deleteArchivedGames() {
        for game in archivedGames {
            modelContext.delete(game)
        }
        try? modelContext.save()
    }

    /// Delete all existing games and related data for a fresh start
    private func deleteAllGameData() {
        // Delete all games (cascades to characters, factions, events via SwiftData relationships)
        for game in games {
            modelContext.delete(game)
        }

        // Clear scenario manager cache
        ScenarioManager.shared.loadingState.clearCache()

        // Clear AI scenario cache and reset circuit breaker
        Task {
            await AIScenarioGenerator.shared.clearCache()
            await AIScenarioGenerator.shared.resetCircuitBreaker()
        }

        // Save changes
        try? modelContext.save()

        #if DEBUG
        print("[ContentView] All game data deleted for fresh start")
        #endif
    }

    private func startNewGame(campaignId: String, factionId: String, chair: PlayableChair?) {
        // Clear all existing data before creating new game
        deleteAllGameData()

        let game = GameBootstrapService.shared.createNewGame(
            campaignId: campaignId,
            factionId: factionId,
            modelContext: modelContext,
            turnLoop: .today,
            playerCharacterTemplateId: chair?.rawValue
        )
        CastPrototypeRoster.publishCommitted(for: game, context: modelContext)

        // Note: setupState is managed by GamePreparationView now - don't set .playing here
    }
}


// MARK: - Game View (with tab navigation)

/// Identifies which modal sheet is currently presented in GameView.
/// Single-source-of-truth replacement for the 8 separate sheet bools that
/// could previously race each other when triggered close together.
enum ActiveSheet: String, Identifiable {
    case memorial   // Replaces former .menu — bottom-nav button now opens "The Removed"
    case world
    case congress
    case security
    case economic
    case military
    case party
    case ministry
    case heirHandover   // Retire and hand power to the heir (confirmation plenum)

    var id: String { rawValue }
}

struct GameView: View {
    @Bindable var game: Game
    @Binding var selectedTab: NavTab
    let onReturnToMenu: () -> Void
    let onRestartWithSameFaction: () -> Void
    var onDeleteAllData: (() -> Void)?
    @Environment(\.theme) var theme
    @Environment(\.modelContext) private var modelContext

    // Outcome data stored between phases
    @State private var currentOutcome: OutcomeData?

    // Game over state
    @State private var showGameOver = false
    @State private var gameOverReason: String = ""
    @State private var gameOverVictoryType: VictoryType?

    // Single source of truth for which modal sheet is presented.
    // Replaces 8 separate Bool flags so SwiftUI can never accidentally
    // try to present two sheets at once.
    @State private var activeSheet: ActiveSheet?

    // Promotion notification state
    @State private var showPromotionNotification = false
    @State private var promotionPosition: LadderPosition?
    @State private var successionNotification: SuccessionNotificationData?

    // Journal navigation state (for toast -> dossier navigation)
    @State private var navigateToJournalEntry: JournalEntry?
    // Guards against double-tapping the end-turn / pass buttons re-entering the
    // (async, multi-second) end-of-turn pipeline and processing the turn twice.
    @State private var isEndingTurn = false
    /// A tab's full-screen overlay is up (HidesBottomNavKey): hide the bar.
    @State private var tabOverlayHidesNav = false
    // Optional "retire with honor" (Survival victory) offer — surfaced once the
    // player has held power long enough, instead of force-ending the game.
    @State private var showRetirementOffer = false

    private var campaignConfig: CampaignConfig {
        CampaignLoader.shared.currentCampaign()
    }

    var body: some View {
        ZStack {
            // Check for game over first
            if showGameOver || game.currentStatus != .active {
                GameOverView(
                    game: game,
                    endReason: gameOverReason.isEmpty ? (game.endReason ?? "Your journey has ended.") : gameOverReason,
                    victoryType: gameOverVictoryType,
                    onNewGame: {
                        startNewGame()
                    },
                    onMainMenu: {
                        onReturnToMenu()
                    }
                )
            } else {
                // Main content based on selected tab and phase
                Group {
                    switch selectedTab {
                    case .desk:
                        deskTabContent
                    case .ledger where game.isTodayLoop:
                        // Country: the Grid and the Plan under one tab.
                        CountryView(game: game,
                                    onWorldTap: { activeSheet = .world },
                                    onCongressTap: { activeSheet = .congress })
                            .broadcastTheme()
                    case .ledger:
                        // The Grid replaces the Ledger (design §7.1.1, §9.1 #4);
                        // NavTab.ledger keeps its case as the logic key.
                        GridView(
                            game: game,
                            onWorldTap: { activeSheet = .world },
                            onCongressTap: { activeSheet = .congress },
                            onSecurityTap: { activeSheet = .security },
                            onEconomicTap: { activeSheet = .economic },
                            onMilitaryTap: { activeSheet = .military },
                            onPartyTap: { activeSheet = .party },
                            onMinistryTap: { activeSheet = .ministry }
                        )
                    case .dossier where game.isTodayLoop:
                        // The new loop's People (core-loop redesign, step 1).
                        PeopleView(game: game, onFallenTap: { activeSheet = .memorial })
                            .broadcastTheme()
                    case .dossier:
                        DossierView(
                            game: game,
                            onWorldTap: { activeSheet = .world },
                            onCongressTap: { activeSheet = .congress },
                            onDeskTap: { selectedTab = .desk },
                            initialTab: navigateToJournalEntry != nil ? .journal : nil,
                            highlightedEntryId: navigateToJournalEntry?.id.uuidString
                        )
                        .onAppear {
                            // Clear the navigation state after view appears
                            if navigateToJournalEntry != nil {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                    navigateToJournalEntry = nil
                                }
                            }
                        }
                    case .codex where game.isTodayLoop:
                        CodexTerminalView(game: game)
                            .broadcastTheme()
                    case .codex:
                        CodexTerminalView(game: game)
                    case .economy:
                        EconomicHubView(game: game)
                    }
                }
                .onPreferenceChange(HidesBottomNavKey.self) { hides in
                    tabOverlayHidesNav = hides
                }

                // Bottom navigation (hidden during outcome and SC meeting phases for focus,
                // and while a full-screen state event awaits ACKNOWLEDGE)
                if game.currentPhase != .outcome && game.currentPhase != .standingCommittee && !game.hasPendingStateEvent
                    && !tabOverlayHidesNav {
                    VStack {
                        Spacer()
                        if game.isTodayLoop {
                            BottomNavBar(selectedTab: $selectedTab, onMenuTap: nil, isTodayLoop: true)
                                .broadcastTheme()
                        } else {
                            BottomNavBar(selectedTab: $selectedTab,
                                         onMenuTap: { activeSheet = .memorial },
                                         isTodayLoop: false)
                        }
                    }
                }
            }

            // State Event overlay — full-screen Constructivist beats staged by
            // services (coup night, conspiracy resolutions) via pendingStateEvent.
            // Presented at the root, above the BottomNavBar, so it covers every
            // tab by construction — the player may have switched tabs while the
            // async end-of-turn pipeline staged it.
            if game.hasPendingStateEvent, let stateEvent = game.pendingStateEvent {
                StateEventOverlay(payload: stateEvent) {
                    game.pendingStateEvent = nil
                }
            }
        }
        .sheet(item: $activeSheet) { sheet in
            // Every sheet but the heir handover (a decision the game waits
            // on) gets a close bar; swiping down still works too.
            switch sheet {
            case .memorial:
                MemorialSheetView(game: game)
                    .sheetCloseBar { activeSheet = nil }
                    .presentationDetents([.large])
            case .world:
                WorldTabView(game: game)
                    .sheetCloseBar { activeSheet = nil }
                    .loopTheme(game.isTodayLoop)
            case .congress:
                CongressTabView(game: game)
                    .sheetCloseBar { activeSheet = nil }
                    .loopTheme(game.isTodayLoop)
            case .security:
                SecurityPortalView(game: game)
                    .sheetCloseBar { activeSheet = nil }
            case .economic:
                EconomicHubView(game: game)
                    .sheetCloseBar { activeSheet = nil }
            case .military:
                MilitaryPortalView(game: game)
                    .sheetCloseBar { activeSheet = nil }
            case .party:
                PartyPortalView(game: game)
                    .sheetCloseBar { activeSheet = nil }
            case .ministry:
                StateMinistryPortalView(game: game)
                    .sheetCloseBar { activeSheet = nil }
            case .heirHandover:
                HeirHandoverSheet(game: game) { outcome in
                    activeSheet = nil
                    handleHandover(outcome)
                }
            }
        }
        .overlay {
            // Promotion notification overlay
            if showPromotionNotification, let position = promotionPosition {
                PromotionNotificationView(
                    position: position,
                    onDismiss: {
                        withAnimation(.easeOut(duration: 0.3)) {
                            showPromotionNotification = false
                            promotionPosition = nil
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }

            if let successionNotification {
                SuccessionNotificationView(
                    data: successionNotification,
                    onDismiss: {
                        withAnimation(.easeOut(duration: 0.3)) {
                            self.successionNotification = nil
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .journalToastOverlay(destinationName: game.isTodayLoop ? "People" : "Dossier", onNavigateToEntry: { entry in
            navigateToJournalEntry = entry
            selectedTab = .dossier
        })
        .alert("Retire with Honor?", isPresented: $showRetirementOffer) {
            Button("Retire — Survival Victory") {
                endGame(result: .won, reason: VictoryType.survival.epitaph, victoryType: .survival)
            }
            if let heir = SuccessionHandoverService.shared.handoverHeir(game: game) {
                Button("Hand Power to \(heir.name) and Continue") {
                    activeSheet = .heirHandover
                }
            }
            Button("Rule On", role: .cancel) {
                game.setIntVariable("retirement_declined_turn", game.turnNumber)
            }
        } message: {
            Text("You have held power for \(game.intVariable("turns_as_leader")) turns. Step down now and history records you as The Survivor — or rule on toward a greater legacy: build the nation, consolidate absolute power, or reform the state.")
        }
        .onAppear {
            // Check if game already ended
            if game.currentStatus != .active {
                showGameOver = true
                gameOverReason = game.endReason ?? "Your journey has ended."
                // Restore victory type from persisted game variables
                if let vtRaw = game.variables["victory_type"] {
                    gameOverVictoryType = VictoryType(rawValue: vtRaw)
                }
            }

            // If the app was killed mid end-of-turn pipeline, finish the
            // remaining stages and advance the turn (completed stages are
            // skipped via the persisted stage counter).
            recoverInterruptedTurnIfNeeded()
        }
    }

    /// Resume and finish a turn pipeline that was interrupted by process
    /// death (backgrounding kill, crash) during end-of-turn processing.
    /// Mirrors completePersonalAction's post-pipeline flow exactly.
    private func recoverInterruptedTurnIfNeeded() {
        guard game.currentStatus == .active,
              GameEngine.shared.hasInterruptedTurnPipeline(game: game),
              !isEndingTurn else { return }
        isEndingTurn = true
        Task {
            await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: campaignConfig.ladder, context: modelContext)
            await MainActor.run {
                defer { isEndingTurn = false }
                let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: campaignConfig.ladder)
                if endCheck.gameOver {
                    if trySuccessionRecovery(from: endCheck, requiresEndTurnProcessing: false) {
                        return
                    }
                    endGame(result: endCheck.result ?? .lost, reason: endCheck.reason ?? "Your journey has ended.", victoryType: endCheck.victoryType)
                    return
                }
                advanceToNextTurn()
            }
        }
    }

    @ViewBuilder
    private var deskTabContent: some View {
        if game.isTodayLoop {
            todayTabContent
        } else {
            classicDeskTabContent
        }
    }

    // MARK: - The new loop (core-loop redesign, step 1)

    /// The day is one screen (TodayView). The Standing Committee keeps its
    /// own screen; after it, the night. The classic phases are never shown.
    @ViewBuilder
    private var todayTabContent: some View {
        if game.currentPhase == .standingCommittee {
            standingCommitteeSession
        } else {
            TodayView(
                game: game,
                onEndDay: { endTodayDay() },
                onWorldTap: { activeSheet = .world },
                onCongressTap: { activeSheet = .congress },
                onRestart: { startNewGame() },
                onMainMenu: { onReturnToMenu() },
                onDeleteAllData: onDeleteAllData,
                onPeopleTap: { selectedTab = .dossier }
            )
            .broadcastTheme()
        }
    }

    /// The Standing Committee session, in the broadcast look.
    private var standingCommitteeSession: some View {
        SCMeetingView(game: game) {
            if game.hasStagedRemoval {
                let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: campaignConfig.ladder)
                if endCheck.gameOver {
                    if trySuccessionRecovery(from: endCheck, requiresEndTurnProcessing: true) { return }
                    endGame(result: endCheck.result ?? .lost, reason: endCheck.reason ?? "Your journey has ended.", victoryType: endCheck.victoryType)
                    return
                }
            }
            game.phase = GamePhase.briefing.rawValue
            runNight()
        }
        .broadcastTheme()
    }

    /// End the day: a loss, the Committee if due, else the night.
    private func endTodayDay() {
        guard !isEndingTurn else { return }
        let advance = withAnimation(.easeInOut(duration: 0.3)) {
            TurnCoordinator.shared.endDay(game: game, ladder: campaignConfig.ladder)
        }
        switch advance {
        case .gameEnded(let endCheck):
            if trySuccessionRecovery(from: endCheck, requiresEndTurnProcessing: true) { return }
            endGame(result: endCheck.result ?? .lost, reason: endCheck.reason ?? "Your journey has ended.", victoryType: endCheck.victoryType)
        case .enteredStandingCommittee:
            break
        case .readyForNight:
            runNight()
        }
    }

    /// The night: the existing end-of-turn path (re-entrancy guard, recovery,
    /// loss and heir checks, the next turn).
    private func runNight() {
        completePersonalAction()
    }

    @ViewBuilder
    private var classicDeskTabContent: some View {
        switch game.currentPhase {
        case .briefing, .decision:
            // Show the desk with briefing
            DeskView(
                game: game,
                onDecisionMade: { outcomeData in
                    currentOutcome = outcomeData
                },
                onWorldTap: { activeSheet = .world },
                onCongressTap: { activeSheet = .congress },
                onDossierTap: { selectedTab = .dossier },  // Navigate to Dossier from memo tray
                onLedgerTap: { selectedTab = .ledger },    // Navigate to Ledger from stats
                onLadderTap: { selectedTab = .economy },   // Navigate to Economy tab
                onEndTurn: { transitionToStandingCommitteeOrDirective() },  // SC check → directives → personal action
                onRestart: { startNewGame() },
                onMainMenu: { onReturnToMenu() },
                onDeleteAllData: onDeleteAllData
            )

        case .standingCommittee:
            // Standing Committee meeting phase
            SCMeetingView(game: game) {
                // A plenum or committee removal is resolved before any more
                // orders are signed — through the same heir path as other losses.
                if game.hasStagedRemoval {
                    let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: campaignConfig.ladder)
                    if endCheck.gameOver {
                        if trySuccessionRecovery(from: endCheck, requiresEndTurnProcessing: true) { return }
                        endGame(result: endCheck.result ?? .lost, reason: endCheck.reason ?? "Your journey has ended.", victoryType: endCheck.victoryType)
                        return
                    }
                }
                transitionToDirectivePhase()
            }

        case .outcome:
            // Show outcome screen
            if let outcome = currentOutcome {
                OutcomeView(
                    game: game,
                    outcomeText: outcome.outcomeText,
                    statChanges: outcome.statChanges,
                    optionArchetype: outcome.optionChosen.archetype
                ) {
                    transitionToStandingCommitteeOrDirective()
                }
            } else {
                // Fallback if no outcome data (shouldn't happen)
                OutcomeView(
                    game: game,
                    outcomeText: "The consequences of your decision unfold...",
                    statChanges: []
                ) {
                    transitionToStandingCommitteeOrDirective()
                }
            }

        case .directive:
            // Show directive phase where player issues bureau orders
            DirectivePhaseView(game: game) {
                transitionToPersonalAction()
            }

        case .personalAction:
            // Show personal action phase with dynamically generated actions
            PersonalActionView(
                game: game,
                actions: PersonalActionGenerator.shared.generateActions(for: game, ladder: campaignConfig.ladder),
                ladder: campaignConfig.ladder
            ) {
                completePersonalAction()
            }
        }
    }

    /// Check if a Standing Committee meeting is due this turn.
    /// Flow: SC (if due) → Directives → Personal Action
    private func transitionToStandingCommitteeOrDirective() {
        let advance = withAnimation(.easeInOut(duration: 0.3)) {
            TurnCoordinator.shared.advanceAfterDecision(game: game, ladder: campaignConfig.ladder)
        }
        if case .gameEnded(let endCheck) = advance {
            // Same heir path as the other loss checks: a personal loss caused
            // by the day's decision can still pass to a designated heir.
            if trySuccessionRecovery(from: endCheck, requiresEndTurnProcessing: true) {
                return
            }
            endGame(result: endCheck.result ?? .lost, reason: endCheck.reason ?? "Your journey has ended.", victoryType: endCheck.victoryType)
        }
    }

    private func transitionToDirectivePhase() {
        withAnimation(.easeInOut(duration: 0.3)) {
            _ = TurnCoordinator.shared.beginDirectivePhase(game: game)
        }
    }

    private func transitionToPersonalAction() {
        // Check for game end conditions after directive phase
        let advance = withAnimation(.easeInOut(duration: 0.3)) {
            TurnCoordinator.shared.beginPersonalActionPhase(game: game, ladder: campaignConfig.ladder)
        }
        if case .gameEnded(let endCheck) = advance {
            if trySuccessionRecovery(from: endCheck, requiresEndTurnProcessing: true) {
                return
            }
            endGame(result: endCheck.result ?? .lost, reason: endCheck.reason ?? "Your journey has ended.", victoryType: endCheck.victoryType)
        }
    }

    private func completePersonalAction() {
        // Re-entrancy guard: the end-of-turn pipeline is async and can take several
        // seconds, during which the personalAction phase (and its buttons) stays
        // mounted. Without this, a double-tap would process the whole turn twice.
        guard !isEndingTurn else { return }
        isEndingTurn = true

        // Apply end-of-turn updates with Codex and Consequence integration
        Task {
            await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: campaignConfig.ladder, context: modelContext)

            // Check for game end conditions (on main actor)
            await MainActor.run {
                defer { isEndingTurn = false }
                let endCheck = GameEngine.shared.checkGameEndConditions(game: game, ladder: campaignConfig.ladder)
                if endCheck.gameOver {
                    if trySuccessionRecovery(from: endCheck, requiresEndTurnProcessing: false) {
                        return
                    }
                    endGame(result: endCheck.result ?? .lost, reason: endCheck.reason ?? "Your journey has ended.", victoryType: endCheck.victoryType)
                    return
                }

                advanceToNextTurn()
            }
        }
    }

    private func trySuccessionRecovery(from endCheck: GameEndCheck, requiresEndTurnProcessing: Bool) -> Bool {
        guard endCheck.gameOver,
              endCheck.result == .lost,
              endCheck.allowsHeirSuccession else {
            return false
        }

        if requiresEndTurnProcessing {
            // Re-entrancy guard mirroring completePersonalAction: this path also
            // launches the async end-of-turn pipeline. If one is already in flight,
            // report handled so the caller doesn't fall through to endGame.
            guard !isEndingTurn else { return true }
            isEndingTurn = true
            Task {
                await GameEngine.shared.endTurnUpdatesWithContext(game: game, ladder: campaignConfig.ladder, context: modelContext)
                await MainActor.run {
                    defer { isEndingTurn = false }
                    if completeHeirSuccession(after: endCheck.reason ?? "Your predecessor has fallen from power.") {
                        advanceToNextTurn(countCompletedTurnTowardPosition: false)
                    } else {
                        endGame(result: endCheck.result ?? .lost, reason: endCheck.reason ?? "Your journey has ended.")
                    }
                }
            }
            return true
        }

        if completeHeirSuccession(after: endCheck.reason ?? "Your predecessor has fallen from power.") {
            advanceToNextTurn(countCompletedTurnTowardPosition: false)
            return true
        }

        return false
    }

    /// The confirmation plenum's verdict on a voluntary handover.
    private func handleHandover(_ outcome: HandoverOutcome) {
        switch outcome {
        case .confirmed(let heir, let predecessor, let withYou, let against):
            currentOutcome = nil
            selectedTab = .desk
            withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
                successionNotification = SuccessionNotificationData(
                    heirName: heir.name,
                    relationshipName: "Designated heir",
                    sourceLabel: "Confirmed by the plenum, \(withYou) to \(against)",
                    reason: "\(predecessor.name) retires to the Central Advisory Council."
                )
            }
        case .rejected(let heir, let withYou, let against):
            endGame(
                result: .won,
                reason: "\(VictoryType.survival.epitaph) But the Central Committee would not accept \(heir.name) as your successor (\(withYou) to \(against)), and the line ends with you.",
                victoryType: .survival
            )
        case .unavailable:
            break
        }
    }

    private func completeHeirSuccession(after reason: String) -> Bool {
        guard let resolvedSuccessor = game.resolveHeirForContinuation() else {
            return false
        }

        if !resolvedSuccessor.wasPreDesignated ||
            game.designatedHeirId != resolvedSuccessor.heir.id.uuidString ||
            game.currentHeirRelationship != resolvedSuccessor.relationship {
            game.designateHeir(resolvedSuccessor.heir, relationship: resolvedSuccessor.relationship)
        }

        let transitionSummary: String
        if resolvedSuccessor.wasPreDesignated {
            transitionSummary = "Following the fall of their predecessor, \(resolvedSuccessor.heir.name) has taken control of the political dynasty."
        } else {
            transitionSummary = "Following the fall of their predecessor, \(resolvedSuccessor.heir.name) emerges through \(resolvedSuccessor.successionSource.lowercased()) to preserve the dynasty."
        }

        guard game.processSuccessionToHeir(storyTransition: transitionSummary) else {
            return false
        }

        let successionEvent = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: "\(resolvedSuccessor.heir.name) carries the dynasty forward."
        )
        successionEvent.importance = 8
        successionEvent.details["reason"] = reason
        successionEvent.details["relationship"] = resolvedSuccessor.relationship.displayName
        successionEvent.details["source"] = resolvedSuccessor.successionSource
        successionEvent.game = game
        game.events.append(successionEvent)

        currentOutcome = nil
        selectedTab = .desk
        clearResolvedSuccessionFailureState()

        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
            successionNotification = SuccessionNotificationData(
                heirName: resolvedSuccessor.heir.name,
                relationshipName: resolvedSuccessor.relationship.displayName,
                sourceLabel: resolvedSuccessor.successionSource,
                reason: reason
            )
        }

        return true
    }

    private func clearResolvedSuccessionFailureState() {
        game.flags.removeAll { flag in
            flag == "player_death_imminent" || flag == "corruption_exposed"
        }
        game.variables.removeValue(forKey: "death_cause")
        game.variables.removeValue(forKey: "corruption_level")
    }

    private func advanceToNextTurn(countCompletedTurnTowardPosition: Bool = true) {
        let result = TurnCoordinator.shared.advanceToNextTurn(
            game: game,
            ladder: campaignConfig.ladder,
            countCompletedTurnTowardPosition: countCompletedTurnTowardPosition
        )
        CastPrototypeRoster.publishCommitted(for: game, context: modelContext)

        if let nextPosition = result.promotedTo {
            promotionPosition = nextPosition
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                showPromotionNotification = true
            }
        }

        currentOutcome = nil

        if result.retirementOfferAvailable {
            showRetirementOffer = true
        }
    }

    private func endGame(result: GameStatus, reason: String, victoryType: VictoryType? = nil) {
        game.status = result.rawValue
        game.endReason = reason
        // A finished game has no turn in flight: clear the pipeline sentinel so
        // relaunch recovery never tries to resume it.
        GameEngine.shared.completeTurnPipeline(game: game)
        gameOverReason = reason
        gameOverVictoryType = victoryType

        // Store victory type in game variables for persistence
        if let vt = victoryType {
            game.variables["victory_type"] = vt.rawValue
        }

        // Log end event
        let endEvent = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .gameEnd,
            summary: result == .won ? "Victory achieved: \(victoryType?.displayTitle ?? "Unknown")." : "Career ended."
        )
        endEvent.importance = 10
        endEvent.game = game
        game.events.append(endEvent)
        CastPrototypeRoster.publishCommitted(for: game, context: modelContext)

        withAnimation(.easeInOut(duration: 0.5)) {
            showGameOver = true
        }
    }

    private func startNewGame() {
        // Mark current game as abandoned if it's somehow still active
        if game.currentStatus == .active {
            game.status = GameStatus.abandoned.rawValue
        }

        // Restart with the same faction
        onRestartWithSameFaction()
    }
}

// MARK: - Promotion Notification View

struct PromotionNotificationView: View {
    let position: LadderPosition
    let onDismiss: () -> Void
    @Environment(\.theme) var theme
    @State private var showContent = false

    private var promotionTitle: String {
        switch position.index {
        case 6: return "COMMAND"
        case 5: return "AUTHORITY ESTABLISHED"
        case 4: return "INFLUENCE GROWS"
        case 3: return "STANDING ELEVATED"
        case 2: return "POSITION SECURED"
        default: return "APPOINTMENT"
        }
    }

    private var flavorText: String {
        switch position.index {
        case 7...8: return "The Party, the State, the Nation — all answer to you now. Power is yours, but keeping it demands vigilance."
        case 5...6: return "Your authority within the apparatus deepens. Allies and enemies alike take notice."
        case 3...4: return "Real influence flows through your hands now. With it comes real danger."
        default: return "Your consolidation of power continues. The apparatus responds."
        }
    }

    var body: some View {
        ZStack {
            // Darkened background
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            // Notification card
            VStack(spacing: 0) {
                // Gold header bar
                Rectangle()
                    .fill(theme.accentGold)
                    .frame(height: 4)

                VStack(spacing: 20) {
                    // Star icon
                    Image(systemName: "star.fill")
                        .font(.system(size: 50))
                        .foregroundColor(theme.accentGold)
                        .shadow(color: theme.accentGold.opacity(0.5), radius: 10)
                        .scaleEffect(showContent ? 1.0 : 0.5)
                        .opacity(showContent ? 1.0 : 0)

                    // Title
                    Text(promotionTitle)
                        .font(.system(size: 24, weight: .black))
                        .tracking(4)
                        .foregroundColor(theme.accentGold)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    // Position name
                    Text(position.title.uppercased())
                        .font(theme.headerFont)
                        .tracking(2)
                        .foregroundColor(theme.inkBlack)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    // Divider
                    Rectangle()
                        .fill(theme.borderTan)
                        .frame(width: 100, height: 1)
                        .opacity(showContent ? 1.0 : 0)

                    // Description
                    Text(position.description)
                        .font(theme.bodyFont)
                        .foregroundColor(theme.inkGray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    // Flavor text
                    Text(flavorText)
                        .font(theme.bodyFontSmall)
                        .italic()
                        .foregroundColor(theme.inkLight)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    // Continue button
                    Button {
                        onDismiss()
                    } label: {
                        Text("ACCEPT POSITION")
                            .font(theme.labelFont)
                            .fontWeight(.bold)
                            .tracking(1)
                            .foregroundColor(.white)
                            .padding(.horizontal, 30)
                            .padding(.vertical, 12)
                            .background(theme.sovietRed)
                    }
                    .opacity(showContent ? 1.0 : 0)
                    .scaleEffect(showContent ? 1.0 : 0.9)
                    .padding(.top, 10)
                }
                .padding(30)
                .background(theme.parchment)

                // Gold footer bar
                Rectangle()
                    .fill(theme.accentGold)
                    .frame(height: 4)
            }
            .frame(maxWidth: 340)
            .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.1)) {
                showContent = true
            }
        }
    }
}

struct SuccessionNotificationData {
    let heirName: String
    let relationshipName: String
    let sourceLabel: String
    let reason: String
}

struct SuccessionNotificationView: View {
    let data: SuccessionNotificationData
    let onDismiss: () -> Void
    @Environment(\.theme) var theme
    @State private var showContent = false

    private var titleText: String {
        "THE DYNASTY ENDURES"
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            VStack(spacing: 0) {
                Rectangle()
                    .fill(theme.sovietRed)
                    .frame(height: 4)

                VStack(spacing: 20) {
                    Image(systemName: "person.2.crop.square.stack.fill")
                        .font(.system(size: 48))
                        .foregroundColor(theme.sovietRed)
                        .shadow(color: theme.sovietRed.opacity(0.35), radius: 10)
                        .scaleEffect(showContent ? 1.0 : 0.5)
                        .opacity(showContent ? 1.0 : 0)

                    Text(titleText)
                        .font(.system(size: 22, weight: .black))
                        .tracking(3)
                        .foregroundColor(theme.sovietRed)
                        .multilineTextAlignment(.center)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    Text(data.heirName.uppercased())
                        .font(theme.headerFont)
                        .tracking(2)
                        .foregroundColor(theme.inkBlack)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    Text(data.sourceLabel.uppercased())
                        .font(theme.labelFont)
                        .tracking(2)
                        .foregroundColor(theme.sovietRed)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    Text(data.relationshipName.uppercased())
                        .font(theme.labelFont)
                        .tracking(2)
                        .foregroundColor(theme.inkGray)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    Rectangle()
                        .fill(theme.borderTan)
                        .frame(width: 120, height: 1)
                        .opacity(showContent ? 1.0 : 0)

                    Text(data.sourceLabel == "Standing Committee Selection" || data.sourceLabel == "Party Election Winner"
                         ? "Your predecessor has fallen, but the apparatus refuses a vacuum. The Party has elevated a successor to preserve continuity and keep the machine in motion."
                         : "Your predecessor has fallen, but the apparatus does not forget old loyalties. The family network, favors, and habits of power now gather around a new figure.")
                        .font(theme.bodyFont)
                        .foregroundColor(theme.inkGray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    Text(data.reason)
                        .font(theme.bodyFontSmall)
                        .italic()
                        .foregroundColor(theme.inkLight)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .opacity(showContent ? 1.0 : 0)
                        .offset(y: showContent ? 0 : 20)

                    Button {
                        onDismiss()
                    } label: {
                        Text("CONTINUE THE LINE")
                            .font(theme.labelFont)
                            .fontWeight(.bold)
                            .tracking(1)
                            .foregroundColor(.white)
                            .padding(.horizontal, 30)
                            .padding(.vertical, 12)
                            .background(theme.sovietRed)
                    }
                    .opacity(showContent ? 1.0 : 0)
                    .scaleEffect(showContent ? 1.0 : 0.9)
                    .padding(.top, 10)
                }
                .padding(30)
                .background(theme.parchment)

                Rectangle()
                    .fill(theme.sovietRed)
                    .frame(height: 4)
            }
            .frame(maxWidth: 360)
            .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.72).delay(0.1)) {
                showContent = true
            }
        }
    }
}

// MARK: - Game Preparation View

struct GamePreparationView: View {
    let onGameReady: () -> Void
    let onCreateGame: () -> Void
    @Environment(\.theme) var theme
    @Environment(\.modelContext) private var modelContext
    @Query private var games: [Game]

    @State private var preparationPhase: PreparationPhase = .creatingGame
    @State private var progress: Double = 0
    @State private var statusMessage: String = "Preparing your first day in office..."
    @State private var isComplete = false

    @ObservedObject private var loadingState = ScenarioManager.shared.loadingState

    private var activeGame: Game? {
        games.first { $0.currentStatus == .active && RepublicContent.isCurrent($0) }
    }

    enum PreparationPhase: Int {
        case creatingGame = 0
        case generatingDocuments = 1
        case generatingBriefing = 2
        case finalizing = 3
        case complete = 4

        var message: String {
            switch self {
            case .creatingGame: return "Creating your political dossier..."
            case .generatingDocuments: return "Preparing government documents..."
            case .generatingBriefing: return "Briefing the General Secretary..."
            case .finalizing: return "Setting up your office..."
            case .complete: return "Your first day begins."
            }
        }
    }

    var body: some View {
        ZStack {
            // Dark background
            Color.black.ignoresSafeArea()

            VStack(spacing: 30) {
                Spacer()

                // Hammer and sickle or state seal icon
                Image(systemName: "star.fill")
                    .font(.system(size: 60))
                    .foregroundColor(theme.accentGold)
                    .shadow(color: theme.accentGold.opacity(0.3), radius: 10)

                // Title
                VStack(spacing: 8) {
                    Text("PREPARING YOUR APPOINTMENT")
                        .font(theme.headerFont)
                        .tracking(3)
                        .foregroundColor(theme.accentGold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 20)

                    Text(statusMessage)
                        .font(theme.bodyFont)
                        .foregroundColor(theme.schemeText.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }

                // Progress bar
                VStack(spacing: 12) {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            // Background
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(hex: "333333"))

                            // Progress fill
                            RoundedRectangle(cornerRadius: 4)
                                .fill(theme.sovietRed)
                                .frame(width: geometry.size.width * progress)
                                .animation(.easeInOut(duration: 0.3), value: progress)
                        }
                    }
                    .frame(height: 8)
                    .padding(.horizontal, 60)

                    Text("\(Int(progress * 100))%")
                        .font(theme.tagFont)
                        .foregroundColor(theme.schemeText.opacity(0.6))
                }

                // Phase indicators
                HStack(spacing: 20) {
                    ForEach(0..<4) { index in
                        Circle()
                            .fill(index <= preparationPhase.rawValue ? theme.accentGold : Color(hex: "444444"))
                            .frame(width: 8, height: 8)
                    }
                }

                Spacer()

                // Flavor text
                Text("The apparatus awaits your orders.")
                    .font(theme.bodyFontSmall)
                    .italic()
                    .foregroundColor(theme.schemeText.opacity(0.4))
                    .padding(.bottom, 40)
            }
        }
        .task {
            await prepareGame()
        }
        .onChange(of: loadingState.isLoading) { wasLoading, isLoading in
            if wasLoading && !isLoading {
                // Loading complete
                completePreparation()
            }
        }
    }

    private func prepareGame() async {
        // Phase 1: Create the game
        await MainActor.run {
            statusMessage = PreparationPhase.creatingGame.message
            progress = 0.1
        }

        // Small delay for visual feedback
        try? await Task.sleep(nanoseconds: 300_000_000)

        // Create the game (this is synchronous)
        await MainActor.run {
            onCreateGame()
            progress = 0.3
            preparationPhase = .generatingDocuments
            statusMessage = PreparationPhase.generatingDocuments.message
        }

        // Phase 2: Generate documents
        try? await Task.sleep(nanoseconds: 200_000_000)

        await MainActor.run {
            if let game = activeGame {
                DocumentQueueService.shared.generateDocumentsForTurn(game: game)
            }
            progress = 0.5
            preparationPhase = .generatingBriefing
            statusMessage = PreparationPhase.generatingBriefing.message
        }

        // Phase 3: Start briefing/scenario generation
        try? await Task.sleep(nanoseconds: 200_000_000)

        await MainActor.run {
            if let game = activeGame {
                let config = CampaignLoader.shared.currentCampaign()
                ScenarioManager.shared.startBackgroundLoading(
                    for: game,
                    config: config,
                    checkDynamicEvents: { nil }  // No dynamic events on first turn
                )
            }
            progress = 0.7
            preparationPhase = .finalizing
            statusMessage = PreparationPhase.finalizing.message
        }

        // Wait for scenario generation with timeout
        let startTime = Date()
        let maxWait: TimeInterval = 35.0  // Wait for AI generation

        while loadingState.isLoading && Date().timeIntervalSince(startTime) < maxWait {
            try? await Task.sleep(nanoseconds: 100_000_000)
            await MainActor.run {
                // Update progress while waiting
                let elapsed = Date().timeIntervalSince(startTime)
                let waitProgress = min(elapsed / maxWait, 1.0)
                progress = 0.7 + (0.25 * waitProgress)
            }
        }

        // Complete
        completePreparation()
    }

    private func completePreparation() {
        guard !isComplete else { return }
        isComplete = true

        preparationPhase = .complete
        statusMessage = PreparationPhase.complete.message
        progress = 1.0

        // Brief pause to show completion, then transition
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            onGameReady()
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Game.self, GameCharacter.self, GameFaction.self, GameEvent.self], inMemory: true)
}
