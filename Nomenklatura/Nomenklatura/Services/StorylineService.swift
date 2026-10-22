//
//  StorylineService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: authored storylines on the existing engines
//  (plan "the playable slice" §6). Owned by lane E.
//
//  The rival's challenge (RivalStoryline.swift for the acts, RivalStorylineContent
//  for the words). The night step `advanceStorylines` (GameEngine, layout "4",
//  right after processConspiracy) calls `advanceNight`; the day side feeds the
//  Today screen through `agendaIssues`, `answer`, `morningCards` and
//  `rivalFront`. Nothing here runs in the classic loop.
//
//  Built on the existing engines:
//  - the public challenge is a scripted `RivalMove`, shown, expired and
//    resolved by RivalMoveGenerator and the rival-move card;
//  - courting moves board stance (disposition), one formula:
//    chance = clamp(50 + (55 − stance) + ambition/10, 10, 90);
//  - the plenum is the board's own `scheduledPlenum` (the gambit), called with
//    `leaked = true` and the rival as organizer, so it convenes, votes and
//    removes (Game.stageRemoval, heir path included) exactly as before, and
//    its Agenda answers are the gambit's own (`answerPlenumLeak`).
//
//  Determinism: every draw is from game.rng in the house pattern; listing
//  (issues, cards, the front) draws nothing and writes nothing; ties break on
//  the cast's order, never templateId or UUID.
//

import Foundation

@MainActor
final class StorylineService: AgendaIssueProvider {
    static let shared = StorylineService()
    private init() {}

    // MARK: - Tuning (the slice's numbers; the new loop's balance windows come in step 2)

    enum Tuning {
        /// The probe stays on the Agenda through this storyline day.
        static let probeLastDay = 2
        /// The last courting night; the count is taken the night after.
        static let lastCourtingDay = 4
        /// The night the bloc is counted and the plenum called.
        static let callDay = 5
        /// Committee members the rival needs to call a plenum.
        static let blocToCall = 2
        /// Called on night 5, the vote lands on night 7.
        static let voteLeadTurns = 2
        /// The rival takes the case to the hall when the plenum is called:
        /// every Central Committee holder not with the player loses this much
        /// disposition toward the player (stance −6), remembered under the
        /// rival's cause and answered by lobbying, meetings and rewards.
        static let hallCaseDisposition = 12
        /// The eve of the vote: the delegates are in the capital and the
        /// rival works every one still not with the player again. Left
        /// unanswered, the count climbs into the vote: over seeds 1–12 the
        /// passive player is removed on 9 (2 without the eve, 7 at 12), and
        /// the greedy player's worst count stays 8 short of a majority (at
        /// 20 here and in the hall case, the greedy player falls on 2).
        static let eveCaseDisposition = 20
        /// A member at this stance toward the player is not courted, and a
        /// bloc member who reaches it leaves the bloc.
        static let loyalStance = 60
        /// What joining the bloc does to the member's disposition toward you.
        static let joinDisposition = -8

        // The probe's answers.
        static let defendGratitude = 10
        static let defendDisposition = 6
        static let defendRivalGrudge = 12
        static let defendEliteCost = -3
        static let letRunDisposition = -10
        static let letRunRivalThreat = 3
        static let probeEvidence = 15
        static let probeAlignment = 0.1
        static let patronFavorCost = -6
        static let patronGratitude = 6
        static let patronBaseOdds = 60

        // The speech (a scripted RivalMove).
        static let speechStanding = -6.0

        // Conceding to the rival (the gambit's own +10 disposition).
        static let concedeDisposition = 10
        // A successful preempt (the gambit's own numbers).
        static let preemptOrganizerDisposition = -20
        static let preemptOrganizerFear = 40
        static let preemptClientGrudge = 15
    }

    static let probeIssueId = "rival_challenge.probe"
    static let plenumIssueId = "rival_challenge.plenum"
    static let defendOptionId = "rival_challenge.probe.defend"
    static let letRunOptionId = "rival_challenge.probe.let_run"
    static let askPatronOptionId = "rival_challenge.probe.ask_patron"
    static let lobbyOptionId = "rival_challenge.plenum.lobby"
    static let preemptOptionId = "rival_challenge.plenum.preempt"
    static let concedeOptionId = "rival_challenge.plenum.concede"
    static let postponeOptionId = "rival_challenge.plenum.postpone"

    private let boardService = NomenklaturaService.shared
    private typealias Content = RivalStorylineContent

    // MARK: - State

    private var cachedRaw: String?
    private var cachedState: RivalStorylineState?

    /// The stored state, nil before the storyline begins.
    func state(in game: Game) -> RivalStorylineState? {
        guard let raw = game.variables[RivalStorylineState.key] else { return nil }
        if raw == cachedRaw, let cachedState { return cachedState }
        guard let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RivalStorylineState.self, from: data) else { return nil }
        cachedRaw = raw
        cachedState = decoded
        return decoded
    }

    func save(_ state: RivalStorylineState, in game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys   // stable bytes → stable saves
        guard let data = try? encoder.encode(state), let raw = String(data: data, encoding: .utf8) else { return }
        game.variables[RivalStorylineState.key] = raw
        cachedRaw = raw
        cachedState = state
    }

    /// The state the storyline would begin with today, or nil when it cannot
    /// begin (the classic loop, no rival, or it has already begun). Pure.
    func initialState(game: Game) -> RivalStorylineState? {
        guard game.isTodayLoop, state(in: game) == nil,
              let rival = game.primaryRival, rival.isAlive, rival.isActive, !rival.isPatron else { return nil }
        var state = RivalStorylineState(
            rivalId: rival.templateId,
            startedTurn: game.turnNumber,
            office: Content.office(of: rival, game: game)
        )
        state.allyId = probeAlly(rival: rival, game: game)?.templateId
        return state
    }

    /// The stored state, or the one that would begin today.
    func currentState(game: Game) -> RivalStorylineState? {
        state(in: game) ?? initialState(game: game)
    }

    /// Begin the storyline if it has not begun (idempotent; draws nothing,
    /// changes no stat). TodayService.startDay should call it once a day so
    /// the ally the probe names is fixed before the player acts.
    func beginDay(game: Game) {
        guard let initial = initialState(game: game) else { return }
        save(initial, in: game)
    }

    // MARK: - Who's who

    func character(_ templateId: String?, in game: Game) -> GameCharacter? {
        guard let templateId else { return nil }
        return game.characters.first { $0.templateId == templateId }
    }

    /// A character's stance toward the player: stanceScore on the board,
    /// else the feeling term around 50.
    func stance(of character: GameCharacter, game: Game) -> Int {
        if let nomenklatura = boardService.board(in: game) {
            return boardService.stanceScore(of: character, board: nomenklatura, game: game)
        }
        return max(0, min(100, Int((50 + OpinionRecorder.feelingTerm(of: character)).rounded())))
    }

    /// The ally the rival moves on: the principal with the highest stance
    /// toward the player, not the patron and not the rival (cast order
    /// breaks ties: the principals come in cast order, the first best wins).
    func probeAlly(rival: GameCharacter, game: Game) -> GameCharacter? {
        var best: (character: GameCharacter, stance: Int)?
        for principal in game.todayPrincipals()
        where principal.id != rival.id && !principal.isPatron && principal.isAlive && principal.isActive {
            let score = stance(of: principal, game: game)
            if let current = best, current.stance >= score { continue }
            best = (principal, score)
        }
        return best?.character
    }

    /// The bloc's members still standing, in the order they joined.
    func blocMembers(game: Game) -> [GameCharacter] {
        guard let state = state(in: game) else { return [] }
        return state.blocIds.compactMap { character($0, in: game) }.filter { $0.isAlive && $0.isActive }
    }

    /// The Standing Committee members the rival may court tonight, in the
    /// order the rival tries them: not in the bloc, not the patron, below
    /// the loyal stance; lowest stance first, then the cast's order.
    func courtingCandidates(game: Game) -> [GameCharacter] {
        guard let state = currentState(game: game), let rival = character(state.rivalId, in: game) else { return [] }
        return courtingCandidates(state: state, rival: rival, game: game)
    }

    /// The member the rival will court next, nil when nobody is left.
    func nextCourtingTarget(game: Game) -> GameCharacter? {
        courtingCandidates(game: game).first
    }

    private func courtingCandidates(state: RivalStorylineState, rival: GameCharacter, game: Game) -> [GameCharacter] {
        guard let committee = game.standingCommittee else { return [] }
        let order = boardService.castOrder(game)
        var seen = Set<String>()
        var candidates: [(member: GameCharacter, stance: Int)] = []
        for templateId in committee.fullMemberIds where !seen.contains(templateId) {
            seen.insert(templateId)
            guard let member = character(templateId, in: game), member.isAlive, member.isActive,
                  member.id != rival.id, !member.isPatron, !state.blocIds.contains(templateId) else { continue }
            let score = stance(of: member, game: game)
            guard score < Tuning.loyalStance else { continue }
            candidates.append((member, score))
        }
        return candidates.sorted { lhs, rhs in
            if lhs.stance != rhs.stance { return lhs.stance < rhs.stance }
            return (order[lhs.member.id] ?? .max) < (order[rhs.member.id] ?? .max)
        }.map(\.member)
    }

    /// The courting formula, in %.
    func courtingChance(targetStance: Int, rival: GameCharacter) -> Int {
        max(10, min(90, 50 + (55 - targetStance) + rival.personalityAmbitious / 10))
    }

    /// Whether the player can see the rival's move on this member.
    func sees(rival: GameCharacter, target: GameCharacter?, game: Game) -> Bool {
        game.knowsIntentions(of: rival.templateId) || (target.map { game.knowsIntentions(of: $0.templateId) } ?? false)
    }

    // MARK: - The night

    /// The night's beat: advance the rival's challenge one turn.
    func advanceNight(game: Game) {
        guard game.isTodayLoop else { return }
        guard var state = currentState(game: game), !state.isEnded else { return }
        let turn = game.turnNumber
        let day = state.day(atTurn: turn)

        guard let rival = character(state.rivalId, in: game) else {
            // The rival's record is gone: nothing left to challenge with.
            end(&state, .sustained, headline: Content.sidelinedHeadline, detail: Content.sidelinedDetail,
                rival: nil, turn: turn, game: game)
            save(state, in: game)
            return
        }

        // Everything the night does is the rival's challenge; each beat
        // below opens its own, more specific cause.
        game.withCause(Cause(kind: .storyline, id: "rival_challenge.night", label: "\(rival.name)'s challenge",
                             actorId: rival.templateId, turn: turn)) {
            if checkEndings(&state, rival: rival, turn: turn, game: game) { return }

            if state.act == .probe {
                if state.challengeMoveId == nil {
                    appendSpeech(&state, rival: rival, turn: turn, game: game)
                }
                if day >= Tuning.probeLastDay {
                    if state.probeAnswer == nil {
                        runProbeByDefault(&state, rival: rival, turn: turn, game: game)
                    }
                    state.act = .courting
                }
            }

            if state.act == .courting {
                defections(&state, rival: rival, turn: turn, game: game)
                if day <= Tuning.lastCourtingDay {
                    court(&state, rival: rival, turn: turn, game: game)
                }
                if day >= Tuning.callDay {
                    callOrBreak(&state, rival: rival, turn: turn, game: game)
                }
            } else if state.act == .plenumCalled, (state.plenumCalledTurn ?? turn) < turn {
                observePlenum(&state, rival: rival, turn: turn, game: game)
            }
        }
        save(state, in: game)
    }

    /// Exposed, bound, removed by the vote, or a rival who no longer counts
    /// as one. True when the storyline ended.
    private func checkEndings(_ state: inout RivalStorylineState, rival: GameCharacter, turn: Int, game: Game) -> Bool {
        if rival.isBoundAlly(in: game) {
            cancelOurPlenum(rival: rival, game: game)
            end(&state, .bound, headline: Content.boundHeadline, detail: Content.boundDetail,
                rival: rival, turn: turn, game: game)
            return true
        }
        let denounced = rival.denouncedByPlayer && (rival.lastDenouncedTurn ?? Int.min) >= state.startedTurn
        if !rival.isAlive || !rival.isActive || denounced {
            cancelOurPlenum(rival: rival, game: game)
            let status = rival.isActive ? "under a cloud" : rival.currentStatus.displayText.lowercased()
            end(&state, .exposed, headline: Content.exposedHeadline,
                detail: Content.fill(Content.exposedDetail, ["status": status]),
                rival: rival, turn: turn, game: game)
            return true
        }
        // The removal the plenum staged tonight.
        if state.act == .plenumCalled, game.hasStagedRemoval,
           let last = boardService.board(in: game)?.lastPlenum, last.turn == turn, !last.carried {
            end(&state, .removed, headline: Content.removedHeadline,
                detail: Content.fill(Content.removedDetail, ["against": "\(last.against)", "withYou": "\(last.withYou)"]),
                rival: rival, turn: turn, game: game)
            return true
        }
        if !rival.isRival {
            // Sidelined to a post with no machine, or the rivalry was talked
            // out: the bloc has no leader.
            cancelOurPlenum(rival: rival, game: game)
            end(&state, .sustained, headline: Content.sidelinedHeadline, detail: Content.sidelinedDetail,
                rival: rival, turn: turn, game: game)
            return true
        }
        return false
    }

    private func end(_ state: inout RivalStorylineState, _ ending: RivalStorylineEnding,
                     headline: String, detail: String, rival: GameCharacter?, turn: Int, game: Game) {
        state.ending = ending
        state.endedTurn = turn
        state.act = .ended
        let values = names(state: state, rival: rival, game: game)
        record(RivalBeat(
            id: "ending:\(ending.rawValue):t\(turn)", turn: turn, kind: .ending,
            headline: Content.fill(headline, values), detail: Content.fill(detail, values),
            known: true, rumor: nil, faceId: rival?.templateId, importance: 10
        ), in: &state)
    }

    // MARK: Act 1 at night

    /// The public challenge: the rival's speech, as a RivalMove the existing
    /// card shows, expires and resolves. A move the generator drew for the
    /// same rival tonight is replaced by it, so the Desk shows one card.
    private func appendSpeech(_ state: inout RivalStorylineState, rival: GameCharacter, turn: Int, game: Game) {
        let values = names(state: state, rival: rival, game: game)
        let text = Content.text(for: state.office)
        let key = "rival_challenge.speech|\(rival.templateId)|\(turn)"
        let created = turn + 1
        let patronName = game.patron?.name ?? Content.noPatronName
        let counters = [
            RivalCounterOption(
                id: Self.stableUUID(key + "|rostrum"),
                label: Content.counterRostrum.label,
                description: Content.counterRostrum.description,
                cost: CounterCost(actionPoints: 1, network: 0, treasury: 0),
                outcome: CounterOutcome(successChance: 0.6,
                                        onSuccess: [StatDelta(stat: "standing", delta: 4), StatDelta(stat: "rivalThreat", delta: -4)],
                                        onFailure: [StatDelta(stat: "standing", delta: -3)])
            ),
            RivalCounterOption(
                id: Self.stableUUID(key + "|bury"),
                label: Content.counterBury.label,
                description: Content.counterBury.description,
                cost: CounterCost(actionPoints: 1, network: 10, treasury: 0),
                outcome: CounterOutcome(successChance: 0.7,
                                        onSuccess: [StatDelta(stat: "standing", delta: 2), StatDelta(stat: "rivalThreat", delta: -2)],
                                        onFailure: [StatDelta(stat: "popularSupport", delta: -3), StatDelta(stat: "standing", delta: -2)])
            ),
            RivalCounterOption(
                id: Self.stableUUID(key + "|patron"),
                label: Content.fill(Content.counterPatron.label, ["patron": patronName]).uppercased(),
                description: Content.fill(Content.counterPatron.description, ["patron": patronName]),
                cost: CounterCost(actionPoints: 0, network: 5, treasury: 0),
                outcome: CounterOutcome(successChance: 0.65,
                                        onSuccess: [StatDelta(stat: "standing", delta: 3), StatDelta(stat: "patronFavor", delta: -2)],
                                        onFailure: [StatDelta(stat: "patronFavor", delta: -4), StatDelta(stat: "standing", delta: -1)])
            ),
        ]
        let move = RivalMove(
            id: Self.stableUUID(key),
            rivalCharacterId: rival.id,
            rivalName: rival.name,
            kind: .rivalConsolidation,
            headline: Content.fill(text.speechHeadline, values),
            body: Content.fill(text.speechBody, values),
            createdTurn: created,
            deadlineTurn: created + BalanceConfig.rivalMoveDeadlineTurns,
            pendingEffect: PendingEffect(stat: "standing", magnitude: Tuning.speechStanding),
            counterOptions: counters
        )

        var moves = game.activeRivalMoves
        let summary = "\(rival.name) is making a move: \(move.headline)"
        if let index = moves.firstIndex(where: { $0.rivalCharacterId == rival.id && $0.createdTurn == turn && $0.resolution == .pending }) {
            let replaced = moves.remove(at: index)
            // Keep the Journal's line in step with the card it now shows.
            if let event = game.events.last(where: {
                $0.turnNumber == turn && $0.details["kind"] == "rival_move_appeared"
                    && $0.details["rivalName"] == replaced.rivalName && $0.details["moveKind"] == replaced.kind.rawValue
            }) {
                event.summary = summary
                event.details["moveKind"] = move.kind.rawValue
                event.details["deadlineTurn"] = String(move.deadlineTurn)
            }
        } else {
            let event = GameEvent(turnNumber: turn, eventType: .crisis, summary: summary)
            event.importance = 8
            event.details = [
                "kind": "rival_move_appeared",
                "rivalName": rival.name,
                "moveKind": move.kind.rawValue,
                "deadlineTurn": String(move.deadlineTurn),
            ]
            event.game = game
            game.events.append(event)
        }
        moves.append(move)
        game.activeRivalMoves = moves
        state.challengeMoveId = move.id.uuidString

        record(RivalBeat(
            id: "speech:\(rival.templateId):t\(turn)", turn: turn, kind: .speech,
            headline: move.headline, detail: move.body, known: true, rumor: nil,
            faceId: rival.templateId, importance: 8
        ), in: &state)
    }

    /// Nobody answered the probe by night 2: it runs.
    private func runProbeByDefault(_ state: inout RivalStorylineState, rival: GameCharacter, turn: Int, game: Game) {
        guard let ally = character(state.allyId, in: game), ally.isAlive, ally.isActive else { return }
        let values = names(state: state, rival: rival, game: game)
        let text = Content.text(for: state.office)
        game.withCause(Cause(kind: .storyline, id: "rival_challenge.probe.ran", label: "\(rival.name)'s probe",
                             actorId: rival.templateId, turn: turn)) {
            FeelingChange(character: ally, disposition: Tuning.letRunDisposition).apply()
            applyProbeCost(to: ally, game: game)
        }
        state.probeAnswer = .letRun
        record(RivalBeat(
            id: "probe_ran:\(ally.templateId):t\(turn)", turn: turn, kind: .probeRan,
            headline: Content.fill(text.probeRanHeadline, values), detail: Content.fill(text.probeRanDetail, values),
            known: true, rumor: Content.fill(Content.probeRanRumor, values), faceId: ally.templateId, importance: 6
        ), in: &state)
    }

    /// What a probe that ran costs the ally: a file, and a delegation that
    /// follows them a little less.
    private func applyProbeCost(to ally: GameCharacter, game: Game) {
        ally.evidenceLevel = min(100, ally.evidenceLevel + Tuning.probeEvidence)
        guard var nomenklatura = boardService.board(in: game),
              let postId = boardService.postId(heldBy: ally, board: nomenklatura, game: game),
              var assignment = nomenklatura.assignments[postId] else { return }
        assignment.alignment = max(0, assignment.alignment - Tuning.probeAlignment)
        nomenklatura.assignments[postId] = assignment
        boardService.save(nomenklatura, in: game)
    }

    // MARK: Act 2 at night

    /// A bloc member whose stance reached the loyal line leaves the bloc;
    /// one who fell leaves it quietly.
    private func defections(_ state: inout RivalStorylineState, rival: GameCharacter, turn: Int, game: Game) {
        var kept: [String] = []
        var leavers: [GameCharacter] = []
        for templateId in state.blocIds {
            guard let member = character(templateId, in: game), member.isAlive, member.isActive else { continue }
            if stance(of: member, game: game) >= Tuning.loyalStance {
                leavers.append(member)
            } else {
                kept.append(templateId)
            }
        }
        state.blocIds = kept
        for member in leavers {
            var values = names(state: state, rival: rival, game: game)
            values["target"] = member.name
            values["count"] = "\(kept.count)"
            record(RivalBeat(
                id: "defected:\(member.templateId):t\(turn)", turn: turn, kind: .defected,
                headline: Content.fill(Content.defectedHeadline, values),
                detail: Content.fill(Content.defectedDetail, values),
                known: sees(rival: rival, target: member, game: game), rumor: Content.defectedRumor,
                faceId: member.templateId, importance: 7
            ), in: &state)
        }
    }

    /// One Committee member courted tonight, on the one formula.
    private func court(_ state: inout RivalStorylineState, rival: GameCharacter, turn: Int, game: Game) {
        guard let target = courtingCandidates(state: state, rival: rival, game: game).first else { return }
        let targetStance = stance(of: target, game: game)
        let chance = courtingChance(targetStance: targetStance, rival: rival)
        var rng = game.rng
        let roll = Int.random(in: 1...100, using: &rng)
        game.rng = rng
        let joined = roll <= chance
        let known = sees(rival: rival, target: target, game: game)

        var values = names(state: state, rival: rival, game: game)
        values["target"] = target.name
        if joined {
            game.withCause(Cause(kind: .storyline, id: "rival_challenge.court:\(target.templateId):t\(turn)",
                                 label: Content.fill(Content.courtingCauseLabel, values),
                                 actorId: rival.templateId, turn: turn)) {
                FeelingChange(character: target, disposition: Tuning.joinDisposition).apply()
            }
            state.blocIds.append(target.templateId)
        }
        values["count"] = "\(state.blocIds.count)"
        state.courtships.append(RivalCourtship(targetId: target.templateId, turn: turn, chance: chance,
                                               roll: roll, joined: joined, known: known))
        record(RivalBeat(
            id: "court:\(target.templateId):t\(turn)", turn: turn, kind: joined ? .courted : .refused,
            headline: Content.fill(joined ? Content.courtedHeadline : Content.refusedHeadline, values),
            detail: Content.fill(joined ? Content.courtedDetail : Content.refusedDetail, values),
            known: known, rumor: Content.courtingRumor, faceId: target.templateId, importance: joined ? 7 : 5
        ), in: &state)
    }

    // MARK: Act 3 at night

    /// Night 5: with a bloc of two or more, the rival calls an extraordinary
    /// plenum through the board's gambit; without one, the bloc did not hold.
    private func callOrBreak(_ state: inout RivalStorylineState, rival: GameCharacter, turn: Int, game: Game) {
        let bloc = state.blocIds.compactMap { character($0, in: game) }.filter { $0.isAlive && $0.isActive }
        guard bloc.count >= Tuning.blocToCall, var nomenklatura = boardService.ensureBoard(game: game) else {
            end(&state, .sustained, headline: Content.blocBrokeHeadline, detail: Content.blocBrokeDetail,
                rival: rival, turn: turn, game: game)
            return
        }
        let organizers = [rival] + bloc
        if let existing = nomenklatura.scheduledPlenum {
            guard existing.organizerIds.first == rival.id.uuidString else {
                // Another challenger's plenum is already called; the bloc
                // folds into that crowd and the rival waits.
                end(&state, .sustained, headline: Content.blocBrokeHeadline, detail: Content.blocBrokeDetail,
                    rival: rival, turn: turn, game: game)
                return
            }
            // The rival's own gambit got there first: adopt it, in the open.
            var plan = existing
            plan.leaked = true
            plan.storylineCalled = true
            nomenklatura.scheduledPlenum = plan
            boardService.save(nomenklatura, in: game)
            state.plenumCalledTurn = plan.calledTurn
            state.plenumConvenesTurn = plan.convenesTurn
        } else {
            let against = boardService.projectedVotesAgainst(organizers: organizers, board: nomenklatura, game: game)
            nomenklatura.scheduledPlenum = PlenumGambit(
                organizerIds: organizers.map(\.id.uuidString),
                calledTurn: turn,
                convenesTurn: turn + Tuning.voteLeadTurns,
                opening: Content.plenumOpening,
                projectedAgainst: against,
                leaked: true,
                storylineCalled: true
            )
            boardService.save(nomenklatura, in: game)
            state.plenumCalledTurn = turn
            state.plenumConvenesTurn = turn + Tuning.voteLeadTurns
        }
        state.act = .plenumCalled
        let heard = takeCaseToTheHall(rival: rival, bloc: bloc, turn: turn, game: game)

        var values = names(state: state, rival: rival, game: game)
        values["heard"] = "\(heard)"
        values["names"] = Content.list(bloc.map(\.name))
        values["turn"] = "\(state.plenumConvenesTurn ?? turn)"
        values["against"] = "\(boardService.scheduledPlenumCount(game: game) ?? 0)"
        values["total"] = "\(NomenklaturaCatalog.totalVotes)"
        values["majority"] = "\(NomenklaturaCatalog.majority)"
        record(RivalBeat(
            id: "plenum_called:\(rival.templateId):t\(turn)", turn: turn, kind: .plenumCalled,
            headline: Content.fill(Content.plenumCalledHeadline, values),
            detail: Content.fill(Content.plenumCalledDetail, values),
            known: true, rumor: nil, faceId: rival.templateId, importance: 9
        ), in: &state)
    }

    /// After the call: the gambit convenes, votes, lapses or is called off
    /// on its own (processNomenklatura runs before this step). Read the result.
    private func observePlenum(_ state: inout RivalStorylineState, rival: GameCharacter, turn: Int, game: Game) {
        let nomenklatura = boardService.board(in: game)
        if let plan = nomenklatura?.scheduledPlenum, plan.organizerIds.first == rival.id.uuidString {
            // Still pending (the vote is ahead, or postponed). On its eve,
            // the delegates arrive.
            if plan.convenesTurn == turn + 1 {
                let bloc = state.blocIds.compactMap { character($0, in: game) }
                let worked = takeCaseToTheHall(rival: rival, bloc: bloc, turn: turn, game: game,
                                               disposition: Tuning.eveCaseDisposition,
                                               causeId: "rival_challenge.corridors:t\(turn)",
                                               label: "\(rival.name) worked the delegations")
                var values = names(state: state, rival: rival, game: game)
                values["heard"] = "\(worked)"
                values["against"] = "\(boardService.scheduledPlenumCount(game: game) ?? plan.projectedAgainst)"
                values["total"] = "\(NomenklaturaCatalog.totalVotes)"
                record(RivalBeat(
                    id: "plenum_eve:\(rival.templateId):t\(turn)", turn: turn, kind: .plenumEve,
                    headline: Content.fill(Content.plenumEveHeadline, values),
                    detail: Content.fill(Content.plenumEveDetail, values),
                    known: true, rumor: nil, faceId: rival.templateId, importance: 8
                ), in: &state)
            }
            return
        }
        if let last = nomenklatura?.lastPlenum, last.turn == turn {
            // A vote tonight that did not remove you (checkEndings caught a
            // removal): the motion failed and you are sustained.
            end(&state, .sustained, headline: Content.sustainedVoteHeadline,
                detail: Content.fill(Content.sustainedVoteDetail, ["withYou": "\(last.withYou)", "against": "\(last.against)"]),
                rival: rival, turn: turn, game: game)
        } else if state.plenumAnswer == NomenklaturaService.gambitConcedeFlag {
            end(&state, .sustained, headline: Content.sustainedOffHeadline, detail: Content.sustainedOffDetail,
                rival: rival, turn: turn, game: game)
        } else {
            end(&state, .sustained, headline: Content.sustainedLapsedHeadline, detail: Content.sustainedLapsedDetail,
                rival: rival, turn: turn, game: game)
        }
    }

    /// The rival puts the case to the Central Committee: every holder of a
    /// delegation who is not with the player (and is not the patron, the
    /// rival or the bloc) hears it. Returns how many heard it. The call
    /// night's case by default; the eve's corridors pass their own.
    private func takeCaseToTheHall(rival: GameCharacter, bloc: [GameCharacter], turn: Int, game: Game,
                                   disposition: Int = Tuning.hallCaseDisposition,
                                   causeId: String? = nil, label: String? = nil) -> Int {
        let skip = Set(bloc.map(\.templateId) + [rival.templateId] + [game.patron?.templateId].compactMap { $0 })
        let cause = Cause(kind: .storyline, id: causeId ?? "rival_challenge.hall:t\(turn)",
                          label: label ?? "\(rival.name) took the case to the hall", actorId: rival.templateId, turn: turn)
        var seen = Set<String>()
        var heard = 0
        game.withCause(cause) {
            for post in NomenklaturaCatalog.posts where post.ccVotes > 0 {
                guard let holder = boardService.holder(of: post.id, in: game),
                      holder.isAlive, holder.isActive,
                      !skip.contains(holder.templateId), !seen.contains(holder.templateId) else { continue }
                seen.insert(holder.templateId)
                guard stance(of: holder, game: game) < 55 else { continue }
                holder.disposition = max(-100, holder.disposition - disposition)
                heard += 1
            }
        }
        return heard
    }

    /// Bound or exposed: the rival's plenum, if still called, is off.
    private func cancelOurPlenum(rival: GameCharacter, game: Game) {
        guard var nomenklatura = boardService.board(in: game), let plan = nomenklatura.scheduledPlenum,
              plan.organizerIds.first == rival.id.uuidString else { return }
        nomenklatura.scheduledPlenum = nil
        boardService.save(nomenklatura, in: game)
    }

    // MARK: - The day: the Agenda

    /// The storyline's issues for today's Agenda: the probe (days 1–2), the
    /// plenum (from the day after it is called, until answered or held).
    func agendaIssues(game: Game) -> [AgendaIssue] {
        guard game.isTodayLoop, let state = currentState(game: game), !state.isEnded,
              let rival = character(state.rivalId, in: game) else { return [] }
        var issues: [AgendaIssue] = []
        if let probe = probeIssue(state: state, rival: rival, game: game) { issues.append(probe) }
        if let plenum = plenumIssue(state: state, rival: rival, game: game) { issues.append(plenum) }
        return issues
    }

    /// Answer a storyline issue inside its cause; return the outcome text.
    /// Runs inside the caller's cause when one is open (TodayService's
    /// answer), so the answered card reads its changes under one cause;
    /// otherwise opens its own `.storyline` cause.
    func answer(issue: AgendaIssue, option: AgendaOption, game: Game) -> String {
        guard game.isTodayLoop else { return "" }
        switch issue.id {
        case Self.probeIssueId: return answerProbe(issue: issue, option: option, game: game)
        case Self.plenumIssueId: return answerPlenum(option: option, game: game)
        default: return ""
        }
    }

    /// The cause an answer is recorded under (for a caller that opens the
    /// frame itself), nil for an unknown issue or option.
    func answerCause(issue: AgendaIssue, option: AgendaOption, game: Game) -> Cause? {
        guard let state = currentState(game: game), let rival = character(state.rivalId, in: game) else { return nil }
        switch issue.id {
        case Self.probeIssueId:
            let shown = issue.sourceId.split(separator: ":").last.map(String.init)
            guard let ally = character(shown ?? state.allyId, in: game) else { return nil }
            return probePlans(state: state, rival: rival, ally: ally, game: game).first { $0.option.id == option.id }?.cause
        case Self.plenumIssueId:
            return plenumPlans(state: state, rival: rival, game: game).first { $0.option.id == option.id }?.cause
        default:
            return nil
        }
    }

    // MARK: The probe

    /// One answer to the probe, with exactly what it will do.
    private struct ProbePlan {
        var option: AgendaOption
        var answer: RivalProbeAnswer
        var changes: [FeelingChange]
        var cause: Cause
    }

    private func probeIssue(state: RivalStorylineState, rival: GameCharacter, game: Game) -> AgendaIssue? {
        guard state.act == .probe, state.probeAnswer == nil,
              state.day(atTurn: game.turnNumber) <= Tuning.probeLastDay,
              let ally = character(state.allyId, in: game), ally.isAlive, ally.isActive else { return nil }
        let values = names(state: state, rival: rival, game: game)
        let text = Content.text(for: state.office)
        return AgendaIssue(
            id: Self.probeIssueId,
            source: .storyline,
            sourceId: "\(Self.probeIssueId):\(ally.templateId)",
            presenterId: ally.templateId,
            presenterName: ally.name,
            presenterTitle: ally.title,
            title: Content.fill(text.probeTitle, values),
            body: Content.fill(text.probeBody, values),
            options: probePlans(state: state, rival: rival, ally: ally, game: game).map(\.option),
            followUpTo: nil
        )
    }

    private func probePlans(state: RivalStorylineState, rival: GameCharacter, ally: GameCharacter, game: Game) -> [ProbePlan] {
        var values = names(state: state, rival: rival, game: game)
        values["ally"] = ally.name
        values["allyFull"] = Content.fullName(ally)
        values["allyTitled"] = Content.titledName(ally)
        let text = Content.text(for: state.office)
        let turn = game.turnNumber
        func cause(_ id: String, _ label: String) -> Cause {
            Cause(kind: .storyline, id: id, label: label, actorId: ally.templateId, turn: turn)
        }

        var plans: [ProbePlan] = []

        let defendChanges = [
            FeelingChange(character: ally, disposition: Tuning.defendDisposition, gratitude: Tuning.defendGratitude),
            FeelingChange(character: rival, grudge: Tuning.defendRivalGrudge),
        ]
        plans.append(ProbePlan(
            option: AgendaOption(
                id: Self.defendOptionId,
                label: Content.fill(text.defendLabel, values),
                detail: Content.fill(text.defendDetail, values),
                stakeholders: stakeholders(defendChanges, notes: [ally.templateId: "you stood in front",
                                                                  rival.templateId: "you stood in the way"]),
                statEffects: ["eliteLoyalty": Tuning.defendEliteCost]
            ),
            answer: .defend, changes: defendChanges,
            cause: cause(Self.defendOptionId, "You defended \(ally.name)")
        ))

        let letRunChanges = [FeelingChange(character: ally, disposition: Tuning.letRunDisposition)]
        plans.append(ProbePlan(
            option: AgendaOption(
                id: Self.letRunOptionId,
                label: Content.fill(text.letRunLabel, values),
                detail: Content.fill(text.letRunDetail, values),
                stakeholders: stakeholders(letRunChanges, notes: [ally.templateId: "you let it run"]),
                statEffects: ["rivalThreat": Tuning.letRunRivalThreat],
                costLines: [Content.fill(text.letRunDetail, values)]
            ),
            answer: .letRun, changes: letRunChanges,
            cause: cause(Self.letRunOptionId, "You let \(rival.name)'s probe run")
        ))

        if let patron = game.patron, patron.id != ally.id {
            values["patron"] = patron.name
            let patronChanges = [FeelingChange(character: ally, gratitude: Tuning.patronGratitude)]
            plans.append(ProbePlan(
                option: AgendaOption(
                    id: Self.askPatronOptionId,
                    label: Content.fill(text.patronLabel, values),
                    detail: Content.fill(Content.patronDetail, values),
                    stakeholders: stakeholders(patronChanges, notes: [ally.templateId: "you went to \(patron.name)"]),
                    statEffects: ["patronFavor": Tuning.patronFavorCost],
                    costLines: ["A debt to \(patron.name)", "If it fails, the probe runs anyway"],
                    odds: patronOdds(game: game)
                ),
                answer: .askPatron, changes: patronChanges,
                cause: cause(Self.askPatronOptionId, "You asked \(patron.name) to bury it")
            ))
        }
        return plans
    }

    /// The odds the patron's call buries the probe, in %.
    func patronOdds(game: Game) -> Int {
        max(20, min(85, Tuning.patronBaseOdds + (game.patronFavor - 50) / 2))
    }

    private func answerProbe(issue: AgendaIssue, option: AgendaOption, game: Game) -> String {
        guard var state = currentState(game: game), state.act == .probe, state.probeAnswer == nil,
              let rival = character(state.rivalId, in: game) else { return "" }
        // The ally the player was shown (the issue carries it).
        let shownAlly = issue.sourceId.split(separator: ":").last.map(String.init)
        guard let ally = character(shownAlly ?? state.allyId, in: game), ally.isAlive, ally.isActive,
              let plan = probePlans(state: state, rival: rival, ally: ally, game: game).first(where: { $0.option.id == option.id })
        else { return "" }
        state.allyId = ally.templateId

        var values = names(state: state, rival: rival, game: game)
        let turn = game.turnNumber
        var outcome = ""
        runInCause(plan.cause, game: game) {
            for change in plan.changes { change.apply() }
            switch plan.answer {
            case .defend:
                game.applyStatEffects(plan.option.statEffects)
                outcome = Content.fill(Content.defendOutcome, values)
            case .letRun:
                applyProbeCost(to: ally, game: game)
                game.applyStatEffects(plan.option.statEffects)
                outcome = Content.fill(Content.letRunOutcome, values)
            case .askPatron:
                values["patron"] = game.patron?.name ?? Content.noPatronName
                var rng = game.rng
                let roll = Int.random(in: 1...100, using: &rng)
                game.rng = rng
                let buried = roll <= (plan.option.odds ?? 0)
                game.applyStatEffects(plan.option.statEffects)
                if !buried { applyProbeCost(to: ally, game: game) }
                state.patronBuriedProbe = buried
                state.patronDebtTurn = turn
                outcome = Content.fill(buried ? Content.patronSuccessOutcome : Content.patronFailureOutcome, values)
            }
        }
        state.probeAnswer = plan.answer
        state.probeAnsweredTurn = turn
        save(state, in: game)
        return outcome
    }

    // MARK: The plenum

    /// The rival's called plenum, when it is the rival's and has leaked.
    private struct OurPlenum {
        var board: NomenklaturaBoard
        var plan: PlenumGambit
        var organizers: [GameCharacter]
    }

    private func ourPlenum(rival: GameCharacter, game: Game) -> OurPlenum? {
        guard let nomenklatura = boardService.board(in: game), let plan = nomenklatura.scheduledPlenum,
              plan.leaked, plan.organizerIds.first == rival.id.uuidString else { return nil }
        let organizers = plan.organizerIds.compactMap { id in
            game.characters.first { $0.id.uuidString == id && $0.isAlive && $0.isActive }
        }
        guard organizers.first?.id == rival.id else { return nil }
        return OurPlenum(board: nomenklatura, plan: plan, organizers: organizers)
    }

    private struct PlenumPlan {
        var option: AgendaOption
        var flag: String
        var cause: Cause
    }

    private func plenumIssue(state: RivalStorylineState, rival: GameCharacter, game: Game) -> AgendaIssue? {
        guard state.act == .plenumCalled, state.plenumAnswer == nil,
              let called = state.plenumCalledTurn, game.turnNumber > called,
              let ours = ourPlenum(rival: rival, game: game) else { return nil }
        var values = names(state: state, rival: rival, game: game)
        values["turn"] = "\(ours.plan.convenesTurn)"
        values["against"] = "\(boardService.scheduledPlenumCount(game: game) ?? ours.plan.projectedAgainst)"
        values["total"] = "\(NomenklaturaCatalog.totalVotes)"
        values["majority"] = "\(NomenklaturaCatalog.majority)"
        let speech = game.activeRivalMoves.first { $0.id.uuidString == state.challengeMoveId }?.headline
        return AgendaIssue(
            id: Self.plenumIssueId,
            source: .storyline,
            sourceId: "\(Self.plenumIssueId):\(rival.templateId)",
            presenterId: rival.templateId,
            presenterName: rival.name,
            presenterTitle: rival.title,
            title: Content.plenumIssueTitle,
            body: Content.fill(Content.plenumIssueBody, values),
            options: plenumPlans(state: state, rival: rival, game: game).map(\.option),
            followUpTo: speech
        )
    }

    private func plenumPlans(state: RivalStorylineState, rival: GameCharacter, game: Game) -> [PlenumPlan] {
        guard let ours = ourPlenum(rival: rival, game: game) else { return [] }
        let nomenklatura = ours.board, plan = ours.plan, organizers = ours.organizers
        let values = names(state: state, rival: rival, game: game)
        let turn = game.turnNumber
        func cause(_ id: String, _ label: String) -> Cause {
            Cause(kind: .storyline, id: id, label: label, actorId: rival.templateId, turn: turn)
        }
        var plans: [PlenumPlan] = []

        // Lobby: both Hours; the wavering holders come to owe you.
        let hasHours = game.actionPoints >= BalanceConfig.gambitLobbyAPCost
        let courted = hasHours ? boardService.lobbyTargets(organizers: organizers, board: nomenklatura, game: game) : []
        let lobbyChanges = courted.map {
            FeelingChange(character: $0, disposition: BalanceConfig.gambitLobbyDisposition,
                          gratitude: BalanceConfig.gambitLobbyGratitude)
        }
        let lobbyNotes = Dictionary(courted.map { ($0.templateId, "you called") }, uniquingKeysWith: { first, _ in first })
        plans.append(PlenumPlan(
            option: AgendaOption(
                id: Self.lobbyOptionId,
                label: "\(Content.lobbyLabel) (both Hours)",
                detail: hasHours ? Content.lobbyDetail : Content.lobbyNoHours,
                stakeholders: stakeholders(lobbyChanges, notes: lobbyNotes),
                costLines: ["Uses both Hours"]
            ),
            flag: NomenklaturaService.gambitLobbyFlag,
            cause: cause(Self.lobbyOptionId, "You lobbied the delegations")
        ))

        // Preempt: the odds State Protection gives; what the arrests do to
        // the principals if they hold (the gambit's own numbers).
        let organizerKeys = Set(plan.organizerIds)
        let fear = max(1, BalanceConfig.gambitPreemptRepression / BalanceConfig.boardRepressionFearDivisor)
        var preemptChanges: [FeelingChange] = []
        for principal in game.todayPrincipals() {
            let key = principal.id.uuidString
            var change = FeelingChange(character: principal)
            if organizerKeys.contains(key) {
                change.disposition = Tuning.preemptOrganizerDisposition
                change.fear = Tuning.preemptOrganizerFear
            } else {
                if nomenklatura.patronOf[key].map(organizerKeys.contains) == true {
                    change.grudge = Tuning.preemptClientGrudge
                }
                if let postId = boardService.postId(heldBy: principal, board: nomenklatura, game: game),
                   (NomenklaturaCatalog.post(postId)?.ccVotes ?? 0) > 0 {
                    change.fear = fear
                }
            }
            if change.isNonZero { preemptChanges.append(change) }
        }
        plans.append(PlenumPlan(
            option: AgendaOption(
                id: Self.preemptOptionId,
                label: Content.preemptLabel,
                detail: Content.preemptDetail,
                stakeholders: stakeholders(preemptChanges, notes: [:], suffix: "if the arrests hold"),
                statEffects: ["eliteLoyalty": BalanceConfig.gambitPreemptEliteCost,
                              "network": BalanceConfig.gambitPreemptNetworkCost],
                costLines: ["If the arrests misfire, the plenum meets at once"],
                odds: boardService.preemptChance(organizers: organizers, board: nomenklatura, game: game)
            ),
            flag: NomenklaturaService.gambitPreemptFlag,
            cause: cause(Self.preemptOptionId, "You moved against \(rival.name)")
        ))

        // Concede, unless their count is overwhelming.
        if boardService.projectedVotesAgainst(organizers: organizers, board: nomenklatura, game: game)
            < BalanceConfig.gambitOverwhelmingVotes {
            let concedeChanges = [FeelingChange(character: rival, disposition: Tuning.concedeDisposition)]
            plans.append(PlenumPlan(
                option: AgendaOption(
                    id: Self.concedeOptionId,
                    label: Content.fill(Content.concedeLabel, values),
                    detail: Content.fill(Content.concedeDetail, values),
                    stakeholders: stakeholders(concedeChanges, notes: [rival.templateId: "you gave way"]),
                    statEffects: ["standing": BalanceConfig.gambitConcedeStandingCost],
                    costLines: ["A post or the line goes to \(rival.name)'s people"]
                ),
                flag: NomenklaturaService.gambitConcedeFlag,
                cause: cause(Self.concedeOptionId, "You gave way to \(rival.name)")
            ))
        }

        // Postpone, once, with a decree charge.
        if !plan.postponed && game.decreeChargesRemaining > 0 {
            var postponeValues = values
            postponeValues["turns"] = "\(BalanceConfig.gambitPostponeTurns)"
            plans.append(PlenumPlan(
                option: AgendaOption(
                    id: Self.postponeOptionId,
                    label: Content.postponeLabel,
                    detail: Content.fill(Content.postponeDetail, postponeValues),
                    costLines: ["Spends a decree charge (\(game.decreeChargesRemaining) left)"]
                ),
                flag: NomenklaturaService.gambitPostponeFlag,
                cause: cause(Self.postponeOptionId, "You postponed the plenum")
            ))
        }
        return plans
    }

    private func answerPlenum(option: AgendaOption, game: Game) -> String {
        guard var state = state(in: game), state.act == .plenumCalled, state.plenumAnswer == nil,
              let rival = character(state.rivalId, in: game),
              let plan = plenumPlans(state: state, rival: rival, game: game).first(where: { $0.option.id == option.id })
        else { return "" }
        var message = ""
        runInCause(plan.cause, game: game) {
            game.applyStatEffects(plan.option.statEffects)
            message = boardService.answerPlenumLeak(flag: plan.flag, game: game) ?? ""
        }
        state.plenumAnswer = plan.flag
        state.plenumAnsweredTurn = game.turnNumber
        save(state, in: game)
        return message
    }

    /// Run inside the caller's cause if one is open, else inside `cause`.
    private func runInCause(_ cause: Cause, game: Game, _ body: () -> Void) {
        if game.currentCause != nil {
            body()
        } else {
            game.withCause(cause, body)
        }
    }

    // MARK: - The day: the Morning

    /// The storyline's cards for this Morning: last night's beats, rumors
    /// labelled as rumors.
    func morningCards(game: Game) -> [MorningCard] {
        guard game.isTodayLoop, let state = state(in: game) else { return [] }
        let night = game.turnNumber - 1
        let rival = character(state.rivalId, in: game)
        return state.beats.filter { $0.turn == night }.map { beat in
            if beat.known {
                let face = character(beat.faceId, in: game)
                return MorningCard(
                    id: "storyline.rival.\(beat.id)",
                    faceId: beat.faceId,
                    faceLabel: face?.name ?? "The Rival",
                    headline: beat.headline,
                    because: beat.detail.isEmpty ? nil : beat.detail,
                    changes: [:],
                    importance: beat.importance,
                    turn: beat.turn
                )
            }
            let who = rival?.name ?? "the rival"
            return MorningCard(
                id: "storyline.rival.\(beat.id)",
                faceId: nil,
                faceLabel: "The Committee",
                headline: "Rumor: \(beat.rumor ?? Content.courtingRumor)",
                because: "Unconfirmed. Your watchers do not cover \(who) or the member concerned.",
                changes: [:],
                importance: max(1, beat.importance - 2),
                turn: beat.turn
            )
        }
    }

    // MARK: - The day: the Rival front

    /// The Rival front's reading while the challenge runs (and on the
    /// Morning after it ends), nil otherwise.
    func rivalFront(game: Game) -> FrontReading? {
        guard game.isTodayLoop, let state = currentState(game: game),
              let rival = character(state.rivalId, in: game) else { return nil }
        let turn = game.turnNumber
        let knows = game.knowsIntentions(of: rival.templateId)
        var values = names(state: state, rival: rival, game: game)
        var lines: [FrontLine] = []
        let status: String
        var clock: String?
        var figure: String?
        let danger: Int

        switch state.act {
        case .probe:
            let probing = state.probeAnswer == nil && state.allyId != nil
            status = Content.fill(probing ? Content.frontProbe : Content.frontSpeech, values)
            if let ally = character(state.allyId, in: game) {
                lines.append(FrontLine(id: "ally", label: "Moving on \(ally.name)", value: nil, turn: state.startedTurn))
            }
            if state.challengeMoveId != nil {
                lines.append(FrontLine(id: "speech", label: Content.fill(Content.frontSpeech, values), value: nil, turn: nil))
            }
            if knows { clock = Self.quarters(state.turn(ofDay: Tuning.callDay) - turn, "Plenum call") }
            danger = 35
        case .courting:
            let members = blocMembers(game: game)
            if knows {
                figure = "\(members.count)/\(Tuning.blocToCall)"
                values["count"] = "\(members.count)"
                values["needed"] = "\(Tuning.blocToCall)"
                status = Content.fill(Content.frontBlocKnown, values)
                clock = Self.quarters(state.turn(ofDay: Tuning.callDay) - turn, "Plenum call")
            } else {
                status = Content.frontBlocRumor
            }
            for member in members where knows || game.knowsIntentions(of: member.templateId) {
                lines.append(FrontLine(id: "bloc.\(member.templateId)", label: "\(member.name) is with \(rival.name)",
                                       value: stance(of: member, game: game), turn: nil))
            }
            danger = knows ? min(80, 35 + 15 * members.count) : 50
        case .plenumCalled:
            let count = boardService.scheduledPlenumCount(game: game) ?? 0
            figure = "\(count)"
            values["against"] = "\(count)"
            values["total"] = "\(NomenklaturaCatalog.totalVotes)"
            status = Content.fill(Content.frontPlenum, values)
            if let plan = boardService.board(in: game)?.scheduledPlenum {
                clock = Self.quarters(plan.convenesTurn - turn, "Plenum")
            }
            lines.append(FrontLine(id: "majority", label: "A majority of \(NomenklaturaCatalog.majority) removes you",
                                   value: count, turn: nil))
            danger = max(50, min(95, 50 + (count - 50) / 2))
        case .ended:
            guard let ended = state.endedTurn, turn <= ended + 1, let ending = state.ending else { return nil }
            switch ending {
            case .exposed: status = Content.fill(Content.frontExposed, values)
            case .bound: status = Content.fill(Content.frontBound, values)
            case .sustained: status = Content.frontSustained
            case .removed:
                // Only ever read after the line passed to the heir: without
                // one the removal ended the game.
                if let succession = SuccessionHandoverService.shared.succession(onTurn: ended, game: game) {
                    values["heir"] = succession.heirName
                    status = Content.fill(Content.frontRemoved, values)
                } else {
                    status = Content.frontRemovedNoHeir
                }
            }
            danger = ending == .removed ? 100 : (ending == .sustained ? 15 : 5)
        }

        for beat in state.beats.suffix(4).reversed() {
            lines.append(FrontLine(id: "beat.\(beat.id)",
                                   label: beat.known ? beat.headline : "Rumor: \(beat.rumor ?? Content.courtingRumor)",
                                   value: nil, turn: beat.turn))
        }
        return FrontReading(kind: .rival, faceId: rival.templateId, status: status, clock: clock,
                            danger: danger, lines: lines, figure: figure)
    }

    /// "Plenum in 2 quarters", "Plenum tonight".
    private static func quarters(_ left: Int, _ what: String) -> String? {
        if left < 0 { return nil }
        if left == 0 { return "\(what) tonight" }
        return "\(what) in \(left) quarter\(left == 1 ? "" : "s")"
    }

    // MARK: - Helpers

    private func names(state: RivalStorylineState, rival: GameCharacter?, game: Game) -> [String: String] {
        let ally = character(state.allyId, in: game)
        return [
            "rival": rival?.name ?? "the rival",
            "rivalFull": Content.fullName(rival),
            "rivalTitled": Content.titledName(rival),
            "ally": ally?.name ?? "your ally",
            "allyFull": Content.fullName(ally),
            "allyTitled": Content.titledName(ally),
            "patron": game.patron?.name ?? Content.noPatronName,
        ]
    }

    private func record(_ beat: RivalBeat, in state: inout RivalStorylineState) {
        state.beats.removeAll { $0.id == beat.id }
        state.beats.append(beat)
        if state.beats.count > RivalStorylineState.beatsKept {
            state.beats.removeFirst(state.beats.count - RivalStorylineState.beatsKept)
        }
    }

    private func stakeholders(_ changes: [FeelingChange], notes: [String: String], suffix: String? = nil) -> [StakeholderEffect] {
        changes.compactMap { change in
            let delta = change.stanceDelta
            guard delta != 0 else { return nil }
            let note = [notes[change.character.templateId], suffix].compactMap { $0 }.joined(separator: ", ")
            return StakeholderEffect(characterId: change.character.templateId,
                                     stanceDelta: Int(delta.rounded()),
                                     note: note.isEmpty ? nil : note)
        }
    }

    /// A deterministic UUID from a key (FNV-1a), for the scripted move and
    /// its counters: the same seed gives the same ids.
    static func stableUUID(_ key: String) -> UUID {
        let high = Game.fnv1a("hi|" + key), low = Game.fnv1a("lo|" + key)
        var bytes = [UInt8](repeating: 0, count: 16)
        for index in 0..<8 {
            bytes[index] = UInt8(truncatingIfNeeded: high >> (UInt64(index) * 8))
            bytes[8 + index] = UInt8(truncatingIfNeeded: low >> (UInt64(index) * 8))
        }
        bytes[6] = (bytes[6] & 0x0f) | 0x40
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: - Feeling changes

    /// A change to one character's four feeling stocks, priced in stance
    /// points exactly as the opinion recorder will remember it: the clamps
    /// applied, the grudge counted as its magnitude. `grudge` is the
    /// deepening of a grudge (positive = more resentment).
    struct FeelingChange {
        let character: GameCharacter
        var disposition = 0
        var gratitude = 0
        var fear = 0
        var grudge = 0

        var isNonZero: Bool { disposition != 0 || gratitude != 0 || fear != 0 || grudge != 0 }

        private var newDisposition: Int { max(-100, min(100, character.disposition + disposition)) }
        private var newGratitude: Int { max(0, min(100, character.gratitudeLevel + gratitude)) }
        private var newFear: Int { max(0, min(100, character.fearLevel + fear)) }
        private var newGrudgeLevel: Int { max(-100, min(100, character.grudgeLevel - grudge)) }

        /// The stance points this change is worth now (what the recorder records).
        var stanceDelta: Double {
            OpinionRecorder.stanceDelta(
                disposition: newDisposition - character.disposition,
                gratitude: newGratitude - character.gratitudeLevel,
                fear: newFear - character.fearLevel,
                grudge: max(0, -newGrudgeLevel) - character.grudgeMagnitude
            )
        }

        func apply() {
            let disposition = newDisposition, gratitude = newGratitude
            let fear = newFear, grudgeLevel = newGrudgeLevel
            character.disposition = disposition
            character.gratitudeLevel = gratitude
            character.fearLevel = fear
            character.grudgeLevel = grudgeLevel
        }
    }
}
