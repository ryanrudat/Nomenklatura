//
//  RegressionTests.swift
//  NomenklaturaTests
//
//  Pinned regression tests for previously-fixed bugs. Each test maps to a
//  named entry in the project memory's known-bug-history so a future
//  refactor reintroducing the bug fails CI.
//
//  Currently covers: Game.applyStat(_:_:) must clamp political stats to
//  0...100 regardless of out-of-range input. This corresponds to the
//  "Stat clamping inconsistency fixed across 7 service files" entry in
//  the project memory (2026-04-14). The richer treasury-application
//  regression was deferred because EconomyService.applyEconomicReport
//  also re-clamps treasury via applyStat (0...100 clamp), which means
//  asserting "treasury changed by exactly netChange" requires synthesizing
//  a Game whose treasury sits well clear of either clamp boundary AND
//  building a fake EconomicReport — entangled enough that it would
//  expand this PR beyond its "establish foundation" scope. See commit
//  message for details.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class RegressionTests: XCTestCase {

    private static let schemaTypes: [any PersistentModel.Type] = [
        Game.self,
        GameCharacter.self,
        GameFaction.self,
        GameEvent.self,
        Policy.self,
        PositionHolder.self,
        SuccessionRelationship.self,
        PurgeCampaign.self,
        UnlockedAchievement.self,
        Region.self,
        ForeignCountry.self,
        Law.self,
        PositionOffer.self,
        TradeAgreement.self,
        NPCRelationship.self,
        CongressSession.self,
        WorldEventRecord.self,
        HistoricalSession.self
    ]

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(Self.schemaTypes)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeGame(in context: ModelContext) -> Game {
        let game = Game(campaignId: "regression_test")
        context.insert(game)
        return game
    }

    /// Regression: applyStat must clamp the stability stat to 0...100 even
    /// when the resulting value would otherwise be out-of-range. Catches
    /// any future refactor that bypasses clampStat or replaces it with a
    /// non-clamping setter.
    func testApplyStatClampsStabilityToValidRange() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        // Fresh Game starts with stability == 50.
        XCTAssertEqual(game.stability, 50, "Precondition: fresh game stability is 50")

        // Apply a massive positive change — must clamp at 100.
        game.applyStat("stability", change: 999_999)
        XCTAssertEqual(game.stability, 100, "Stability must clamp to 100 (was \(game.stability))")

        // Apply a massive negative change — must clamp at 0.
        game.applyStat("stability", change: -999_999)
        XCTAssertEqual(game.stability, 0, "Stability must clamp to 0 (was \(game.stability))")

        // Mid-range change still works (0 + 50 = 50).
        game.applyStat("stability", change: 50)
        XCTAssertEqual(game.stability, 50, "Mid-range change should add normally")
    }

    /// Regression: applyStat clamps every political stat, not just stability.
    /// If a future refactor introduces a switch-case that forgets clampStat
    /// for one stat (a class of bug the project has hit before per the
    /// known-issues memory), this test catches it.
    func testApplyStatClampsAllPoliticalStats() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        let stats: [(String, () -> Int)] = [
            ("popularSupport", { game.popularSupport }),
            ("militaryLoyalty", { game.militaryLoyalty }),
            ("eliteLoyalty", { game.eliteLoyalty }),
            ("internationalStanding", { game.internationalStanding })
        ]

        for (key, getter) in stats {
            // Push way past upper bound.
            game.applyStat(key, change: 999_999)
            XCTAssertEqual(getter(), 100, "\(key) must clamp to 100 (was \(getter()))")

            // Push way past lower bound.
            game.applyStat(key, change: -999_999)
            XCTAssertEqual(getter(), 0, "\(key) must clamp to 0 (was \(getter()))")
        }
    }

    // MARK: - Revenge loop (2026-07)

    /// Rehabilitation restores standing, not forgiveness: a returning cadre
    /// must come back embittered (grudge floored, disposition capped) so the
    /// conspiracy system treats them as prime recruitment material. Guards
    /// the processFallenReturns grudge wiring against future refactors that
    /// restore the status without the memory of the fall.
    func testRehabilitationCarriesGrudge() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)
        game.turnNumber = 10

        let fallen = GameCharacter(
            templateId: "fallen_deputy",
            name: "Deputy Kessler",
            title: "Former First Deputy",
            role: .neutral
        )
        fallen.status = CharacterStatus.imprisoned.rawValue
        fallen.statusChangedTurn = 0
        fallen.canReturnFlag = true
        fallen.returnProbability = 100     // deterministic roll
        fallen.previousPositionIndex = 6
        fallen.disposition = 40            // pre-fall goodwill must not survive
        fallen.grudgeLevel = 0
        game.characters.append(fallen)

        GameEngine.shared.processFallenReturns(game: game)

        XCTAssertEqual(fallen.currentStatus, .rehabilitated, "100% return roll after 6+ turns must rehabilitate")
        XCTAssertLessThanOrEqual(fallen.grudgeLevel, -60, "Imprisonment must floor the grudge at -60 (was \(fallen.grudgeLevel))")
        XCTAssertLessThanOrEqual(fallen.disposition, -15, "A returnee must not come back friendly (was \(fallen.disposition))")
        XCTAssertTrue(fallen.isEmbitteredReturnee, "Returnee with a deep grudge must register as embittered for the conspiracy system")
        XCTAssertEqual(fallen.previousPositionIndex, 6, "Former rank must be preserved — it powers their conspiracy weight")
    }

    // MARK: - Chairman health (2026-07)

    /// The decline must seed its onset turn once, in the expected window,
    /// and never report aging before the pipeline first runs the health step.
    func testChairmanHealthSeedsOnsetWindow() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        XCTAssertEqual(game.chairmanHealth, 100, "Pre-feature saves and fresh games read full health")
        XCTAssertFalse(game.chairmanAgingBegun, "No onset before the first health step runs")

        ChairmanHealthService.shared.processTurn(game: game)

        let onset = game.intVariable(ChairmanHealthService.onsetKey)
        XCTAssertTrue((32...40).contains(onset), "Onset must seed in the 32...40 window (was \(onset))")
    }

    /// Treatment stance must restore health (net of at most 2 points of
    /// same-turn decline) and consume its flag.
    func testChairmanTreatmentRestoresHealth() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)
        game.setIntVariable(ChairmanHealthService.onsetKey, 1)
        game.setIntVariable(ChairmanHealthService.healthKey, 50)
        game.turnNumber = 40
        game.flags.append(ChairmanHealthService.treatmentFlag)

        ChairmanHealthService.shared.processTurn(game: game)

        XCTAssertFalse(game.flags.contains(ChairmanHealthService.treatmentFlag), "Treatment flag must be consumed")
        XCTAssertGreaterThanOrEqual(game.chairmanHealth, 60, "Treatment (+12) minus at most 2 decline must land ≥60 (was \(game.chairmanHealth))")
    }

    /// Death in office must route through the EXISTING succession machinery:
    /// health 0 raises player_death_imminent + death_cause, which
    /// checkFlaggedPersonalLossConditions already consumes (heir succession
    /// when resolvable, loss otherwise). This is the load-bearing hook.
    func testChairmanHealthDeathRaisesSuccessionFlag() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)
        game.setIntVariable(ChairmanHealthService.onsetKey, 1)
        game.setIntVariable(ChairmanHealthService.healthKey, 0)
        game.turnNumber = 60

        ChairmanHealthService.shared.processTurn(game: game)

        XCTAssertTrue(game.flags.contains("player_death_imminent"), "Health 0 must raise the death flag the loss path consumes")
        XCTAssertNotNil(game.variables["death_cause"], "Death cause must be recorded for the loss narrative")
    }

    // MARK: - Action exploit fixes (2026-07)

    /// Regression: abrogate_treaty must actually terminate the treaty. The
    /// original bug applied the −35 relations penalty but left the treaty in
    /// place, so its per-turn benefits persisted and the action could be
    /// repeated against the same treaty forever.
    func testAbrogateTreatyRemovesTreatyOnSuccess() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)
        // Pin the RNG stream: success is capped at 95%, and seed 10's first
        // 1...100 draw is 4 — a guaranteed success even at the 5% floor.
        game.variables["rng_seed"] = "10"

        let country = ForeignCountry(
            countryId: "test_partner",
            name: "Test Partner",
            officialName: "Test Partner Republic",
            bloc: .nonAligned,
            government: .authoritarianRepublic
        )
        country.addTreaty(ActiveTreaty(
            type: .tradeAgreement,
            signedTurn: 1,
            expirationTurn: nil,
            terms: "Trade Agreement with Test Partner",
            isSecret: false
        ))
        context.insert(country)
        game.foreignCountries.append(country)

        let action = try XCTUnwrap(DiplomaticAction.action(withId: "abrogate_treaty"))
        let result = DiplomaticActionService.shared.executeAction(
            action,
            targetCountry: country,
            for: game,
            modelContext: context
        )

        XCTAssertTrue(result.succeeded, "Pinned seed must make the abrogation roll succeed")
        XCTAssertTrue(country.treaties.isEmpty, "Abrogation must remove the treaty (still had \(country.treaties.count))")
        XCTAssertLessThan(country.relationshipScore, 0, "The relations penalty must still apply")
    }

    /// Regression: control_security_apparatus was an infinite stat pump —
    /// cooldownTurns 0, 100% base chance, minimal risk — so the player could
    /// loop it for stats every tap. The action was cut outright in the Tier B
    /// merge pass; this pins the cooldown-rejection contract on a surviving
    /// director-tier action so a future zero-cooldown regression is caught.
    func testDirectorTierActionRejectsImmediateReuse() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        let action = try XCTUnwrap(SecurityAction.action(withId: "fabricate_conspiracy"))
        XCTAssertGreaterThan(action.cooldownTurns, 0, "Action must carry a real cooldown")

        // First use goes through validation (rolls; cooldown set either way).
        _ = SecurityActionService.shared.executeAction(
            action,
            targetCharacter: nil,
            targetFaction: nil,
            for: game,
            modelContext: context
        )

        let secondUse = SecurityActionService.shared.executeAction(
            action,
            targetCharacter: nil,
            targetFaction: nil,
            for: game,
            modelContext: context
        )

        XCTAssertFalse(secondUse.succeeded, "Second immediate use must be rejected")
        XCTAssertTrue(secondUse.description.lowercased().contains("cooldown"), "Rejection must cite the cooldown (was: \(secondUse.description))")
    }
}
