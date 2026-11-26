//
//  ConspiracyService.swift
//  Nomenklatura
//
//  The aggregator the betrayal fantasy was missing: individual grudges,
//  factional resentment, and regime weakness coalesce into an actual plot
//  against the Chairman — one that forms silently, recruits over turns,
//  leaks through your network, offers a dramatic decision when exposed,
//  and climaxes in a coup attempt resolved against your real defenses —
//  or, when the plotters count enough Central Committee votes, in a plenum
//  (NomenklaturaService.conspiracyPlenumRoute), where your defense is your
//  majority instead. On the board a plot recruits through patronage (the
//  instigator's clients and those already against you first), its strength
//  is the votes its members command, and a sidelined official with a tail
//  can still lead or join one.
//
//  Deliberately schema-free: the single active conspiracy is JSON-encoded
//  into game.variables["active_conspiracy"] (the RivalMove/prosecution
//  pattern). Counterplay works through EXISTING tools — detain, exile, or
//  execute an exposed conspirator via the Dossier/Security bureau and the
//  plot weakens automatically; remove the instigator and it collapses.
//

import Foundation

struct Conspiracy: Codable {
    var instigatorId: String          // GameCharacter.templateId
    var memberIds: [String]           // includes instigator
    var formedTurn: Int
    var exposed: Bool = false
    var watchBonus: Bool = false      // player chose WATCH after exposure
    var whisperSent: Bool = false     // early ambient warning fired
}

@MainActor
final class ConspiracyService {
    static let shared = ConspiracyService()
    private init() {}

    private static let storageKey = "active_conspiracy"

    // MARK: - Persistence

    func activeConspiracy(in game: Game) -> Conspiracy? {
        guard let raw = game.variables[Self.storageKey],
              let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Conspiracy.self, from: data)
    }

    private func save(_ conspiracy: Conspiracy?, in game: Game) {
        guard let conspiracy,
              let data = try? JSONEncoder().encode(conspiracy),
              let raw = String(data: data, encoding: .utf8) else {
            game.variables[Self.storageKey] = nil
            return
        }
        game.variables[Self.storageKey] = raw
    }

    // MARK: - Turn Processing

    func processTurn(game: Game) {
        var rng = game.rng
        defer { game.rng = rng }

        // Reader for `parallel_security_created` (create_security_agency,
        // Tier D): the parallel directorate cuts both ways — its informant
        // web makes plots leak faster (see the exposure roll below), but a
        // rival chain of command corrodes the army's trust in the Chairman
        // for as long as it exists.
        if game.flags.contains("parallel_security_created"),
           game.turnNumber % BalanceConfig.parallelAgencyDriftIntervalTurns == 0 {
            game.applyStat("militaryLoyalty", change: BalanceConfig.parallelAgencyMilitaryLoyaltyDrift)
        }

        guard var conspiracy = activeConspiracy(in: game) else {
            // Stale response flags from a previous conspiracy would silently
            // auto-resolve the next one the turn it forms — clear them first.
            // Only mutate the persisted flags array when something matches,
            // so the common no-conspiracy path stays a true no-op.
            if game.flags.contains(where: { $0.hasPrefix("conspiracy_") }) {
                game.flags.removeAll { $0.hasPrefix("conspiracy_") }
            }
            checkFormation(game: game, using: &rng)
            return
        }

        // Resolve the player's exposure-event stance from last briefing.
        if game.flags.contains("conspiracy_strike") {
            game.flags.removeAll { $0.hasPrefix("conspiracy_") }
            resolveStrike(conspiracy, game: game)
            save(nil, in: game)
            return
        }
        if game.flags.contains("conspiracy_infiltrate") {
            game.flags.removeAll { $0.hasPrefix("conspiracy_") }
            resolveInfiltration(conspiracy, game: game)
            save(nil, in: game)
            return
        }
        if game.flags.contains("conspiracy_watch") {
            game.flags.removeAll { $0.hasPrefix("conspiracy_") }
            conspiracy.watchBonus = true
        }

        // Members removed from active service (detained, exiled, executed by
        // the player's existing tools) fall out of the plot.
        let before = conspiracy.memberIds.count
        conspiracy.memberIds = conspiracy.memberIds.filter { id in
            character(id, in: game)?.isActive == true
        }
        if conspiracy.memberIds.count < before {
            logEvent(game, importance: 6,
                     "The arrests have been noticed. Certain late-night meetings have gone quiet.")
        }

        // Decapitation: instigator removed -> the plot unravels.
        guard conspiracy.memberIds.contains(conspiracy.instigatorId),
              let instigator = character(conspiracy.instigatorId, in: game) else {
            collapse(conspiracy, game: game)
            save(nil, in: game)
            return
        }

        // Recruitment: one attempt per turn, capped at 5 members.
        if conspiracy.memberIds.count < BalanceConfig.conspiracyMaxMembers, Int.random(in: 1...100, using: &rng) <= BalanceConfig.conspiracyRecruitChance,
           let recruit = recruitCandidate(for: instigator, conspiracy: conspiracy, game: game, using: &rng) {
            conspiracy.memberIds.append(recruit.templateId)
        }

        // Early ambient warning — paranoia fuel, names no one.
        if !conspiracy.whisperSent && !conspiracy.exposed
            && game.turnNumber >= conspiracy.formedTurn + BalanceConfig.conspiracyWhisperDelayTurns && game.network >= BalanceConfig.conspiracyWhisperNetworkThreshold {
            conspiracy.whisperSent = true
            logEvent(game, importance: 7,
                     "Your sources report a pattern: certain senior men keep finding reasons to meet without minutes being taken.")
        }

        // Leak: more conspirators = more surfaces; your network does the rest.
        // A parallel security directorate (create_security_agency) adds its
        // own informant web to the exposure roll.
        if !conspiracy.exposed {
            let agencyBonus = game.flags.contains("parallel_security_created")
                ? BalanceConfig.parallelAgencyConspiracyLeakBonus : 0
            let leakChance = conspiracy.memberIds.count * BalanceConfig.conspiracyLeakChancePerMember + game.network / BalanceConfig.conspiracyLeakNetworkDivisor + agencyBonus
            if Int.random(in: 1...100, using: &rng) <= leakChance {
                conspiracy.exposed = true
                queueExposureEvent(conspiracy, instigator: instigator, game: game)
                // The player must get at least one turn to answer the
                // exposure event before the climax can fire.
                save(conspiracy, in: game)
                return
            }
        }

        // Climax: the plot moves when it is strong or has waited long enough.
        let turnsActive = game.turnNumber - conspiracy.formedTurn
        if turnsActive >= BalanceConfig.conspiracyClimaxMaxTurns || (strength(of: conspiracy, in: game) >= BalanceConfig.conspiracyEarlyClimaxStrength && turnsActive >= BalanceConfig.conspiracyEarlyClimaxMinTurns) {
            // Plotters who count the votes take them to a plenum, not the
            // barracks. (The plenum draws on game.rng: hand it the live stream.)
            let members = conspiracy.memberIds.compactMap { character($0, in: game) }.filter(\.isActive)
            game.rng = rng
            let plenum = NomenklaturaService.shared.conspiracyPlenumRoute(
                members: members, forewarned: conspiracy.watchBonus, game: game)
            rng = game.rng
            if plenum == nil {
                resolveCoupAttempt(conspiracy, game: game, using: &rng)
            }
            save(nil, in: game)
            return
        }

        save(conspiracy, in: game)
    }

    // MARK: - Formation

    private func checkFormation(game: Game, using rng: inout SeededRNG) {
        // Regime weakness is the precondition; a credible aggrieved senior
        // figure is the spark. The primary rival qualifies naturally — and a
        // Chairman whose failing health is public raises the question of
        // succession all by itself.
        let weakness = game.eliteLoyalty < BalanceConfig.conspiracyEliteLoyaltyWeaknessThreshold || game.stability < BalanceConfig.conspiracyStabilityWeaknessThreshold
            || game.intVariable("elite_resentment") >= 50
            || game.flags.contains(ChairmanHealthService.publicIllnessFlag)
        guard weakness, game.turnNumber > BalanceConfig.conspiracyFormationGraceTurns else { return }

        let candidates = instigatorCandidates(game: game)

        var formationChance = BalanceConfig.conspiracyFormationBaseChance
        if candidates.contains(where: { $0.isEmbitteredReturnee }) { formationChance += BalanceConfig.conspiracyReturneeFormationBonus }
        if game.flags.contains(ChairmanHealthService.publicIllnessFlag) { formationChance += BalanceConfig.conspiracyIllnessFormationBonus }
        // A broken term limit leaves no agreed successor: plotters circle,
        // more so while the Chairman's illness is public (TermLimitService).
        if game.flags.contains(TermLimitService.brokenFlag) {
            formationChance += BalanceConfig.conspiracyThirdTermFormationBonus
            if game.flags.contains(ChairmanHealthService.publicIllnessFlag) {
                formationChance += BalanceConfig.conspiracyThirdTermIllnessBonus
            }
        }

        guard !candidates.isEmpty, Int.random(in: 1...100, using: &rng) <= formationChance,
              let instigator = candidates.randomElement(using: &rng) else { return }

        let conspiracy = Conspiracy(
            instigatorId: instigator.templateId,
            memberIds: [instigator.templateId],
            formedTurn: game.turnNumber
        )
        save(conspiracy, in: game)
        // Formation is silent. The Chairman learns of it the hard way.
    }

    /// Who could start a plot: credible, driven and aggrieved. Embittered
    /// returnees qualify on the rank they USED to hold — the networks of a
    /// purged deputy don't vanish with the title — and for them a deep
    /// enough grudge substitutes for ambition (the revenge loop). A sidelined
    /// official keeps a voice through patronage: an honorary chair or an
    /// embassy with a tail of clients behind it still counts, and a rival
    /// you sidelined nurses the grievance.
    /// Internal (not private) so the board tests can pin it.
    func instigatorCandidates(game: Game) -> [GameCharacter] {
        let service = NomenklaturaService.shared
        return game.characters.filter { c in
            guard c.isActive && !c.isPatron else { return false }
            let seniority = max(c.positionIndex ?? 0,
                                c.isEmbitteredReturnee ? (c.previousPositionIndex ?? 0) : 0)
            let sidelinedVoice = service.hasSidelinedVoice(c, in: game)
            let driven = c.personalityAmbitious >= 50
                || (c.isEmbitteredReturnee && c.grudgeMagnitude >= 50)
            let aggrieved = c.disposition <= -20 || c.grudgeLevel <= -40
                || (c.isRival && c.disposition <= 10)
                || (sidelinedVoice && wasSidelinedRival(c, in: game) && c.disposition <= 10)
            return (seniority >= BalanceConfig.conspiracyInstigatorMinSeniority || sidelinedVoice) && driven && aggrieved
        }
    }

    /// Internal (not private) so the board tests can drive it directly.
    func recruitCandidate(for instigator: GameCharacter, conspiracy: Conspiracy, game: Game, using rng: inout SeededRNG) -> GameCharacter? {
        let service = NomenklaturaService.shared
        let board = service.board(in: game)
        let instigatorKey = instigator.id.uuidString
        // On the board a plot recruits through patronage: the instigator's
        // own clients, and the holders already voting against you.
        func isClient(_ c: GameCharacter) -> Bool { board?.patronOf[c.id.uuidString] == instigatorKey }
        func isAgainstYou(_ c: GameCharacter) -> Bool {
            guard let board, service.holdsWorkingPost(c, in: game) else { return false }
            return service.stance(forScore: service.stanceScore(of: c, board: board, game: game)) == .against
        }
        let pool = game.characters.filter { c in
            guard c.isActive && !c.isPatron && service.isPoliticalActor(c)
                    && !conspiracy.memberIds.contains(c.templateId)
                    && c.fearLevel <= BalanceConfig.npcHighFearThreshold else { return false }   // the terrified do not conspire
            let seniority = max(c.positionIndex ?? 0,
                                c.isEmbitteredReturnee ? (c.previousPositionIndex ?? 0) : 0)
            guard seniority >= 4 || isClient(c) || service.hasSidelinedVoice(c, in: game) else { return false }
            return isClient(c) || isAgainstYou(c)
                || (c.disposition < 25 && c.grudgeLevel < -20)
                || (c.factionId != nil && c.factionId == instigator.factionId && c.disposition < 35)
                || c.isEmbitteredReturnee   // the returned need no other reason
        }
        // The instigator's people and your open opponents are asked first.
        let firstAsked = pool.filter { isClient($0) || isAgainstYou($0) }
        let asked = firstAsked.isEmpty ? pool : firstAsked
        // The returned conspire first — weight embittered returnees triple.
        var weighted = asked
        for c in asked where c.isEmbitteredReturnee {
            weighted.append(c)
            weighted.append(c)
        }
        return weighted.randomElement(using: &rng)
    }

    // MARK: - Exposure decision

    private func queueExposureEvent(_ conspiracy: Conspiracy, instigator: GameCharacter, game: Game) {
        let others = conspiracy.memberIds.count - 1
        let scale = others > 0 ? "at least \(others) other figure\(others == 1 ? "" : "s")" : "an unknown number of others"
        let event = DynamicEvent(
            eventType: .urgentInterruption,
            priority: .critical,
            title: "A Conspiracy Uncovered",
            briefText: "A courier you trust delivers a single sheet, unsigned.\n\n\(instigator.name) has been holding meetings that do not appear in any calendar. \(scale.prefix(1).uppercased() + scale.dropFirst()) attend. They speak of \"the question of succession\" — and you are still alive.\n\nHow the Chairman answers a conspiracy defines the Chairmanship.",
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: [
                EventResponse(
                    id: "strike",
                    text: "Strike now — arrest everyone implicated tonight",
                    shortText: "Strike Now",
                    effects: [:],
                    followUpHint: "Decisive, public, and the elite will remember the knock at the door",
                    setsFlag: "conspiracy_strike"
                ),
                EventResponse(
                    id: "infiltrate",
                    text: "Turn one of them quietly — unravel it from inside",
                    shortText: "Infiltrate",
                    effects: ["network": -15],
                    followUpHint: "Bloodless, if your network is good enough to manage it",
                    setsFlag: "conspiracy_infiltrate"
                ),
                EventResponse(
                    id: "watch",
                    text: "Watch and wait — let them commit themselves fully",
                    shortText: "Watch",
                    effects: [:],
                    followUpHint: "Forewarned is forearmed — but the plot keeps growing",
                    setsFlag: "conspiracy_watch"
                )
            ],
            iconName: "eye.trianglebadge.exclamationmark.fill",
            accentColor: "stampRed"
        )
        game.queueDynamicEvent(event)
        logEvent(game, importance: 9, "Conspiracy exposed: \(instigator.name) is plotting against the Chairman.")
    }

    // MARK: - Resolutions

    private func resolveStrike(_ conspiracy: Conspiracy, game: Game) {
        let members = conspiracy.memberIds.compactMap { character($0, in: game) }
        for member in members where member.isActive {
            member.markRemovedFromPosition(reason: .imprisoned, turn: game.turnNumber)
            member.fearLevel = min(100, member.fearLevel + 40)
            member.disposition = max(-100, member.disposition - 20)
        }
        game.applyStat("standing", change: 8)
        game.applyStat("stability", change: -5)
        game.applyStat("eliteLoyalty", change: -(3 * members.count))
        let summary = "The conspiracy is broken in a single night. \(members.map(\.name).joined(separator: ", ")) taken from their beds. The Politburo is silent at breakfast — the kind of silence that remembers."
        logEvent(game, importance: 9, summary)
        stageOverlay(game, stamp: "EXECUTED", title: "THE NIGHT OF ARRESTS", body: summary, accent: .red)
        game.variables["press_domestic_flash"] = "order_restored"
    }

    private func resolveInfiltration(_ conspiracy: Conspiracy, game: Game) {
        let members = conspiracy.memberIds.compactMap { character($0, in: game) }
        for member in members {
            member.fearLevel = min(100, member.fearLevel + 30)
            member.disposition = max(-100, member.disposition - 10)
        }
        game.applyStat("rivalThreat", change: -5)
        let summary = "Your agent inside the conspiracy delivered everything: names, dates, hesitations. Confronted privately with their own words, the plotters scatter. No arrests, no martyrs — only \(members.count) senior figures who now know the Chairman saw them coming. Full list filed: \(members.map(\.name).joined(separator: ", "))."
        logEvent(game, importance: 9, summary)
        stageOverlay(game, stamp: "CLASSIFIED", title: "THE PLOT UNRAVELED", body: summary, accent: .gold)
    }

    private func collapse(_ conspiracy: Conspiracy, game: Game) {
        for id in conspiracy.memberIds {
            if let member = character(id, in: game), member.isActive {
                member.fearLevel = min(100, member.fearLevel + 25)
            }
        }
        logEvent(game, importance: 7,
                 "With its center removed, the conspiracy dissolves before it ever had a name. Its members return to their offices and wait, very quietly, to see who knew.")
    }

    private func resolveCoupAttempt(_ conspiracy: Conspiracy, game: Game, using rng: inout SeededRNG) {
        let attack = strength(of: conspiracy, in: game) + Int.random(in: 1...BalanceConfig.coupAttackRollMax, using: &rng)
        let chiefCompetence = bureauChief(for: "securityServices", in: game)?.personalityCompetent ?? 50
        let defense = game.militaryLoyalty / 2 + game.network / 4 + game.eliteLoyalty / 4
            + chiefCompetence / 5 + (conspiracy.watchBonus ? BalanceConfig.coupWatchDefenseBonus : 0)

        let members = conspiracy.memberIds.compactMap { character($0, in: game) }
        let names = members.map(\.name).joined(separator: ", ")

        if attack > defense {
            if game.militaryLoyalty < BalanceConfig.coupFatalMilitaryLoyaltyThreshold {
                // The garrison does not answer. Staged so a designated heir can
                // still inherit — the end check after the pipeline resolves it.
                game.stageRemoval(reason: "Soldiers in the corridors before dawn. The men who came for you carried a typed resolution with \(members.count) signatures — and the garrison commander's was among them.")
                logEvent(game, importance: 10, "The conspiracy struck. The military did not answer the Chairman's call.")
            } else {
                // The coup fails to take the building but wounds the throne.
                for member in members where member.isActive {
                    member.disposition = max(-100, member.disposition - 10)
                }
                if let instigator = character(conspiracy.instigatorId, in: game), instigator.isActive {
                    instigator.markRemovedFromPosition(reason: .exiled, turn: game.turnNumber)
                }
                game.applyStat("standing", change: -25)
                game.applyStat("eliteLoyalty", change: -15)
                game.applyStat("stability", change: -12)
                game.applyStat("militaryLoyalty", change: -8)
                game.applyStat("rivalThreat", change: 20)
                let summary = "A night of confused orders and seized radio stations. You hold the building — barely. \(names) moved openly against you, and though the plot failed, the whole apparatus watched the Chairman bleed."
                logEvent(game, importance: 10, summary)
                stageOverlay(game, stamp: "STATE OF EMERGENCY", title: "THE NIGHT THEY MOVED", body: summary, accent: .red)
                game.variables["press_domestic_flash"] = "state_of_emergency"
            }
        } else {
            for member in members where member.isActive {
                member.markRemovedFromPosition(reason: .imprisoned, turn: game.turnNumber)
                member.fearLevel = min(100, member.fearLevel + 40)
            }
            game.applyStat("standing", change: 10)
            game.applyStat("eliteLoyalty", change: 5)
            game.applyStat("stability", change: -5)
            let summary = "They moved at 3 a.m. and found every door already held against them. \(names) in custody by sunrise. The apparatus draws the obvious lesson: the Chairman cannot be surprised."
            logEvent(game, importance: 10, summary)
            stageOverlay(game, stamp: "ORDER RESTORED", title: "THE 3 A.M. PLOT", body: summary, accent: .gold)
            game.variables["press_domestic_flash"] = "order_restored"
        }
    }

    // MARK: - Helpers

    /// Internal (not private) so the board tests can pin it.
    func strength(of conspiracy: Conspiracy, in game: Game) -> Int {
        // On the board a plot is as strong as the votes its members command:
        // their own delegations plus their clients'.
        let service = NomenklaturaService.shared
        if let board = service.board(in: game) {
            return conspiracy.memberIds.compactMap { character($0, in: game) }
                .reduce(0) { $0 + service.commandedVotes(of: $1, board: board, game: game) }
                + conspiracy.memberIds.count * BalanceConfig.conspiracyStrengthPerMember
        }
        return conspiracy.memberIds.compactMap { character($0, in: game) }
            .reduce(0) { total, member in
                // Returnees plot with the residual networks of the rank they
                // held before the fall (slightly decayed) — a purged deputy
                // is not a nobody just because their office was taken.
                let residual = member.isEmbitteredReturnee
                    ? max(0, (member.previousPositionIndex ?? 0) - 1) : 0
                return total + max(member.positionIndex ?? 0, residual) * 2
            } + conspiracy.memberIds.count * BalanceConfig.conspiracyStrengthPerMember
    }

    private func character(_ templateId: String, in game: Game) -> GameCharacter? {
        game.characters.first { $0.templateId == templateId }
    }

    /// A former principal rival you sent to an honorary chair or an embassy.
    private func wasSidelinedRival(_ character: GameCharacter, in game: Game) -> Bool {
        !character.isRival && game.flags.contains("rival_designated_\(character.id.uuidString)")
    }

    /// Stage the full-screen Constructivist overlay for the next briefing.
    private func stageOverlay(_ game: Game, stamp: String, title: String, body: String, accent: StateEventPayload.Accent) {
        game.stageStateEvent(StateEventPayload(
            id: UUID().uuidString, stampText: stamp, title: title, body: body, accent: accent
        ), priority: 3)
    }

    private func logEvent(_ game: Game, importance: Int, _ summary: String) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .crisis, summary: summary)
        event.importance = importance
        event.game = game
        game.events.append(event)
    }
}
