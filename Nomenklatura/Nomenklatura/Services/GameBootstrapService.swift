//
//  GameBootstrapService.swift
//  Nomenklatura
//
//  Creates and seeds a new Game so both the app UI and a headless
//  test harness bootstrap through the same code path.
//

import Foundation
import SwiftData

@MainActor
final class GameBootstrapService {
    static let shared = GameBootstrapService()

    private init() {}

    /// Create, seed, and insert a fully initialized new Game.
    /// `generateCodexWelcome` gates the async Codex welcome-message kick-off
    /// so a synchronous harness can skip it.
    @discardableResult
    func createNewGame(
        campaignId: String,
        factionId: String,
        modelContext: ModelContext,
        generateCodexWelcome: Bool = true,
        rngSeed: UInt64? = nil,
        turnLoop: TurnLoop = .classic,
        playerCharacterTemplateId: String? = nil
    ) -> Game {
        // The six bureau services register as `BureauActionOwner` in their
        // singletons' init; touch them so the registry is populated before
        // the first directive card or Standing Committee meeting (R21).
        BureauActionRegistry.ensureRegistered()
        // The society lever resolver and the `society:` card route (the
        // Founders' Square), registered here and on load, never from a view.
        SocietyService.ensureRegistered()

        // Reset cross-game singleton state so a new run never inherits
        // pacing/cooldown/cache state from the previous game.
        ScenarioManager.shared.resetForNewGame()
        DocumentQueueService.shared.resetForNewGame()
        DynamicEventTriggerService.shared.resetForNewGame()
        GoalDrivenAgencyService.shared.resetForNewGame()

        let config = CampaignLoader.shared.currentCampaign()
        let chair = playerCharacterTemplateId.flatMap(PlayableChair.init(rawValue:))
        let selectedChair = chair?.template(in: config)
        let authoredPatronId = selectedChair.flatMap { NomenklaturaCatalog.openingPatrons[$0.id] }

        let newGame = Game(campaignId: campaignId)
        newGame.playerFactionId = selectedChair?.factionId ?? factionId
        if let selectedChair {
            newGame.variables[Game.startingPlayerIdentityKey] = selectedChair.id
            newGame.playerCharacterTemplateId = selectedChair.id
            SuccessionHandoverService.shared.save(
                DynastyRecord(currentRulerName: selectedChair.name, currentRulerStartTurn: newGame.turnNumber),
                in: newGame
            )
        }
        // Every path that creates a game, the harness included, records the
        // content edition; ContentView resumes only games of this edition.
        newGame.variables[RepublicContent.versionKey] = RepublicContent.version
        // The turn loop, written explicitly (TurnLoop.swift): the app passes
        // the new loop; tests and the classic harness keep the default.
        newGame.variables[TodayLoop.variableKey] = turnLoop.rawValue

        // Pin the RNG stream before any seeding draws so a caller-supplied
        // seed makes the entire bootstrap (and the run after it) reproducible.
        if let rngSeed {
            newGame.variables["rng_seed"] = String(rngSeed)
        }

        // Set starting stats (base values)
        newGame.stability = config.startingStats.stability
        newGame.popularSupport = config.startingStats.popularSupport
        newGame.militaryLoyalty = config.startingStats.militaryLoyalty
        newGame.eliteLoyalty = config.startingStats.eliteLoyalty
        newGame.treasury = config.startingStats.treasury
        newGame.industrialOutput = config.startingStats.industrialOutput
        newGame.foodSupply = config.startingStats.foodSupply
        newGame.internationalStanding = config.startingStats.internationalStanding

        newGame.standing = config.startingPersonalStats.standing
        newGame.patronFavor = config.startingPersonalStats.patronFavor
        newGame.rivalThreat = config.startingPersonalStats.rivalThreat
        newGame.network = config.startingPersonalStats.network

        newGame.currentPositionIndex = config.startingPosition

        // Apply player faction bonuses/penalties
        let playerFaction = newGame.playerFaction
        if let playerFaction {
            applyFactionModifiers(to: newGame, faction: playerFaction)
        }

        // Randomize General Secretary faction at start of each new game.
        // Falls back through the hardcoded list defensively so an empty array
        // — which should be impossible, but the game must never crash here —
        // still yields a usable faction id.
        let possibleGSFactions = ["youth_league", "princelings", "reformists", "old_guard", "regional"]
        var bootstrapRNG = newGame.rng
        let randomGSFaction = possibleGSFactions.randomElement(using: &bootstrapRNG) ?? possibleGSFactions.first ?? "old_guard"
        newGame.rng = bootstrapRNG

        // The player holds the chair through the existing player state. Seed the
        // rest of the cast as NPCs so the selected official can't hold two posts.
        for template in config.startingCharacters where template.id != selectedChair?.id {
            let character = GameCharacter(
                templateId: template.id,
                name: template.name,
                title: template.title,
                role: CharacterRole(rawValue: template.role) ?? .neutral
            )
            character.positionIndex = template.positionIndex
            character.positionTrack = template.positionTrack
            character.isPatron = authoredPatronId.map { template.id == $0 } ?? template.isPatron
            character.isRival = template.isRival
            character.disposition = template.startingDisposition
            character.speechPattern = template.speechPattern

            // Randomize General Secretary's faction each new game
            if template.id == "brenner" {
                character.factionId = randomGSFaction
            } else {
                character.factionId = template.factionId
            }

            character.personalityAmbitious = template.personality.ambitious
            character.personalityParanoid = template.personality.paranoid
            character.personalityRuthless = template.personality.ruthless
            character.personalityCompetent = template.personality.competent
            character.personalityLoyal = template.personality.loyal
            character.personalityCorrupt = template.personality.corrupt

            // Copy biographical data from template
            character.backstory = template.backstory
            character.ageCategory = template.ageCategory
            character.originLocation = template.originLocation
            character.familyBackground = template.familyBackground

            // Copy historical connections
            character.historicalConnections = template.historicalConnections ?? []

            // Explicitly insert character into context to ensure persistence
            modelContext.insert(character)
            character.game = newGame
            newGame.characters.append(character)
        }
        // The cast's order is the campaign's authored order: saved now,
        // while the array still holds it (`NomenklaturaService.castOrder`).
        NomenklaturaService.shared.recordCastOrder(newGame)

        // One-time disposition bias so the player's own faction starts warmer and
        // opposing factions start cooler. Idempotent via Game.flags — safe even if
        // start-of-game seeding is ever re-invoked.
        FactionService.shared.applyFactionStartingDisposition(game: newGame)

        // Seat the cast into the nomenklatura's named posts (mirrors rank,
        // track and title onto each holder). Runs before rival designation
        // and committee seeding, which both read positionIndex; the former
        // General Secretary becomes the Predecessor on the Advisory Council.
        NomenklaturaService.shared.bootstrap(game: newGame)

        // Designate the principal rival at random from the senior cast (rather than
        // a fixed seeded character) so the antagonist varies each game. Run AFTER
        // the faction bias so the rival stays antagonistic. (Rival rework 2026-06.)
        GameEngine.shared.designatePrimaryRival(game: newGame)

        // Create factions and apply player faction relationship modifiers
        for factionConfig in config.factions {
            let faction = GameFaction(
                factionId: factionConfig.id,
                name: factionConfig.name,
                description: factionConfig.description
            )
            faction.power = factionConfig.startingPower

            // Base standing + any modifier from player's faction choice
            var standing = factionConfig.startingPlayerStanding
            if let pf = playerFaction {
                if let modifier = pf.factionRelationshipModifiers.first(where: { $0.targetFactionId == factionConfig.id }) {
                    standing += modifier.standingModifier
                }
            }
            faction.playerStanding = max(0, min(100, standing))

            // Explicitly insert faction into context to ensure persistence
            modelContext.insert(faction)
            faction.game = newGame
            newGame.factions.append(faction)
        }

        // Add start event with faction flavor
        let factionName = playerFaction?.name ?? "the Party"
        let electionSummary = selectedChair.map { "The Standing Committee has elected you, \($0.name), General Secretary." }
            ?? "You have been elected General Secretary by a divided Standing Committee."
        let startEvent = GameEvent(
            turnNumber: 1,
            eventType: .gameStart,
            summary: "\(electionSummary) As a figure from the \(factionName), your hold on power is fragile. The real work begins now."
        )
        startEvent.importance = 10
        modelContext.insert(startEvent)
        startEvent.game = newGame
        newGame.events.append(startEvent)

        // Insert into context
        modelContext.insert(newGame)

        // Initialize position history tracking
        PositionHistoryService.shared.initializePositionHistory(
            game: newGame,
            ladder: config.ladder
        )

        // Initialize NPC-to-NPC relationships for autonomous actions
        CharacterAgencyService.shared.initializeNPCRelationships(game: newGame)

        // Initialize NPC behavior system (goals, needs)
        CharacterAgencyService.shared.initializeBehaviorSystem(game: newGame)

        // Initialize laws
        let defaultLaws = Law.createDefaultLaws()
        for law in defaultLaws {
            modelContext.insert(law)
            law.game = newGame
            newGame.laws.append(law)
        }

        // Initialize regions (domestic zones)
        let defaultRegions = Region.createDefaultRegions()
        for region in defaultRegions {
            modelContext.insert(region)
            region.game = newGame
            newGame.regions.append(region)
        }

        // Regional first secretaries govern their regions; the inherited
        // vacancies are the first thing on the new General Secretary's desk.
        NomenklaturaService.shared.syncRegionGovernors(game: newGame)
        NomenklaturaService.shared.announceOpeningVacancies(game: newGame)

        // Initialize foreign countries (international relations)
        let defaultCountries = ForeignCountry.createDefaultCountries()
        for country in defaultCountries {
            modelContext.insert(country)
            country.game = newGame
            newGame.foreignCountries.append(country)
        }

        // Seed starter trade agreements so the Trade view has data from turn 1
        let starterAgreements = TradeAgreement.createStarterAgreements(countries: defaultCountries)
        for agreement in starterAgreements {
            modelContext.insert(agreement)
            agreement.game = newGame
            newGame.tradeAgreements.append(agreement)
        }

        // Initialize policies for all bureaus/institutions
        PolicyService.shared.initializePolicies(for: newGame)
        for slot in newGame.policySlots {
            modelContext.insert(slot)
        }

        // Initialize Standing Committee with player as Chairman
        let committee = StandingCommitteeService.shared.initializeCommittee(for: newGame)
        committee.addPlayer(as: .chairman)
        modelContext.insert(committee)
        newGame.standingCommittee = committee

        // Generate initial pending agenda items
        InitialAgendaGenerator.shared.generateInitialAgenda(for: committee, game: newGame)

        // Generate 43 years of historical sessions
        HistoricalSessionGenerator.shared.generateAllHistoricalSessions(for: newGame, context: modelContext)

        // Record initial stats for sparkline history (so graphs have a starting point)
        newGame.recordAllStatHistory()

        // Society (design §8.2.7): the closed-form opening state and its
        // anchors, seeded after the board, the regions and the agenda and
        // before the reserves and the sectors, then the public number. After
        // the sparkline record, so the opening equilibrium reads the growth
        // index (gdpHistory) the first society step reads, and the opening is
        // a fixed point of the step with the inputs frozen (§2.10 case 1). A
        // player faction's popularSupport bonus or penalty
        // (applyFactionModifiers, above) is carried as an inherited public
        // shock that fades 10% a turn (P1 ruling).
        let factionPublicShock = Double(newGame.popularSupport - config.startingStats.popularSupport)
        SocietyService.shared.seedOpening(game: newGame, inheritedShock: factionPublicShock)
        // The turn-0 sparkline shows the society-written public number.
        var publicHistory = newGame.popularSupportHistory
        if !publicHistory.isEmpty {
            publicHistory[publicHistory.count - 1] = newGame.popularSupport
            newGame.popularSupportHistory = publicHistory
        }

        // Ruling R6 / §8.2.6: S₀, the inherited Stability levy that pays the
        // opening bill, computed from the owners' bill functions.
        EconomyService.shared.seedInheritedFunding(game: newGame)

        // Seed a modest starting buffer of foundational resources so the strategic
        // supply chain isn't self-starved on turn 1 while default sector focuses ramp
        // up production. Without this, default steel-consuming focuses ran at 0% and
        // bled loyalty before the player made a single choice. (Economy audit 2026-06.)
        newGame.strategicReserves = [.components: 14, .grain: 16, .energy: 16]

        // The inherited economy has been running for years: start every sector
        // at the steady state its focus, investment and ministry produce.
        EconomyService.shared.settleSectors(game: newGame)

        // The Chairman's household — an attack surface, not a sanctuary.
        var rng = newGame.rng
        newGame.playerFamily = PlayerFamily.generateRandomFamily(using: &rng)
        newGame.rng = rng

        // Generate Turn 0 economic report so the economy view has data from game start
        EconomyService.shared.snapshotEconomicReport(game: newGame)

        // The new loop opens the first day with its two Hours, and with an
        // empty causal ledger: the bootstrap's own setup changes are not
        // something the player did or saw (lane A's request).
        if turnLoop == .today {
            newGame.setTurnLoop(.today)
            newGame.discardCausalLedger()
        }

        // Anyone the setup added after the authored cast joins the order.
        NomenklaturaService.shared.recordCastOrder(newGame)

        // Generate initial Codex messages (welcome message from patron)
        if generateCodexWelcome {
            Task {
                await CodexService.shared.generateMessagesForTurn(game: newGame, context: modelContext)
            }
        }

        return newGame
    }

    /// Apply faction stat modifiers to the new game
    private func applyFactionModifiers(to game: Game, faction: PlayerFactionConfig) {
        // Apply bonuses, then penalties, each in sorted key order so a clamp
        // resolves the same way on every launch.
        game.applyStatEffects(faction.statBonuses)
        game.applyStatEffects(faction.statPenalties)

        // Add faction-specific event targeting tags as flags
        for tag in faction.eventTargetingTags {
            if !game.flags.contains(tag) {
                game.flags.append(tag)
            }
        }

        // Store ability and vulnerability IDs for later reference
        if let ability = faction.specialAbility {
            game.flags.append("ability_\(ability.id)")
        }
        if let vulnerability = faction.vulnerability {
            game.flags.append("vulnerability_\(vulnerability.id)")
        }
    }
}


/// Authored opening characters available in the named campaign setup.
enum PlayableChair: String, CaseIterable {
    case kovarn = "kowalski"
    case morvesk = "morozova"
    case ozvane = "ozols"
    case valesk = "wallace"
    case bodeth = "bodine"

    func template(in campaign: CampaignConfig) -> CharacterTemplate? {
        campaign.startingCharacters.first { $0.id == rawValue }
    }
}

extension Game {
    static let startingPlayerIdentityKey = "starting_player_character_template_id"
    private static let playerIdentityKey = "player_character_template_id"

    var startingPlayerCharacterTemplateId: String? {
        variables[Self.startingPlayerIdentityKey]
    }

    var playerCharacterTemplateId: String? {
        get { variables[Self.playerIdentityKey] }
        set { variables[Self.playerIdentityKey] = newValue }
    }

    var playerFormerPostId: String? {
        startingPlayerCharacterTemplateId.flatMap { NomenklaturaCatalog.openingSeating[$0] }
    }
}
