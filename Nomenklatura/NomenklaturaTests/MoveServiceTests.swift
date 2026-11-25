//
//  MoveServiceTests.swift
//  NomenklaturaTests
//
//  Core-loop redesign, step 1 (plan "the playable slice"): the Chairman's
//  moves (MoveService). Each move costs exactly one Hour, is refused at zero,
//  files its stat changes under its own `.move` cause, and listing them draws
//  no RNG. The odds shown are the odds played: the engines' odds mirrors match
//  the engines, and the organ head moves them.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class MoveServiceTests: XCTestCase {

    private let moves = MoveService.shared

    // MARK: - Fixtures

    private func makeGame(seed: UInt64 = 11, in context: ModelContext) -> Game {
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "move_test_\(seed)",
            factionId: "youth_league",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed,
            turnLoop: .today
        )
        game.actionPoints = TodayLoop.hoursPerTurn
        return game
    }

    private func rival(_ game: Game) throws -> GameCharacter {
        try XCTUnwrap(game.primaryRival, "a new game designates a rival")
    }

    /// The heads of every organ a move can use.
    private func organHeads(_ game: Game) -> Set<UUID> {
        Set(MoveService.Organ.allCases.compactMap { NomenklaturaService.shared.holder(of: $0.postId, in: game)?.id })
    }

    /// A principal who is neither the rival, the patron, nor an organ head.
    private func bystander(_ game: Game) throws -> GameCharacter {
        let heads = organHeads(game)
        return try XCTUnwrap(game.todayPrincipals().first {
            !$0.isRival && !$0.isPatron && !heads.contains($0.id)
        }, "the principals include a plain official")
    }

    /// Open every gate: evidence for an accusation, standing for a deal,
    /// treasury for a reward and a bribe, the Hours.
    private func enableAll(_ target: GameCharacter, game: Game) {
        target.evidenceLevel = 60
        game.standing = 80
        game.treasury = 80
        game.actionPoints = TodayLoop.hoursPerTurn
    }

    private func option(_ kind: MoveKind, on target: GameCharacter, game: Game) throws -> MoveOption {
        try XCTUnwrap(moves.options(for: target, game: game).first { $0.kind == kind }, "\(kind) is listed")
    }

    private func rngState(_ game: Game) -> String? { game.variables["rng_seed"] }

    private func setSeed(_ seed: UInt64, _ game: Game) { game.variables["rng_seed"] = String(seed) }

    /// The game stats a move can touch.
    private static let stats: [(String, KeyPath<Game, Int>)] = [
        ("network", \.network), ("patronFavor", \.patronFavor), ("reputationCunning", \.reputationCunning),
        ("reputationLoyal", \.reputationLoyal), ("rivalThreat", \.rivalThreat), ("standing", \.standing),
        ("treasury", \.treasury),
    ]

    private func statValues(_ game: Game) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: Self.stats.map { ($0.0, game[keyPath: $0.1]) })
    }

    /// The ledger as (stat, cause id) → total, to diff around a move.
    private func ledgerTotals(_ game: Game) -> [String: Int] {
        var totals: [String: Int] = [:]
        for entry in game.causalLedger.entries {
            totals["\(entry.stat)|\(entry.cause.kind.rawValue)|\(entry.cause.id)", default: 0] += entry.delta
        }
        return totals
    }

    // MARK: - Hours

    func testEveryMoveCostsExactlyOneHour() throws {
        let container = try SimulationFixtures.makeContainer()
        for kind in MoveKind.allCases {
            let game = makeGame(in: container.mainContext)
            let target = try rival(game)
            enableAll(target, game: game)
            let move = try option(kind, on: target, game: game)
            XCTAssertTrue(move.isAvailable, "\(kind): \(move.unavailableReason ?? "")")
            XCTAssertEqual(move.hours, 1)

            XCTAssertNotNil(moves.perform(move, game: game, context: container.mainContext), "\(kind) is made")
            XCTAssertEqual(game.actionPoints, TodayLoop.hoursPerTurn - 1, "\(kind) costs exactly one Hour")
        }
    }

    func testEveryMoveIsRefusedAtZeroHours() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try rival(game)
        enableAll(target, game: game)
        game.actionPoints = 0
        let seed = rngState(game)
        let before = (target.evidenceLevel, target.disposition, target.fearLevel, target.gratitudeLevel, target.grudgeLevel)
        let stats = statValues(game)

        let options = moves.options(for: target, game: game)
        XCTAssertEqual(options.map(\.kind), MoveKind.allCases)
        for move in options {
            XCTAssertFalse(move.isAvailable, "\(move.kind) is refused at zero Hours")
            XCTAssertEqual(move.unavailableReason, "No Hours left")
            XCTAssertNil(moves.perform(move, game: game, context: container.mainContext), "\(move.kind) does nothing")
        }
        XCTAssertEqual(game.actionPoints, 0, "Hours never go negative")
        XCTAssertEqual(rngState(game), seed, "A refused move draws nothing")
        XCTAssertTrue(before == (target.evidenceLevel, target.disposition, target.fearLevel, target.gratitudeLevel, target.grudgeLevel),
                      "A refused move changes no one")
        XCTAssertEqual(statValues(game), stats, "A refused move changes no stat")
    }

    // MARK: - Causes

    func testEachMoveFilesItsStatChangesUnderItsMoveCause() throws {
        let container = try SimulationFixtures.makeContainer()
        for kind in MoveKind.allCases {
            let game = makeGame(in: container.mainContext)
            let target = try rival(game)
            enableAll(target, game: game)
            // Room for every change to show unclamped.
            game.patronFavor = 50
            game.rivalThreat = 50
            game.network = 50
            game.reputationCunning = 50
            game.reputationLoyal = 50
            let move = try option(kind, on: target, game: game)
            let statsBefore = statValues(game)
            let ledgerBefore = ledgerTotals(game)

            let result = try XCTUnwrap(moves.perform(move, game: game, context: container.mainContext))

            let causeId = "move:\(kind.rawValue):\(target.templateId):\(game.turnNumber)"
            let moveEntries = game.causalLedger.entries(turn: game.turnNumber).filter { $0.cause.id == causeId }
            for entry in moveEntries {
                XCTAssertEqual(entry.cause.kind, .move)
                XCTAssertEqual(entry.cause.label, MoveService.causeLabel(kind, name: target.name))
                XCTAssertEqual(entry.cause.actorId, target.templateId)
            }

            // Everything the ledger gained during the move is filed under the move.
            var changed: [String: Int] = [:]
            for (key, value) in ledgerTotals(game) where value != ledgerBefore[key] ?? 0 {
                changed[key] = value - (ledgerBefore[key] ?? 0)
            }
            for key in changed.keys.sorted() {
                XCTAssertTrue(key.hasSuffix("|move|\(causeId)"), "\(kind): \(key) is filed under the move")
            }
            // And every stat the move changed is there, at its clamped value.
            let outcome = result.succeeded ? "landed" : "failed"
            for (stat, value) in statValues(game) where value != statsBefore[stat] {
                XCTAssertEqual(changed["\(stat)|move|\(causeId)"], value - (statsBefore[stat] ?? 0),
                               "\(kind) (\(outcome)): the \(stat) change is in the ledger")
            }

            if kind == .reward {
                XCTAssertEqual(moveEntries.first { $0.stat == "treasury" }?.delta, -MoveService.Tuning.rewardTreasury)
            }
        }
    }

    // MARK: - Listing

    func testListingDrawsNoRNG() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try rival(game)
        enableAll(target, game: game)
        let seed = rngState(game)
        for principal in game.todayPrincipals() {
            _ = moves.options(for: principal, game: game)
        }
        game.actionPoints = 0
        _ = moves.options(for: target, game: game)
        XCTAssertEqual(rngState(game), seed, "Listing the moves draws no RNG")
    }

    func testEveryKindIsListedAndOfferADealOnlyForThePrimaryRival() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try rival(game)
        XCTAssertEqual(moves.options(for: target, game: game).map(\.kind), MoveKind.allCases)

        let others = game.todayPrincipals().filter { $0.id != target.id }
        XCTAssertFalse(others.isEmpty)
        for person in others {
            let kinds = moves.options(for: person, game: game).map(\.kind)
            XCTAssertEqual(kinds, MoveKind.allCases.filter { $0 != .offerDeal },
                           "\(person.name) is offered every move but a deal")
        }
        for move in moves.options(for: target, game: game) where !move.isAvailable {
            XCTAssertNotNil(move.unavailableReason, "\(move.kind) says why not")
        }
    }

    func testEveryMoveNamesItsOrganAndItsCost() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try rival(game)
        enableAll(target, game: game)
        for move in moves.options(for: target, game: game) {
            XCTAssertEqual(move.organ, MoveService.organ(for: move.kind).name, "\(move.kind)'s organ")
            XCTAssertEqual(move.hours, 1)
            XCTAssertFalse(move.detail.isEmpty)
        }
        XCTAssertEqual(try option(.reward, on: target, game: game).treasury, MoveService.Tuning.rewardTreasury)
        XCTAssertEqual(try option(.expose, on: target, game: game).organ, "The Discipline Commission")
    }

    // MARK: - Determinism

    func testTheSameSeedGivesTheSameResult() throws {
        let container = try SimulationFixtures.makeContainer()
        /// The moves' ledger entries, in a fixed order. (The bootstrap's own
        /// unattributed entries arrive in dictionary order, which differs
        /// between instances: lane C request 1. The co-opt engine pays its
        /// costs in dictionary order too: request 2.)
        func moveEntries(_ ledger: CausalLedger) -> [CausalEntry] {
            ledger.entries.filter { $0.cause.kind == .move }
                .sorted { ($0.cause.id, $0.stat) < ($1.cause.id, $1.stat) }
        }
        func play() throws -> (results: [MoveResult], seed: String?, target: [Int], ledger: [CausalEntry]) {
            let game = makeGame(seed: 2026, in: container.mainContext)
            let target = try rival(game)
            enableAll(target, game: game)
            var results: [MoveResult] = []
            for kind in [MoveKind.meet, .pullFile, .watch, .warn, .reward, .expose, .offerDeal] {
                game.actionPoints = TodayLoop.hoursPerTurn
                guard let move = moves.options(for: target, game: game).first(where: { $0.kind == kind && $0.isAvailable }),
                      let result = moves.perform(move, game: game, context: container.mainContext) else { continue }
                results.append(result)
            }
            return (results, rngState(game),
                    [target.disposition, target.gratitudeLevel, target.fearLevel, target.grudgeLevel, target.evidenceLevel],
                    moveEntries(game.causalLedger))
        }
        let first = try play()
        let second = try play()
        XCTAssertGreaterThanOrEqual(first.results.count, 5)
        XCTAssertFalse(first.ledger.isEmpty, "The moves filed changes")
        XCTAssertEqual(first.results, second.results, "Same seed, same moves, same results")
        XCTAssertEqual(first.seed, second.seed, "Same seed, same stream")
        XCTAssertEqual(first.target, second.target)
        XCTAssertEqual(first.ledger, second.ledger)
    }

    // MARK: - The moves

    func testExposeIsUnavailableWithoutEvidence() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try rival(game)
        target.evidenceLevel = MoveService.Tuning.exposeEvidence - 1
        let move = try option(.expose, on: target, game: game)
        XCTAssertFalse(move.isAvailable)
        XCTAssertEqual(move.unavailableReason, "Needs evidence — pull their file or watch them")
        XCTAssertNil(moves.perform(move, game: game, context: container.mainContext))
        XCTAssertEqual(game.actionPoints, TodayLoop.hoursPerTurn)

        target.evidenceLevel = MoveService.Tuning.exposeEvidence
        XCTAssertTrue(try option(.expose, on: target, game: game).isAvailable, "Enough evidence opens the accusation")
    }

    func testWatchMakesIntentionsKnownForFourTurns() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try bystander(game)
        XCTAssertFalse(game.knowsIntentions(of: target.templateId))
        let evidence = target.evidenceLevel

        let result = try XCTUnwrap(moves.perform(try option(.watch, on: target, game: game), game: game, context: nil))

        XCTAssertTrue(game.knowsIntentions(of: target.templateId), "A watch shows the target's intentions")
        XCTAssertTrue(game.isWatched(target.templateId))
        XCTAssertEqual(target.evidenceLevel, min(100, evidence + MoveService.Tuning.watchEvidence))
        XCTAssertFalse(result.headline.isEmpty)
        let again = try option(.watch, on: target, game: game)
        XCTAssertFalse(again.isAvailable, "One watch a quarter")

        let turn = game.turnNumber
        game.turnNumber = turn + MoveService.Tuning.watchExtraTurns
        XCTAssertTrue(game.isWatched(target.templateId), "Still watched three turns on")
        game.turnNumber = turn + MoveService.Tuning.watchExtraTurns + 1
        XCTAssertFalse(game.isWatched(target.templateId), "The watch lapses after four turns")
    }

    func testANoticedWatchLeavesAGrudge() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try bystander(game)
        target.personalityParanoid = 100
        var noticed = 0, unnoticed = 0
        for seed in UInt64(1)...60 {
            setSeed(seed, game)
            game.turnNumber = Int(seed) + 1 // a new quarter: one watch each
            game.actionPoints = TodayLoop.hoursPerTurn
            target.disposition = 50
            target.grudgeLevel = 0
            let move = try option(.watch, on: target, game: game)
            XCTAssertNotNil(move.odds, "A paranoid target may notice")
            let result = try XCTUnwrap(moves.perform(move, game: game, context: nil))
            if result.succeeded {
                unnoticed += 1
                XCTAssertEqual(target.grudgeMagnitude, 0)
                XCTAssertEqual(target.disposition, 50)
            } else {
                noticed += 1
                XCTAssertEqual(target.grudgeMagnitude, MoveService.Tuning.watchNoticedGrudge)
                XCTAssertEqual(target.disposition, 50 + MoveService.Tuning.watchNoticedDisposition)
            }
        }
        XCTAssertGreaterThan(noticed, 0)
        XCTAssertGreaterThan(unnoticed, 0)
    }

    func testRewardAndWarnAlwaysLand() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try bystander(game)
        target.disposition = 50
        target.gratitudeLevel = 10
        target.fearLevel = 10
        target.grudgeLevel = 0
        let treasury = game.treasury

        let reward = try XCTUnwrap(moves.perform(try option(.reward, on: target, game: game), game: game, context: nil))
        XCTAssertTrue(reward.succeeded)
        XCTAssertNil(try option(.reward, on: target, game: game).odds, "A reward cannot fail")
        XCTAssertEqual(game.treasury, treasury - MoveService.Tuning.rewardTreasury)
        XCTAssertEqual(target.gratitudeLevel, 10 + MoveService.Tuning.rewardGratitude)
        XCTAssertEqual(target.disposition, 50 + MoveService.Tuning.rewardDisposition)

        let warn = try XCTUnwrap(moves.perform(try option(.warn, on: target, game: game), game: game, context: nil))
        XCTAssertTrue(warn.succeeded)
        XCTAssertEqual(target.fearLevel, 10 + MoveService.Tuning.warnFear)
        XCTAssertEqual(target.grudgeMagnitude, MoveService.Tuning.warnGrudge)
        XCTAssertEqual(target.disposition, 50 + MoveService.Tuning.rewardDisposition + MoveService.Tuning.warnDisposition)
        XCTAssertEqual(game.actionPoints, 0)
    }

    func testAPulledFileIsMarkedOnlyWhenThePullLands() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try bystander(game)
        var landed = 0, missed = 0
        XCTAssertNil(game.filePulledTurn(target.templateId))
        for seed in UInt64(1)...40 {
            setSeed(seed, game)
            game.turnNumber = Int(seed) + 1 // a new quarter, so a mark is this quarter's
            game.actionPoints = TodayLoop.hoursPerTurn
            let result = try XCTUnwrap(moves.perform(try option(.pullFile, on: target, game: game), game: game, context: nil))
            XCTAssertEqual(game.filePulledTurn(target.templateId) == game.turnNumber, result.succeeded,
                           "The file is marked pulled exactly when the pull lands")
            XCTAssertEqual(game.knowsIntentions(of: target.templateId), game.filePulledTurn(target.templateId) != nil)
            if result.succeeded { landed += 1 } else { missed += 1 }
        }
        XCTAssertGreaterThan(landed, 0)
        XCTAssertGreaterThan(missed, 0)
    }

    func testALandedAccusationPutsTheTargetUnderInvestigation() throws {
        let container = try SimulationFixtures.makeContainer()
        var landed = false
        for seed in UInt64(1)...20 where !landed {
            let game = makeGame(seed: seed, in: container.mainContext)
            let target = try rival(game)
            enableAll(target, game: game)
            let result = try XCTUnwrap(moves.perform(try option(.expose, on: target, game: game), game: game, context: nil))
            if result.succeeded {
                landed = true
                XCTAssertEqual(target.currentStatus, .underInvestigation)
                XCTAssertEqual(target.statusChangedTurn, game.turnNumber)
                XCTAssertNotEqual(game.primaryRival?.id, target.id, "The rival is suspended")
            } else {
                XCTAssertTrue(target.isRival, "A failed accusation makes an enemy")
            }
        }
        XCTAssertTrue(landed, "Strong evidence lands an accusation on some seed")
    }

    func testOfferADealNeedsTheEnginesStanding() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try rival(game)
        game.standing = MoveService.Tuning.dealStanding - 1
        let move = try option(.offerDeal, on: target, game: game)
        XCTAssertFalse(move.isAvailable)
        XCTAssertEqual(move.unavailableReason, "Requires Standing \(MoveService.Tuning.dealStanding)+ (you have \(game.standing))")

        game.standing = 80
        game.treasury = 80
        let open = try option(.offerDeal, on: target, game: game)
        XCTAssertTrue(open.isAvailable)
        XCTAssertNotNil(open.odds)
    }

    // MARK: - Organs and odds

    func testTheOrganHeadMovesTheOdds() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try bystander(game)
        let head = try XCTUnwrap(NomenklaturaService.shared.holder(of: MoveService.Organ.office.postId, in: game))
        let engine = MoveService.EngineOdds.cultivation(patron: target.isPatron, target: target, game: game)

        func lean(_ toward: Bool) {
            head.disposition = toward ? 100 : -100
            head.gratitudeLevel = toward ? 100 : 0
            head.fearLevel = toward ? 100 : 0
            head.grudgeLevel = toward ? 0 : -100
        }

        lean(true)
        XCTAssertEqual(moves.organReading(for: .meet, target: target, game: game).modifier, MoveService.Tuning.headWithYou)
        let with = try option(.meet, on: target, game: game)
        XCTAssertEqual(with.organHeadId, head.templateId)
        XCTAssertEqual(with.odds, Int((MoveService.moveOdds(engine: engine, modifier: 10) * 100).rounded()))
        XCTAssertTrue(with.detail.contains("\(head.name) is with you"), with.detail)

        lean(false)
        XCTAssertEqual(moves.organReading(for: .meet, target: target, game: game).modifier, MoveService.Tuning.headAgainstYou)
        let against = try option(.meet, on: target, game: game)
        XCTAssertEqual(against.odds, Int((MoveService.moveOdds(engine: engine, modifier: -15) * 100).rounded()))
        XCTAssertTrue(against.detail.contains("\(head.name) is against you"), against.detail)

        // The head of the organ that would act is the target of a hostile move.
        let fileHead = try XCTUnwrap(NomenklaturaService.shared.holder(of: MoveService.Organ.dataAdministration.postId, in: game)
                                     ?? NomenklaturaService.shared.holder(of: MoveService.Organ.stateSecurity.postId, in: game))
        XCTAssertEqual(moves.organReading(for: .pullFile, target: fileHead, game: game).modifier, MoveService.Tuning.headIsTarget)
    }

    func testTheOddsShownAreTheOddsPlayed() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try bystander(game)
        let head = try XCTUnwrap(NomenklaturaService.shared.holder(of: MoveService.Organ.office.postId, in: game))
        head.disposition = -100
        head.gratitudeLevel = 0
        head.grudgeLevel = -100
        target.personalityParanoid = 50
        target.personalityAmbitious = 50
        game.network = 40

        let runs = 400
        var landed = 0
        var shown: Int?
        for seed in UInt64(1)...UInt64(runs) {
            setSeed(seed, game)
            game.actionPoints = TodayLoop.hoursPerTurn
            target.disposition = 50
            // A meeting that lands adds network, and network moves the odds.
            game.network = 40
            let move = try option(.meet, on: target, game: game)
            shown = shown ?? move.odds
            XCTAssertEqual(move.odds, shown)
            if try XCTUnwrap(moves.perform(move, game: game, context: nil)).succeeded { landed += 1 }
        }
        let odds = Double(try XCTUnwrap(shown)) / 100
        XCTAssertLessThan(odds, MoveService.EngineOdds.cultivation(patron: false, target: target, game: game),
                          "A hostile head lowers the odds")
        XCTAssertEqual(Double(landed) / Double(runs), odds, accuracy: 0.08, "Meet lands at the odds shown")
    }

    func testAlignedEngineRollsAgreeWithTheMove() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let target = try bystander(game)
        let interaction = engineInteraction(MoveService.EngineId.meet)
        for seed in UInt64(1)...200 {
            setSeed(seed, game)
            target.disposition = 50
            let engine = MoveService.EngineOdds.cultivation(patron: false, target: target, game: game)
            let odds = MoveService.moveOdds(engine: engine, modifier: seed % 2 == 0 ? 10 : -25)
            let decided = moves.rollAligned(odds: odds, engineOdds: engine, game: game)
            let result = CharacterInteractionSystem.shared.executeCultivation(interaction, target: target, game: game)
            XCTAssertEqual(result.success, decided, "seed \(seed): the engine plays the move's outcome")
        }
    }

    // MARK: - The engines' odds mirrors

    private func engineInteraction(_ id: String) -> CharacterInteraction {
        CharacterInteraction(id: id, title: "Test", description: "Test", category: .intelligence,
                             riskLevel: .low, costAP: 1, effects: [:],
                             successNarratives: ["ok"], failureNarratives: ["no"])
    }

    /// Seeds whose engine roll falls just below and just above `chance`.
    private func seedsAround(_ chance: Double, game: Game) -> (below: UInt64?, above: UInt64?) {
        var below: UInt64?, above: UInt64?
        for seed in UInt64(1)...20_000 where below == nil || above == nil {
            var rng = SeededRNG(seed: seed)
            let roll = Double.random(in: 0...1, using: &rng)
            if below == nil, roll < chance, roll >= chance - 0.02 { below = seed }
            if above == nil, roll >= chance, roll < chance + 0.02 { above = seed }
        }
        return (below, above)
    }

    /// The engine lands for a roll just under the mirrored chance and misses
    /// for one just over it.
    private func assertMirror(_ chance: Double, _ label: String, game: Game,
                              reset: () -> Void, engine: () -> Bool) {
        let (below, above) = seedsAround(chance, game: game)
        if chance > 0.02, let below {
            reset()
            setSeed(below, game)
            XCTAssertTrue(engine(), "\(label): a roll just under \(chance) lands")
        }
        if chance < 0.98, let above {
            reset()
            setSeed(above, game)
            XCTAssertFalse(engine(), "\(label): a roll just over \(chance) misses")
        }
    }

    func testEngineOddsMatchTheEngines() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let system = CharacterInteractionSystem.shared
        let theRival = try rival(game)
        let plain = try bystander(game)
        let patron = try XCTUnwrap(game.characters.first { $0.isPatron })

        for target in [theRival, plain] {
            for disposition in [10, 30, 50, 70] {
                for paranoid in [30, 80] {
                    for ambitious in [40, 80] {
                        for network in [40, 55, 65] {
                            for protected in [false, true] {
                                func reset() {
                                    target.disposition = disposition
                                    target.personalityParanoid = paranoid
                                    target.personalityAmbitious = ambitious
                                    target.hasProtection = protected
                                    target.isRival = target.id == theRival.id
                                    game.network = network
                                }
                                reset()
                                let label = "\(target.name) d\(disposition) p\(paranoid) a\(ambitious) n\(network) prot \(protected)"
                                assertMirror(MoveService.EngineOdds.cultivation(patron: false, target: target, game: game),
                                             "meet \(label)", game: game, reset: reset) {
                                    system.executeCultivation(engineInteraction(MoveService.EngineId.meet), target: target, game: game).success
                                }
                                reset()
                                assertMirror(MoveService.EngineOdds.investigation(target: target, game: game),
                                             "pull \(label)", game: game, reset: reset) {
                                    system.executeInvestigation(engineInteraction(MoveService.EngineId.pullFile), target: target, game: game).success
                                }
                                for evidence in [10, 35, 70] {
                                    for count in [0, 2] {
                                        func resetAccusation() {
                                            reset()
                                            target.evidenceLevel = evidence
                                            target.denouncementCount = count
                                        }
                                        resetAccusation()
                                        assertMirror(MoveService.EngineOdds.denouncement(target: target, game: game),
                                                     "expose \(label) e\(evidence) c\(count)", game: game, reset: resetAccusation) {
                                            system.executeDenouncement(engineInteraction(MoveService.EngineId.expose), target: target, game: game).success
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Strengthen Bond with the patron.
        for disposition in [10, 50, 70] {
            func reset() { patron.disposition = disposition; game.network = 40 }
            reset()
            assertMirror(MoveService.EngineOdds.cultivation(patron: true, target: patron, game: game),
                         "meet the patron d\(disposition)", game: game, reset: reset) {
                system.executeCultivation(engineInteraction(MoveService.EngineId.meetPatron), target: patron, game: game).success
            }
        }

        // A co-opt on every path.
        for paranoid in [10, 50, 90] {
            for path in CooptPath.allCases {
                func reset() {
                    theRival.personalityParanoid = paranoid
                    theRival.isRival = true
                    game.standing = 80
                    game.treasury = 80
                    game.network = 80
                }
                reset()
                assertMirror(MoveService.EngineOdds.coopt(path, target: theRival),
                             "deal \(path) p\(paranoid)", game: game, reset: reset) {
                    system.cooptRival(targetId: theRival.id, path: path, in: game).success
                }
            }
        }
    }
}
