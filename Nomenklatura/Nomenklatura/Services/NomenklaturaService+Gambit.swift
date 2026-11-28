//
//  NomenklaturaService+Gambit.swift
//  Nomenklatura
//
//  Phase 3 of docs/plans/NOMENKLATURA_BOARD_DESIGN.md (§7): the threat. The
//  Central Committee that elects you can also remove you. Each turn every
//  challenger — the principal rival, a conspiracy's instigator, a Second
//  Secretary or Organization Department head with a large tail, a hostile
//  Predecessor — counts the votes against you. With enough of them and an
//  opening (you abroad at a summit, the country in disorder, your health in
//  question, a failed Five-Year Plan) they call an extraordinary plenum for
//  two turns later; with an overwhelming count (five votes in six) they
//  need no opening at all. It may leak through your network, and then you can lobby, preempt,
//  concede (unless their count is overwhelming) or postpone; or you learn of
//  it in the hall. A
//  plenum that removes you is staged (Game.stageRemoval), so a designated
//  heir can still inherit.
//
//  A conspiracy whose plotters count enough votes takes the same route at
//  its climax instead of a coup (conspiracyPlenumRoute).
//
//  Randomness (leaks, the arrest, the vote) is drawn from game.rng only.
//

import Foundation

extension NomenklaturaService {

    static let gambitFlagPrefix = "plenum_gambit_"
    static let gambitLobbyFlag = "plenum_gambit_lobby"
    static let gambitPreemptFlag = "plenum_gambit_preempt"
    static let gambitConcedeFlag = "plenum_gambit_concede"
    static let gambitPostponeFlag = "plenum_gambit_postpone"
    /// Responses to the sustained plenum's anti-party group.
    static let sweepGroupFlag = "plenum_sweep_group"
    static let spareGroupFlag = "plenum_spare_group"
    /// Written by the Five-Year Plan review when the plan fails.
    static let fiveYearPlanFailedTurnKey = "five_year_plan_failed_turn"
    static let secondSecretaryPostId = "second_secretary"
    static let stateProtectionPostId = "state_protection"

    private static var gambitAnswerFlags: [String] {
        [gambitLobbyFlag, gambitPreemptFlag, gambitConcedeFlag, gambitPostponeFlag]
    }

    // MARK: - Challengers

    /// Everyone positioned to call a plenum against you, in order of claim:
    /// the rival, a conspiracy's instigator, a kingmaker with a tail, a
    /// hostile Predecessor. Nobody who is with you, and nobody still waiting
    /// out a failed or bought-off attempt.
    func plenumChallengers(board: NomenklaturaBoard, game: Game) -> [GameCharacter] {
        var found: [GameCharacter] = []
        func consider(_ character: GameCharacter?) {
            guard let character, character.isAlive, character.isActive, isPoliticalActor(character),
                  !found.contains(where: { $0.id == character.id }) else { return }
            if let until = board.gambitCooldowns[character.id.uuidString], game.turnNumber < until { return }
            guard stanceScore(of: character, board: board, game: game) < BalanceConfig.ccWithYouThreshold else { return }
            found.append(character)
        }

        consider(game.primaryRival)
        if let conspiracy = ConspiracyService.shared.activeConspiracy(in: game) {
            consider(game.characters.first { $0.templateId == conspiracy.instigatorId })
        }
        for postId in [Self.secondSecretaryPostId, Self.cadresPostId] {
            if case .held(let holder) = occupancy(of: postId, board: board, game: game),
               tailVotes(of: holder, board: board, game: game) >= BalanceConfig.gambitKingmakerTailVotes {
                consider(holder)
            }
        }
        if let predecessor = game.characters.first(where: { $0.templateId == NomenklaturaCatalog.predecessorTemplateId }),
           predecessor.isActive,
           stanceScore(of: predecessor, board: board, game: game) <= BalanceConfig.ccAgainstThreshold {
            consider(predecessor)
        }
        return found
    }

    /// The challenger and, for a conspiracy's instigator, the other plotters.
    func gambitOrganizers(for challenger: GameCharacter, game: Game) -> [GameCharacter] {
        var organizers = [challenger]
        if let conspiracy = ConspiracyService.shared.activeConspiracy(in: game),
           conspiracy.instigatorId == challenger.templateId {
            for templateId in conspiracy.memberIds where templateId != challenger.templateId {
                if let member = game.characters.first(where: { $0.templateId == templateId && $0.isActive }) {
                    organizers.append(member)
                }
            }
        }
        return organizers
    }

    /// The motion every challenger moves: relieve the General Secretary.
    /// Organizers vote for it and their clients lean with them.
    func removalMotion(organizers: [GameCharacter]) -> PlenumMotion {
        let names = organizers.map(\.name).joined(separator: ", ")
        return PlenumMotion(
            kind: .noConfidence,
            targetIds: organizers.map(\.id.uuidString),
            title: "Relieve the General Secretary of their duties",
            detail: "Moved at an extraordinary plenum by \(names.isEmpty ? "a hostile bloc" : names)."
        )
    }

    /// The count a challenger makes before acting: every delegation that
    /// would not vote with you on their motion (no noise).
    func projectedVotesAgainst(organizers: [GameCharacter], board: NomenklaturaBoard, game: Game) -> Int {
        NomenklaturaCatalog.totalVotes - projectedVotes(on: removalMotion(organizers: organizers), board: board, game: game)
    }

    /// The live count against you on the plenum that has been called.
    func scheduledPlenumCount(game: Game) -> Int? {
        guard let board = board(in: game), let plan = board.scheduledPlenum else { return nil }
        let organizers = activeOrganizers(of: plan, game: game)
        guard !organizers.isEmpty else { return nil }
        return projectedVotesAgainst(organizers: organizers, board: board, game: game)
    }

    // MARK: - Openings

    /// A moment of weakness that lets a challenger move. nil = none today.
    func plenumOpening(game: Game) -> String? {
        let window = BalanceConfig.gambitOpeningWindowTurns
        if DiplomaticActionService.shared.isGeneralSecretaryAbroad(game: game) {
            return "while you are abroad at the summit"
        }
        if game.flags.contains(ChairmanHealthService.treatmentFlag) {
            return "while you are in the sanatorium"
        }
        let lastScare = game.intVariable(ChairmanHealthService.lastScareKey)
        if game.flags.contains(ChairmanHealthService.publicIllnessFlag)
            || (lastScare > 0 && game.turnNumber - lastScare <= window) {
            return "while your health is in question"
        }
        let failedPlan = game.intVariable(Self.fiveYearPlanFailedTurnKey)
        if failedPlan > 0 && game.turnNumber - failedPlan <= window {
            return "after the failure of the Five-Year Plan"
        }
        if game.stability < BalanceConfig.gambitStabilityOpening {
            return "with the country in disorder"
        }
        return nil
    }

    // MARK: - Turn Processing

    /// Answer any leak response that arrived only as a flag, then advance a
    /// called plenum (leak, re-offer, convene) or let the challengers count.
    /// No-op without a board.
    func processPlenumGambit(game: Game) {
        guard board(in: game) != nil else { return }

        for flag in Self.gambitAnswerFlags where game.flags.contains(flag) {
            answerPlenumLeak(flag: flag, game: game)
        }
        resolveGroupFlags(game: game)

        guard var board = board(in: game) else { return }
        if let plan = board.scheduledPlenum {
            advance(plan, board: &board, game: game)
            return
        }

        guard game.turnNumber >= BalanceConfig.gambitMinTurn else { return }

        var best: (organizers: [GameCharacter], against: Int)?
        for challenger in plenumChallengers(board: board, game: game) {
            let organizers = gambitOrganizers(for: challenger, game: game)
            let against = projectedVotesAgainst(organizers: organizers, board: board, game: game)
            if against > (best?.against ?? -1) { best = (organizers, against) }
        }
        guard let best, best.against >= BalanceConfig.gambitTriggerVotes else { return }
        // An opening, or a count so large that none is needed.
        let opening: String
        if let weakness = plenumOpening(game: game) {
            opening = weakness
        } else if best.against >= BalanceConfig.gambitOverwhelmingVotes {
            opening = "with five votes in six already counted"
        } else {
            return
        }

        var plan = PlenumGambit(
            organizerIds: best.organizers.map(\.id.uuidString),
            calledTurn: game.turnNumber,
            convenesTurn: game.turnNumber + BalanceConfig.gambitLeadTurns,
            opening: opening,
            projectedAgainst: best.against
        )
        // Calling a plenum is done quietly. The canvass may leak at once.
        rollLeak(&plan, organizers: best.organizers, board: board, game: game)
        board.scheduledPlenum = plan
        save(board, in: game)
    }

    private func advance(_ plan: PlenumGambit, board: inout NomenklaturaBoard, game: Game) {
        var plan = plan
        let organizers = activeOrganizers(of: plan, game: game)
        guard let lead = organizers.first, lead.id.uuidString == plan.organizerIds.first else {
            board.scheduledPlenum = nil
            save(board, in: game)
            if plan.leaked {
                recordPlenum("With its organizer gone, the extraordinary plenum never meets. The delegates go home and say they were never asked.",
                             title: "The Plenum Is Called Off", game: game)
            }
            return
        }

        if game.turnNumber >= plan.convenesTurn {
            board.scheduledPlenum = nil
            save(board, in: game)
            convene(plan, organizers: organizers, game: game)
            return
        }

        if !plan.leaked {
            rollLeak(&plan, organizers: organizers, board: board, game: game)
        } else if plan.postponed && !plan.reoffered {
            // The delegates are still in the capital; the choice comes round again.
            plan.reoffered = true
            queueLeakEvent(plan, organizers: organizers, board: board, game: game)
        }
        board.scheduledPlenum = plan
        save(board, in: game)
    }

    private func activeOrganizers(of plan: PlenumGambit, game: Game) -> [GameCharacter] {
        plan.organizerIds.compactMap { id in
            game.characters.first { $0.id.uuidString == id && $0.isAlive && $0.isActive }
        }
    }

    // MARK: - The Leak

    /// The conspiracy formula (members × 4 + network / 10, plus a parallel
    /// security directorate's informants). A plenum needs votes, so the
    /// members are everyone canvassed: the organizers, their clients in
    /// vote-bearing posts, and every holder who is not already with you.
    func gambitLeakChance(organizers: [GameCharacter], board: NomenklaturaBoard, game: Game) -> Int {
        let organizerKeys = Set(organizers.map(\.id.uuidString))
        var canvassed = organizers.count
        for post in NomenklaturaCatalog.posts where post.ccVotes > 0 {
            guard case .held(let holder) = occupancy(of: post.id, board: board, game: game),
                  !organizerKeys.contains(holder.id.uuidString) else { continue }
            let isClient = board.patronOf[holder.id.uuidString].map(organizerKeys.contains) ?? false
            if isClient || stance(forScore: stanceScore(of: holder, board: board, game: game)) != .withYou {
                canvassed += 1
            }
        }
        let agency = game.flags.contains("parallel_security_created") ? BalanceConfig.parallelAgencyConspiracyLeakBonus : 0
        let chance = canvassed * BalanceConfig.conspiracyLeakChancePerMember
            + game.network / BalanceConfig.conspiracyLeakNetworkDivisor + agency
        return min(BalanceConfig.gambitLeakChanceCap, max(0, chance))
    }

    private func rollLeak(_ plan: inout PlenumGambit, organizers: [GameCharacter], board: NomenklaturaBoard, game: Game) {
        let chance = gambitLeakChance(organizers: organizers, board: board, game: game)
        var rng = game.rng
        let roll = Int.random(in: 1...100, using: &rng)
        game.rng = rng
        guard roll <= chance else { return }
        plan.leaked = true
        queueLeakEvent(plan, organizers: organizers, board: board, game: game)
    }

    private func queueLeakEvent(_ plan: PlenumGambit, organizers: [GameCharacter], board: NomenklaturaBoard, game: Game) {
        guard let lead = organizers.first else { return }
        let against = projectedVotesAgainst(organizers: organizers, board: board, game: game)
        let others = organizers.dropFirst().map(\.name)
        let who = others.isEmpty ? lead.name : "\(lead.name), with \(others.joined(separator: ", ")),"
        let turnsLeft = max(0, plan.convenesTurn - game.turnNumber)
        let when = turnsLeft <= 1 ? "next turn" : "in \(turnsLeft) turns"

        var brief: String
        if plan.reoffered {
            brief = "The postponement holds, for now. The delegates \(lead.name) summoned are still in the capital, and the extraordinary plenum is set again for turn \(plan.convenesTurn).\n\nTheir count: \(against) of \(NomenklaturaCatalog.totalVotes). A majority of \(NomenklaturaCatalog.majority) removes you."
        } else {
            brief = "Your sources in the Central Committee apparatus report that \(who) is canvassing the delegations \(plan.opening). They want an extraordinary plenum \(when) with a single item on the agenda: your removal \"for reasons of health.\"\n\nTheir count: \(against) of \(NomenklaturaCatalog.totalVotes). A majority of \(NomenklaturaCatalog.majority) removes you."
        }
        // With five votes in six counted, there is nothing left you could offer them.
        let overwhelming = against >= BalanceConfig.gambitOverwhelmingVotes
        if overwhelming {
            brief += "\n\nWith five votes in six counted, \(lead.name) no longer needs anything you could offer."
        }
        brief += "\n\nThe Dossier's BOARD shows who stands where."

        var options = [
            EventResponse(
                id: "gambit_lobby",
                text: "Work the telephones: court the wavering delegations",
                shortText: "Lobby",
                effects: [:],
                followUpHint: "Costs \(BalanceConfig.gambitLobbyAPCost) action points. Up to \(BalanceConfig.gambitLobbyHolders) wavering holders come to owe you more",
                setsFlag: Self.gambitLobbyFlag
            ),
            EventResponse(
                id: "gambit_preempt",
                text: "Arrest the organizers before the plenum meets",
                shortText: "Preempt",
                effects: ["eliteLoyalty": BalanceConfig.gambitPreemptEliteCost, "network": BalanceConfig.gambitPreemptNetworkCost],
                riskLevel: .high,
                followUpHint: "State Protection puts the odds near \(preemptChance(organizers: organizers, board: board, game: game))%. If the arrests misfire, the plenum meets at once",
                setsFlag: Self.gambitPreemptFlag
            ),
        ]
        if !overwhelming {
            options.append(EventResponse(
                id: "gambit_concede",
                text: "Give \(lead.name) what they want: \(concessionDescription(for: lead, board: board, game: game))",
                shortText: "Concede",
                effects: ["standing": BalanceConfig.gambitConcedeStandingCost],
                followUpHint: "The plenum is called off. Their following grows",
                setsFlag: Self.gambitConcedeFlag
            ))
        }
        if !plan.postponed && game.decreeChargesRemaining > 0 {
            options.append(EventResponse(
                id: "gambit_postpone",
                text: "Sign a decree postponing the plenum",
                shortText: "Postpone",
                effects: [:],
                followUpHint: "Spends a decree charge and buys \(BalanceConfig.gambitPostponeTurns) turns",
                setsFlag: Self.gambitPostponeFlag
            ))
        }

        game.queueDynamicEvent(DynamicEvent(
            eventType: .networkIntel,
            priority: .elevated,
            title: plan.reoffered ? "The Plenum Is Set Again" : "An Extraordinary Plenum",
            briefText: brief,
            initiatingCharacterId: lead.id,
            initiatingCharacterName: lead.name,
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: options,
            iconName: "building.columns.fill",
            accentColor: "stampRed"
        ))
        logEvent("Your network reports that \(lead.name) is organizing an extraordinary plenum to remove you (their count: \(against) votes).",
                 game: game, kind: "plenum_gambit_leaked", importance: 9, characterId: lead.id.uuidString)
    }

    /// The board's popups that must be seen on time: a plenum warning (it
    /// convenes on its own date) and the sweep window after a plenum you won.
    static func isTimeCritical(_ event: DynamicEvent) -> Bool {
        event.responseOptions?.contains { option in
            guard let flag = option.setsFlag else { return false }
            return gambitAnswerFlags.contains(flag) || flag == sweepGroupFlag || flag == spareGroupFlag
        } ?? false
    }

    // MARK: - Answers

    /// A response the board's events offer, chosen in the UI or the harness
    /// (TurnCoordinator.applyDynamicEventResponse). Returns whether the
    /// board handled it.
    @discardableResult
    func handleEventResponse(_ response: EventResponse, game: Game) -> Bool {
        guard let flag = response.setsFlag else { return false }
        if Self.gambitAnswerFlags.contains(flag) {
            answerPlenumLeak(flag: flag, game: game)
            return true
        }
        if flag == Self.sweepGroupFlag || flag == Self.spareGroupFlag {
            resolveGroupFlags(game: game)
            return true
        }
        return false
    }

    /// Lobby, preempt, concede or postpone the plenum that leaked.
    @discardableResult
    func answerPlenumLeak(flag: String, game: Game) -> String? {
        game.flags.removeAll { $0 == flag }
        guard var board = board(in: game), var plan = board.scheduledPlenum, plan.leaked else { return nil }
        let organizers = activeOrganizers(of: plan, game: game)
        guard let lead = organizers.first else { return nil }
        let leadKey = lead.id.uuidString

        let message: String
        switch flag {
        case Self.gambitLobbyFlag:
            guard game.actionPoints >= BalanceConfig.gambitLobbyAPCost else {
                message = "There was no time to work the telephones. The delegations make up their own minds."
                break
            }
            game.actionPoints -= BalanceConfig.gambitLobbyAPCost
            let courted = court(lobbyTargets(organizers: organizers, board: board, game: game))
            plan.lobbied = true
            board.scheduledPlenum = plan
            message = courted.isEmpty
                ? "You work the telephones, but nobody on the line is still undecided."
                : "You work the telephones through the night. \(courted.map(\.name).joined(separator: ", ")) will remember who called."

        case Self.gambitPreemptFlag:
            let chance = preemptChance(organizers: organizers, board: board, game: game)
            var rng = game.rng
            let roll = Int.random(in: 1...100, using: &rng)
            game.rng = rng
            if roll <= chance {
                for organizer in organizers {
                    organizer.markRemovedFromPosition(reason: .imprisoned, turn: game.turnNumber)
                    organizer.fearLevel = min(100, organizer.fearLevel + 40)
                    organizer.disposition = max(-100, organizer.disposition - 20)
                }
                let organizerKeys = Set(plan.organizerIds)
                for client in game.characters where board.patronOf[client.id.uuidString].map(organizerKeys.contains) ?? false {
                    client.grudgeLevel = max(-100, client.grudgeLevel - 15)
                }
                applyRepressionFear(intensity: BalanceConfig.gambitPreemptRepression, game: game)
                board.scheduledPlenum = nil
                message = "State Protection moves before dawn. \(organizers.map(\.name).joined(separator: ", ")) are taken from their offices, and the extraordinary plenum is never convened. The delegations go home very quietly."
            } else {
                // The arrests misfire: the organizers convene the plenum at once.
                plan.convenesTurn = game.turnNumber
                board.scheduledPlenum = plan
                for client in game.characters where board.patronOf[client.id.uuidString] == leadKey {
                    client.disposition = max(-100, client.disposition - 10)
                }
                message = "The arrests misfire: \(lead.name) is warned and reaches the Central Committee building first. The plenum convenes at once, and every delegate knows you tried."
            }

        case Self.gambitConcedeFlag:
            guard projectedVotesAgainst(organizers: organizers, board: board, game: game) < BalanceConfig.gambitOverwhelmingVotes else {
                message = "\(lead.name) takes the meeting and listens politely. With five votes in six counted, they no longer need anything you could offer."
                break
            }
            message = concede(to: lead, board: &board, game: game)
            board.scheduledPlenum = nil
            board.gambitCooldowns[leadKey] = game.turnNumber + BalanceConfig.gambitConcedeCooldownTurns

        case Self.gambitPostponeFlag:
            guard !plan.postponed, game.decreeChargesRemaining > 0 else {
                message = "No decree can be issued. The plenum stands on its date."
                break
            }
            game.decreeChargesRemaining -= 1
            plan.postponed = true
            plan.convenesTurn += BalanceConfig.gambitPostponeTurns
            board.scheduledPlenum = plan
            message = "By decree the extraordinary plenum is postponed to turn \(plan.convenesTurn). \(lead.name) keeps counting."

        default:
            return nil
        }

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)
        JournalService.shared.addEntry(
            to: game,
            category: .plotDevelopment,
            title: "The Extraordinary Plenum",
            content: message,
            relatedCharacterId: leadKey,
            importance: 8,
            showToast: true
        )
        logEvent(message, game: game, kind: "plenum_gambit_answer", importance: 8, characterId: leadKey)
        return message
    }

    /// The holders a lobbying campaign reaches: undecided or narrowly
    /// against on the removal motion, heaviest followed delegations first.
    func lobbyTargets(organizers: [GameCharacter], board: NomenklaturaBoard, game: Game) -> [GameCharacter] {
        let organizerKeys = Set(organizers.map(\.id.uuidString))
        let low = Double(BalanceConfig.ccAgainstThreshold - BalanceConfig.gambitLobbyReach)
        let high = Double(BalanceConfig.ccWithYouThreshold)
        let order = castOrder(game)
        let reachable: [(holder: GameCharacter, weight: Double)] = NomenklaturaCatalog.posts.compactMap { post in
            guard post.ccVotes > 0,
                  case .held(let holder) = occupancy(of: post.id, board: board, game: game),
                  !organizerKeys.contains(holder.id.uuidString) else { return nil }
            var score = Double(stanceScore(of: holder, board: board, game: game))
            if let patron = board.patronOf[holder.id.uuidString], organizerKeys.contains(patron) {
                score -= BalanceConfig.plenumClientDefensePenalty
            }
            guard score >= low, score < high else { return nil }
            return (holder, Double(post.ccVotes) * (board.assignments[post.id]?.alignment ?? 0))
        }
        return reachable
            .sorted { ($0.weight, -(order[$0.holder.id] ?? Int.max)) > ($1.weight, -(order[$1.holder.id] ?? Int.max)) }
            .prefix(BalanceConfig.gambitLobbyHolders)
            .map(\.holder)
    }

    @discardableResult
    private func court(_ holders: [GameCharacter]) -> [GameCharacter] {
        for holder in holders {
            holder.gratitudeLevel = min(100, holder.gratitudeLevel + BalanceConfig.gambitLobbyGratitude)
            holder.disposition = min(100, holder.disposition + BalanceConfig.gambitLobbyDisposition)
        }
        return holders
    }

    /// Odds the arrests come off: your network, the Director of State
    /// Protection's loyalty, and the size of the organizer's machine.
    func preemptChance(organizers: [GameCharacter], board: NomenklaturaBoard, game: Game) -> Int {
        guard let lead = organizers.first else { return 0 }
        var chance = BalanceConfig.gambitPreemptBaseChance + (game.network - 50) / 2
            - commandedVotes(of: lead, board: board, game: game) / 3
        if case .held(let director) = occupancy(of: Self.stateProtectionPostId, board: board, game: game) {
            let directorKey = director.id.uuidString
            let inOnIt = organizers.contains { $0.id == director.id }
                || board.patronOf[directorKey].map { patron in organizers.contains { $0.id.uuidString == patron } } ?? false
            if inOnIt {
                chance -= BalanceConfig.gambitPreemptSecurityHostility
            } else {
                switch stance(forScore: stanceScore(of: director, board: board, game: game)) {
                case .withYou: chance += BalanceConfig.gambitPreemptSecurityBacking
                case .against: chance -= BalanceConfig.gambitPreemptSecurityHostility
                case .undecided: break
                }
            }
        }
        return min(90, max(5, chance))
    }

    /// What a concession hands over: a post for one of theirs, or failing
    /// that, their faction's line.
    private func concessionPost(for lead: GameCharacter, board: NomenklaturaBoard, game: Game) -> (post: PostDefinition, displaced: GameCharacter?)? {
        let eligible = NomenklaturaCatalog.posts.filter {
            $0.ccVotes > 0 && $0.id != Self.heirPostId && $0.id != Self.cadresPostId && !isRegionLost($0, game: game)
        }
        let byWeight = eligible.sorted { ($0.ccVotes, $1.id) > ($1.ccVotes, $0.id) }
        if let vacancy = byWeight.first(where: { post in
            if case .vacant = occupancy(of: post.id, board: board, game: game) { return true }
            return false
        }) {
            return (vacancy, nil)
        }
        // No vacancy: they want a seat held by someone who is not yours.
        let leadKey = lead.id.uuidString
        for post in byWeight {
            guard case .held(let holder) = occupancy(of: post.id, board: board, game: game),
                  holder.id != lead.id,
                  board.patronOf[holder.id.uuidString] != leadKey,
                  board.patronOf[holder.id.uuidString] != Self.playerPatron,
                  stance(forScore: stanceScore(of: holder, board: board, game: game)) != .withYou else { continue }
            return (post, holder)
        }
        return nil
    }

    private func concessionDescription(for lead: GameCharacter, board: NomenklaturaBoard, game: Game) -> String {
        guard let (post, displaced) = concessionPost(for: lead, board: board, game: game) else {
            return "their faction's line, adopted as policy"
        }
        if let displaced { return "the post of \(post.title) for one of their people (\(displaced.name) is moved out)" }
        return "the vacant post of \(post.title) for one of their people"
    }

    private func concede(to lead: GameCharacter, board: inout NomenklaturaBoard, game: Game) -> String {
        lead.disposition = min(100, lead.disposition + 10)
        if let (post, displaced) = concessionPost(for: lead, board: board, game: game),
           let pick = actingPick(for: post, by: lead, board: &board, game: game) {
            if let displaced {
                vacatePost(heldBy: displaced, board: &board, game: game)
                unseat(displaced, rank: post.rank)
                displaced.title = "Cadre of the Reserve"
                displaced.grudgeLevel = max(-100, displaced.grudgeLevel + BalanceConfig.boardActingDisplacedGrudge)
            }
            install(pick, in: post, appointedBy: lead.id.uuidString,
                    alignment: BalanceConfig.ccNewAppointeeAlignment, board: &board, game: game)
            board.patronOf[pick.id.uuidString] = lead.id.uuidString
            return "You give way. \(pick.name), \(lead.name)'s choice, becomes \(post.title), and the extraordinary plenum is quietly called off. \(lead.name)'s following grows by \(post.ccVotes) votes."
        }
        if let faction = game.factions.first(where: { $0.factionId == lead.factionId }) {
            faction.power = min(100, faction.power + BalanceConfig.gambitConcedeFactionGain)
            faction.playerStanding = min(100, faction.playerStanding + BalanceConfig.gambitConcedeFactionGain)
        }
        return "You give way: \(lead.name)'s faction has its line adopted as policy, and the extraordinary plenum is quietly called off."
    }

    // MARK: - The Plenum Convenes

    private func convene(_ plan: PlenumGambit, organizers: [GameCharacter], game: Game) {
        guard var board = board(in: game), let lead = organizers.first else { return }
        let leadKey = lead.id.uuidString
        let motion = removalMotion(organizers: organizers)

        // On the day the organizers recount; short of a majority, they let it
        // lapse. A storyline's plenum goes to the vote regardless: the rival
        // has staked the challenge on it.
        if plan.storylineCalled != true,
           NomenklaturaCatalog.totalVotes - projectedVotes(on: motion, board: board, game: game) < NomenklaturaCatalog.majority {
            board.gambitCooldowns[leadKey] = game.turnNumber + BalanceConfig.gambitWithdrawCooldownTurns
            save(board, in: game)
            if plan.leaked {
                recordPlenum("On the eve of the plenum \(lead.name) counts again and finds the votes are no longer there. The extraordinary plenum is allowed to lapse.",
                             title: "The Plenum Lapses", game: game)
            }
            return
        }

        let (withYou, against) = castVotes(on: motion, board: board, game: game)
        applyGambitVerdict(plan, organizers: organizers, withYou: withYou, against: against, game: game)
    }

    /// The hall has voted: removal is staged (an heir may inherit); a
    /// defeat exposes the organizers as an anti-party group.
    /// Internal (not private) so the board tests can pin both verdicts.
    func applyGambitVerdict(_ plan: PlenumGambit, organizers: [GameCharacter], withYou: Int, against: Int, game: Game) {
        guard var board = board(in: game), let lead = organizers.first else { return }
        let leadKey = lead.id.uuidString
        let motion = removalMotion(organizers: organizers)
        board.lastPlenum = PlenumRecord(turn: game.turnNumber, title: motion.title, withYou: withYou, against: against,
                                        carried: against < NomenklaturaCatalog.majority)
        HallSessionPresentation.recordResolvedGambit(plan, in: game)
        if against >= NomenklaturaCatalog.majority {
            save(board, in: game)
            let surprise = plan.leaked ? "" : " You learned of it in the hall."
            let reason = "An extraordinary plenum of the Central Committee, called by \(lead.name) \(plan.opening), votes \(against) to \(withYou) to relieve you of your duties \"for reasons of health.\"\(surprise)"
            recordPlenum(reason, title: "Extraordinary Plenum: The General Secretary Is Relieved", game: game)
            game.stageRemoval(reason: reason)
            return
        }

        board.exposedPlotters = organizers.map(\.id.uuidString)
        board.exposedTurn = game.turnNumber
        board.gambitCooldowns[leadKey] = game.turnNumber + BalanceConfig.gambitDefeatCooldownTurns
        save(board, in: game)
        game.applyStat("standing", change: BalanceConfig.gambitSustainedStandingGain)
        let narrative = "The extraordinary plenum \(lead.name) called meets and rejects the motion to remove you, \(withYou) to \(against). The organizers stand exposed as an anti-party group."
        recordPlenum(narrative, title: "Extraordinary Plenum: You Are Sustained", game: game)
        queueGroupEvent(organizers: organizers, withYou: withYou, against: against, game: game)
    }

    // MARK: - The Conspiracy's Plenum Route

    /// The votes a group of plotters can deliver themselves: the followed
    /// share of every delegation held by one of them or by their clients.
    func blocVotes(of members: [GameCharacter], board: NomenklaturaBoard, game: Game) -> Int {
        let keys = Set(members.map(\.id.uuidString))
        var votes = 0.0
        for post in NomenklaturaCatalog.posts where post.ccVotes > 0 && !isRegionLost(post, game: game) {
            guard case .held(let holder) = occupancy(of: post.id, board: board, game: game) else { continue }
            let key = holder.id.uuidString
            guard keys.contains(key) || board.patronOf[key].map(keys.contains) == true else { continue }
            votes += Double(post.ccVotes) * (board.assignments[post.id]?.alignment ?? 0)
        }
        return Int(votes.rounded())
    }

    /// A conspiracy at its climax whose plotters command enough votes of
    /// their own goes to a plenum instead of the barracks. Your defense
    /// there is your Central Committee, not the garrison. Forewarned (you
    /// chose to watch), you worked the delegations first. Returns nil when
    /// the plotters' bloc is too small — the coup goes ahead — or there is
    /// no board.
    func conspiracyPlenumRoute(members: [GameCharacter], forewarned: Bool, game: Game) -> PlenumResult? {
        guard var board = board(in: game), !members.isEmpty else { return nil }
        guard blocVotes(of: members, board: board, game: game) >= BalanceConfig.conspiracyPlenumRouteVotes else { return nil }
        let motion = removalMotion(organizers: members)

        if forewarned {
            court(lobbyTargets(organizers: members, board: board, game: game))
        }
        let (withYou, against) = castVotes(on: motion, board: board, game: game)
        let removed = against >= NomenklaturaCatalog.majority
        let names = members.map(\.name).joined(separator: ", ")
        board.lastPlenum = PlenumRecord(turn: game.turnNumber, title: motion.title, withYou: withYou, against: against, carried: !removed)
        // Whatever the verdict, no other challenger's plenum survives this one.
        board.scheduledPlenum = nil

        let narrative: String
        if removed {
            narrative = "The plotters do not send soldiers. They send telegrams. \(names) convene the Central Committee, and it votes \(against) to \(withYou) to relieve you of your duties \"for reasons of health.\""
            save(board, in: game)
            recordPlenum(narrative, title: "Plenum: The Conspiracy Prevails", game: game)
            game.stageRemoval(reason: narrative)
        } else {
            board.exposedPlotters = members.map(\.id.uuidString)
            board.exposedTurn = game.turnNumber
            save(board, in: game)
            narrative = "The plotters take their case to the Central Committee instead of the barracks, and lose it, \(withYou) to \(against). \(names) stand exposed as an anti-party group."
            recordPlenum(narrative, title: "Plenum: The Conspiracy Is Exposed", game: game)
            queueGroupEvent(organizers: members, withYou: withYou, against: against, game: game)
        }
        return PlenumResult(motion: motion, withYou: withYou, against: against, sustained: !removed, narrative: narrative)
    }

    // MARK: - The Anti-Party Group

    private func queueGroupEvent(organizers: [GameCharacter], withYou: Int, against: Int, game: Game) {
        let names = organizers.map(\.name).joined(separator: ", ")
        game.queueDynamicEvent(DynamicEvent(
            eventType: .institutionalChange,
            priority: .elevated,
            title: "The Plenum Sustains You",
            briefText: "The Central Committee has voted \(withYou) to \(against) to keep you. \(names) moved against you and lost.\n\nFor a day or two the hall will let you do as you like with them.",
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: [
                EventResponse(
                    id: "sweep_group",
                    text: "Sweep them from the Central Committee and their posts",
                    shortText: "Sweep",
                    effects: [:],
                    followUpHint: "The plenum has already condemned them. The cost is small, and their posts fall vacant",
                    setsFlag: Self.sweepGroupFlag
                ),
                EventResponse(
                    id: "spare_group",
                    text: "Show restraint: let them keep their seats",
                    shortText: "Spare",
                    effects: [:],
                    followUpHint: "They keep their posts, and know that you know",
                    setsFlag: Self.spareGroupFlag
                ),
            ],
            iconName: "building.columns.fill",
            accentColor: "stampRed"
        ))
    }

    private func resolveGroupFlags(game: Game) {
        if game.flags.contains(Self.sweepGroupFlag) {
            game.flags.removeAll { $0 == Self.sweepGroupFlag || $0 == Self.spareGroupFlag }
            sweepAntiPartyGroup(game: game)
        } else if game.flags.contains(Self.spareGroupFlag) {
            game.flags.removeAll { $0 == Self.spareGroupFlag }
            spareAntiPartyGroup(game: game)
        }
    }
}
