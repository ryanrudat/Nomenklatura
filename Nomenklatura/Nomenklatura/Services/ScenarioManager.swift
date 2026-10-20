//
//  ScenarioManager.swift
//  Nomenklatura
//
//  Manages scenario selection with AI generation and fallback
//

import Foundation
import Combine
import SwiftUI
import os.log

private let scenarioLogger = Logger(subsystem: "com.ryanrudat.Nomenklatura", category: "ScenarioManager")

// MARK: - Background Loading State

/// Observable class that tracks scenario loading state across views
@MainActor
class ScenarioLoadingState: ObservableObject {
    @Published var isLoading: Bool = false
    @Published var loadingMessage: String = "Preparing briefing..."
    @Published var cachedScenario: Scenario?
    @Published var cachedNewspaper: NewspaperEdition?
    @Published var cachedSamizdat: NewspaperEdition?
    @Published var cachedDynamicEvent: DynamicEvent?
    @Published var isAIGenerated: Bool = false
    @Published var turnNumber: Int = 0

    /// Check if we have a cached scenario for the current turn
    func hasCachedContent(for turn: Int) -> Bool {
        return turnNumber == turn && (cachedScenario != nil || cachedNewspaper != nil || cachedDynamicEvent != nil)
    }

    /// Clear all cached content
    func clearCache() {
        cachedScenario = nil
        cachedNewspaper = nil
        cachedSamizdat = nil
        cachedDynamicEvent = nil
        isAIGenerated = false
    }
}

/// Sendable snapshot of the Game state needed by background scenario loading.
///
/// Captured on the MainActor before launching the background task so the task
/// itself never touches the `@Model Game` instance from outside MainActor work.
/// Adding a new background-loading input means extending this struct rather than
/// reaching for `game` from the closure body.
private struct ScenarioRequestSnapshot: Sendable {
    let turnNumber: Int
    let promptParts: ScenarioPromptBuilder.PromptParts
    let cacheKey: String
    let useAI: Bool
}

class ScenarioManager {
    static let shared = ScenarioManager()

    /// Shared loading state that can be observed by views
    @MainActor
    let loadingState = ScenarioLoadingState()

    /// Background loading task (persists across view lifecycle)
    private var backgroundTask: Task<Void, Never>?

    /// Lock to prevent multiple simultaneous loads
    private var isLoadingInProgress = false

    // Track recently used scenarios to avoid repetition
    private var recentlyUsedIds: [String] = []
    private let maxRecentHistory = 5

    // Track if last scenario was AI-generated
    private(set) var lastWasAIGenerated = false

    // Store narrative metadata from last AI-generated scenario
    private(set) var lastNarrativeMetadata: ScenarioNarrativeMetadata?

    // Pacing constants
    private let maxConsecutiveDecisions = 2  // Force variety after just 2 decisions
    private let maxCategoryHistory = 5       // Track more history for better variety
    private let onboardingTurns = 4           // First turns are curated to avoid chaotic early prompts

    // Newspaper appearance chance (base 25%, modified by events)
    private let baseNewspaperChance: Double = 0.25

    // MARK: - Async API (with AI)

    /// Get a scenario using AI generation with fallback to local scenarios
    /// Call this from async context for AI-powered scenarios
    @MainActor
    func getScenarioAsync(for game: Game, config: CampaignConfig) async -> Scenario {
        // Keep the opening turns deterministic and grounded.
        if game.turnNumber <= onboardingTurns {
            lastWasAIGenerated = false
            lastNarrativeMetadata = nil
            return getFallbackScenario(for: game)
        }

        // Build prompt and cache key on MainActor (needs Game access)
        let promptParts = ScenarioPromptBuilder.buildPromptParts(for: game, config: config)
        let cacheKey = ScenarioPromptBuilder.buildCacheKey(for: game)

        // Try AI generation
        let result = await AIScenarioGenerator.shared.generateScenario(systemPrompt: promptParts.systemPrompt, userPrompt: promptParts.userPrompt, cacheKey: cacheKey)

        switch result {
        case .success(let scenario, let metadata):
            lastWasAIGenerated = true
            lastNarrativeMetadata = metadata
            markAsUsed(scenario.templateId, category: scenario.category, turnNumber: game.turnNumber, game: game)
            return scenario

        case .fallback(let reason):
            #if DEBUG
            print("AI fallback: \(reason)")
            #endif
            lastWasAIGenerated = false
            lastNarrativeMetadata = nil
            return getFallbackScenario(for: game)
        }
    }

    /// Check if AI scenario generation is available
    func isAIAvailable() async -> Bool {
        await AIScenarioGenerator.shared.isAvailable()
    }

    // MARK: - Background Loading API

    /// Start loading scenario in background (continues even if view disappears)
    /// This is the preferred method - call this when entering a turn.
    ///
    /// Implementation note: this method previously used `Task.detached`, which
    /// captured the `@Model Game` reference into a non-MainActor closure. That
    /// is rejected under Swift 6 strict concurrency (`@Model` is not Sendable)
    /// and was always a latent race against MainActor mutations of the same
    /// Game instance. The fix is two-pronged:
    ///
    ///   1. All Game-derived inputs are snapshotted into a `Sendable` struct
    ///      (`ScenarioRequestSnapshot`) on the MainActor before the background
    ///      task launches. The async AI call only reads the snapshot.
    ///   2. The background task is now `Task { @MainActor … }` instead of
    ///      `Task.detached`. The task still survives view dismissal because
    ///      it's retained on `self.backgroundTask`. Awaiting the AI call
    ///      suspends the MainActor, so the main thread isn't blocked while
    ///      the HTTP request is in flight.
    @MainActor
    func startBackgroundLoading(for game: Game, config: CampaignConfig, checkDynamicEvents: @escaping () -> DynamicEvent?) {
        let currentTurn = game.turnNumber

        // Skip if already loading for this turn
        guard !isLoadingInProgress else {
            #if DEBUG
            print("[ScenarioManager] Already loading, skipping duplicate request")
            #endif
            return
        }

        // Skip if we already have cached content for this turn
        if loadingState.hasCachedContent(for: currentTurn) {
            #if DEBUG
            print("[ScenarioManager] Using cached content for turn \(currentTurn)")
            #endif
            return
        }

        // Clear previous cache if turn changed
        if loadingState.turnNumber != currentTurn {
            loadingState.clearCache()
            loadingState.turnNumber = currentTurn
        }

        // Cancel any existing background task
        backgroundTask?.cancel()

        // Mark as loading
        isLoadingInProgress = true
        loadingState.isLoading = true
        loadingState.loadingMessage = "Preparing briefing..."

        // Snapshot every Game-derived value the background task will need.
        // After this point the task body never touches `game` outside of an
        // explicit MainActor hop, so the snapshot can travel into the async
        // closure without violating Sendable.
        let snapshot = ScenarioRequestSnapshot(
            turnNumber: currentTurn,
            promptParts: ScenarioPromptBuilder.buildPromptParts(for: game, config: config),
            cacheKey: ScenarioPromptBuilder.buildCacheKey(for: game),
            useAI: Secrets.isAIEnabled && Secrets.userAIEnabled && currentTurn > onboardingTurns
        )

        // STEP 1: Check for dynamic events synchronously on the MainActor.
        // This used to be the first MainActor.run inside the detached task; we
        // can do it inline now since we're already on the MainActor.
        if let dynamicEvent = checkDynamicEvents() {
            loadingState.cachedDynamicEvent = dynamicEvent
            loadingState.isLoading = false
            isLoadingInProgress = false
            return
        }

        loadingState.loadingMessage = "Generating scenario..."

        // STEP 2: Generate scenario.
        // Run on the MainActor so any read/write of `game` or `loadingState` is
        // already isolated. The AI generator suspends the actor via `await` so
        // network I/O does not block the main thread.
        backgroundTask = Task { @MainActor [weak self, game] in
            guard let self = self else { return }

            var scenario: Scenario
            var wasAIGenerated = false

            if snapshot.useAI {
                let result = await AIScenarioGenerator.shared.generateScenario(
                    systemPrompt: snapshot.promptParts.systemPrompt,
                    userPrompt: snapshot.promptParts.userPrompt,
                    cacheKey: snapshot.cacheKey
                )

                switch result {
                case .success(let aiScenario, let metadata):
                    scenario = aiScenario
                    wasAIGenerated = true
                    self.lastNarrativeMetadata = metadata

                case .fallback(let reason):
                    #if DEBUG
                    print("[ScenarioManager] AI fallback: \(reason)")
                    #endif
                    scenario = self.getFallbackScenario(for: game)
                }
            } else {
                scenario = self.getFallbackScenario(for: game)
            }

            // Apply results — entirely on MainActor, so reading/writing `game`
            // and `loadingState` is race-free.
            self.lastWasAIGenerated = wasAIGenerated
            self.loadingState.isAIGenerated = wasAIGenerated
            self.markAsUsed(scenario.templateId,
                            category: scenario.category,
                            turnNumber: snapshot.turnNumber,
                            game: game)

            if scenario.format == .newspaper {
                let newspaper = NewspaperGenerator.shared.generateNewspaper(for: game)
                self.loadingState.cachedNewspaper = newspaper

                if SamizdatGenerator.shared.isSamizdatAvailable(for: game) {
                    self.loadingState.cachedSamizdat = SamizdatGenerator.shared.generateSamizdat(for: game)
                }
            } else {
                self.loadingState.cachedScenario = scenario
            }

            self.loadingState.isLoading = false
            self.isLoadingInProgress = false
            self.loadingState.loadingMessage = "Preparing briefing..."

            #if DEBUG
            print("[ScenarioManager] Background loading complete for turn \(snapshot.turnNumber)")
            #endif
        }
    }

    /// Reset all cross-game mutable state when a new game is created.
    @MainActor
    func resetForNewGame() {
        backgroundTask?.cancel()
        backgroundTask = nil
        isLoadingInProgress = false
        recentlyUsedIds = []
        lastWasAIGenerated = false
        lastNarrativeMetadata = nil
        loadingState.clearCache()
        loadingState.isLoading = false
        loadingState.turnNumber = 0
        loadingState.loadingMessage = "Preparing briefing..."
    }

    /// Cancel any in-progress background loading
    func cancelBackgroundLoading() {
        backgroundTask?.cancel()
        backgroundTask = nil
        isLoadingInProgress = false
        Task { @MainActor in
            loadingState.isLoading = false
        }
    }

    // MARK: - Sync API (fallback only)

    /// Get a fallback scenario (synchronous, no AI)
    /// Use this when you need immediate results without async
    func getScenario(for game: Game) -> Scenario {
        lastWasAIGenerated = false
        return getFallbackScenario(for: game)
    }

    // MARK: - Fallback Selection

    /// Select from local fallback scenarios
    private func getFallbackScenario(for game: Game) -> Scenario {
        // Special case: Turn 1 always gets introduction scenario
        if game.turnNumber == 1 {
            return getIntroductionScenario(for: game)
        }

        var rng = game.rng
        defer { game.rng = rng }

        // Step 1: Select category with weighted randomness and pacing logic
        let category = selectCategory(for: game, rng: &rng)

        // Step 2: Handle non-decision categories
        if !category.requiresDecision {
            return getNonDecisionScenario(for: game, category: category, rng: &rng)
        }

        // Step 3: Get scenarios for that category (exclude introduction)
        let categoryScenarios = allScenarios.filter {
            $0.category == category && $0.category != .introduction
        }

        // Step 4: Filter out recently used
        var candidates = categoryScenarios.filter { !recentlyUsedIds.contains($0.templateId) }

        // If all scenarios in category were recently used, allow repeats
        if candidates.isEmpty {
            candidates = categoryScenarios
        }

        // Step 5: Score by relevance to game state
        let scored = candidates.map { scenario -> (Scenario, Int) in
            let score = calculateRelevanceScore(scenario: scenario, game: game, rng: &rng)
            return (scenario, score)
        }.sorted { $0.1 > $1.1 }

        // Step 6: Pick from top candidates with randomness
        let topCount = min(3, scored.count)
        let topCandidates = Array(scored.prefix(topCount))
        guard let selected = topCandidates.randomElement(using: &rng)?.0 ?? allScenarios.first(where: { $0.category != .introduction }) else {
            return allScenarios[0]
        }

        // Track usage
        markAsUsed(selected.templateId, category: selected.category, turnNumber: game.turnNumber, game: game)

        return selected
    }

    /// Get a non-decision scenario for pacing/atmosphere
    private func getNonDecisionScenario(for game: Game, category: ScenarioCategory, rng: inout SeededRNG) -> Scenario {
        let scenarios: [Scenario]

        switch category {
        case .routineDay:
            scenarios = routineDayScenarios
        case .characterMoment:
            scenarios = characterMomentScenarios
        case .tensionBuilder:
            scenarios = tensionBuilderScenarios
        case .newspaper:
            // Newspaper will be handled separately with NewspaperGenerator
            // For now, return a placeholder that will trigger newspaper view
            return createNewspaperPlaceholder(for: game)
        default:
            scenarios = routineDayScenarios
        }

        // Filter out recently used
        var candidates = scenarios.filter { !recentlyUsedIds.contains($0.templateId) }
        if candidates.isEmpty {
            candidates = scenarios
        }

        // Random selection from candidates
        guard let selected = candidates.randomElement(using: &rng) ?? scenarios.first else {
            return createNewspaperPlaceholder(for: game)
        }

        markAsUsed(selected.templateId, category: selected.category, turnNumber: game.turnNumber, game: game)

        return selected
    }

    /// Create a placeholder scenario for newspaper (actual content generated separately)
    private func createNewspaperPlaceholder(for game: Game) -> Scenario {
        return Scenario(
            templateId: "newspaper_\(game.turnNumber)",
            category: .newspaper,
            format: .newspaper,
            briefing: "", // Will be populated by NewspaperGenerator
            presenterName: "State Media",
            presenterTitle: nil,
            options: [],
            isFallback: true
        )
    }

    /// Get the Turn 1 introduction scenario - customized for player's chosen faction/background
    private func getIntroductionScenario(for game: Game) -> Scenario {
        // Get player's chosen faction/background
        let playerFaction = game.playerFactionId.flatMap { PlayerFactionConfig.faction(withId: $0) }
        let factionName = playerFaction?.name ?? "the Party"

        // Build faction-specific intro text for a new General Secretary
        let factionContext: String
        switch game.playerFactionId {
        case "youth_league":
            factionContext = """
            Your power base is the Youth League — you rose through it and the elite universities into the cadres who run the dashboards, and you proved yourself on the numbers, not on connections. The plenum chose you because you owe nothing to the old factions.

            "The Youth League cadres celebrate your election," Sasha notes. "The inner circles are less certain. They see an outsider in the General Secretary's chair."
            """
        case "princelings":
            factionContext = """
            Your grandfather commanded a division in the Frontier War, and your family sits on the boards of the state firms and the integrators. That name — your name — carried you through every committee and every vote. The plenum chose you because your bloodline reassures the old guard.

            "Your family's legacy won you this office," Sasha says carefully. "But some on the Committee resent a leader who inherited what others spent decades earning."
            """
        case "reformists":
            factionContext = """
            You made your name in Selveth, where the finance ministry and the platform founders meet. You believe in careful, measured change: the old ways built this state, but the world moves on. The plenum chose you as a signal that reform is possible without chaos.

            "The reformist faction believes their moment has come," Sasha observes. "The old guard voted for you because they think you can be controlled. Prove them wrong — or right."
            """
        case "old_guard":
            factionContext = """
            You came up through the organs and the propaganda departments, and you remember why the revolution was fought. While others chase growth figures and foreign platforms, you hold fast to the principles that built this state. The plenum chose you to steady the ship.

            "The Party apparatus trusts you," Sasha notes. "But the younger members whisper that the old ways are a dead end. They will test your resolve."
            """
        case "regional":
            factionContext = """
            You built your power base far from these marble halls — in provincial committees where the local data bosses answer to you and loyalty is simpler. The plenum chose you because the regions demanded representation at the top.

            "Your regional allies secured the votes," Sasha advises. "But the capital factions view you as a temporary arrangement. They are already planning your succession."
            """
        default:
            factionContext = """
            Your path here wound through every level of the Party — committees, departments, ministries. You survived purges that claimed better people. The plenum chose you because you were the only candidate no faction could veto.

            "A compromise candidate," Sasha observes quietly. "But every General Secretary in history was a compromise — until they weren't."
            """
        }

        // Ground the stakes in the actually-designated patron and rival (both
        // assigned during new-game setup, before the first scenario loads).
        // These names were previously hardcoded and usually wrong.
        let patronLine: String
        if let patron = game.patron {
            let title = patron.title.map { "\($0) " } ?? ""
            patronLine = "\(title)\(patron.name) championed your candidacy on the Standing Committee. Loyalty is expected in return."
        } else {
            patronLine = "The elders who championed your candidacy expect loyalty in return."
        }
        let rivalLine: String
        if let rival = game.primaryRival {
            let title = rival.title.map { "\($0) " } ?? ""
            rivalLine = "\(title)\(rival.name) believes the chair you now occupy was stolen — and is already counting allies."
        } else {
            rivalLine = "Someone on the Committee believes the chair you now occupy was stolen — and is already counting allies."
        }

        // The predecessor is alive (the campaign: a stroke, then the Central
        // Advisory Council), so the office still carries his portrait.
        let predecessor = game.characters.first { $0.title?.contains("Central Advisory Council") == true }?.name
            ?? "your predecessor"

        let customizedBriefing = """
        The heavy oak doors of the General Secretary's office close behind you. The room is larger than you expected — a long desk, red curtains, and a wall of screens: every ministry, every military district, every camera the Grid can reach.

        \(predecessor)'s portrait still hangs behind the desk. The old General Secretary built the Grid. Since the stroke they watch from the Central Advisory Council's villa across the river, and half the Central Committee still owes them favors. Nobody has dared take the portrait down.

        \(factionContext)

        Your chief of staff, Sasha, sets a leather portfolio on the desk. "Comrade Chairman. Your first morning briefing."

        "\(patronLine) \(rivalLine)"

        Sasha opens the portfolio. "The stroke emptied the chair, and the plenum filled it with you because no faction would accept another. The Standing Committee is fractured. Three factions are already maneuvering. But you hold the seals of office, and for now, that is enough."

        "How do you wish to begin your tenure as General Secretary, representing \(factionName)?"
        """

        return Scenario(
            templateId: "introduction",
            category: .introduction,
            briefing: customizedBriefing,
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: introductionOptions(for: game),
            isFallback: true
        )
    }

    /// The introduction's options with the game's actual patron and rival in
    /// place of the template's Valesk and Sulvar (the briefing already names
    /// them from game state; the outcomes used to name someone else).
    private func introductionOptions(for game: Game) -> [ScenarioOption] {
        func surname(_ character: GameCharacter?) -> String? {
            character?.name.split(separator: " ").last.map(String.init)
        }
        let patron = surname(game.patron)
        let rival = surname(game.primaryRival)
        return introductionScenario.options.map { option in
            var option = option
            for keyPath in [\ScenarioOption.shortDescription, \ScenarioOption.immediateOutcome] {
                var text = option[keyPath: keyPath]
                if let patron { text = text.replacingOccurrences(of: "Valesk", with: patron) }
                if let rival { text = text.replacingOccurrences(of: "Sulvar", with: rival) }
                option[keyPath: keyPath] = text
            }
            return option
        }
    }

    /// Weighted category selection that avoids obvious patterns
    /// Now includes pacing logic to force variety after consecutive decision events
    private func selectCategory(for game: Game, rng: inout SeededRNG) -> ScenarioCategory {
        // Onboarding window: avoid high-chaos categories while the player is still learning.
        if game.turnNumber <= onboardingTurns {
            return selectOnboardingCategory(for: game, rng: &rng)
        }

        // Check if we should force a non-decision event for pacing
        // Use the game's persisted counter
        if game.consecutiveDecisionEvents >= maxConsecutiveDecisions {
            // Force a breather - pick from non-decision categories
            return selectNonDecisionCategory(rng: &rng)
        }

        // Check for random newspaper chance (but not back-to-back)
        // Use the game's persisted last newspaper turn
        if game.turnNumber > game.lastNewspaperTurn + 1 {
            let newspaperChance = calculateNewspaperChance(for: game)
            if Double.random(in: 0...1, using: &rng) < newspaperChance {
                return .newspaper
            }
        }

        // Convert persisted categories to enum
        let recentCategories = game.recentScenarioCategories.compactMap {
            ScenarioCategory(rawValue: $0)
        }

        // Build weights, reducing weight for recently used categories
        var weights: [ScenarioCategory: Int] = [:]

        for category in ScenarioCategory.allCases {
            var weight = category.selectionWeight

            // Skip categories with 0 weight (introduction, newspaper handled separately)
            guard weight > 0 else { continue }

            // Heavier penalty for recent usage - 20 points per occurrence
            let recentCount = recentCategories.filter { $0 == category }.count
            weight = max(3, weight - (recentCount * 20))

            // Extra penalty if this was the most recent category (avoid back-to-back)
            if recentCategories.last == category {
                weight = max(3, weight - 15)
            }

            // Slight penalty for crisis if we've had any crisis in recent history
            // This reduces the "always urgent" feel
            if category == .crisis && recentCategories.contains(.crisis) {
                weight = max(3, weight - 10)
            }

            weights[category] = weight
        }

        // Weighted random selection
        let totalWeight = weights.values.reduce(0, +)
        guard totalWeight > 0 else { return .routine }

        var random = Int.random(in: 0..<totalWeight, using: &rng)

        for category in ScenarioCategory.allCases {
            guard let weight = weights[category] else { continue }
            random -= weight
            if random < 0 {
                return category
            }
        }

        return .routine // Fallback
    }

    /// Curated category selection for the first few turns.
    /// As General Secretary, early turns introduce crisis, governance, and intrigue.
    private func selectOnboardingCategory(for game: Game, rng: inout SeededRNG) -> ScenarioCategory {
        if game.turnNumber == 2 {
            return .crisis  // Turn 2: A border crisis or intelligence briefing — teaches desk/document mechanics
        }
        if game.turnNumber == 3 {
            return .routine  // Turn 3: Standing Committee demands a meeting — introduces factional politics
        }
        if game.turnNumber == 4 {
            return .character  // Turn 4: A rival makes a move — introduces intrigue/threat
        }

        let onboardingCategories: [(ScenarioCategory, Int)] = [
            (.crisis, 30),
            (.routine, 30),
            (.character, 25),
            (.opportunity, 15)
        ]

        let totalWeight = onboardingCategories.reduce(0) { $0 + $1.1 }
        var random = Int.random(in: 0..<totalWeight, using: &rng)

        for (category, weight) in onboardingCategories {
            random -= weight
            if random < 0 {
                return category
            }
        }

        return .routine
    }

    /// Select from non-decision categories to break up decision fatigue
    private func selectNonDecisionCategory(rng: inout SeededRNG) -> ScenarioCategory {
        let nonDecisionCategories: [(ScenarioCategory, Int)] = [
            (.routineDay, 40),
            (.characterMoment, 30),
            (.tensionBuilder, 30)
        ]

        let totalWeight = nonDecisionCategories.reduce(0) { $0 + $1.1 }
        var random = Int.random(in: 0..<totalWeight, using: &rng)

        for (category, weight) in nonDecisionCategories {
            random -= weight
            if random < 0 {
                return category
            }
        }

        return .routineDay
    }

    /// Calculate newspaper appearance chance based on game state
    private func calculateNewspaperChance(for game: Game) -> Double {
        var chance = baseNewspaperChance

        // Increase chance after major events (check recent events for deaths, purges)
        let recentMajorEvents = game.events.filter {
            $0.turnNumber >= game.turnNumber - 2 &&
            ($0.eventType == "death" || $0.eventType == "purge" || $0.importance >= 8)
        }

        if !recentMajorEvents.isEmpty {
            chance += 0.30 // Significant boost after major events
        }

        // Increase slightly if it's been a while since last newspaper
        let turnsSinceNewspaper = game.turnNumber - game.lastNewspaperTurn
        if turnsSinceNewspaper > 5 {
            chance += 0.15
        }

        return min(chance, 0.60) // Cap at 60%
    }

    private func markAsUsed(_ templateId: String, category: ScenarioCategory, turnNumber: Int, game: Game? = nil) {
        recentlyUsedIds.append(templateId)
        if recentlyUsedIds.count > maxRecentHistory {
            recentlyUsedIds.removeFirst()
        }

        // Update persisted game state if available
        if let game = game {
            // Track recent categories
            game.recentScenarioCategories.append(category.rawValue)
            if game.recentScenarioCategories.count > maxCategoryHistory {
                game.recentScenarioCategories.removeFirst()
            }

            // Track consecutive decision events for pacing
            if category.requiresDecision {
                game.consecutiveDecisionEvents += 1
            } else {
                game.consecutiveDecisionEvents = 0 // Reset counter after non-decision event
            }

            // Track newspaper appearances
            if category == .newspaper {
                game.lastNewspaperTurn = turnNumber
            }
        }
    }

    private func calculateRelevanceScore(scenario: Scenario, game: Game, rng: inout SeededRNG) -> Int {
        var score = 10 // Base score

        // Reduced relevance bonuses to prevent crisis domination
        // Previously these were 15-20, now they're 8-12
        switch scenario.templateId {
        // Crisis scenarios - appear when things are bad (but with moderated bonuses)
        case "food_shortage":
            if game.foodSupply < 40 { score += 12 }
            if game.popularSupport < 40 { score += 5 }

        case "military_funding":
            if game.militaryLoyalty < 50 { score += 12 }
            if game.treasury < 40 { score += 5 }

        case "foreign_incident":
            if game.internationalStanding < 50 { score += 10 }
            if game.militaryLoyalty > 60 { score += 5 }

        case "party_faction":
            if game.eliteLoyalty < 50 { score += 12 }
            if game.standing > 40 { score += 5 }

        case "university_protests":
            if game.popularSupport < 50 { score += 10 }
            if game.eliteLoyalty < 50 { score += 8 }

        // Routine scenarios - boost these to compete with crisis
        // These should appear even when times are tough (the state still functions)
        case "budget_allocation":
            score += 8  // Base boost for routine scenarios
            if game.treasury > 40 { score += 10 }
            if game.stability > 50 { score += 5 }

        case "cultural_exhibition":
            score += 8
            if game.internationalStanding > 40 { score += 8 }
            if game.popularSupport > 40 { score += 5 }

        case "regional_appointment":
            score += 10  // Appointments always happen
            if game.standing > 30 { score += 8 }

        case "protocol_violation":
            score += 8
            if game.eliteLoyalty < 60 { score += 8 }

        // Opportunity scenarios - these should appear regularly
        case "foreign_delegation":
            score += 10
            if game.internationalStanding > 50 { score += 10 }
            if game.standing > 40 { score += 5 }

        case "patron_project":
            score += 10
            if game.patronFavor > 40 { score += 10 }
            if game.standing < 60 { score += 5 }

        case "rival_stumble":
            score += 8
            if game.rivalThreat > 30 { score += 12 }
            if game.network > 40 { score += 5 }

        case "committee_vacancy":
            score += 10
            if game.standing > 30 { score += 8 }
            if game.eliteLoyalty > 50 { score += 5 }

        // Character scenarios - these should appear regularly for immersion
        case "patron_test":
            score += 12  // Character moments are important for immersion
            if game.patronFavor < 60 { score += 8 }

        case "rival_approach":
            score += 12
            if game.rivalThreat > 20 { score += 10 }

        case "old_friend":
            score += 10
            if game.network > 30 { score += 8 }

        case "subordinate_problem":
            score += 10
            if game.standing > 30 { score += 8 }

        default:
            break
        }

        // Add randomness to prevent predictability
        score += Int.random(in: 0...15, using: &rng)

        return score
    }

    // MARK: - All Scenarios

    private var allScenarios: [Scenario] {
        crisisScenarios + routineScenarios + opportunityScenarios + characterScenarios
    }

    /// Every local fallback scenario, for the content scrub tests.
    var fallbackScenarios: [Scenario] { allScenarios }

    // MARK: - Crisis Scenarios (Urgent problems)

    private let crisisScenarios: [Scenario] = [
        // 1. University Protests
        Scenario(
            templateId: "university_protests",
            category: .crisis,
            briefing: "\"Comrade, we have a situation. Students at the State University have organized an unauthorized gathering. They claim to be 'discussing philosophy,' but our informants report subversive literature is being circulated. Already the rector is demanding we act before Concord journalists notice.\"",
            presenterName: "Chairman Valesk",
            presenterTitle: "Head of State Security",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .repress,
                    shortDescription: "Support Valesk's crackdown. Authorize arrests of the ringleaders.",
                    immediateOutcome: "Security forces move in at 3 AM. By morning, fourteen students are in custody, and the dormitories are silent.\n\nDirector Valesk catches your eye across the briefing room table. A slight nod. You've proven yourself reliable.\n\nBut in the lecture halls, the remaining students sit in terrified silence. The images of their classmates being dragged away will inspire some, and silence others.",
                    statEffects: ["stability": 15, "popularSupport": -20],
                    personalEffects: ["patronFavor": 5],
                    followUpHook: "The students remember...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .reform,
                    shortDescription: "Propose allowing supervised discussion groups. Channel the energy.",
                    immediateOutcome: "\"Young minds need guidance, not suppression,\" you announce to the assembled committee. A murmur ripples through the room.\n\nThe students return to their studies, now with official 'Revolutionary Doctrine Circles' to attend. The subversive literature quietly disappears.\n\nSome members of the Politburo take note of your pragmatism. Others mark you as dangerously soft.",
                    statEffects: ["popularSupport": 10, "eliteLoyalty": -10],
                    personalEffects: ["standing": 8],
                    followUpHook: "Some in the Politburo notice your pragmatism.",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .deflect,
                    shortDescription: "Quietly suggest the rector allowed this to fester...",
                    immediateOutcome: "After the meeting, you linger near the General Secretary. \"A troubling situation, Comrade. One wonders how the rector allowed such activities under their own roof...\"\n\nThe old man's eyes narrow. The General Secretary says nothing, but you can see the calculation behind them.\n\nThe rector will be reassigned within the month. But the students' grievances remain unaddressed.",
                    statEffects: [:],
                    personalEffects: ["network": 5, "reputationCunning": 10],
                    followUpHook: "The new rector owes you a favor.",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 2. Food Shortage Crisis
        Scenario(
            templateId: "food_shortage",
            category: .crisis,
            briefing: "\"The harvest reports are in, Comrade. They are... not encouraging.\" Director Marrane adjusts their glasses nervously. \"The agri-conglomerates in the eastern provinces have fallen forty percent short of projections. The cities have perhaps three weeks of grain reserves remaining.\"",
            presenterName: "Director Marrane",
            presenterTitle: "Agricultural Planning",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .repress,
                    shortDescription: "Implement emergency requisitions from the countryside.",
                    immediateOutcome: "The requisition teams fan out across the provinces. Granaries that farmers had hidden for their own families are discovered and seized.\n\nThe cities will eat this winter. The countryside will not forget.\n\nReports filter back of villages where not a single sack of grain remains. But the party newspapers print photographs of smiling workers receiving their bread rations.",
                    statEffects: ["foodSupply": 15, "popularSupport": -25, "stability": -10],
                    personalEffects: ["reputationRuthless": 10],
                    followUpHook: "The countryside remembers the hunger...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .negotiate,
                    shortDescription: "Request emergency grain imports from allied nations.",
                    immediateOutcome: "Your request travels through diplomatic channels. The fraternal socialist republics agree to help—at a price.\n\nShips laden with grain arrive in the harbors. The treasury takes a significant hit, but the bread lines remain manageable.\n\nIn foreign capitals, they note that the People's Republic cannot feed itself.",
                    statEffects: ["foodSupply": 20, "treasury": -20, "internationalStanding": -10],
                    personalEffects: ["standing": 5],
                    followUpHook: "The debt will need to be repaid...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .deflect,
                    shortDescription: "Blame saboteurs and demand an investigation into Agricultural Planning.",
                    immediateOutcome: "\"Clearly, counter-revolutionary elements have infiltrated our agricultural apparatus,\" you declare. Director Marrane goes pale.\n\nThe investigation begins. Several mid-level officials are arrested. The food shortage continues, but now everyone is too afraid to report accurate numbers.\n\nMarrane is quietly reassigned. Marrane's replacement knows better than to bring bad news.",
                    statEffects: ["stability": 5, "foodSupply": -5],
                    personalEffects: ["reputationCunning": 8, "network": 5],
                    followUpHook: "The true harvest numbers remain hidden...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 3. Military Funding Dispute
        Scenario(
            templateId: "military_funding",
            category: .crisis,
            briefing: "General Andresk stands at attention, chest heavy with medals. \"The Maritime Union has deployed new missiles in the Lakelands. Our current defense budget is insufficient to respond. I am requesting a forty percent increase in military allocations.\"",
            presenterName: "General Andresk",
            presenterTitle: "Defense Minister",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .appease,
                    shortDescription: "Grant the full military budget increase.",
                    immediateOutcome: "The Marshal's stern face softens almost imperceptibly. \"The Motherland will not forget this, Comrade.\"\n\nNew tanks roll off the assembly lines. Soldiers receive better equipment. The generals toast to your wisdom.\n\nBut the funds must come from somewhere. Factory modernization is delayed. Hospital supplies run short. The people tighten their belts.",
                    statEffects: ["militaryLoyalty": 20, "treasury": -25, "industrialOutput": -10],
                    personalEffects: ["standing": 5],
                    followUpHook: "The military remembers its friends...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .negotiate,
                    shortDescription: "Approve a modest increase, but demand efficiency reforms.",
                    immediateOutcome: "\"Twenty percent, Marshal. And I expect a full audit of current expenditures.\"\n\nAndresk's jaw tightens, but the Marshal nods. The military gets some of what it wants. The treasury survives.\n\nIn the barracks, officers grumble about civilian interference. But they cannot argue with the logic.",
                    statEffects: ["militaryLoyalty": 5, "treasury": -10],
                    personalEffects: ["standing": 3, "reputationCompetent": 8],
                    followUpHook: "The military reform commission begins its work...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .attack,
                    shortDescription: "Deny the request and question the military's spending priorities.",
                    immediateOutcome: "\"Perhaps, Marshal, if your generals spent less on their country houses and more on their soldiers, we would not be having this conversation.\"\n\nThe room goes silent. Andresk's face turns to stone.\n\nYou have made a powerful enemy today. But among the civilian ministers, there are nods of approval. Someone finally said it.",
                    statEffects: ["militaryLoyalty": -20, "treasury": 10, "eliteLoyalty": 5],
                    personalEffects: ["rivalThreat": 15, "reputationRuthless": 5],
                    followUpHook: "The Marshal has a long memory...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 4. Foreign Diplomatic Incident
        Scenario(
            templateId: "foreign_incident",
            category: .crisis,
            briefing: "\"Our embassy in the Concord capital was raided last night. Three of our diplomats have been expelled for 'espionage activities.'\" Foreign Secretary Nedane pauses. \"They were, of course, doing exactly what they were accused of. But we cannot let this stand.\"",
            presenterName: "Secretary Nedane",
            presenterTitle: "Foreign Affairs",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .attack,
                    shortDescription: "Expel their diplomats in retaliation and close their cultural center.",
                    immediateOutcome: "Within hours, Concord diplomats are escorted to the airport. Their cultural center is padlocked. State media broadcasts footage of the expulsions.\n\nThe people cheer the strong response. The international community condemns it.\n\nBehind closed doors, back-channel communications go silent. The next crisis will be harder to manage.",
                    statEffects: ["internationalStanding": -20, "popularSupport": 10, "stability": 5],
                    personalEffects: ["standing": 5],
                    followUpHook: "Relations enter a deep freeze...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .negotiate,
                    shortDescription: "Issue a formal protest but maintain diplomatic relations.",
                    immediateOutcome: "The protest is lodged. The ambassador delivers a stern speech. Life continues.\n\nNedane nods approvingly. \"Sometimes the strongest move is restraint, Comrade.\"\n\nThe hardliners mutter about weakness. But the trade agreements remain intact, and the back channels stay open.",
                    statEffects: ["internationalStanding": 5],
                    personalEffects: ["reputationCompetent": 5, "standing": -3],
                    followUpHook: "Quiet negotiations continue...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .deflect,
                    shortDescription: "Use this as justification to increase internal security measures.",
                    immediateOutcome: "\"This incident proves that foreign agents are everywhere,\" you announce. \"We must be more vigilant.\"\n\nNew security protocols are implemented. Travel restrictions tighten. Valesk's department receives expanded powers.\n\nThe foreign incident is forgotten. The new surveillance apparatus is not.",
                    statEffects: ["stability": 10, "popularSupport": -10],
                    personalEffects: ["patronFavor": 8, "network": 5],
                    followUpHook: "The security apparatus grows...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 5. Party Faction Struggle
        Scenario(
            templateId: "party_faction",
            category: .crisis,
            briefing: "\"There is talk of a resolution at the next Party Congress.\" Comrade Petresk speaks quietly, glancing at the door. \"The reformists want to rehabilitate certain... former comrades. The conservatives are furious. The General Secretary has not indicated which way to move.\"",
            presenterName: "Comrade Petresk",
            presenterTitle: "Secretary of Ideology",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .reform,
                    shortDescription: "Support the rehabilitation. It's time to address past mistakes.",
                    immediateOutcome: "Your speech at the Congress is measured but clear. \"We honor the party by acknowledging where it has erred.\"\n\nThe reformists embrace you as one of their own. The conservatives mark you as a dangerous revisionist.\n\nFamilies of the rehabilitated send grateful letters. In certain offices, your photograph is quietly removed from the wall.",
                    statEffects: ["eliteLoyalty": -10, "popularSupport": 15],
                    personalEffects: ["standing": 10, "patronFavor": -10],
                    followUpHook: "The conservatives plot their response...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .delay,
                    shortDescription: "Argue that the timing is wrong—propose a committee to study the matter.",
                    immediateOutcome: "\"This matter requires careful consideration,\" you declare. \"I propose a special committee to review each case individually.\"\n\nBoth sides are frustrated. Neither is satisfied. But neither can accuse you of opposing them.\n\nThe committee will deliberate for months. By then, the political winds may have shifted.",
                    statEffects: ["eliteLoyalty": 5],
                    personalEffects: ["standing": 3, "reputationCunning": 5],
                    followUpHook: "The committee begins its endless deliberations...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .repress,
                    shortDescription: "Oppose rehabilitation. The party's past decisions must not be questioned.",
                    immediateOutcome: "\"To rehabilitate these individuals is to condemn the party itself,\" you declare. \"I will not stand for it.\"\n\nThe conservatives rally to your banner. The reformists retreat, for now.\n\nPetresk looks at you with something like disappointment. But in the halls of power, the old guard nods approvingly.",
                    statEffects: ["eliteLoyalty": 15, "popularSupport": -10],
                    personalEffects: ["patronFavor": 10, "reputationLoyal": 10],
                    followUpHook: "The reformists bide their time...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        )
    ]

    // MARK: - Routine Scenarios (Normal governance)

    private let routineScenarios: [Scenario] = [
        // 1. Budget Allocation
        Scenario(
            templateId: "budget_allocation",
            category: .routine,
            briefing: "\"The quarterly budget review, Comrade.\" Deputy Treasurer Orvane spreads papers across the table. \"We have modest surplus funds to allocate. The ministries have submitted their requests, but we cannot fund everything.\"",
            presenterName: "Deputy Orvane",
            presenterTitle: "State Treasury",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .appease,
                    shortDescription: "Prioritize military equipment upgrades.",
                    immediateOutcome: "The generals receive their new equipment. General Andresk personally thanks you at the next Politburo meeting.\n\n\"Sound investment in our defense capabilities,\" the General announces. The other ministers note your priorities.",
                    statEffects: ["militaryLoyalty": 10, "treasury": -10],
                    personalEffects: ["standing": 3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .reform,
                    shortDescription: "Invest in consumer goods production.",
                    immediateOutcome: "New production lines begin turning out radios, refrigerators, and textiles. The waiting lists at state stores grow shorter.\n\nWorkers smile a little more. The ideologues grumble about 'consumerism.' But empty shelves breed more discontent than any sermon.",
                    statEffects: ["popularSupport": 10, "industrialOutput": 5, "treasury": -10],
                    personalEffects: ["reputationCompetent": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .delay,
                    shortDescription: "Hold the funds in reserve for emergencies.",
                    immediateOutcome: "\"Prudent management,\" Orvane nods. The surplus remains untouched.\n\nNo one is particularly happy. No one is particularly upset. The treasury grows slightly larger, and you've made no enemies today.",
                    statEffects: ["treasury": 5],
                    personalEffects: ["reputationCompetent": 3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 2. Cultural Exhibition
        Scenario(
            templateId: "cultural_exhibition",
            category: .routine,
            briefing: "\"The Lakeland have proposed a cultural exchange exhibition,\" announces Secretary Sulvar. \"Socialist realism displayed in Lindvaar, Lakeland art here. It would be the first such exchange in years. The Foreign Ministry supports it, but the ideological implications concern some.\"",
            presenterName: "Secretary Sulvar",
            presenterTitle: "Culture and Propaganda",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .reform,
                    shortDescription: "Approve the exchange. Cultural opening shows confidence.",
                    immediateOutcome: "The exhibition opens to great fanfare. Concord journalists photograph citizens studying Impressionist paintings.\n\nSome party members whisper about 'decadent influences.' But the international press coverage is overwhelmingly positive.\n\n\"A new chapter in cultural relations,\" the Lakeland ambassador declares.",
                    statEffects: ["internationalStanding": 10, "eliteLoyalty": -5],
                    personalEffects: ["standing": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .negotiate,
                    shortDescription: "Accept, but curate the Concord art carefully.",
                    immediateOutcome: "The exhibition proceeds, but only 'acceptable' Concord works are displayed. Landscapes and still lifes. Nothing too abstract or provocative.\n\nThe Lakeland are mildly disappointed. The conservatives are mildly reassured. The cultural event becomes thoroughly unremarkable.",
                    statEffects: ["internationalStanding": 5],
                    personalEffects: ["reputationCompetent": 3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .repress,
                    shortDescription: "Decline. Socialist art needs no Concord validation.",
                    immediateOutcome: "\"Our artists serve the people, not the bourgeois salons of Lindvaar,\" you declare.\n\nThe conservatives applaud. The opportunity for cultural diplomacy passes.\n\nSulvar hides their disappointment. In Concord capitals, they note the rejection.",
                    statEffects: ["internationalStanding": -5, "eliteLoyalty": 5],
                    personalEffects: ["reputationLoyal": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 3. Regional Appointment
        Scenario(
            templateId: "regional_appointment",
            category: .routine,
            briefing: "\"The governor of the Eastern Province has requested retirement due to health reasons.\" Comrade Nelsar reviews the dossiers. \"We have two candidates. Comrade Brennane is experienced but old guard. Comrade Barnes is younger, more dynamic, but less connected.\"",
            presenterName: "Comrade Nelsar",
            presenterTitle: "Personnel Department",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .appease,
                    shortDescription: "Recommend Brennane. Experience matters.",
                    immediateOutcome: "Brennane assumes the position. The old guard approves—one of their own elevated.\n\nThe province continues much as before. Stability maintained, if not progress.\n\nBrennane will remember who recommended them.",
                    statEffects: ["eliteLoyalty": 5, "stability": 5],
                    personalEffects: ["network": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .reform,
                    shortDescription: "Recommend Barnes. Fresh leadership is needed.",
                    immediateOutcome: "Barnes's appointment surprises many. The new governor immediately begins implementing new agricultural techniques.\n\nThe old guard mutters about 'inexperience.' The younger officials see a sign of opportunity.\n\nBarnes will remember who gave them this chance.",
                    statEffects: ["eliteLoyalty": -5, "industrialOutput": 5],
                    personalEffects: ["standing": 5, "network": 3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .deflect,
                    shortDescription: "Suggest a third candidate—someone neutral.",
                    immediateOutcome: "\"Perhaps we should consider expanding the search,\" you suggest. A compromise candidate is found.\n\nNeither faction is pleased, but neither is offended. The province receives competent if uninspired leadership.\n\nYou've avoided making any commitments.",
                    statEffects: [:],
                    personalEffects: ["reputationCunning": 3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 4. Protocol Violation
        Scenario(
            templateId: "protocol_violation",
            category: .routine,
            briefing: "\"An awkward matter, Comrade.\" Secretary Irveth looks uncomfortable. \"At the state dinner last week, Ambassador Fostane's remarks about Concord agricultural practices were... enthusiastic. Too enthusiastic. Some have complained. It's technically a protocol violation.\"",
            presenterName: "Secretary Irveth",
            presenterTitle: "Protocol Office",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .repress,
                    shortDescription: "Fostane must face consequences. Standards must be maintained.",
                    immediateOutcome: "Fostane is quietly recalled from the post. The Ambassador's career, which spanned decades, ends not with a bang but with a memo.\n\nThe diplomatic corps takes note. Future dinner conversations become more carefully scripted.\n\nFostane's friends remember your role in the downfall.",
                    statEffects: ["stability": 5],
                    personalEffects: ["network": -5, "reputationRuthless": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .deflect,
                    shortDescription: "A private warning should suffice. No need for formal action.",
                    immediateOutcome: "Fostane receives a quiet reprimand. The Ambassador is more careful at the next dinner.\n\nThe complainers are not entirely satisfied, but the matter fades. Fostane remains in post.\n\nThe Ambassador catches your eye at the next reception. A small nod of gratitude.",
                    statEffects: [:],
                    personalEffects: ["network": 3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .attack,
                    shortDescription: "Who complained? Perhaps they should be investigated.",
                    immediateOutcome: "\"Before we discuss Fostane, perhaps we should examine why certain comrades are so eager to report their colleagues.\"\n\nIrveth blinks. The complaint mysteriously vanishes. So does the complainant's next promotion.\n\nWord spreads: bringing matters to your attention can be dangerous.",
                    statEffects: ["stability": -5],
                    personalEffects: ["reputationCunning": 5, "reputationRuthless": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        )
    ]

    // MARK: - Opportunity Scenarios (Chances for advancement)

    private let opportunityScenarios: [Scenario] = [
        // 1. Foreign Delegation
        Scenario(
            templateId: "foreign_delegation",
            category: .opportunity,
            briefing: "\"A delegation from the Non-Aligned Movement will visit next month.\" Foreign Secretary Nedane looks thoughtful. \"They are considering closer ties. Someone must lead the welcoming committee. It's a visible role—success or failure will be noticed.\"",
            presenterName: "Secretary Nedane",
            presenterTitle: "Foreign Affairs",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .negotiate,
                    shortDescription: "Volunteer to lead the delegation. This is an opportunity.",
                    immediateOutcome: "You spend weeks preparing. The delegation arrives, and everything proceeds smoothly. Trade agreements are discussed. Photographs are taken.\n\nThe General Secretary mentions your name favorably at the Politburo. \"Comrade handled the visitors well.\"\n\nNedane notes your ambition. So do others.",
                    statEffects: ["internationalStanding": 10],
                    personalEffects: ["standing": 10, "rivalThreat": 5],
                    followUpHook: "Your visibility has increased...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .delay,
                    shortDescription: "Suggest a colleague better suited for the role.",
                    immediateOutcome: "Deputy Valesk's nephew gets the assignment. The delegation proceeds adequately.\n\nYou've avoided risk. Valesk appreciates your deference. Some wonder why you passed on the opportunity.\n\n\"Not ambitious enough,\" someone whispers. \"Or too clever by half.\"",
                    statEffects: ["internationalStanding": 5],
                    personalEffects: ["patronFavor": 5, "standing": -3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .deflect,
                    shortDescription: "Propose a joint committee—share the risk and the glory.",
                    immediateOutcome: "A committee is formed. Responsibilities are distributed. When the delegation arrives, several officials share the spotlight.\n\nThe event succeeds, though no one receives particular credit. You've avoided risk while remaining involved.\n\nNedane notes your political instincts.",
                    statEffects: ["internationalStanding": 5],
                    personalEffects: ["reputationCunning": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 2. Patron's Project
        Scenario(
            templateId: "patron_project",
            category: .opportunity,
            briefing: "Chairman Valesk summons you privately. \"The General Secretary wants a new sports complex built for the Youth Games. It's been mentioned several times. I'm looking for someone to oversee the project. Successfully, of course.\"",
            presenterName: "Chairman Valesk",
            presenterTitle: "Head of State Security",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .appease,
                    shortDescription: "Accept enthusiastically. This is the General Secretary's pet project.",
                    immediateOutcome: "The sports complex becomes your responsibility. Months of construction oversight follow. You push contractors, redirect materials, pull strings.\n\nThe complex opens on time. The General Secretary smiles at the ribbon cutting.\n\n\"Well done,\" Valesk says afterward. \"The old man is pleased.\"",
                    statEffects: ["treasury": -10],
                    personalEffects: ["patronFavor": 15, "standing": 8],
                    followUpHook: "The General Secretary remembers those who deliver...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .negotiate,
                    shortDescription: "Accept, but request adequate resources and authority.",
                    immediateOutcome: "\"I'll need real authority over contractors and materials allocation,\" you tell Valesk.\n\nValesk nods. \"Reasonable. I'll arrange it.\"\n\nThe project proceeds with fewer obstacles. The complex opens successfully, though some resent your expanded powers.",
                    statEffects: ["treasury": -5],
                    personalEffects: ["patronFavor": 10, "standing": 5, "rivalThreat": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .delay,
                    shortDescription: "Hesitate. This project has many ways to fail.",
                    immediateOutcome: "\"I'm not certain I'm the right choice, Comrade Minister.\"\n\nValesk's expression flickers. \"I see. I'll find someone else.\"\n\nThe project goes to another. When construction delays occur, you're glad you declined. But Valesk remembers your hesitation.",
                    statEffects: [:],
                    personalEffects: ["patronFavor": -10, "reputationCompetent": -5],
                    followUpHook: "Valesk's disappointment lingers...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 3. Rival's Stumble
        Scenario(
            templateId: "rival_stumble",
            category: .opportunity,
            briefing: "Your aide Sasha speaks quietly. \"Comrade, I have news. Deputy Minister Gravane—the one who blocked your initiative last month—has made an error. The production figures from Gravane's department were falsified. I have documentation. What would you like me to do with it?\"",
            presenterName: "Sasha",
            presenterTitle: "Personal Aide",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .attack,
                    shortDescription: "Forward the evidence to the appropriate authorities.",
                    immediateOutcome: "The documentation reaches the Central Committee. An investigation follows. Gravane is removed from office within weeks.\n\nGravane's allies know who provided the evidence. But they are scattered now, leaderless.\n\nYou've made enemies. But you've also removed one.",
                    statEffects: ["stability": -5],
                    personalEffects: ["rivalThreat": -15, "reputationRuthless": 10, "network": -5],
                    followUpHook: "Gravane's allies remember...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .negotiate,
                    shortDescription: "Approach Gravane privately. The Deputy Minister now owes you.",
                    immediateOutcome: "You request a private meeting. The documents are displayed. Gravane goes pale.\n\n\"I think we can come to an understanding, Comrade.\"\n\nGravane nods slowly. A former enemy becomes a reluctant asset. The evidence remains in your safe.",
                    statEffects: [:],
                    personalEffects: ["network": 10, "reputationCunning": 10],
                    followUpHook: "Gravane is now in your debt...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .delay,
                    shortDescription: "Hold the information for now. Timing is everything.",
                    immediateOutcome: "\"Keep this safe, Sasha. We'll know when to use it.\"\n\nThe documentation goes into your private files. Gravane carries on, unaware of the sword hanging overhead.\n\nSomeday, the timing will be right.",
                    statEffects: [:],
                    personalEffects: ["reputationCunning": 5],
                    followUpHook: "The evidence waits in your files...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 4. Committee Vacancy
        Scenario(
            templateId: "committee_vacancy",
            category: .opportunity,
            briefing: "\"Comrade Evesk has passed away.\" Secretary Nelsar adjusts their papers. \"Evesk's seat on the Economic Planning Committee is now vacant. Several names are being considered. Your name has been mentioned.\"",
            presenterName: "Secretary Nelsar",
            presenterTitle: "Personnel Department",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .negotiate,
                    shortDescription: "Actively campaign for the position.",
                    immediateOutcome: "You make calls, arrange meetings, remind colleagues of past favors. The lobbying is transparent but effective.\n\nThe appointment is announced. You join the Economic Planning Committee.\n\nSome admire your ambition. Others note your eagerness. The position brings both influence and scrutiny.",
                    statEffects: ["industrialOutput": 5],
                    personalEffects: ["standing": 12, "rivalThreat": 8],
                    followUpHook: "Your new position draws attention...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .delay,
                    shortDescription: "Express interest quietly, but let others advocate for you.",
                    immediateOutcome: "You mention your interest to the right people, then step back. Allies speak on your behalf.\n\nThe appointment goes to another—but one who remembers your discretion. You're told you'll be considered for the next vacancy.\n\n\"Patience is a virtue,\" Nelsar observes.",
                    statEffects: [:],
                    personalEffects: ["standing": 3, "reputationCompetent": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .deflect,
                    shortDescription: "Recommend a colleague instead—build goodwill.",
                    immediateOutcome: "\"I'm not certain I'm ready, Comrade Nelsar. Perhaps Deputy Vaskar would serve better.\"\n\nVaskar receives the appointment and is publicly grateful. A future ally, perhaps.\n\nThe General Secretary's office notes your recommendation. Selflessness—or strategy?",
                    statEffects: [:],
                    personalEffects: ["network": 8, "standing": -3],
                    followUpHook: "Vaskar remembers your generosity...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        )
    ]

    // MARK: - Character Scenarios (NPC-driven events)

    private let characterScenarios: [Scenario] = [
        // 1. Patron's Test
        Scenario(
            templateId: "patron_test",
            category: .character,
            briefing: "Chairman Valesk invites you to the country house for the weekend. \"Just a few close colleagues,\" the Chairman says. \"Informal. We'll discuss... various matters.\" Valesk's eyes hold yours a moment longer than necessary. This is more than a social invitation.",
            presenterName: "Chairman Valesk",
            presenterTitle: "Head of State Security",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .appease,
                    shortDescription: "Accept immediately. A patron's invitation is a command.",
                    immediateOutcome: "The weekend at Valesk's country house is tense beneath the surface pleasantries. The Chairman probes your loyalties, your ambitions, your weaknesses.\n\nBy Sunday, you've passed some unspoken test. \"I think we understand each other now,\" Valesk says as you leave.\n\nYou are more deeply in the Chairman's orbit than before.",
                    statEffects: [:],
                    personalEffects: ["patronFavor": 15, "network": 5],
                    followUpHook: "Valesk's trust brings expectations...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .negotiate,
                    shortDescription: "Accept, but bring your spouse. Keep it social.",
                    immediateOutcome: "You arrive with your spouse, deflecting the invitation's more intimate implications.\n\nValesk's expression flickers—surprise, then something like respect. \"A family man,\" the Chairman says. \"Good.\"\n\nThe weekend remains social. You've kept distance without giving offense.",
                    statEffects: [:],
                    personalEffects: ["patronFavor": 5, "reputationCompetent": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .delay,
                    shortDescription: "Decline politely—previous commitments.",
                    immediateOutcome: "\"I regret I cannot attend, Comrade Minister. Family obligations.\"\n\nValesk's smile doesn't reach the eyes. \"Of course. Another time.\"\n\nBut there may not be another time. Some doors, once closed, stay closed.",
                    statEffects: [:],
                    personalEffects: ["patronFavor": -10, "standing": -5],
                    followUpHook: "Valesk's disappointment is noted...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 2. Rival's Approach
        Scenario(
            templateId: "rival_approach",
            category: .character,
            briefing: "You find Deputy Gravane waiting in your office. Gravane shouldn't be here. \"We need to talk,\" the Deputy says. \"Our... disagreements have been counterproductive. Perhaps we share more interests than you realize.\"",
            presenterName: "Deputy Gravane",
            presenterTitle: "Your Known Rival",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .negotiate,
                    shortDescription: "Hear Gravane out. Even enemies can be useful.",
                    immediateOutcome: "You listen. Gravane proposes a temporary alliance against a common threat—the rising influence of the reformists.\n\n\"We don't have to like each other,\" the Deputy says. \"Just recognize our mutual interests.\"\n\nAn uneasy truce begins. Trust remains scarce.",
                    statEffects: [:],
                    personalEffects: ["rivalThreat": -10, "reputationCunning": 5],
                    followUpHook: "The alliance with Gravane is fragile...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .attack,
                    shortDescription: "Reject Gravane coldly. The Deputy is desperate and dangerous.",
                    immediateOutcome: "\"Get out of my office, Gravane.\"\n\nGravane's face hardens. \"You'll regret this.\"\n\nPerhaps. But better a known enemy than a treacherous ally. Gravane leaves, desperation confirmed.",
                    statEffects: [:],
                    personalEffects: ["rivalThreat": 10, "reputationRuthless": 5],
                    followUpHook: "Gravane's enmity deepens...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .deflect,
                    shortDescription: "Seem interested, but commit to nothing.",
                    immediateOutcome: "You nod thoughtfully, ask questions, make vague agreements. Gravane leaves believing progress has been made.\n\nYou've learned the Deputy's concerns without revealing yours. The information may prove useful.\n\nBut Gravane will eventually realize they've been played.",
                    statEffects: [:],
                    personalEffects: ["reputationCunning": 10],
                    followUpHook: "Gravane will expect follow-through...",
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 3. Old Friend
        Scenario(
            templateId: "old_friend",
            category: .character,
            briefing: "A letter arrives from David, your old university friend, now assigned to a remote posting—clearly a punishment. \"I made enemies,\" David writes. \"I need someone to speak for me. You're the only one who might help.\"",
            presenterName: "David",
            presenterTitle: "Old University Friend",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .negotiate,
                    shortDescription: "Use your connections to help David. Friends matter.",
                    immediateOutcome: "You make calls, call in favors. Within months, David receives a better posting.\n\nAnother letter comes—grateful, almost tearful. \"I won't forget this.\"\n\nSome colleagues notice your efforts. \"Loyal to old friends,\" they say. Is that admiration or warning?",
                    statEffects: [:],
                    personalEffects: ["network": 8, "patronFavor": -5, "reputationLoyal": 10],
                    followUpHook: "David owes you a significant debt...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .delay,
                    shortDescription: "Promise to help, but move slowly. Be careful.",
                    immediateOutcome: "You write encouraging letters, make tentative inquiries. Nothing too obvious.\n\nMonths pass. David remains in the posting, but hope keeps your friend going. Eventually, a modest improvement comes.\n\n\"Better than nothing,\" David writes. There's disappointment beneath the gratitude.",
                    statEffects: [:],
                    personalEffects: ["network": 3, "reputationCunning": 3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .repress,
                    shortDescription: "Distance yourself. David made those enemies; you have yours.",
                    immediateOutcome: "You don't reply to the letter. David writes again, then again. Eventually, the letters stop.\n\nYears later, you hear David died in the remote posting. Natural causes, they say.\n\nYou've protected yourself. The price was an old friendship.",
                    statEffects: [:],
                    personalEffects: ["network": -5, "reputationRuthless": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        ),

        // 4. Subordinate's Problem
        Scenario(
            templateId: "subordinate_problem",
            category: .character,
            briefing: "Your secretary, Anya, pale-faced, asks to speak privately. \"Comrade, my brother has been arrested. They're calling it dissidence. It isn't—my brother only asked questions. I wouldn't ask, but...\" Anya trails off, terrified.",
            presenterName: "Anya",
            presenterTitle: "Personal Secretary",
            options: [
                ScenarioOption(
                    id: "A",
                    archetype: .negotiate,
                    shortDescription: "Look into it. A loyal secretary is worth protecting.",
                    immediateOutcome: "You make discreet inquiries. The brother's case is minor—wrong questions at the wrong time.\n\nA word in the right ear. The charges are reduced. Anya's brother is released with a warning.\n\nAnya's gratitude is boundless. Your secretary will never betray you now.",
                    statEffects: ["stability": -3],
                    personalEffects: ["network": 10, "patronFavor": -3],
                    followUpHook: "Anya's loyalty is absolute...",
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "B",
                    archetype: .delay,
                    shortDescription: "Express sympathy but explain you cannot interfere.",
                    immediateOutcome: "\"I understand, Anya. But these matters... I cannot be seen to interfere.\"\n\nAnya nods, eyes wet. \"I understand, Comrade.\"\n\nThe work continues, efficient as ever. But something has changed. Anya knows the limits of your protection.",
                    statEffects: [:],
                    personalEffects: ["network": -3],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                ),
                ScenarioOption(
                    id: "C",
                    archetype: .repress,
                    shortDescription: "Tell Anya to forget having a brother. These associations are dangerous.",
                    immediateOutcome: "\"Anya, you must understand. If your brother is under investigation, any connection threatens us both. You must distance yourself.\"\n\nAnya stares at you, something dying in those eyes. \"Yes, Comrade.\"\n\nThe work continues. But the efficiency now has a mechanical quality.",
                    statEffects: [:],
                    personalEffects: ["network": -5, "reputationRuthless": 5],
                    followUpHook: nil,
                    isLocked: false,
                    lockReason: nil
                )
            ],
            isFallback: true
        )
    ]

    // MARK: - Introduction Scenario (Turn 1 only)

    private let introductionScenario = Scenario(
        templateId: "introduction",
        category: .introduction,
        briefing: """
        The heavy oak doors of the General Secretary's office close behind you. The room is larger than you expected — mahogany desk, red curtains, a wall of secure lines connecting you to every ministry, every military district, every corner of the Republic.

        Your chief of staff, Sasha, sets a leather portfolio on the desk. "Comrade General Secretary. Your first morning briefing."

        "Chairman Valesk championed your candidacy on the Standing Committee. The Chairman expects loyalty — and controls State Security. Deputy Director Sulvar believes they should be sitting where you sit."

        Sasha opens the portfolio. "The Standing Committee is fractured. Three factions are maneuvering. But you hold the seals of office. How do you wish to begin?"
        """,
        presenterName: "Sasha",
        presenterTitle: "Chief of Staff",
        options: [
            ScenarioOption(
                id: "A",
                archetype: .appease,
                shortDescription: "Summon Chairman Valesk. Reward your champion on the Standing Committee.",
                immediateOutcome: """
                Valesk arrives promptly — the head of State Security does not keep the General Secretary waiting. The Chairman sits across from you, smoke curling from a cigarette.

                "You made the right choice, Comrade General Secretary. I didn't champion you out of sentiment. I championed you because you can be trusted to keep things... stable."

                Valesk briefs you on the state of play — which Standing Committee members are reliable, which are already meeting privately with Sulvar, where the military's true loyalties lie.

                "I am your shield," Valesk says, rising to leave. "Use me wisely."

                You now understand your patron's price: Valesk's continued power over the security apparatus.
                """,
                statEffects: [:],
                personalEffects: ["patronFavor": 10, "standing": 3],
                followUpHook: "Valesk expects to remain the most powerful man after you...",
                isLocked: false,
                lockReason: nil
            ),
            ScenarioOption(
                id: "B",
                archetype: .negotiate,
                shortDescription: "Review your predecessor's private files. Learn what they knew — and feared.",
                immediateOutcome: """
                The safe behind the portrait contains decades of secrets. Dossiers on every Standing Committee member. Financial records. Intelligence assessments. Personal correspondence that would destroy careers.

                Your predecessor knew everything about everyone, and still does, from the Central Advisory Council's villa across the river. The stroke spared that memory. Yet someone arranged the plenum that retired the old General Secretary "for reasons of health," and none of these files says who.

                A web of relationships emerges. Valesk's shadow network. Sulvar's foreign contacts. The Defense Minister's secret meetings with regional commanders.

                "Knowledge is the only true power in this building," Sasha observes. "Your predecessor understood that. It didn't save them."

                But now you know what they knew. And that changes everything.
                """,
                statEffects: [:],
                personalEffects: ["network": 8, "reputationCompetent": 5],
                followUpHook: "The old General Secretary still remembers every page of those files...",
                isLocked: false,
                lockReason: nil
            ),
            ScenarioOption(
                id: "C",
                archetype: .deflect,
                shortDescription: "Convene the Standing Committee. Let them speak first — observe the factions.",
                immediateOutcome: """
                The Standing Committee chamber falls silent as you enter. Seven faces study you — allies, rivals, and the undecided.

                You say little. You let them debate the agricultural quota revisions, the embassy staffing requests, the border patrol budget. You watch who allies with whom, who defers to Sulvar, who glances at Valesk for guidance.

                The old Marshal, Andresk, watches you watching them. A flicker of respect crosses the Marshal's weathered face.

                "The new General Secretary listens," someone murmurs afterward. Some find this reassuring. Others find it unsettling.

                You now know the factional map. The real work begins tomorrow.
                """,
                statEffects: [:],
                personalEffects: ["standing": 3, "reputationCunning": 5],
                followUpHook: "Your silence has been noted — and interpreted in many ways...",
                isLocked: false,
                lockReason: nil
            ),
            ScenarioOption(
                id: "D",
                archetype: .attack,
                shortDescription: "Issue your first directive. Show them the office has a new occupant.",
                immediateOutcome: """
                Before the Standing Committee can settle into routine, you announce a directive: an immediate review of all ministerial appointments made in the last six months of your predecessor's tenure.

                The room freezes. Sulvar's jaw tightens — several of those appointments were Sulvar's allies. Valesk leans back, surprised but intrigued.

                "Comrade General Secretary," Sulvar begins carefully, "surely the wisdom of continuity—"

                "The review will be completed within the month," you reply. "That is all."

                You have drawn a line. Everyone in this room now understands that the old arrangements are not guaranteed. Some will respect this. Others will begin plotting immediately.
                """,
                statEffects: ["stability": -5],
                personalEffects: ["standing": 10, "rivalThreat": 8],
                followUpHook: "Your first act as General Secretary sent a clear signal — for better or worse...",
                isLocked: false,
                lockReason: nil
            )
        ],
        isFallback: true
    )

    // MARK: - Routine Day Scenarios (No decisions, just atmosphere)

    private let routineDayScenarios: [Scenario] = [
        Scenario(
            templateId: "routine_morning_briefing",
            category: .routineDay,
            format: .narrative,
            briefing: "The morning briefing proceeds as usual. Ministers present their reports one by one — production figures, diplomatic cables, troop readiness assessments. They watch your face for reactions, calibrating their words to your mood.\n\nYou sign authorizations, ask a pointed question about grain reserves, and dismiss them by noon.",
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: [],
            narrativeConclusion: "By midday, you've reviewed seventeen reports, authorized four ministerial requests, and set the agenda for next week's Standing Committee session. The machinery of state grinds forward under your signature. Tedium means stability, and stability means survival.",
            isFallback: true
        ),
        Scenario(
            templateId: "routine_paperwork",
            category: .routineDay,
            format: .narrative,
            briefing: "Your desk is covered with papers requiring the General Secretary's signature. Agricultural quotas. Military procurement authorizations. Ambassadorial credentials. Each one a small act of state power.\n\nSasha brings tea. Outside, guards patrol the courtyard below. The radiator clicks and hums.",
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: [],
            narrativeConclusion: "Hours pass in methodical work. No crises today. No betrayals to navigate. Just the quiet weight of decisions that affect millions. Tomorrow may bring storms — but today is for governance.",
            isFallback: true
        ),
        Scenario(
            templateId: "routine_committee_meeting",
            category: .routineDay,
            format: .narrative,
            briefing: "You preside over the Committee on Agricultural Development for its monthly review. The ministers report their figures, eyes downcast. No one wants to be the bearer of bad numbers to the General Secretary.\n\nThe data is unremarkable. You let them sweat anyway.",
            presenterName: "Committee Chairman",
            presenterTitle: "Agricultural Development",
            options: [],
            narrativeConclusion: "The meeting ends when you decide it ends. Nothing dramatic was accomplished, but your presence reminded every minister in the room who holds the authority. These gatherings exist to demonstrate that you are watching. You return to your office.",
            isFallback: true
        ),
        Scenario(
            templateId: "routine_quiet_lunch",
            category: .routineDay,
            format: .narrative,
            briefing: "The General Secretary's private dining room is silent today. You eat alone — borscht, black bread, strong tea. Through the window, guards and officials move through the courtyard.\n\nFor once, no one has requested an audience. The secure lines are quiet.",
            presenterName: "",
            presenterTitle: nil,
            options: [],
            narrativeConclusion: "You finish your meal in rare solitude. At this level, being left alone is either a luxury or a warning. Today, you choose to believe it is a luxury. Tomorrow, the factions will resume their maneuvering, the ministers their petitions, the generals their demands. But this hour belongs to you.",
            isFallback: true
        ),
        Scenario(
            templateId: "routine_reviewing_files",
            category: .routineDay,
            format: .narrative,
            briefing: "Sasha has organized this week's intelligence summaries — the ones marked for the General Secretary's eyes only. Troop movements on the northern border. A foreign ambassador's private remarks at a reception. An intercepted cable between two Standing Committee members.",
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: [],
            narrativeConclusion: "The reports reveal little you didn't already suspect. But reading them is the ritual of power — knowing what others think you don't know. The intercepted cable between Standing Committee members is filed away for future use. In this office, even routine intelligence is a weapon waiting to be deployed.",
            isFallback: true
        ),
        Scenario(
            templateId: "routine_waiting",
            category: .routineDay,
            format: .narrative,
            briefing: "Your schedule shows three meetings this afternoon. The Defense Minister wants additional budget allocation. The Foreign Minister has concerns about the Zimograd ambassador's latest demands. A regional governor requests a private audience.\n\nYou make them wait. All three sit in your anteroom, studying their papers, avoiding each other's eyes.",
            presenterName: "",
            presenterTitle: nil,
            options: [],
            narrativeConclusion: "Eventually, you see the Defense Minister first — sending a signal about priorities. The Foreign Minister is next, and briefer than expected. The regional governor is told the General Secretary is tired; the meeting will be rescheduled. The governor returns to the province with questions unanswered. Being made to wait is its own kind of message.",
            isFallback: true
        )
    ]

    // MARK: - Character Moment Scenarios (Brief NPC interactions, no decisions)

    private let characterMomentScenarios: [Scenario] = [
        Scenario(
            templateId: "moment_corridor_encounter",
            category: .characterMoment,
            format: .interlude,
            briefing: "Sulvar steps aside in the corridor to let you pass. The deference is correct — perfectly timed, perfectly calibrated.\n\n\"Comrade General Secretary,\" the Deputy says, with a smile that doesn't reach the eyes.\n\nYou nod and continue walking. Your security detail falls into step behind you. But you can feel Sulvar watching.",
            presenterName: "Deputy Sulvar",
            presenterTitle: "Your Chief Rival",
            options: [],
            narrativeConclusion: "A moment passes. The encounter means nothing — or everything. Sulvar was once favored for this office. Every greeting is a reminder that Sulvar feels robbed. You file it away and move on.",
            isFallback: true
        ),
        Scenario(
            templateId: "moment_patron_nod",
            category: .characterMoment,
            format: .interlude,
            briefing: "Chairman Valesk lingers after the Standing Committee session. The others file out, but Valesk takes their time gathering papers, clearly waiting for a private word.\n\nThe Chairman catches your eye. A slight nod — conspiratorial, almost paternal.\n\n\"Well managed, Comrade General Secretary,\" Valesk murmurs, and leaves.",
            presenterName: "Chairman Valesk",
            presenterTitle: "Your Key Ally",
            options: [],
            narrativeConclusion: "Valesk's approval should be reassuring. Instead, it reminds you of the price of that support. The head of State Security does not offer praise freely. Every compliment is a claim on future loyalty.",
            isFallback: true
        ),
        Scenario(
            templateId: "moment_overheard_whispers",
            category: .characterMoment,
            format: .interlude,
            briefing: "Your security detail reports that two Standing Committee members were seen meeting privately in Sulvar's office last evening. No official agenda was filed.\n\nSasha adds quietly: \"The same two members who abstained during your election vote, Comrade General Secretary.\"",
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: [],
            narrativeConclusion: "You file the information away. Sulvar, the abstainers, a private meeting. Perhaps nothing. Perhaps the first stirring of a coalition against you. In this building, private meetings always precede storms.",
            isFallback: true
        ),
        Scenario(
            templateId: "moment_aide_observation",
            category: .characterMoment,
            format: .interlude,
            briefing: "Sasha leans in while organizing your briefing papers. \"Comrade General Secretary, I thought you should know — General Andresk has been making inquiries about the military budget through unofficial channels. Not through your office, but through the Defense Ministry directly.\"\n\nYour chief of staff's expression is carefully neutral.",
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: [],
            narrativeConclusion: "Why would the Defense Minister bypass the General Secretary's office? Is the Marshal testing your authority? Building a power base? Or simply following old habits from your predecessor's time? You thank Sasha and make a mental note to remind Andresk who signs the budget.",
            isFallback: true
        ),
        Scenario(
            templateId: "moment_old_comrade",
            category: .characterMoment,
            format: .interlude,
            briefing: "An elderly marshal, retired now, approaches during a state reception. You remember this face from the early days — a hero of the Revolution, now mostly forgotten.\n\n\"I served three General Secretaries,\" the marshal says quietly, leaning on a cane. \"The ones who lasted listened more than they spoke.\" The veteran raises a glass to you and shuffles away.",
            presenterName: "Retired Marshal",
            presenterTitle: "Hero of the Revolution",
            options: [],
            narrativeConclusion: "Was that advice? A warning? The old guard has seen leaders rise and fall. Perhaps the marshal sees something in your future more clearly than you do. Or perhaps it's simply an old soldier, dispensing wisdom to anyone who will listen.",
            isFallback: true
        ),
        Scenario(
            templateId: "moment_photograph_removed",
            category: .characterMoment,
            format: .interlude,
            briefing: "You notice that the official portrait gallery in the main corridor has been updated. Your predecessor's photograph — the old General Secretary, retired by the plenum after the stroke and still watching from the Central Advisory Council — has been replaced with yours.\n\nThe painter made you look sterner than you feel. But perhaps that's the point.",
            presenterName: "",
            presenterTitle: nil,
            options: [],
            narrativeConclusion: "Every General Secretary's portrait eventually comes down. Your predecessor's lasted fourteen years. You study your own face on the wall, wondering how long yours will remain. In this building, even art is a measure of survival.",
            isFallback: true
        )
    ]

    // MARK: - Tension Builder Scenarios (Foreshadowing, warnings)

    private let tensionBuilderScenarios: [Scenario] = [
        Scenario(
            templateId: "tension_patron_distant",
            category: .tensionBuilder,
            format: .narrative,
            briefing: "Chairman Valesk has declined your last three meeting requests. The Chairman's secretary offers excuses — operational matters, field inspections, illness. But the head of State Security does not avoid the General Secretary without reason.\n\nThe silence is louder than any words.",
            presenterName: "Valesk's Secretary",
            presenterTitle: nil,
            options: [],
            narrativeConclusion: "You return to your desk, unease settling in your stomach. When your most powerful ally grows distant, it means something has changed. Has Valesk learned something? Is the Chairman hedging bets? Or building something that doesn't include you? A General Secretary who cannot command the security services is a General Secretary on borrowed time.",
            isFallback: true
        ),
        Scenario(
            templateId: "tension_security_questions",
            category: .tensionBuilder,
            format: .narrative,
            briefing: "Sasha reports that State Security agents have been interviewing members of your personal staff. Routine vetting, they claim. But the questions are pointed — your meetings last month, who visited your private residence, which Standing Committee members you've dined with.\n\nSomeone ordered this inquiry. And it wasn't you.",
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: [],
            narrativeConclusion: "You are the General Secretary. The security services answer to you — in theory. But Valesk built that apparatus long before you took this office. If the Chairman is investigating you through that very organization, it means the ground beneath your feet is less solid than you thought.",
            isFallback: true
        ),
        Scenario(
            templateId: "tension_rivals_meeting",
            category: .tensionBuilder,
            format: .narrative,
            briefing: "Sasha reports that Sulvar was seen leaving General Andresk's private quarters at the military compound last evening. The Defense Minister and your chief rival rarely have cause to meet privately.\n\nUnless they've found common cause — against you.",
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: [],
            narrativeConclusion: "You dismiss Sasha with thanks, but the information burns. Sulvar with the military. If the Defense Minister throws their support behind Sulvar at the next Standing Committee session, the balance of power shifts. You need to shore up your own alliances — and quickly.",
            isFallback: true
        ),
        Scenario(
            templateId: "tension_empty_desk",
            category: .tensionBuilder,
            format: .narrative,
            briefing: "A regional governor — one who supported your candidacy — has been recalled to the capital for \"consultation.\" The governor has not been seen since arriving three days ago.\n\nA deputy has assumed temporary control of the region. No official explanation has been issued.",
            presenterName: "",
            presenterTitle: nil,
            options: [],
            narrativeConclusion: "You did not order this recall. Which means someone else did — using your authority, or acting without it. Either possibility is alarming. If your allies can be disappeared without your knowledge, your control over the apparatus is weaker than it appears.",
            isFallback: true
        ),
        Scenario(
            templateId: "tension_standing_committee_mood",
            category: .tensionBuilder,
            format: .narrative,
            briefing: "The Standing Committee session today felt different. Normally deferential members challenged your agricultural quota proposal. Two abstained on a routine vote. Sulvar watched the proceedings with barely concealed satisfaction.\n\nThe balance is shifting.",
            presenterName: "",
            presenterTitle: nil,
            options: [],
            narrativeConclusion: "When the Standing Committee stops rubber-stamping your proposals, it means the factions are recalculating. Someone has been building a coalition — or at least testing whether one is possible. You need to identify which members are wavering and remind them why they supported you in the first place.",
            isFallback: true
        ),
        Scenario(
            templateId: "tension_foreign_journalists",
            category: .tensionBuilder,
            format: .narrative,
            briefing: "A delegation of Concord journalists has arrived in the capital. Officially, they're covering the Youth Festival. Unofficially, they're publishing stories about internal power struggles — naming names, citing sources close to the Standing Committee.\n\nSomeone has been talking to foreign press. That is treason.",
            presenterName: "Sasha",
            presenterTitle: "Chief of Staff",
            options: [],
            narrativeConclusion: "Foreign journalists publishing accurate details about internal politics means someone powerful is feeding them information. Either to undermine you abroad, to signal foreign governments, or to create pressure for change. You need to find the leak — and decide what to do when you find it.",
            isFallback: true
        )
    ]
}
