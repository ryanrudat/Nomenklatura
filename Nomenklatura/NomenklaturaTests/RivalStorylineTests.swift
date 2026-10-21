//
//  RivalStorylineTests.swift
//  NomenklaturaTests
//
//  Core-loop redesign, step 1 (plan "the playable slice" §6): the rival's
//  challenge. Owned by lane E.
//
//  - Unit: every act transition and all four endings, set up directly with
//    the rolls forced (a stream whose next draw is known); the office table
//    covers every post; no pronouns in the beats; the probe's stakeholders
//    are exactly what answering records.
//  - Smoke: the two new-loop strategies × seeds 1–3, ten turns.
//  - Determinism: the same seed twice gives the same stats, ledger, opinion
//    records and storyline state.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class RivalStorylineTests: XCTestCase {

    /// Integrator: set true once lanes B, C and D are merged (Morning cards,
    /// 2–4 Agenda issues through TodayService, moves). Until then the
    /// assertions that need them are skipped.
    private static let todayLanesIntegrated = true

    private let storyline = StorylineService.shared
    private let board = NomenklaturaService.shared

    // MARK: - Fixtures

    private func makeGame(seed: UInt64 = 11, loop: TurnLoop = .today, in context: ModelContext) -> Game {
        GameBootstrapService.shared.createNewGame(
            campaignId: "storyline_test_\(seed)",
            factionId: "old_guard",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: seed,
            turnLoop: loop
        )
    }

    private func state(_ game: Game) throws -> RivalStorylineState {
        try XCTUnwrap(storyline.state(in: game), "the storyline has begun")
    }

    private func edit(_ game: Game, _ change: (inout RivalStorylineState) -> Void) throws {
        var current = try state(game)
        change(&current)
        storyline.save(current, in: game)
    }

    private func character(_ templateId: String?, _ game: Game) throws -> GameCharacter {
        try XCTUnwrap(game.characters.first { $0.templateId == templateId }, "missing \(templateId ?? "nil")")
    }

    /// A stream whose next 1...100 draw satisfies `accept`.
    private func stream(where accept: (Int) -> Bool) throws -> SeededRNG {
        for seed: UInt64 in 1...10_000 {
            var probe = SeededRNG(seed: seed)
            if accept(Int.random(in: 1...100, using: &probe)) { return SeededRNG(seed: seed) }
        }
        throw XCTSkip("no seed found")
    }

    /// Two Standing Committee members the rival could court (not the rival,
    /// not the patron), in the committee's order.
    private func committeeMembers(_ game: Game, apartFrom rival: GameCharacter) throws -> [GameCharacter] {
        let committee = try XCTUnwrap(game.standingCommittee)
        let members = committee.fullMemberIds.compactMap { id in game.characters.first { $0.templateId == id } }
            .filter { $0.id != rival.id && !$0.isPatron && $0.isActive }
        guard members.count >= 2 else { throw XCTSkip("the committee has fewer than two members to court") }
        return members
    }

    /// Set a character firmly against the player (stance well under 60).
    private func sour(_ character: GameCharacter) {
        character.disposition = -40
        character.gratitudeLevel = 0
        character.grudgeLevel = -20
    }

    /// Set a character firmly with the player (stance at or over 60).
    private func sweeten(_ character: GameCharacter) {
        character.disposition = 100
        character.gratitudeLevel = 100
        character.grudgeLevel = 0
    }

    /// Begin the storyline and run the nights until the courting act, with
    /// the probe left unanswered.
    private func courtingGame(in context: ModelContext) throws -> (Game, GameCharacter) {
        let game = makeGame(in: context)
        let rival = try XCTUnwrap(game.primaryRival)
        storyline.beginDay(game: game)
        storyline.advanceNight(game: game)          // night 1: the speech
        game.turnNumber = 2
        game.rng = try stream { $0 >= 95 }          // the first courting is refused
        storyline.advanceNight(game: game)          // night 2: the probe runs, courting begins
        XCTAssertEqual(try state(game).act, .courting)
        return (game, rival)
    }

    /// The storyline with a two-member bloc on night 5: the plenum is called.
    private func plenumGame(in context: ModelContext) throws -> (Game, GameCharacter, [GameCharacter]) {
        let (game, rival) = try courtingGame(in: context)
        let bloc = Array(try committeeMembers(game, apartFrom: rival).prefix(2))
        for member in bloc { sour(member) }
        try edit(game) { $0.blocIds = bloc.map(\.templateId) }
        game.turnNumber = 5
        storyline.advanceNight(game: game)
        return (game, rival, bloc)
    }

    // MARK: - The office table

    func testTheOfficeTableNamesEveryPost() {
        let posts = Set(NomenklaturaCatalog.posts.map(\.id))
        for post in NomenklaturaCatalog.posts {
            XCTAssertNotNil(RivalStorylineContent.office(forPostId: post.id), "the office table names \(post.id)")
        }
        XCTAssertEqual(Set(RivalStorylineContent.postOffices.keys), posts, "the table names only catalog posts")
        for office in RivalOffice.allCases {
            XCTAssertNotNil(RivalStorylineContent.officeText[office], "\(office) has its two beats")
        }
        // Every group a rival can hold (the posts of rank 5 and up with votes)
        // has its own beats, not the default's.
        let rivalPosts = NomenklaturaCatalog.posts.filter { $0.rank >= 5 && !$0.isSidelining }
        let groups = Set(rivalPosts.compactMap { RivalStorylineContent.office(forPostId: $0.id) })
        XCTAssertTrue(groups.isSuperset(of: [.discipline, .organization, .propaganda, .plan, .military]),
                      "the five office groups are all reachable by a rival: \(groups)")
    }

    func testTheRivalsOfficeComesFromTheRivalsPost() throws {
        for seed: UInt64 in [1, 2, 3, 11] {
            let container = try SimulationFixtures.makeContainer()
            let game = makeGame(seed: seed, in: container.mainContext)
            let rival = try XCTUnwrap(game.primaryRival)
            storyline.beginDay(game: game)
            let office = try state(game).office
            XCTAssertEqual(office, RivalStorylineContent.office(of: rival, game: game))
            if let post = board.post(heldBy: rival, in: game) {
                XCTAssertEqual(office, RivalStorylineContent.office(forPostId: post.id),
                               "seed \(seed): the office is the post's group (\(post.id))")
            }
        }
    }

    // MARK: - No pronouns

    private static let pronoun = try! NSRegularExpression(pattern: "\\b(he|she|his|her|him|hers|himself|herself)\\b",
                                                          options: [.caseInsensitive])

    private func assertNoPronouns(_ text: String, _ context: String, file: StaticString = #filePath, line: UInt = #line) {
        let range = NSRange(text.startIndex..., in: text)
        XCTAssertNil(Self.pronoun.firstMatch(in: text, range: range), "\(context): \"\(text)\" uses a pronoun", file: file, line: line)
    }

    func testTheBeatsUseNoPronouns() throws {
        for template in RivalStorylineContent.allTemplates {
            assertNoPronouns(template, "template")
        }
        // And as filled in a played storyline.
        let container = try SimulationFixtures.makeContainer()
        let (game, _, _) = try plenumGame(in: container.mainContext)
        game.turnNumber = 6
        var texts: [String] = []
        for issue in storyline.agendaIssues(game: game) {
            texts += [issue.title, issue.body] + issue.options.flatMap { [$0.label, $0.detail ?? ""] + $0.costLines }
        }
        for beat in try state(game).beats {
            texts += [beat.headline, beat.detail, beat.rumor ?? ""]
        }
        for move in game.activeRivalMoves {
            texts += [move.headline, move.body] + move.counterOptions.flatMap { [$0.label, $0.description] }
        }
        XCTAssertFalse(texts.isEmpty)
        for text in texts {
            assertNoPronouns(text, "filled")
            XCTAssertFalse(text.contains("{"), "\"\(text)\" has an unfilled placeholder")
        }
    }

    // MARK: - Act 1: the probe

    func testTheProbeNamesTheClosestAllyWithThreeAnswers() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try XCTUnwrap(game.primaryRival)
        _ = try XCTUnwrap(game.patron, "the cast has a patron")

        // The ally, worked out independently: highest stance, not the patron
        // or the rival, cast order on ties.
        let order = board.castOrder(game)
        let expected = game.todayPrincipals()
            .filter { $0.id != rival.id && !$0.isPatron }
            .max { lhs, rhs in
                let l = storyline.stance(of: lhs, game: game), r = storyline.stance(of: rhs, game: game)
                return l != r ? l < r : (order[lhs.id] ?? 0) > (order[rhs.id] ?? 0)
            }

        storyline.beginDay(game: game)
        let begun = try state(game)
        XCTAssertEqual(begun.rivalId, rival.templateId, "the rival is the game's primary rival")
        XCTAssertEqual(begun.startedTurn, 1)
        XCTAssertEqual(begun.act, .probe)
        XCTAssertEqual(begun.allyId, expected?.templateId)

        let issues = storyline.agendaIssues(game: game)
        let probe = try XCTUnwrap(issues.first { $0.id == StorylineService.probeIssueId })
        XCTAssertEqual(probe.source, .storyline)
        XCTAssertEqual(probe.presenterId, begun.allyId, "the ally brings the problem")
        XCTAssertEqual(probe.options.map(\.id),
                       [StorylineService.defendOptionId, StorylineService.letRunOptionId, StorylineService.askPatronOptionId])
        let ask = try XCTUnwrap(probe.options.last)
        XCTAssertNotNil(ask.odds, "asking the patron can fail")
        XCTAssertEqual(ask.statEffects["patronFavor"], StorylineService.Tuning.patronFavorCost, "a debt to the patron")
        for option in probe.options {
            let hasCost = option.stakeholders.contains { $0.stanceDelta < 0 } || option.statEffects.values.contains { $0 < 0 }
                || !option.costLines.isEmpty
            XCTAssertTrue(hasCost, "\(option.id) names a loser or a cost")
        }

        // Day 2 still shows it; day 3 does not.
        game.turnNumber = 2
        XCTAssertTrue(storyline.agendaIssues(game: game).contains { $0.id == StorylineService.probeIssueId })
        game.turnNumber = 3
        XCTAssertFalse(storyline.agendaIssues(game: game).contains { $0.id == StorylineService.probeIssueId })
    }

    /// Each answer's stakeholder effects are exactly the opinion change the
    /// answer makes (the feeling term the opinion recorder diffs), and no
    /// other principal moves.
    func testTheProbesStakeholdersAreWhatTheAnswerRecords() throws {
        for (optionId, buriedWanted) in [(StorylineService.defendOptionId, true), (StorylineService.letRunOptionId, true),
                                         (StorylineService.askPatronOptionId, true), (StorylineService.askPatronOptionId, false)] {
            let container = try SimulationFixtures.makeContainer()
            let game = makeGame(in: container.mainContext)
            storyline.beginDay(game: game)
            let issue = try XCTUnwrap(storyline.agendaIssues(game: game).first { $0.id == StorylineService.probeIssueId })
            let option = try XCTUnwrap(issue.options.first { $0.id == optionId })
            let ally = try character(issue.presenterId, game)
            let principals = game.todayPrincipals()
            let before = Dictionary(uniqueKeysWithValues: principals.map { ($0.templateId, OpinionRecorder.feelingTerm(of: $0)) })
            let elite = game.eliteLoyalty, evidence = ally.evidenceLevel, favor = game.patronFavor
            // The patron's odds are 20–85: a draw of 5 or less buries the probe, 96 or more fails.
            game.rng = try stream { buriedWanted ? $0 <= 5 : $0 >= 96 }

            let outcome = storyline.answer(issue: issue, option: option, game: game)
            XCTAssertFalse(outcome.isEmpty, "\(optionId): the answer says what happened")

            for principal in principals {
                let delta = OpinionRecorder.feelingTerm(of: principal) - (before[principal.templateId] ?? 0)
                let predicted = option.stakeholders.first { $0.characterId == principal.templateId }?.stanceDelta ?? 0
                XCTAssertEqual(Int(delta.rounded()), predicted, "\(optionId): \(principal.name) moved as the card said")
            }
            let answered = try state(game)
            switch optionId {
            case StorylineService.defendOptionId:
                XCTAssertEqual(answered.probeAnswer, .defend)
                XCTAssertEqual(game.eliteLoyalty, max(0, elite + StorylineService.Tuning.defendEliteCost))
                XCTAssertEqual(ally.evidenceLevel, evidence, "a defended ally is spared the cost")
            case StorylineService.letRunOptionId:
                XCTAssertEqual(answered.probeAnswer, .letRun)
                XCTAssertEqual(ally.evidenceLevel, min(100, evidence + StorylineService.Tuning.probeEvidence), "the probe costs the ally")
            default:
                XCTAssertEqual(answered.probeAnswer, .askPatron)
                XCTAssertEqual(answered.patronDebtTurn, 1, "the debt is recorded")
                XCTAssertEqual(game.patronFavor, max(0, favor + StorylineService.Tuning.patronFavorCost))
                let buried = try XCTUnwrap(answered.patronBuriedProbe)
                XCTAssertEqual(buried, buriedWanted, "the roll decides whether the patron's call takes")
                XCTAssertEqual(ally.evidenceLevel, buried ? evidence : min(100, evidence + StorylineService.Tuning.probeEvidence))
            }
            XCTAssertTrue(storyline.agendaIssues(game: game).isEmpty, "\(optionId): the probe is answered once")
        }
    }

    // MARK: - Act 1: the public challenge

    func testNightOneAppendsTheSpeechAsARivalMove() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try XCTUnwrap(game.primaryRival)
        storyline.beginDay(game: game)
        storyline.advanceNight(game: game)

        let begun = try state(game)
        let moveId = try XCTUnwrap(begun.challengeMoveId)
        let move = try XCTUnwrap(game.activeRivalMoves.first { $0.id.uuidString == moveId })
        XCTAssertEqual(move.rivalCharacterId, rival.id)
        XCTAssertEqual(move.createdTurn, 2, "the public challenge is turn 2's")
        XCTAssertEqual(move.deadlineTurn, 2 + BalanceConfig.rivalMoveDeadlineTurns)
        XCTAssertEqual(move.pendingEffect.stat, "standing")
        XCTAssertEqual(move.counterOptions.count, 3)
        XCTAssertEqual(game.activeRivalMoves.filter { $0.rivalCharacterId == rival.id && !$0.resolution.isResolved }.count, 1,
                       "the Desk shows one card from the rival")
        XCTAssertEqual(move.headline, RivalStorylineContent.fill(RivalStorylineContent.text(for: begun.office).speechHeadline,
                                                                 ["rival": rival.name]))
        XCTAssertEqual(begun.act, .probe, "night 1 stays in the probe")

        // Morning 2 reports it.
        game.turnNumber = 2
        let cards = storyline.morningCards(game: game)
        XCTAssertTrue(cards.contains { $0.headline == move.headline && $0.faceId == rival.templateId })

        // The existing code expires it: 1.5× its pending effect.
        let standing = game.standing
        game.turnNumber = move.deadlineTurn + 1
        RivalMoveGenerator.shared.processTurn(for: game)
        let expired = try XCTUnwrap(game.activeRivalMoves.first { $0.id == move.id })
        XCTAssertEqual(expired.resolution, .expired)
        XCTAssertEqual(game.standing, max(0, standing + Int((StorylineService.Tuning.speechStanding * 1.5).rounded())))
    }

    func testTheSpeechResolvesThroughTheCounterCode() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        storyline.beginDay(game: game)
        storyline.advanceNight(game: game)
        let moveId = try XCTUnwrap(try state(game).challengeMoveId)
        let move = try XCTUnwrap(game.activeRivalMoves.first { $0.id.uuidString == moveId })
        RivalMoveGenerator.shared.resolve(move: move, with: move.counterOptions[0], in: game)
        guard case .countered? = game.activeRivalMoves.first(where: { $0.id == move.id })?.resolution else {
            return XCTFail("the speech is countered")
        }
    }

    // MARK: - Act 2: courting

    func testAnUnansweredProbeRunsOnNightTwoAndCourtingBegins() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        storyline.beginDay(game: game)
        let ally = try character(try state(game).allyId, game)
        let evidence = ally.evidenceLevel
        storyline.advanceNight(game: game)
        game.turnNumber = 2
        storyline.advanceNight(game: game)

        let after = try state(game)
        XCTAssertEqual(after.probeAnswer, .letRun, "the probe ran by default")
        XCTAssertEqual(after.act, .courting)
        XCTAssertEqual(after.courtships.count, 1, "night 2 is the first courting night")
        XCTAssertEqual(ally.evidenceLevel, min(100, evidence + StorylineService.Tuning.probeEvidence))
        XCTAssertTrue(after.beats.contains { $0.kind == .probeRan && $0.turn == 2 })
    }

    func testCourtingOrderExcludesThePatronAndTheLoyal() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try XCTUnwrap(game.primaryRival)
        storyline.beginDay(game: game)
        let members = try committeeMembers(game, apartFrom: rival)
        sweeten(members[0])
        let candidates = storyline.courtingCandidates(game: game)
        XCTAssertFalse(candidates.contains { $0.id == members[0].id }, "a member at 60 or more is not courted")
        XCTAssertFalse(candidates.contains { $0.isPatron || $0.id == rival.id })
        let stances = candidates.map { storyline.stance(of: $0, game: game) }
        XCTAssertEqual(stances, stances.sorted(), "lowest stance first")
        XCTAssertTrue(stances.allSatisfy { $0 < StorylineService.Tuning.loyalStance })
    }

    func testTheCourtingFormula() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        let rival = try XCTUnwrap(game.primaryRival)
        rival.personalityAmbitious = 80
        XCTAssertEqual(storyline.courtingChance(targetStance: 55, rival: rival), 58)
        XCTAssertEqual(storyline.courtingChance(targetStance: 0, rival: rival), 90, "clamped high")
        XCTAssertEqual(storyline.courtingChance(targetStance: 100, rival: rival), 13)
        rival.personalityAmbitious = 0
        XCTAssertEqual(storyline.courtingChance(targetStance: 100, rival: rival), 10, "clamped low")
    }

    func testASuccessfulCourtingJoinsTheBlocAsARumor() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival) = try courtingGame(in: container.mainContext)
        let target = try XCTUnwrap(storyline.nextCourtingTarget(game: game))
        let disposition = target.disposition
        let chance = storyline.courtingChance(targetStance: storyline.stance(of: target, game: game), rival: rival)
        game.turnNumber = 3
        game.rng = try stream { $0 <= 5 }
        storyline.advanceNight(game: game)

        let after = try state(game)
        XCTAssertEqual(after.blocIds, [target.templateId])
        XCTAssertEqual(target.disposition, max(-100, disposition + StorylineService.Tuning.joinDisposition),
                       "joining costs the player disposition")
        let courtship = try XCTUnwrap(after.courtships.last)
        XCTAssertTrue(courtship.joined)
        XCTAssertFalse(courtship.known, "nobody watches the rival or the member")
        XCTAssertEqual(courtship.chance, chance, "the one formula")

        game.turnNumber = 4
        let card = try XCTUnwrap(storyline.morningCards(game: game).first { $0.id.contains("court:") })
        XCTAssertEqual(card.headline, "Rumor: \(RivalStorylineContent.courtingRumor)")
        XCTAssertNil(card.faceId, "a rumor has no face")
        XCTAssertEqual(storyline.rivalFront(game: game)?.status, RivalStorylineContent.frontBlocRumor)
    }

    func testCourtingIsSeenWithTheRivalsFilePulled() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival) = try courtingGame(in: container.mainContext)
        game.markFilePulled(rival.templateId)
        let target = try XCTUnwrap(storyline.nextCourtingTarget(game: game))
        game.turnNumber = 3
        game.rng = try stream { $0 <= 5 }
        storyline.advanceNight(game: game)
        XCTAssertEqual(try state(game).courtships.last?.known, true)

        game.turnNumber = 4
        let card = try XCTUnwrap(storyline.morningCards(game: game).first { $0.id.contains("court:") })
        XCTAssertEqual(card.faceId, target.templateId)
        XCTAssertFalse(card.headline.hasPrefix("Rumor"))
        let front = try XCTUnwrap(storyline.rivalFront(game: game))
        XCTAssertEqual(front.status, "Building a bloc: 1 of the 2 needed")
        XCTAssertEqual(front.clock, "Plenum call in 1 quarter")
        XCTAssertEqual(front.faceId, rival.templateId)
    }

    func testARefusedCourtingLeavesTheBlocAlone() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, _) = try courtingGame(in: container.mainContext)
        game.turnNumber = 3
        game.rng = try stream { $0 >= 95 }
        storyline.advanceNight(game: game)
        let after = try state(game)
        XCTAssertTrue(after.blocIds.isEmpty)
        XCTAssertEqual(after.courtships.last?.joined, false)
        XCTAssertTrue(after.beats.contains { $0.kind == .refused && $0.turn == 3 })
    }

    func testABlocMemberWhoComesToTheLoyalLineDefects() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival) = try courtingGame(in: container.mainContext)
        let members = try committeeMembers(game, apartFrom: rival)
        try edit(game) { $0.blocIds = [members[0].templateId, members[1].templateId] }
        sour(members[1])
        sweeten(members[0])
        game.turnNumber = 3
        game.rng = try stream { $0 >= 95 }
        storyline.advanceNight(game: game)
        let after = try state(game)
        XCTAssertEqual(after.blocIds, [members[1].templateId], "the member at 60 or more left the bloc")
        XCTAssertTrue(after.beats.contains { $0.kind == .defected && $0.faceId == members[0].templateId })
    }

    // MARK: - Act 3: the plenum

    func testNightFiveCallsThePlenumWithABlocOfTwo() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival, bloc) = try plenumGame(in: container.mainContext)

        let after = try state(game)
        XCTAssertEqual(after.act, .plenumCalled)
        XCTAssertEqual(after.plenumCalledTurn, 5)
        XCTAssertEqual(after.plenumConvenesTurn, 7, "the vote lands on night 7")
        let plan = try XCTUnwrap(board.board(in: game)?.scheduledPlenum)
        XCTAssertEqual(plan.organizerIds, ([rival] + bloc).map(\.id.uuidString), "the rival, then the bloc")
        XCTAssertEqual(plan.convenesTurn, 7)
        XCTAssertTrue(plan.leaked, "called in the open")
        XCTAssertEqual(plan.opening, RivalStorylineContent.plenumOpening)

        // Day 6: the plenum on the Agenda, priced.
        game.turnNumber = 6
        game.actionPoints = TodayLoop.hoursPerTurn
        let issue = try XCTUnwrap(storyline.agendaIssues(game: game).first { $0.id == StorylineService.plenumIssueId })
        let ids = issue.options.map(\.id)
        XCTAssertEqual(ids.first, StorylineService.lobbyOptionId)
        XCTAssertTrue(ids.contains(StorylineService.preemptOptionId))
        XCTAssertTrue(ids.contains(StorylineService.postponeOptionId), "a decree charge is left")
        let lobby = try XCTUnwrap(issue.options.first)
        XCTAssertTrue(lobby.label.contains("both Hours"))
        let preempt = try XCTUnwrap(issue.options.first { $0.id == StorylineService.preemptOptionId })
        let organizers = ([rival] + bloc)
        XCTAssertEqual(preempt.odds, board.preemptChance(organizers: organizers, board: try XCTUnwrap(board.board(in: game)), game: game))
        XCTAssertEqual(preempt.statEffects["network"], BalanceConfig.gambitPreemptNetworkCost)
        let front = try XCTUnwrap(storyline.rivalFront(game: game))
        XCTAssertEqual(front.clock, "Plenum in 1 quarter")
    }

    func testTheEveOfTheVoteIsOnTheMorning() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival, bloc) = try plenumGame(in: container.mainContext)
        game.turnNumber = 6
        storyline.advanceNight(game: game)
        XCTAssertEqual(try state(game).act, .plenumCalled, "night 6: the vote is still ahead")
        game.turnNumber = 7
        let card = try XCTUnwrap(storyline.morningCards(game: game).first { $0.id.contains("plenum_eve:") })
        XCTAssertEqual(card.headline, RivalStorylineContent.plenumEveHeadline)
        XCTAssertEqual(card.faceId, rival.templateId)
        let called = try XCTUnwrap(try state(game).beats.first { $0.kind == .plenumCalled })
        XCTAssertTrue(called.detail.hasPrefix("\(rival.name) and \(RivalStorylineContent.list(bloc.map(\.name))) have called"))
    }

    func testNightFiveWithoutABlocEndsSustained() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival) = try courtingGame(in: container.mainContext)
        let members = try committeeMembers(game, apartFrom: rival)
        sour(members[0])
        try edit(game) { $0.blocIds = [members[0].templateId] }
        game.turnNumber = 5
        storyline.advanceNight(game: game)
        let after = try state(game)
        XCTAssertEqual(after.ending, .sustained, "the bloc did not hold")
        XCTAssertEqual(after.endedTurn, 5)
        XCTAssertNil(board.board(in: game)?.scheduledPlenum)
        XCTAssertTrue(after.beats.contains { $0.kind == .ending && $0.headline == RivalStorylineContent.blocBrokeHeadline })
    }

    func testLobbyingSpendsBothHours() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, _, _) = try plenumGame(in: container.mainContext)
        game.turnNumber = 6
        game.actionPoints = TodayLoop.hoursPerTurn
        let issue = try XCTUnwrap(storyline.agendaIssues(game: game).first { $0.id == StorylineService.plenumIssueId })
        let lobby = try XCTUnwrap(issue.options.first { $0.id == StorylineService.lobbyOptionId })
        let principals = game.todayPrincipals()
        let before = Dictionary(uniqueKeysWithValues: principals.map { ($0.templateId, OpinionRecorder.feelingTerm(of: $0)) })
        _ = storyline.answer(issue: issue, option: lobby, game: game)
        XCTAssertEqual(game.actionPoints, 0, "lobbying is both Hours")
        XCTAssertEqual(board.board(in: game)?.scheduledPlenum?.lobbied, true)
        for effect in lobby.stakeholders {
            guard let principal = principals.first(where: { $0.templateId == effect.characterId }) else { continue }
            let delta = OpinionRecorder.feelingTerm(of: principal) - (before[effect.characterId] ?? 0)
            XCTAssertEqual(Int(delta.rounded()), effect.stanceDelta, "\(principal.name) moved as the card said")
        }
        XCTAssertFalse(storyline.agendaIssues(game: game).contains { $0.id == StorylineService.plenumIssueId },
                       "answered once")
    }

    func testPostponingSpendsADecreeAndMovesTheVote() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, _, _) = try plenumGame(in: container.mainContext)
        game.turnNumber = 6
        let charges = game.decreeChargesRemaining
        let issue = try XCTUnwrap(storyline.agendaIssues(game: game).first { $0.id == StorylineService.plenumIssueId })
        let postpone = try XCTUnwrap(issue.options.first { $0.id == StorylineService.postponeOptionId })
        _ = storyline.answer(issue: issue, option: postpone, game: game)
        XCTAssertEqual(game.decreeChargesRemaining, charges - 1)
        XCTAssertEqual(board.board(in: game)?.scheduledPlenum?.convenesTurn, 7 + BalanceConfig.gambitPostponeTurns)

        // Night 7: no vote, the storyline waits.
        game.turnNumber = 7
        storyline.advanceNight(game: game)
        XCTAssertEqual(try state(game).act, .plenumCalled, "the plenum is still pending")
    }

    // MARK: - The endings

    func testExposedEndsTheStorylineAtTheNextNight() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival, _) = try plenumGame(in: container.mainContext)
        rival.status = CharacterStatus.underInvestigation.rawValue
        game.turnNumber = 6
        storyline.advanceNight(game: game)
        let after = try state(game)
        XCTAssertEqual(after.ending, .exposed)
        XCTAssertEqual(after.endedTurn, 6)
        XCTAssertNil(board.board(in: game)?.scheduledPlenum, "the rival's plenum is off")

        // Ended means ended.
        game.turnNumber = 7
        storyline.advanceNight(game: game)
        XCTAssertEqual(try state(game), after)
        XCTAssertTrue(storyline.agendaIssues(game: game).isEmpty)
    }

    func testADenunciationThatLandedExposesTheRival() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival) = try courtingGame(in: container.mainContext)
        rival.denouncedByPlayer = true
        rival.lastDenouncedTurn = 3
        game.turnNumber = 3
        storyline.advanceNight(game: game)
        XCTAssertEqual(try state(game).ending, .exposed)
        XCTAssertEqual(try state(game).courtships.count, 1, "no courting once exposed")
    }

    func testADealTakenBindsTheRival() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival, _) = try plenumGame(in: container.mainContext)
        game.flags.append("bound_ally_until_turn_\(game.turnNumber + 20)_target_\(rival.id.uuidString)")
        rival.isRival = false
        game.invalidateCharacterRoleCaches()
        game.turnNumber = 6
        storyline.advanceNight(game: game)
        let after = try state(game)
        XCTAssertEqual(after.ending, .bound)
        XCTAssertNil(board.board(in: game)?.scheduledPlenum, "the bound rival's plenum is called off")

        // The ending card is the next Morning's.
        game.turnNumber = 7
        let card = try XCTUnwrap(storyline.morningCards(game: game).first { $0.id.contains("ending:") })
        XCTAssertEqual(card.importance, 10)
        XCTAssertEqual(storyline.rivalFront(game: game)?.status, "\(rival.name) is bound to you by a deal")
    }

    func testAPlenumThatFailsSustainsYou() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival, bloc) = try plenumGame(in: container.mainContext)
        game.turnNumber = 7
        try vote(game, organizers: [rival] + bloc, withYou: 100, against: 50)
        storyline.advanceNight(game: game)
        let after = try state(game)
        XCTAssertEqual(after.ending, .sustained)
        XCTAssertEqual(after.endedTurn, 7)
        XCTAssertFalse(game.hasStagedRemoval)
        game.turnNumber = 8
        let card = try XCTUnwrap(storyline.morningCards(game: game).first { $0.id.contains("ending:") })
        XCTAssertEqual(card.headline, RivalStorylineContent.sustainedVoteHeadline, "Morning 8 reports the ending")
    }

    func testAPlenumThatLapsesSustainsYou() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, _, _) = try plenumGame(in: container.mainContext)
        // The organizers count again and let it lapse: the plan is gone, no vote.
        var nomenklatura = try XCTUnwrap(board.board(in: game))
        nomenklatura.scheduledPlenum = nil
        board.save(nomenklatura, in: game)
        game.turnNumber = 7
        storyline.advanceNight(game: game)
        XCTAssertEqual(try state(game).ending, .sustained)
        XCTAssertTrue(try state(game).beats.contains { $0.headline == RivalStorylineContent.sustainedLapsedHeadline })
    }

    func testAPlenumThatRemovesYouEndsRemoved() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival, bloc) = try plenumGame(in: container.mainContext)
        game.turnNumber = 7
        try vote(game, organizers: [rival] + bloc, withYou: 40, against: 110)
        XCTAssertTrue(game.hasStagedRemoval, "the existing gambit staged the removal")
        storyline.advanceNight(game: game)
        XCTAssertEqual(try state(game).ending, .removed)
        let ladder = CampaignLoader.shared.currentCampaign().ladder
        let check = GameEngine.shared.checkGameEndConditions(game: game, ladder: ladder)
        XCTAssertTrue(check.gameOver, "the existing loss path ends the game")
        XCTAssertEqual(check.result, .lost)
    }

    func testARemovalThatPassesToTheHeirSaysSoOnTheMorning() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival, bloc) = try plenumGame(in: container.mainContext)
        let heir = try XCTUnwrap(game.characters.first { character in
            character.isAlive && character.isActive && character.id != rival.id
                && !bloc.contains { $0.id == character.id } && character.id != game.patron?.id
        })
        game.designateHeir(heir, relationship: .protege)
        game.standing = 60
        game.turnNumber = 7
        try vote(game, organizers: [rival] + bloc, withYou: 40, against: 110)
        storyline.advanceNight(game: game)
        let fallen = SuccessionHandoverService.shared.record(in: game).currentRulerName
        let check = GameEngine.shared.checkGameEndConditions(game: game, ladder: CampaignLoader.shared.currentCampaign().ladder)
        XCTAssertTrue(check.allowsHeirSuccession, "a named heir can take the line")
        // As ContentView's heir path does after the night.
        XCTAssertTrue(game.processSuccessionToHeir())
        XCTAssertFalse(game.hasStagedRemoval, "the removal is spent")

        game.turnNumber = 8
        let cards = MorningService.cards(game: game)
        let vote = try XCTUnwrap(cards.firstIndex { $0.id.contains("ending:removed") }, "Morning 8 reports the vote")
        let succession = try XCTUnwrap(cards.firstIndex { $0.id == "succession:7" }, "and who holds the chair")
        XCTAssertLessThan(vote, succession, "the vote, then the heir")
        let card = cards[succession]
        XCTAssertEqual(card.headline, "\(heir.name) takes the chair")
        XCTAssertTrue(card.because?.contains(fallen) == true, "the card names the fallen reign: \(card.because ?? "")")
        XCTAssertTrue(card.because?.contains("You play on as \(heir.name)") == true)
        XCTAssertEqual(card.changes["standing"], 36 - 60, "the heir inherits 60% of standing, shown as the cause")

        let front = try XCTUnwrap(storyline.rivalFront(game: game), "the Rival front reports the ending on the Morning after")
        XCTAssertEqual(front.status, "Removed: \(heir.name) takes the chair")
        XCTAssertFalse(front.status.contains("{"), "every placeholder filled")
    }

    func testEveryEndingReadsAsASentenceOnTheFront() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, rival, bloc) = try plenumGame(in: container.mainContext)
        game.turnNumber = 7
        try vote(game, organizers: [rival] + bloc, withYou: 100, against: 50)
        storyline.advanceNight(game: game)
        game.turnNumber = 8
        let front = try XCTUnwrap(storyline.rivalFront(game: game))
        XCTAssertEqual(front.status, RivalStorylineContent.frontSustained)
        XCTAssertNil(MorningService.cards(game: game).first { $0.id.hasPrefix("succession:") },
                     "no succession, no succession card")
    }

    /// The vote as the gambit's convene casts it: the plan is cleared, then
    /// the verdict applies.
    private func vote(_ game: Game, organizers: [GameCharacter], withYou: Int, against: Int) throws {
        var nomenklatura = try XCTUnwrap(board.board(in: game))
        let plan = try XCTUnwrap(nomenklatura.scheduledPlenum)
        nomenklatura.scheduledPlenum = nil
        board.save(nomenklatura, in: game)
        board.applyGambitVerdict(plan, organizers: organizers, withYou: withYou, against: against, game: game)
    }

    // MARK: - When it does not run

    func testTheClassicLoopHasNoStoryline() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(loop: .classic, in: container.mainContext)
        storyline.beginDay(game: game)
        storyline.advanceNight(game: game)
        XCTAssertNil(storyline.state(in: game))
        XCTAssertTrue(storyline.agendaIssues(game: game).isEmpty)
        XCTAssertTrue(storyline.morningCards(game: game).isEmpty)
        XCTAssertNil(storyline.rivalFront(game: game))
    }

    func testWithNoRivalTheStorylineNeverStarts() throws {
        let container = try SimulationFixtures.makeContainer()
        let game = makeGame(in: container.mainContext)
        for character in game.characters where character.isRival { character.isRival = false }
        game.invalidateCharacterRoleCaches()
        let seed = game.variables["rng_seed"]
        storyline.beginDay(game: game)
        storyline.advanceNight(game: game)
        XCTAssertNil(storyline.state(in: game))
        XCTAssertEqual(game.variables["rng_seed"], seed, "no draw without a rival")
    }

    func testListingDrawsNothing() throws {
        let container = try SimulationFixtures.makeContainer()
        let (game, _, _) = try plenumGame(in: container.mainContext)
        game.turnNumber = 6
        let seed = game.variables["rng_seed"], raw = game.variables[RivalStorylineState.key]
        _ = storyline.agendaIssues(game: game)
        _ = storyline.morningCards(game: game)
        _ = storyline.rivalFront(game: game)
        _ = storyline.courtingCandidates(game: game)
        XCTAssertEqual(game.variables["rng_seed"], seed)
        XCTAssertEqual(game.variables[RivalStorylineState.key], raw)
    }

    // MARK: - Smoke: two strategies × seeds 1–3, ten turns

    private static let smokeStrategies: [TodayStrategy] = [TodayGreedyStrategy(), TodayPassiveStrategy()]

    func testSmokeTheNewLoopPlaysTenTurns() async throws {
        let runner = try SimulationRunner()
        var reachedPlenumAndEnding: [String] = []
        for strategy in Self.smokeStrategies {
            for seed: UInt64 in 1...3 {
                let result = await runner.run(seed: seed, strategy: strategy, maxTurns: 10)
                let log = try XCTUnwrap(TodayHarness.log(strategy: strategy.name, seed: seed))
                let label = "\(strategy.name) seed \(seed)"
                XCTAssertFalse(log.turns.isEmpty, "\(label): played")
                for turn in log.turns {
                    XCTAssertEqual(turn.hoursAtStart, TodayLoop.hoursPerTurn, "\(label) t\(turn.turn): two Hours at dawn")
                    XCTAssertGreaterThanOrEqual(turn.minHours, 0, "\(label) t\(turn.turn): Hours never negative")
                    XCTAssertFalse(turn.phases.contains(GamePhase.directive.rawValue), "\(label) t\(turn.turn): no directive phase")
                    XCTAssertFalse(turn.phases.contains(GamePhase.personalAction.rawValue), "\(label) t\(turn.turn): no personal-action phase")
                }
                if let story = log.storyline, let called = story.plenumCalledTurn, called <= 6,
                   let ended = story.endedTurn, ended <= 8 {
                    reachedPlenumAndEnding.append(label)
                }
                print("SMOKE \(label): turns=\(result.turnsPlayed) end=\(result.endReason ?? "survived") "
                      + "act=\(log.storyline?.act.rawValue ?? "-") ending=\(log.storyline?.ending?.rawValue ?? "-") "
                      + "plenum=\(log.storyline?.plenumCalledTurn.map(String.init) ?? "-") ended=\(log.storyline?.endedTurn.map(String.init) ?? "-") "
                      + "bloc=\(log.storyline?.blocIds ?? []) courtships=\(log.storyline?.courtships.map { "\($0.turn):\($0.chance)/\($0.roll)\($0.joined ? "+" : "-")" } ?? []) "
                      + "storylineCards=\(log.turns.map(\.storylineCards)) answered=\(log.turns.map(\.answered.count))")
                for beat in log.storyline?.beats ?? [] {
                    print("SMOKE   t\(beat.turn) \(beat.kind.rawValue)\(beat.known ? "" : " (rumor: \(beat.rumor ?? ""))"): \(beat.headline) / \(beat.detail)")
                }
            }
        }
        XCTAssertFalse(reachedPlenumAndEnding.isEmpty, "at least one run reaches a plenum by turn 6 and an ending by turn 8")
    }

    /// What needs lanes B, C and D: the Morning every turn from turn 2, 2–4
    /// Agenda issues a turn through TodayService with a loser or a cost on
    /// every option, the storyline's issues among them, and moves made.
    func testSmokeTheTodayScreenAfterIntegration() async throws {
        guard Self.todayLanesIntegrated else {
            throw XCTSkip("Integrator: needs lanes B, C and D merged (TodayService's Morning and Agenda, MoveService). Set todayLanesIntegrated = true.")
        }
        let runner = try SimulationRunner()
        for strategy in Self.smokeStrategies {
            for seed: UInt64 in 1...3 {
                _ = await runner.run(seed: seed, strategy: strategy, maxTurns: 10)
                let log = try XCTUnwrap(TodayHarness.log(strategy: strategy.name, seed: seed))
                let label = "\(strategy.name) seed \(seed)"
                for turn in log.turns {
                    if turn.turn >= 2 {
                        XCTAssertGreaterThan(turn.morningCards, 0, "\(label) t\(turn.turn): a Morning card")
                    }
                    XCTAssertTrue((2...4).contains(turn.agendaIssues), "\(label) t\(turn.turn): 2–4 issues (\(turn.agendaIssues))")
                    XCTAssertTrue(turn.everyOptionHasACost, "\(label) t\(turn.turn): every option has a loser or a cost")
                    XCTAssertFalse(turn.usedStorylineFallback, "\(label) t\(turn.turn): TodayService carries the storyline's issues")
                    if strategy is TodayGreedyStrategy {
                        // Hours go to moves, to rival-move counters, or to
                        // lobbying the plenum; the greedy player spends them.
                        XCTAssertLessThan(turn.minHours, turn.hoursAtStart,
                                          "\(label) t\(turn.turn): the greedy player spends Hours (moves \(turn.moves), counters \(turn.counters))")
                    }
                }
            }
        }
    }

    // MARK: - Determinism

    func testTheSameSeedPlaysTheSameStoryline() async throws {
        func play() async throws -> (curves: [String: [Int]], ledger: String?, memories: String?, storyline: String?) {
            let runner = try SimulationRunner()
            var last: Game?
            let result = await runner.run(seed: 2, strategy: TodayGreedyStrategy(), maxTurns: 8, observe: { last = $0 })
            let game = try XCTUnwrap(last)
            return (result.curves, game.variables[Game.causalLedgerKey], game.variables["opinion_memories"],
                    game.variables[RivalStorylineState.key])
        }
        let first = try await play()
        let second = try await play()
        XCTAssertEqual(first.curves, second.curves, "same stats")
        // Compared as decoded JSON: the ledger's encoder does not sort its
        // keys, so the same ledger can be written in a different key order.
        XCTAssertTrue(sameJSON(first.ledger, second.ledger), "same causal ledger")
        XCTAssertTrue(sameJSON(first.memories, second.memories), "same opinion records")
        XCTAssertEqual(first.storyline, second.storyline, "same storyline state (sorted keys: same bytes)")
        XCTAssertNotNil(first.storyline, "the storyline ran")
        XCTAssertNotNil(first.ledger, "the ledger recorded")
    }

    /// Two JSON strings with the same content (dictionary key order ignored).
    private func sameJSON(_ lhs: String?, _ rhs: String?) -> Bool {
        guard let lhs, let rhs else { return lhs == rhs }
        guard let left = try? JSONSerialization.jsonObject(with: Data(lhs.utf8)),
              let right = try? JSONSerialization.jsonObject(with: Data(rhs.utf8)) else { return lhs == rhs }
        return (left as AnyObject).isEqual(right)
    }
}
