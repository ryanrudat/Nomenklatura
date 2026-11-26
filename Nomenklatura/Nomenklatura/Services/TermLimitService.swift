//
//  TermLimitService.swift
//  Nomenklatura
//
//  The two-term convention (CORE_LOOP_REDESIGN.md §6). Party convention
//  allows a General Secretary two terms. It is a convention, not a law,
//  which is the Leninist system's weak point. On the day of your second
//  Congress as leader (PartyCalendar: turn 40 for the opening ruler) the
//  Agenda asks you to choose:
//  - step down: the reign closes with the Party's honors (LegacyService)
//    and the game ends;
//  - hand power to your heir: the existing confirmation vote
//    (SuccessionHandoverService), and you play on as the heir;
//  - stand for a third term: the Central Committee votes at the Congress.
//    If it carries, the term limit is abolished, which opens the Supreme
//    tier, and the costs last for the rest of the reign:
//    - every principal remembers it, the ambitious with a grudge and the
//      rest with fear;
//    - your heir turns rival, and no successor is agreed;
//    - standing abroad falls;
//    - with no agreed successor, plotters circle, more so while your
//      illness is public.
//    If it fails, the Congress relieves you, as a plenum removal does, and
//    a named heir can still take the line.
//  Left unanswered, the convention holds and you step down.
//  The choice is the new loop's; the classic loop keeps its own term-limit
//  action. The vote is cast on the Congress night, in PartyCalendarService,
//  on the game's random stream like every other plenum.
//

import Foundation

@MainActor
enum TermLimitService {
    static let thirdTermOptionId = "third_term"
    static let handOverOptionId = "hand_over"
    static let stepDownOptionId = "step_down"
    /// Set when a Congress broke the convention for you.
    static let brokenFlag = "term_limit_broken"

    static func issueId(turn: Int) -> String { "congress:term:t\(turn)" }
    static func decisionKey(turn: Int) -> String { "term_decision_t\(turn)" }
    static func outcomeKey(turn: Int) -> String { "term_outcome_t\(turn)" }
    static func causeId(turn: Int) -> String { "termlimit:t\(turn)" }

    // MARK: - When the limit falls

    /// Congresses the current ruler has faced as leader, through `turn`.
    static func congressesFaced(game: Game, through turn: Int) -> Int {
        let start = SuccessionHandoverService.shared.record(in: game).currentRulerStartTurn
        guard turn >= start else { return 0 }
        return (start...turn).filter { PartyCalendar.isCongressTurn($0) }.count
    }

    /// The Congress on `turn` ends the current ruler's second term under the
    /// convention.
    static func limitFalls(game: Game, atCongress turn: Int) -> Bool {
        game.isTodayLoop
            && !game.termLimitsAbolished
            && PartyCalendar.isCongressTurn(turn)
            && congressesFaced(game: game, through: turn) >= BalanceConfig.termLimitCongresses
    }

    static func limitFallsTonight(game: Game) -> Bool {
        limitFalls(game: game, atCongress: game.turnNumber)
    }

    // MARK: - The vote

    static func thirdTermMotion(game: Game) -> PlenumMotion {
        let congress = PartyCalendar.congressNumber(meetingAt: PartyCalendar.congressTurn(onOrAfter: game.turnNumber))
        return PlenumMotion(
            kind: .thirdTerm,
            targetIds: [],
            title: "Elect the General Secretary to a third term",
            detail: "The \(RevolutionaryCalendar.ordinal(congress)) Congress is asked to set aside the two-term convention."
        )
    }

    /// Projected votes with you on a third term, and the chance it carries.
    static func projectedThirdTerm(game: Game) -> (votes: Int, chance: Int)? {
        let motion = thirdTermMotion(game: game)
        let service = NomenklaturaService.shared
        guard let votes = service.projectedVotes(on: motion, game: game),
              let chance = service.carryChance(on: motion, game: game) else { return nil }
        return (votes, chance)
    }

    // MARK: - The Agenda

    /// The choice, on the day of the Congress that ends the second term.
    static func agendaIssues(game: Game) -> [AgendaIssue] {
        guard limitFallsTonight(game: game) else { return [] }
        let turn = game.turnNumber
        let congress = RevolutionaryCalendar.ordinal(PartyCalendar.congressNumber(meetingAt: turn))
        let name = SuccessionHandoverService.shared.record(in: game).currentRulerName
        let majority = NomenklaturaCatalog.majority
        var options: [AgendaOption] = []

        let projection = projectedThirdTerm(game: game)
        options.append(AgendaOption(
            id: thirdTermOptionId,
            label: "Stand for a third term",
            detail: projection.map { "The Central Committee votes tonight: \($0.votes) of \(NomenklaturaCatalog.totalVotes) projected with you, \(majority) needed. If it fails, the Congress relieves you." }
                ?? "The Central Committee votes tonight. If it fails, the Congress relieves you.",
            statEffects: ["internationalStanding": BalanceConfig.thirdTermStandingAbroad],
            costLines: [
                "Every principal remembers it, some with fear and some with a grudge",
                "Your heir turns rival, and no successor is agreed",
                "Plotters circle as your health fails"
            ],
            odds: projection?.chance
        ))

        if let heir = SuccessionHandoverService.shared.handoverHeir(game: game) {
            let confirmation = SuccessionHandoverService.shared.projectedConfirmation(game: game)
            let honors = LegacyService.preview(game: game, exit: .handedOver)
            options.append(AgendaOption(
                id: handOverOptionId,
                label: "Hand power to \(heir.name)",
                detail: (confirmation.map { "The Central Committee votes tonight: \($0.votes) projected for your heir. " } ?? "")
                    + "If confirmed, you play on as \(heir.name). The Party's honors for your reign: \(honors.tier.title).",
                odds: confirmation?.carryChance
            ))
        }

        let stepDown = LegacyService.preview(game: game, exit: .retired)
        options.append(AgendaOption(
            id: stepDownOptionId,
            label: "Step down at the Congress",
            detail: "The reign closes and the game ends. The Party's honors: \(stepDown.tier.title). \(LegacyService.resolution(name: name, honors: stepDown))"
        ))

        return [AgendaIssue(
            id: issueId(turn: turn),
            source: .congress,
            sourceId: "term_limit",
            presenterId: nil,
            presenterName: "The \(congress) Party Congress",
            presenterTitle: "Tonight",
            title: "Your second term ends at tonight's Congress",
            body: "Party convention allows a General Secretary two terms. It is a convention, not a law: the Congress can set it aside, if the Central Committee votes it through. If you do not answer, the convention holds and you step down tonight.",
            options: options
        )]
    }

    /// Answering records the choice; the Congress acts on it tonight.
    static func answer(issue: AgendaIssue, option: AgendaOption, game: Game) -> String {
        game.variables[decisionKey(turn: game.turnNumber)] = option.id
        switch option.id {
        case thirdTermOptionId:
            return "You will stand for a third term. The Central Committee votes at tonight's Congress."
        case handOverOptionId:
            return "You will ask tonight's Congress to confirm your heir."
        default:
            return "You will step down at tonight's Congress."
        }
    }

    // MARK: - The Congress night

    /// Act on the choice at the Congress that ends the second term, after the
    /// Congress has met and before the new Central Committee's 1st plenum.
    static func resolveAtCongress(game: Game) {
        guard limitFallsTonight(game: game) else { return }
        let turn = game.turnNumber
        let congress = RevolutionaryCalendar.ordinal(PartyCalendar.congressNumber(meetingAt: turn))
        let decision = game.variables[decisionKey(turn: turn)] ?? stepDownOptionId
        let service = NomenklaturaService.shared

        switch decision {
        case thirdTermOptionId:
            guard let board = service.ensureBoard(game: game) else {
                return stepDown(game: game, reason: "The \(congress) Congress met and the convention held: you stepped down after two terms.")
            }
            let (withYou, against) = service.castVotes(on: thirdTermMotion(game: game), board: board, game: game)
            if withYou >= NomenklaturaCatalog.majority {
                breakTheLimit(game: game, withYou: withYou, against: against, congress: congress)
            } else {
                game.variables[outcomeKey(turn: turn)] = "denied:\(withYou):\(against)"
                service.recordPlenum(
                    "The \(congress) Congress will not set the convention aside, \(withYou) to \(against). It relieves the General Secretary.",
                    title: "Congress: A Third Term Refused", game: game)
                game.stageRemoval(reason: "The \(congress) Party Congress refused you a third term, \(withYou) to \(against), and relieved you of your posts. The convention held.")
            }
        case handOverOptionId:
            switch SuccessionHandoverService.shared.performHandover(game: game) {
            case .confirmed(let heir, _, let withYou, let against):
                game.variables[outcomeKey(turn: turn)] = "handedOver:\(withYou):\(against):\(heir.name)"
            case .rejected(let heir, let withYou, let against):
                stepDown(game: game, reason: "\(VictoryType.survival.epitaph) You stepped down at the \(congress) Congress, but the Central Committee would not accept \(heir.name) as your successor (\(withYou) to \(against)), and the line ends with you.")
            case .unavailable:
                stepDown(game: game, reason: "You stepped down at the \(congress) Congress after two terms, as the convention asks.")
            }
        default:
            stepDown(game: game, reason: "You stepped down at the \(congress) Congress after two terms, as the convention asks.")
        }
    }

    /// The convention holds: the reign closes as a Survival victory.
    private static func stepDown(game: Game, reason: String) {
        game.variables[outcomeKey(turn: game.turnNumber)] = "steppedDown"
        game.status = GameStatus.won.rawValue
        game.endReason = reason
        game.variables["victory_type"] = VictoryType.survival.rawValue
    }

    /// The Congress sets the convention aside, and the reign pays for it.
    private static func breakTheLimit(game: Game, withYou: Int, against: Int, congress: String) {
        let turn = game.turnNumber
        game.variables[outcomeKey(turn: turn)] = "broken:\(withYou):\(against)"
        game.termLimitsLaw?.modify(to: .abolished, by: "The \(congress) Party Congress", forced: false, turn: turn)
        game.termLimitsAbolished = true
        if !game.flags.contains(brokenFlag) { game.flags.append(brokenFlag) }

        game.withCause(Cause(kind: .event, id: causeId(turn: turn), label: "The third term",
                             actorId: nil, turn: turn)) {
            game.applyStat("internationalStanding", change: BalanceConfig.thirdTermStandingAbroad)
        }
        game.setIntVariable("elite_resentment",
                            min(100, game.intVariable("elite_resentment") + BalanceConfig.thirdTermEliteResentment))

        // The passed-over heir turns rival, and no successor is agreed.
        let heir = SuccessionHandoverService.shared.handoverHeir(game: game) ?? game.designatedHeir
        if let heir {
            heir.disposition = max(-100, heir.disposition + BalanceConfig.thirdTermHeirDisposition)
            heir.grudgeLevel = max(-100, heir.grudgeLevel - BalanceConfig.thirdTermHeirGrudge)
            heir.isRival = true
        }
        game.designatedHeirId = nil
        game.heirRelationship = nil
        game.variables.removeValue(forKey: "designated_heir_id")
        game.variables.removeValue(forKey: "heir_is_family")

        // Every principal remembers it.
        let service = NomenklaturaService.shared
        let principals = NomenklaturaCatalog.posts.compactMap { service.holder(of: $0.id, in: game) }
            .filter { $0.isAlive && $0.isActive && $0.id != heir?.id }
        for principal in principals {
            if principal.personalityAmbitious >= BalanceConfig.thirdTermGrudgeAmbition {
                principal.grudgeLevel = max(-100, principal.grudgeLevel - BalanceConfig.thirdTermGrudge)
            } else {
                principal.fearLevel = min(100, principal.fearLevel + BalanceConfig.thirdTermFear)
            }
        }

        JudgmentLedger.record(kind: brokenFlag, game: game)
        service.recordPlenum(
            "The \(congress) Congress sets the two-term convention aside and elects the General Secretary to a third term, \(withYou) to \(against).",
            title: "Congress: A Third Term", game: game)
    }

    // MARK: - The Morning

    /// The Morning after the Congress that broke the convention.
    static func morningCards(game: Game, night: Int) -> [MorningCard] {
        guard let outcome = game.variables[outcomeKey(turn: night)], outcome.hasPrefix("broken:") else { return [] }
        let parts = outcome.split(separator: ":")
        let tally = parts.count >= 3 ? "\(parts[1]) to \(parts[2])" : ""
        let congress = RevolutionaryCalendar.ordinal(PartyCalendar.congressNumber(meetingAt: night))
        let changes = game.causalLedger.changesByCause(turn: night)
            .filter { $0.cause.id == causeId(turn: night) }
            .reduce(into: [String: Int]()) { total, entry in
                for (stat, delta) in entry.changes { total[stat, default: 0] += delta }
            }
            .filter { $0.value != 0 }
        return [MorningCard(
            id: "termlimit:\(night)",
            faceId: nil,
            faceLabel: "The Party Congress",
            headline: "The \(congress) Congress elected you to a third term, \(tally). The convention is broken.",
            because: "The principals remember it, your heir has turned rival, and no successor is agreed.",
            changes: changes,
            importance: 9,
            turn: night
        )]
    }
}
