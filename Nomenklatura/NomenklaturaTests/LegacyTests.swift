//
//  LegacyTests.swift
//  NomenklaturaTests
//
//  The Party's honors for a closed reign (LegacyService): the score and its
//  tiers, the portrait, monument and Thought each tier grants, and what the
//  honors do to the heir's start on both ways the line continues, a
//  confirmed handover and a fall that passes to the heir.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class LegacyTests: XCTestCase {

    private let board = NomenklaturaService.shared
    private let handover = SuccessionHandoverService.shared

    private func makeGame(seed: UInt64 = 42, in context: ModelContext) -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "legacy_test_\(seed)", factionId: "youth_league",
            modelContext: context, generateCodexWelcome: false, rngSeed: seed, turnLoop: .today
        )
    }

    private func chapter(turns: Int, elite: Int, stability: Int, ccWithYou: Int? = nil,
                         name: String = "Arvel Ozvane") -> DynastyChapter {
        DynastyChapter(name: name, startTurn: 1, endTurn: 1 + turns, ending: "",
                       finalStats: ["eliteLoyalty": elite, "stability": stability, "popularSupport": 40,
                                    "treasury": 30, "internationalStanding": 45, "militaryLoyalty": 50],
                       ccWithYou: ccWithYou)
    }

    /// The heir's start, read back from the ledger under the honors' cause.
    private func heirChanges(_ game: Game, turn: Int) -> [String: Int] {
        game.causalLedger.changesByCause(turn: turn)
            .filter { $0.cause.id == LegacyService.causeId(turn: turn) }
            .reduce(into: [String: Int]()) { total, entry in
                for (stat, delta) in entry.changes { total[stat, default: 0] += delta }
            }
    }

    // MARK: - The score and the tiers

    func testTheWorkedExamplesSetTheTiers() {
        let majority = NomenklaturaCatalog.majority
        let handedOver = chapter(turns: 40, elite: 60, stability: 60, ccWithYou: majority)
        XCTAssertEqual(LegacyService.score(of: handedOver, exit: .handedOver), 76)
        XCTAssertEqual(LegacyService.honors(for: handedOver, exit: .handedOver).tier, .revered)

        let retired = chapter(turns: 40, elite: 50, stability: 50)
        XCTAssertEqual(LegacyService.score(of: retired, exit: .retired), 50)
        XCTAssertEqual(LegacyService.honors(for: retired, exit: .retired).tier, .honored)

        let died = chapter(turns: 30, elite: 55, stability: 50)
        XCTAssertEqual(LegacyService.honors(for: died, exit: .diedInOffice).tier, .honored)

        let brief = chapter(turns: 4, elite: 20, stability: 20)
        XCTAssertEqual(LegacyService.honors(for: brief, exit: .handedOver).tier, .remembered,
                       "A short, weak reign handed over in order still earns its portrait")

        for exit in [ReignExit.fell, .regimeFell] {
            XCTAssertEqual(LegacyService.honors(for: handedOver, exit: exit).tier, .struck,
                           "Whoever removed you writes the record, whatever the reign was worth")
        }
    }

    func testEachTierGrantsItsHonors() {
        let revered = LegacyService.honors(for: chapter(turns: 40, elite: 60, stability: 60,
                                                         ccWithYou: NomenklaturaCatalog.majority), exit: .handedOver)
        XCTAssertTrue(revered.portrait)
        XCTAssertEqual(revered.monument, LegacyService.monument(for: "Arvel Ozvane"))
        XCTAssertTrue(revered.monument?.contains("Ozvane") == true, revered.monument ?? "")
        XCTAssertEqual(revered.thought, "Ozvane Thought")
        XCTAssertEqual(revered.teachings.count, 3)
        XCTAssertEqual(revered.teachings.first, "Power is held in trust and passed on in order.")
        XCTAssertTrue(revered.teachings.contains("Order is the first freedom.") && revered.teachings.contains("The Party's unity is the people's shield."),
                      "The two strongest pillars of the reign: \(revered.teachings)")

        let honored = LegacyService.honors(for: chapter(turns: 40, elite: 50, stability: 50), exit: .retired)
        XCTAssertTrue(honored.portrait)
        XCTAssertNotNil(honored.monument)
        XCTAssertNil(honored.thought, "Only a revered reign becomes a Thought")

        let remembered = LegacyService.honors(for: chapter(turns: 4, elite: 20, stability: 20), exit: .handedOver)
        XCTAssertTrue(remembered.portrait)
        XCTAssertNil(remembered.monument)
        XCTAssertTrue(remembered.heirEffects.isEmpty)

        let struck = LegacyService.honors(for: chapter(turns: 40, elite: 60, stability: 60), exit: .fell)
        XCTAssertFalse(struck.portrait)
        XCTAssertNil(struck.monument)
        XCTAssertEqual(LegacyService.resolution(name: "Arvel Ozvane", honors: struck),
                       "Arvel Ozvane's portraits come down, and the name leaves the textbooks.")
        XCTAssertEqual(LegacyService.monument(for: "Arvel Ozvane"), LegacyService.monument(for: "Arvel Ozvane"),
                       "The same name always gets the same monument")
    }

    // MARK: - The line continues

    func testAConfirmedHandoverHonorsTheReignAndShapesTheHeirsStart() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.actionPoints = 20
        let incumbent = try XCTUnwrap(board.holder(of: NomenklaturaService.heirPostId, in: game))
        XCTAssertTrue(board.dismiss(incumbent, game: game).success)
        let heir = try XCTUnwrap(board.candidates(for: NomenklaturaService.heirPostId, game: game).first).character
        XCTAssertTrue(board.appoint(heir, to: NomenklaturaService.heirPostId, game: game).success)
        for character in game.characters {
            character.disposition = 100
            character.gratitudeLevel = 100
            character.grudgeLevel = 0
        }
        game.eliteLoyalty = 80
        game.turnNumber = 41
        game.setIntVariable("turns_as_leader", 40)
        let founder = handover.record(in: game).currentRulerName

        let preview = LegacyService.preview(game: game, exit: .handedOver)
        guard case .confirmed = handover.performHandover(game: game) else {
            return XCTFail("A Central Committee that loves you confirms your heir")
        }

        let closed = try XCTUnwrap(handover.record(in: game).chapters.last)
        XCTAssertEqual(closed.name, founder)
        XCTAssertEqual(closed.exit, ReignExit.handedOver.rawValue)
        let honors = try XCTUnwrap(closed.honors)
        XCTAssertEqual(honors.tier, .revered, "Forty turns, a loyal elite and an orderly handover: score \(honors.score)")
        XCTAssertEqual(honors.tier, preview.tier, "The handover screen previewed what the Party granted")
        XCTAssertNotNil(honors.thought)

        let changes = heirChanges(game, turn: 41)
        XCTAssertEqual(changes["eliteLoyalty"], BalanceConfig.legacyReveredHeirElite,
                       "The Party closes ranks behind the anointed heir: \(changes)")
        XCTAssertLessThanOrEqual(changes["network"] ?? 0, 0, "The old network still answers to the Predecessor")

        game.turnNumber = 42
        let card = try XCTUnwrap(LegacyService.morningCards(game: game, night: 41).first)
        XCTAssertTrue(card.headline.hasPrefix("\(founder)'s portrait hangs in the Great Hall"), card.headline)
        XCTAssertTrue(card.headline.contains("Thought is written into the Party Constitution"), card.headline)
        XCTAssertEqual(card.changes["eliteLoyalty"], BalanceConfig.legacyReveredHeirElite)
        XCTAssertTrue(MorningService.cards(game: game).contains { $0.id == card.id }, "The heir's first Morning carries it")
    }

    func testAFallStrikesTheReignFromTheRecord() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let heir = try XCTUnwrap(game.characters.first { $0.isAlive && $0.isActive && $0.id != game.patron?.id })
        game.designateHeir(heir, relationship: .protege)
        game.turnNumber = 12
        game.eliteLoyalty = 50
        game.network = 30
        let fallen = handover.record(in: game).currentRulerName

        XCTAssertTrue(game.processSuccessionToHeir())
        let closed = try XCTUnwrap(handover.record(in: game).chapters.last)
        XCTAssertEqual(closed.exit, ReignExit.fell.rawValue)
        XCTAssertEqual(closed.honors?.tier, .struck)
        let changes = heirChanges(game, turn: 12)
        XCTAssertEqual(changes["eliteLoyalty"], BalanceConfig.legacyStruckHeirElite)
        XCTAssertEqual(changes["network"], BalanceConfig.legacyStruckHeirNetwork,
                       "The old network has no one to answer to but the heir")

        game.turnNumber = 13
        let card = try XCTUnwrap(LegacyService.morningCards(game: game, night: 12).first)
        XCTAssertEqual(card.headline, "\(fallen)'s portraits come down, and the name leaves the textbooks.")
    }

    func testDyingInOfficeIsNotAFall() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let heir = try XCTUnwrap(game.characters.first { $0.isAlive && $0.isActive && $0.id != game.patron?.id })
        game.designateHeir(heir, relationship: .protege)
        game.turnNumber = 31
        game.eliteLoyalty = 60
        game.flags.append("player_death_imminent")

        XCTAssertTrue(game.processSuccessionToHeir())
        let closed = try XCTUnwrap(handover.record(in: game).chapters.last)
        XCTAssertEqual(closed.exit, ReignExit.diedInOffice.rawValue)
        XCTAssertTrue(closed.ending.hasPrefix("Died in office"), closed.ending)
        XCTAssertGreaterThan(closed.honors?.tier ?? .struck, .struck, "A Chairman who dies in office keeps the portrait")
    }

    func testTheFinalReignIsHonoredOnTheLastScreen() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        game.turnNumber = 41
        let last = try XCTUnwrap(handover.epilogueChapters(game: game, finalEnding: "Retired with honor", exit: .retired).last)
        XCTAssertEqual(last.exit, ReignExit.retired.rawValue)
        XCTAssertNotNil(last.honors)

        game.status = GameStatus.won.rawValue
        game.variables["victory_type"] = VictoryType.survival.rawValue
        XCTAssertEqual(LegacyService.finalExit(game: game), .retired)
        game.variables["victory_type"] = VictoryType.legacy.rawValue
        XCTAssertEqual(LegacyService.finalExit(game: game), .won)
        game.status = GameStatus.lost.rawValue
        XCTAssertEqual(LegacyService.finalExit(game: game), .fell)
    }
}
