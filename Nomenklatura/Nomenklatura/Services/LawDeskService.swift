//
//  LawDeskService.swift
//  Nomenklatura
//
//  One law, end to end, in the new loop. The first slice is the
//  Appointment Confirmation Process: while it stands, senior appointments
//  go to the Standing Committee.
//
//  You file a change at the law desk for an Hour. The desk names the
//  sitting that will hear it, the count as it stands, and what passing it
//  sets in motion. The Committee votes at that sitting; its verdict reaches
//  the next Morning, and what the change scheduled shows as Coming due
//  before it lands. The proposal sheet, the law board, the Morning and the
//  tests all read this one place, so what the desk promises is what the
//  sitting and the night do.
//

import Foundation

@MainActor
enum LawDeskService {
    /// While it stands, senior appointments need the Committee
    /// (`NomenklaturaService.appointmentsNeedCommitteeApproval`).
    static let appointmentLawId = "appointment_approval"

    /// Hours to file a change (the sponsor charge, §7.1.7).
    static var filingCost: Int { BalanceConfig.gridLawSponsorAP }

    /// "1 Hour" in the new loop, "1 action point" in the classic one.
    static func costText(_ cost: Int, game: Game) -> String {
        game.isTodayLoop ? TodayLoop.hoursText(cost) : "\(cost) action point\(cost == 1 ? "" : "s")"
    }

    // MARK: - The sitting

    /// Turns between the Committee's regular sittings (a crisis can call one sooner).
    static func sittingInterval(game: Game) -> Int {
        CampaignLoader.shared.currentCampaign().leadershipConfig?.meetingFrequency ?? 4
    }

    /// The turn of the next regular sitting, which hears what is filed now:
    /// today, after End Day, when one is due
    /// (`StandingCommitteeMeetingService.shouldHaveMeeting`). Nil with no Committee.
    static func nextSittingTurn(game: Game) -> Int? {
        guard let committee = game.standingCommittee else { return nil }
        return max(game.turnNumber, committee.lastMeetingTurn + sittingInterval(game: game))
    }

    /// "today, when you end the day" or "in the Third Quarter, Year 104 (3
    /// quarters from now)": a turn is a quarter.
    static func sittingText(game: Game) -> String? {
        guard let turn = nextSittingTurn(game: game) else { return nil }
        let quarters = turn - game.turnNumber
        if quarters <= 0 { return "today, when you end the day" }
        return "in the \(RevolutionaryCalendar.formatTurnWithQuarter(turn)) (\(quartersText(quarters)) from now)"
    }

    /// "1 quarter", "3 quarters".
    static func quartersText(_ quarters: Int) -> String {
        "\(quarters) quarter\(quarters == 1 ? "" : "s")"
    }

    // MARK: - Filing

    /// The changes the proposal sheet offers for this law. Reform-axis laws
    /// move one rung at a time; ordinary laws offer any state but the
    /// current one, and restoring the standard form only once changed.
    static func proposableStates(for law: Law) -> [LawState] {
        LawState.allCases.filter { state in
            guard state != law.lawCurrentState else { return false }
            if ReformLaws.isReformLaw(law) {
                return ReformLaws.isLegalTransition(law: law, to: state)
            }
            return state != .defaultState || law.lawCurrentState != .defaultState
        }
    }

    /// The least power consolidation that opens any change to this law: the
    /// law board's door to the sheet. Each change keeps its own gate there
    /// (`filingBlockReason`). Nil when no change is on offer.
    static func lowestPowerToChange(law: Law, game: Game) -> Int? {
        proposableStates(for: law)
            .map { LawChangeRequirement.requirements(for: law, toState: $0, game: game).powerRequired }
            .min()
    }

    /// The change already before the Committee for this law, if there is one.
    static func pendingItem(for law: Law, game: Game) -> CommitteeAgendaItem? {
        game.standingCommittee?.pendingAgenda.first { $0.relatedLawId == law.lawId }
    }

    /// Why this change cannot be filed now, in words; nil when it can: no
    /// Committee, a change already before it, a structural block, too little
    /// power or faction support (`LawChangeRequirement`), or no Hours left.
    static func filingBlockReason(law: Law, newState: LawState, game: Game) -> String? {
        guard game.standingCommittee != nil else { return "There is no Standing Committee to hear it." }
        if let pending = pendingItem(for: law, game: game) {
            let aim = pending.proposedLawState.flatMap(LawState.init(rawValue:)).map { " (to \(infinitive(for: $0)) it)" } ?? ""
            return "A change to this law\(aim) is already before the Committee, to be heard \(sittingText(game: game) ?? "at its next sitting")."
        }
        if let reason = ReformLaws.blockReason(law: law, to: newState, game: game) { return reason }
        let requirements = LawChangeRequirement.requirements(for: law, toState: newState, game: game)
        if game.powerConsolidationScore < requirements.powerRequired {
            return "Filing it needs power consolidation of \(requirements.powerRequired); yours is \(game.powerConsolidationScore)."
        }
        for (factionId, needed) in (requirements.factionSupportRequired ?? [:]).sorted(by: { $0.key < $1.key }) {
            let faction = game.factions.first { $0.factionId == factionId }
            let standing = faction?.playerStanding ?? 0
            if standing < needed {
                return "Filing it needs \(faction?.name ?? factionId) at \(needed) standing with you; they are at \(standing)."
            }
        }
        if game.actionPoints < filingCost {
            return "Filing costs \(costText(filingCost, game: game)); none is left today."
        }
        return nil
    }

    /// File the change on the Committee's agenda, for its Hour. False, with
    /// nothing spent, when it cannot be filed.
    @discardableResult
    static func file(law: Law, newState: LawState, game: Game) -> Bool {
        guard filingBlockReason(law: law, newState: newState, game: game) == nil,
              StandingCommitteeService.shared.proposeLawChange(law: law, newState: newState, sponsor: nil, game: game)
        else { return false }
        game.actionPoints -= filingCost
        return true
    }

    // MARK: - The count

    /// How the Committee stands on the change with you voting for it: the
    /// filed item when there is one, else the item it would be filed as.
    /// Reads no RNG (`projectVote`).
    static func projectedVote(law: Law, newState: LawState, game: Game) -> VoteProjection? {
        guard game.standingCommittee != nil else { return nil }
        let item = pendingItem(for: law, game: game)
            ?? StandingCommitteeService.shared.lawChangeItem(law: law, newState: newState, sponsor: nil, game: game)
        return StandingCommitteeMeetingService.shared.projectVote(item: item, playerVote: .for, game: game)
    }

    /// "Likely 4 for, 2 against, 1 uncertain: it would pass."
    static func countText(_ projection: VoteProjection) -> String {
        let verdict: String
        switch projection.projectedPassed {
        case true?: verdict = "it would pass"
        case false?: verdict = "it would fail"
        case nil: verdict = "too close to call"
        }
        return "Likely \(projection.likelyFor) for, \(projection.likelyAgainst) against, \(projection.uncertain) uncertain: \(verdict)."
    }

    // MARK: - What it changes

    /// One thing passing the change does: a sentence, and the stat changes
    /// it carries (empty when it carries none).
    struct Effect: Equatable {
        let text: String
        var changes: [String: Int] = [:]
    }

    /// Everything passing the change does, in the order it happens: the
    /// rule it changes, what it schedules, and who it pleases or angers.
    static func effects(law: Law, newState: LawState, game: Game) -> [Effect] {
        var effects: [Effect] = []
        if let rule = ruleChange(law: law, newState: newState, game: game) {
            effects.append(Effect(text: rule))
        }
        let sitting = nextSittingTurn(game: game) ?? game.turnNumber
        for consequence in StandingCommitteeService.shared.scheduledLawConsequences(
            law: law, newState: newState, chairmanSponsored: true, turn: sitting, game: game) {
            let quarters = consequence.triggerTurn - sitting
            effects.append(Effect(text: "\(quartersText(quarters)) after it passes: \(consequence.description).",
                                  changes: consequence.statEffects ?? [:]))
        }
        let standing = StandingCommitteeService.lawChangeStanding(law: law, newState: newState)
        for (factionId, change) in standing.sorted(by: { $0.key < $1.key }) where change != 0 {
            let name = game.factions.first { $0.factionId == factionId }?.name ?? factionId
            effects.append(Effect(text: "\(name): \(change > 0 ? "+" : "−")\(abs(change)) standing with you."))
        }
        return effects
    }

    /// What bypassing the Committee costs at your tier: "Elite Loyalty −3".
    static func bypassText(game: Game) -> String? {
        let elite = game.committeeBypassCost.elite
        return elite != 0 ? StatDescriptions.changeList(["eliteLoyalty": elite]) : nil
    }

    /// What changing the law does to the rules of play, where something
    /// reads it. Only the Appointment Confirmation Process so far.
    static func ruleChange(law: Law, newState: LawState, game: Game) -> String? {
        guard law.lawId == appointmentLawId else { return nil }
        let price = bypassText(game: game)
        if newState == .abolished {
            return "Senior appointments stop going to the Committee" + (price.map { ": signing one no longer costs \($0)." } ?? ".")
        }
        if law.lawCurrentState == .abolished {
            return "Senior appointments go back to the Committee" + (price.map { ": each one you sign without it costs \($0)." } ?? ".")
        }
        return "Senior appointments still go to the Committee: only abolishing the law changes that."
    }

    /// What the law means for play as it stands now: the line the law board
    /// and the Morning give. Only the Appointment Confirmation Process so far.
    static func ruleNow(_ law: Law, game: Game) -> String? {
        guard law.lawId == appointmentLawId else { return nil }
        if law.lawCurrentState == .abolished {
            return "Senior appointments no longer go to the Committee, and signing one costs nothing extra."
        }
        return "Senior appointments go to the Committee" + (bypassText(game: game).map { "; signing one without it costs \($0)." } ?? ".")
    }

    // MARK: - Verdicts

    /// A sitting's decision on a law change, kept for the next Morning and
    /// the law board.
    struct Verdict: Codable, Equatable {
        let lawId: String
        let lawName: String
        /// `LawState` raw values: the state before the vote, and the one proposed.
        let fromState: String
        let toState: String
        let passed: Bool
        /// Members' votes, as the sitting counted them.
        let votesFor: Int
        let votesAgainst: Int
        let turn: Int
        /// The sponsor's templateId; nil when you filed it.
        let sponsorId: String?
    }

    /// `game.variables` key: the last `verdictsKept` verdicts, as JSON.
    static let verdictsKey = "law_desk_verdicts"
    static let verdictsKept = 12

    static func verdicts(game: Game) -> [Verdict] {
        guard let json = game.variables[verdictsKey], let data = json.data(using: .utf8),
              let list = try? JSONDecoder().decode([Verdict].self, from: data) else { return [] }
        return list
    }

    /// Record the sitting's law decisions. Called by `completeMeeting`
    /// before any law changes, so a verdict keeps the state the law was in.
    static func recordVerdicts(_ results: [SCMeetingVoteResult], game: Game) {
        var list = verdicts(game: game)
        let before = list.count
        for result in results {
            guard let lawId = result.item.relatedLawId, let toState = result.item.proposedLawState,
                  let law = game.laws.first(where: { $0.lawId == lawId }) else { continue }
            list.append(Verdict(lawId: lawId, lawName: law.name,
                                fromState: law.lawCurrentState.rawValue, toState: toState,
                                passed: result.passed,
                                votesFor: result.votesFor.count, votesAgainst: result.votesAgainst.count,
                                turn: game.turnNumber, sponsorId: result.item.sponsorId))
        }
        guard list.count != before else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(Array(list.suffix(verdictsKept))),
           let json = String(data: data, encoding: .utf8) {
            game.variables[verdictsKey] = json
        }
    }

    static func lastVerdict(for law: Law, game: Game) -> Verdict? {
        verdicts(game: game).last { $0.lawId == law.lawId }
    }

    /// "abolish", "amend", "restore", "strengthen".
    static func infinitive(for state: LawState) -> String {
        switch state {
        case .abolished: return "abolish"
        case .strengthened: return "strengthen"
        case .defaultState: return "restore"
        case .modifiedWeak, .modifiedStrong: return "amend"
        }
    }

    /// "abolished", "amended", "restored", "strengthened".
    static func verb(for state: LawState) -> String {
        switch state {
        case .abolished: return "abolished"
        case .strengthened: return "strengthened"
        case .defaultState: return "restored"
        case .modifiedWeak, .modifiedStrong: return "amended"
        }
    }

    // MARK: - The law board

    /// The law board's line for a law: the change before the Committee, else
    /// the last verdict on it. Nil when neither exists.
    static func boardLine(law: Law, game: Game) -> String? {
        if let pending = pendingItem(for: law, game: game),
           let state = pending.proposedLawState.flatMap(LawState.init(rawValue:)) {
            return "Before the Committee, to \(infinitive(for: state)) it: heard \(sittingText(game: game) ?? "at its next sitting")."
        }
        guard let verdict = lastVerdict(for: law, game: game) else { return nil }
        let date = RevolutionaryCalendar.formatTurnWithQuarter(verdict.turn)
        let tally = "\(verdict.votesFor)–\(verdict.votesAgainst)"
        guard verdict.passed else { return "A change was voted down, \(date), \(tally)." }
        let state = LawState(rawValue: verdict.toState) ?? .modifiedWeak
        return "\(verb(for: state).capitalized) by the Committee, \(date), \(tally)."
    }

    // MARK: - The Morning

    /// The law cards for the Morning after `night`: each verdict that
    /// night's sitting reached, then each consequence a change scheduled
    /// for tonight or next quarter (Coming due, design §5).
    static func morningCards(game: Game, night: Int) -> [MorningCard] {
        var cards = verdicts(game: game).filter { $0.turn == night }.map { verdictCard($0, game: game) }
        for law in game.laws {
            for consequence in law.pendingConsequences {
                let nights = consequence.triggerTurn - game.turnNumber
                guard (0...1).contains(nights) else { continue }
                let state = law.lawCurrentState
                let when = law.turnEnacted.map { " in the \(RevolutionaryCalendar.formatTurnWithQuarter($0))" } ?? ""
                cards.append(MorningCard(
                    id: "law:due:\(consequence.id.uuidString)",
                    faceId: nil,
                    faceLabel: "Coming due",
                    headline: "\(nights == 0 ? "Tonight" : "Next quarter"): \(consequence.description).",
                    because: "Because the \(law.name) was \(verb(for: state))\(when).",
                    changes: consequence.statEffects ?? [:],
                    importance: 7,
                    turn: game.turnNumber
                ))
            }
        }
        return cards
    }

    static func verdictCard(_ verdict: Verdict, game: Game) -> MorningCard {
        let sponsor = verdict.sponsorId.flatMap { id in game.characters.first { $0.templateId == id }?.name }
        let tally = "\(verdict.votesFor)–\(verdict.votesAgainst)"
        let headline: String
        let because: String
        if verdict.passed {
            let state = LawState(rawValue: verdict.toState) ?? .modifiedWeak
            headline = "The Committee \(verb(for: state)) the \(verdict.lawName), \(tally)."
            let filed = sponsor.map { "\($0) filed the change." } ?? "The change you filed."
            because = game.laws.first { $0.lawId == verdict.lawId }.flatMap { ruleNow($0, game: game) } ?? filed
        } else {
            headline = "The Committee voted down \(sponsor.map { "\($0)'s" } ?? "your") change to the \(verdict.lawName), \(tally)."
            let stands = LawState(rawValue: verdict.fromState)?.displayName ?? "as it was"
            because = "The law stands: \(stands)."
        }
        return MorningCard(
            id: "law:verdict:\(verdict.lawId):\(verdict.turn)",
            faceId: verdict.sponsorId,
            faceLabel: "The Standing Committee",
            headline: headline,
            because: because,
            changes: [:],
            importance: verdict.sponsorId == nil ? 8 : 6,
            turn: verdict.turn
        )
    }
}
