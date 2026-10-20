//
//  ChairmanHealthService.swift
//  Nomenklatura
//
//  The Chairman ages. From a seeded onset turn (~32-40) the player's health
//  begins a slow decline, punctuated by health scares that force the genre's
//  defining choice: conceal the episode (and risk the leak), withdraw for
//  treatment (and let the apparatus see the empty chair), or stand at the
//  parade regardless (and pray the body cooperates). Publicly failing health
//  raises "the question of succession" — it feeds conspiracy formation
//  directly — and death in office routes through the EXISTING succession
//  machinery: the player_death_imminent flag + death_cause variable that
//  checkFlaggedPersonalLossConditions already consumes, so a designated (or
//  resolvable) heir survives the death and the dynasty continues.
//
//  Deliberately schema-free: all state lives in game.variables/flags, so old
//  saves need no migration — an absent health key reads as full health and
//  the onset seeds itself on the first processed turn.
//

import Foundation

extension Game {
    /// The Chairman's physical health (0-100). Absent key = full health,
    /// so pre-feature saves start pristine.
    var chairmanHealth: Int {
        Int(variables[ChairmanHealthService.healthKey] ?? "") ?? 100
    }

    /// True once the Chairman's decline has begun (the seeded onset turn
    /// has been reached). Before onset, health is not a factor and no UI
    /// surfaces it.
    var chairmanAgingBegun: Bool {
        let onset = intVariable(ChairmanHealthService.onsetKey)
        return onset > 0 && turnNumber >= onset
    }
}

@MainActor
final class ChairmanHealthService {
    static let shared = ChairmanHealthService()
    private init() {}

    // Variable keys
    static let healthKey = "chairman_health"
    static let onsetKey = "chairman_health_onset"
    static let lastScareKey = "chairman_health_last_scare"

    // Flags
    /// The Chairman's illness is publicly known — the succession question is open.
    static let publicIllnessFlag = "chairman_health_public"
    /// Stance flags set by the health-scare event; resolved next turn here.
    static let concealFlag = "chairman_health_conceal"
    static let treatmentFlag = "chairman_health_treatment"
    static let appearFlag = "chairman_health_appear"
    // One-time threshold announcement flags
    private static let notice70Flag = "chairman_health_notice_70"
    private static let notice40Flag = "chairman_health_notice_40"
    private static let notice15Flag = "chairman_health_notice_15"

    // Tuning
    private static let onsetBaseTurn = BalanceConfig.chairmanHealthOnsetBaseTurn       // + seeded 0...8
    private static let scareCooldown = BalanceConfig.healthScareCooldownTurns
    private static let scareHealthCeiling = BalanceConfig.healthScareCeiling  // no scares while healthier than this

    // MARK: - Turn Processing

    func processTurn(game: Game) {
        var rng = game.rng
        defer { game.rng = rng }

        seedOnsetIfNeeded(game: game, using: &rng)
        resolveStanceFlags(game: game, using: &rng)

        guard game.chairmanAgingBegun else { return }

        applyDecline(game: game, using: &rng)
        announceThresholds(game: game)
        maybeQueueScare(game: game, using: &rng)
        checkDeath(game: game)
    }

    // MARK: - Onset

    private func seedOnsetIfNeeded(game: Game, using rng: inout SeededRNG) {
        guard game.intVariable(Self.onsetKey) == 0 else { return }
        let onset = Self.onsetBaseTurn + Int.random(in: 0...BalanceConfig.chairmanHealthOnsetVariance, using: &rng)
        game.setIntVariable(Self.onsetKey, onset)
        if game.variables[Self.healthKey] == nil {
            game.setIntVariable(Self.healthKey, 100)
        }
    }

    // MARK: - Scare stance resolution (flags set by the event last briefing)

    private func resolveStanceFlags(game: Game, using rng: inout SeededRNG) {
        if game.flags.contains(Self.concealFlag) {
            game.flags.removeAll { $0 == Self.concealFlag }
            // Sealing the file works — until a clerk, a nurse, a rival's man
            // inside the clinic. 30% the fiction cracks.
            if !game.flags.contains(Self.publicIllnessFlag),
               Int.random(in: 1...100, using: &rng) <= BalanceConfig.concealLeakChancePercent {
                markIllnessPublic(game: game)
                game.applyStat("standing", change: BalanceConfig.concealLeakStandingPenalty)
                game.applyStat("rivalThreat", change: BalanceConfig.concealLeakRivalThreatGain)
                logEvent(game, importance: 8,
                         "The sealed medical file was not sealed well enough. By evening, every corridor in Kestrane knows the Chairman's heart faltered — and that the Chairman lied about it.")
            } else {
                logEvent(game, importance: 4,
                         "The medical file is sealed, the physicians reminded of their obligations. The fiction of the tireless Chairman holds — for now.")
            }
        }

        if game.flags.contains(Self.treatmentFlag) {
            game.flags.removeAll { $0 == Self.treatmentFlag }
            adjustHealth(game, by: BalanceConfig.treatmentHealthGain)
            logEvent(game, importance: 5,
                     "Three weeks at the lakeside sanatorium. The treatments help. The apparatus, meanwhile, has been staring at an empty chair — and drawing conclusions.")
        }

        if game.flags.contains(Self.appearFlag) {
            game.flags.removeAll { $0 == Self.appearFlag }
            adjustHealth(game, by: BalanceConfig.appearHealthCost)
            // 15% the body refuses the script — a public collapse.
            if Int.random(in: 1...100, using: &rng) <= BalanceConfig.publicCollapseChancePercent {
                markIllnessPublic(game: game)
                adjustHealth(game, by: BalanceConfig.publicCollapseHealthPenalty)
                game.applyStat("standing", change: BalanceConfig.publicCollapseStandingPenalty)
                game.applyStat("stability", change: BalanceConfig.publicCollapseStabilityPenalty)
                let summary = "Forty minutes into the parade, the Chairman's knees buckled at the reviewing stand. The cameras were live. The apparatus saw. The world saw."
                logEvent(game, importance: 9, summary)
                game.stageStateEvent(StateEventPayload(
                    id: UUID().uuidString,
                    stampText: "WITNESSED",
                    title: "THE CHAIRMAN STUMBLES",
                    body: summary,
                    accent: .red
                ), priority: 2)
            } else {
                logEvent(game, importance: 5,
                         "Two hours on the reviewing stand, spine straight, in the cold. The apparatus saw exactly what it was meant to see: a Chairman of iron. Only the physicians know what it cost.")
            }
        }
    }

    // MARK: - Decline

    private func applyDecline(game: Game, using rng: inout SeededRNG) {
        var loss = 0
        if Int.random(in: 1...100, using: &rng) <= BalanceConfig.baseDeclineChancePercent { loss += 1 }
        // The office grinds: ruling through chaos accelerates the decline.
        if game.stability < BalanceConfig.crisisStressStabilityThreshold, Int.random(in: 1...100, using: &rng) <= BalanceConfig.crisisStressDeclineChancePercent { loss += 1 }
        if loss > 0 {
            adjustHealth(game, by: -loss)
        }
    }

    private func announceThresholds(game: Game) {
        let health = game.chairmanHealth
        if health < BalanceConfig.healthNoticeThresholdMild && !game.flags.contains(Self.notice70Flag) {
            game.flags.append(Self.notice70Flag)
            logEvent(game, importance: 6,
                     "Your personal physician lingers after the examination. \"Comrade Chairman, the body keeps its own ledger. It is beginning to call in debts.\" The physician recommends rest you both know you will not take.")
        }
        if health < BalanceConfig.healthNoticeThresholdSerious && !game.flags.contains(Self.notice40Flag) {
            game.flags.append(Self.notice40Flag)
            logEvent(game, importance: 7,
                     "The mornings are gray now regardless of weather. Stairs are planned in advance. Your physician no longer recommends — only warns.")
        }
        if health < BalanceConfig.healthNoticeThresholdTerminal && !game.flags.contains(Self.notice15Flag) {
            game.flags.append(Self.notice15Flag)
            logEvent(game, importance: 8,
                     "The physicians are blunt, as only men with nothing to gain can be: the question is no longer whether, but when — and whether the succession is in order.")
        }
    }

    // MARK: - Health scares

    private func maybeQueueScare(game: Game, using rng: inout SeededRNG) {
        let health = game.chairmanHealth
        guard health <= Self.scareHealthCeiling, health > 0 else { return }
        // Don't stack a new scare on an unresolved one.
        guard !game.flags.contains(Self.concealFlag),
              !game.flags.contains(Self.treatmentFlag),
              !game.flags.contains(Self.appearFlag) else { return }
        let lastScare = game.intVariable(Self.lastScareKey)
        guard lastScare == 0 || game.turnNumber - lastScare >= Self.scareCooldown else { return }

        let chance = min(BalanceConfig.scareChanceCap, BalanceConfig.scareChanceBase + (Self.scareHealthCeiling - health) / BalanceConfig.scareChanceHealthDivisor)
        guard Int.random(in: 1...100, using: &rng) <= chance else { return }
        game.setIntVariable(Self.lastScareKey, game.turnNumber)

        let alreadyPublic = game.flags.contains(Self.publicIllnessFlag)
        var responses: [EventResponse] = []
        if !alreadyPublic {
            responses.append(EventResponse(
                id: "conceal",
                text: "Seal the medical file — no one learns of this",
                shortText: "Conceal",
                effects: [:],
                followUpHint: "The apparatus runs on the fiction of a tireless Chairman — while the fiction holds",
                setsFlag: Self.concealFlag
            ))
        }
        responses.append(EventResponse(
            id: "treatment",
            text: "Withdraw to the sanatorium for real treatment",
            shortText: "Treatment",
            effects: ["standing": BalanceConfig.treatmentStandingCost, "eliteLoyalty": BalanceConfig.treatmentEliteLoyaltyCost],
            followUpHint: "Weeks of rest that will actually help — under a chair everyone can see is empty",
            setsFlag: Self.treatmentFlag
        ))
        responses.append(EventResponse(
            id: "appear",
            text: "Stand at the parade regardless — let them see strength",
            shortText: "Show Strength",
            effects: ["standing": BalanceConfig.appearStandingGain, "popularSupport": BalanceConfig.appearPopularSupportGain],
            followUpHint: "The apparatus sees iron. Pray the body cooperates in front of the cameras",
            setsFlag: Self.appearFlag
        ))

        let briefText: String
        if alreadyPublic {
            briefText = "It happens at your desk this time: the room tilting, your secretary's voice arriving from a great distance. The physicians are summoned through the corridors in daylight, where everyone can count them.\n\nThe illness is already public. The only question left is how the Chairman carries it."
        } else {
            briefText = "It happens between one sentence and the next: the pen suddenly heavy, the room too bright, your own heartbeat loud and wrong. Your physician's face, on arrival, is carefully blank.\n\n\"An episode,\" the physician says. \"There will be others.\"\n\nOnly three people know. What the Chairman does in the next hour decides how long that stays true."
        }

        let event = DynamicEvent(
            eventType: .urgentInterruption,
            priority: .critical,
            title: "An Episode",
            briefText: briefText,
            turnGenerated: game.turnNumber,
            isUrgent: true,
            responseOptions: responses,
            iconName: "waveform.path.ecg",
            accentColor: "stampRed"
        )
        game.queueDynamicEvent(event)
        logEvent(game, importance: 7, "The Chairman suffered a health episode. Very few know — for now.")
    }

    // MARK: - Death in office

    private func checkDeath(game: Game) {
        guard game.chairmanHealth <= 0,
              !game.flags.contains("player_death_imminent") else { return }
        game.flags.append("player_death_imminent")
        game.variables["death_cause"] = "Heart failure, after a long decline the state was never told about"
        logEvent(game, importance: 10,
                 "The Chairman's heart stopped in the early morning. The physicians worked for an hour out of protocol, not hope. The apparatus holds its breath: is the succession in order?")
    }

    // MARK: - Helpers

    private func adjustHealth(_ game: Game, by delta: Int) {
        let newValue = max(0, min(100, game.chairmanHealth + delta))
        game.setIntVariable(Self.healthKey, newValue)
    }

    private func markIllnessPublic(game: Game) {
        guard !game.flags.contains(Self.publicIllnessFlag) else { return }
        game.flags.append(Self.publicIllnessFlag)
    }

    private func logEvent(_ game: Game, importance: Int, _ summary: String) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .narrative, summary: summary)
        event.importance = importance
        event.game = game
        game.events.append(event)
    }
}
