//
//  LossWatch.swift
//  Nomenklatura
//
//  Core-loop redesign, pillar 4 (CORE_LOOP_REDESIGN.md §1): "No loss arrives
//  without at least two turns of visible warning naming the threat."
//
//  `GameEngine.checkGameEndConditions` ends the game on a dozen conditions.
//  The five fronts read only a few of the stats those conditions test, so a
//  Chairman could be removed for a standing the screen never showed, or lose
//  to a coup, a famine, a war or a failing heart with no line about it.
//
//  This reads every one of those conditions and says how close it is, in
//  plain words with the numbers the engine compares. A warning belongs to a
//  front when one fits (the front's danger rises to it and its breakdown
//  leads with it) and stands alone when none does (the world, the
//  Chairman's health). The Morning reports each warning at
//  `reportThreshold` or more.
//
//  Reads only; no RNG. The thresholds are the engine's own (BalanceConfig),
//  so a retuned loss retunes its warning.
//

import Foundation

@MainActor
enum LossWatch {
    /// The danger at which a warning is reported: the fronts' "breaking" line.
    static let reportThreshold = 65

    struct Warning: Identifiable, Equatable {
        /// Stable across turns: "standing", "army", "world".
        let id: String
        /// The front that owns it, or nil when none does.
        let front: FrontKind?
        /// Who says so, when no character does ("The Party", "The army").
        let faceLabel: String
        /// A few words for the strip and the lead ("Standing 12 · out below 5").
        let short: String
        /// The sentence, with the numbers the engine compares.
        let headline: String
        /// What moves it.
        let detail: String
        /// 0 (far) … 100 (it ends the game tonight).
        let danger: Int
    }

    /// Every loss the engine checks that is in sight, the nearest first
    /// (danger desc, then id). Nothing below `floor` is returned.
    static func warnings(game: Game, floor: Int = 40) -> [Warning] {
        var found: [Warning] = []
        func add(_ warning: Warning?) {
            if let warning, warning.danger >= floor { found.append(warning) }
        }
        add(standing(game))
        add(planVerdict(game))
        add(heir(game))
        add(termLimit(game))
        add(patron(game))
        add(rivalCoup(game))
        add(corruption(game))
        add(plot(game))
        add(stateCollapse(game))
        add(armyCoup(game))
        add(revolution(game))
        add(secession(game))
        add(war(game))
        add(health(game))
        return found.sorted { lhs, rhs in
            if lhs.danger != rhs.danger { return lhs.danger > rhs.danger }
            return lhs.id < rhs.id
        }
    }

    /// The warnings the Morning and the lead report.
    static func reported(game: Game) -> [Warning] {
        warnings(game: game, floor: reportThreshold)
    }

    // MARK: Closeness

    /// How close a loss is, from how far its stat stands from the line:
    /// 100 at or past the line, `reportThreshold` at `warnAt` points away,
    /// 0 far off.
    static func closeness(margin: Int, warnAt: Int) -> Int {
        guard margin > 0 else { return 100 }
        guard warnAt > 0 else { return 0 }
        return max(0, 100 - margin * (100 - reportThreshold) / warnAt)
    }

    // MARK: The Committee

    /// `standing < standingDismissalThreshold`: dismissed.
    private static func standing(_ game: Game) -> Warning? {
        let line = BalanceConfig.standingDismissalThreshold
        let margin = game.standing - line + 1
        return Warning(
            id: "standing", front: .committee, faceLabel: "The Party",
            short: "Standing \(game.standing) · out below \(line)",
            headline: "Your standing is \(game.standing). Below \(line) the Party removes you.",
            detail: "Standing rises when you beat a rival's move and when the Committee respects your answers. It falls when a move against you goes unanswered.",
            danger: closeness(margin: margin, warnAt: 12))
    }

    /// Corruption exposed, evidence at 70 and protection (favor + standing)
    /// under 50.
    private static func corruption(_ game: Game) -> Warning? {
        guard game.flags.contains("corruption_exposed") else { return nil }
        let protection = game.patronFavor + game.standing
        let margin = max(70 - game.corruptionEvidence, protection - 49)
        return Warning(
            id: "corruption", front: .committee, faceLabel: "The Discipline Commission",
            short: "Evidence \(game.corruptionEvidence) of 70",
            headline: "The file against you holds evidence \(game.corruptionEvidence) of 70, and your protection is \(protection).",
            detail: "At evidence 70 with protection (patron favor plus standing) under 50, the Party makes an example of you.",
            danger: closeness(margin: margin, warnAt: 15))
    }

    // MARK: The Purse

    /// Not a loss, but the biggest single fall of standing the game has,
    /// on a date: the Five-Year Plan's verdict (`Game.completeFiveYearPlan`).
    /// Reported in its last year when fewer than three targets hold.
    private static func planVerdict(_ game: Game) -> Warning? {
        let plan = FrontsService.plan(game: game)
        guard plan.met < 3, plan.quartersLeft <= BalanceConfig.turnsPerPlanYear else { return nil }
        let danger: Int
        switch (plan.met, plan.quartersLeft) {
        case (2, _): danger = 55
        case (_, ...2): danger = 80
        default: danger = 68
        }
        return Warning(
            id: "plan", front: .purse, faceLabel: "The Central Plan Office",
            short: "Plan verdict \(plan.when) · \(plan.met) of 4",
            headline: "The Five-Year Plan's verdict falls \(plan.when) with \(plan.met) of 4 targets holding: \(plan.verdict).",
            detail: "Short: \(plan.misses.joined(separator: "; ")). Sector focus and the credit stance (Country, Economy) move output, industry and food.",
            danger: danger)
    }

    // MARK: The succession

    /// A neglected heir loses loyalty every quarter and, ambitious enough,
    /// becomes a rival (`SuccessionRelationship.processTurn`). A good
    /// meeting is the mentoring that stops it.
    private static func heir(_ game: Game) -> Warning? {
        guard let heir = game.designatedHeir, heir.isAlive, heir.isActive,
              let bond = MoveService.heirBond(with: heir, game: game),
              bond.neglectCounter >= 1 else { return nil }
        var danger = 45
        if bond.protegeLoyalty < 55 { danger = 65 }
        if bond.protegeLoyalty < 40 && bond.neglectCounter >= 2 { danger = 80 }
        return Warning(
            id: "heir", front: nil, faceLabel: heir.name,
            short: "Your heir is drifting",
            headline: "\(heir.name), your heir, has gone \(game.turnNumber - bond.lastMentoringTurn) quarters without your time. Loyalty \(bond.protegeLoyalty).",
            detail: "Meet \(heir.name): a meeting that goes well is mentoring. A neglected, ambitious heir with loyalty under 40 becomes a rival.",
            danger: danger)
    }

    // MARK: The term limit

    /// The Congress that ends the second term (TermLimitService): every
    /// answer but a third term that carries, or an heir confirmed, ends the
    /// reign that night.
    private static func termLimit(_ game: Game) -> Warning? {
        let turn = game.turnNumber
        // Two quarters out, the quarter before, and the day (pillar 4: two
        // Mornings of warning at least).
        guard let ahead = (0...2).first(where: { TermLimitService.limitFalls(game: game, atCongress: turn + $0) }) else { return nil }
        let congress = RevolutionaryCalendar.ordinal(PartyCalendar.congressNumber(meetingAt: turn + ahead))
        let when = ahead == 0 ? "tonight" : (ahead == 1 ? "next quarter" : "in two quarters")
        let odds = TermLimitService.projectedThirdTerm(game: game).map { " A third term would carry \($0.chance)% of the time." } ?? ""
        return Warning(
            id: "term_limit", front: .committee, faceLabel: "The Party Congress",
            short: "Second term ends \(when)",
            headline: "The \(congress) Congress ends your second term \(when).\(odds)",
            detail: "Step down, hand power to your heir, or stand for a third term. If a third term is refused, the Congress relieves you.",
            danger: [85, 70, 65][ahead])
    }

    // MARK: The Patron

    /// `patronFavor < patronPurgeLossThreshold` while the patron holds a
    /// working post.
    private static func patron(_ game: Game) -> Warning? {
        guard let patron = game.patron,
              NomenklaturaService.shared.holdsWorkingPost(patron, in: game) else { return nil }
        let line = BalanceConfig.patronPurgeLossThreshold
        let margin = game.patronFavor - line + 1
        return Warning(
            id: "patron", front: .patron, faceLabel: patron.name,
            short: "Favor \(game.patronFavor) · purge below \(line)",
            headline: "\(patron.name)'s favor is \(game.patronFavor). Below \(line) the patron's men arrive at dawn.",
            detail: "Meet \(patron.name), reward them, or give an answer the patron wants.",
            danger: closeness(margin: margin, warnAt: 10))
    }

    // MARK: The Rival

    /// `rivalThreat >= assassinationRivalThreat` with
    /// `network <= assassinationNetworkThreshold`.
    private static func rivalCoup(_ game: Game) -> Warning? {
        let threatLine = BalanceConfig.assassinationRivalThreat
        let networkLine = BalanceConfig.assassinationNetworkThreshold
        let margin = max(threatLine - game.rivalThreat, game.network - networkLine)
        return Warning(
            id: "rival_coup", front: .rival, faceLabel: game.primaryRival?.name ?? "Your rivals",
            short: "Threat \(game.rivalThreat) · network \(game.network)",
            headline: "Rival threat is \(game.rivalThreat) and your network is \(game.network). At threat \(threatLine) with a network of \(networkLine) or less, your rivals remove you.",
            detail: "Answering a rival's move lowers the threat. Meetings that go well rebuild the network.",
            danger: closeness(margin: margin, warnAt: 15))
    }

    /// A conspiracy moves within `conspiracyClimaxMaxTurns`, or earlier once
    /// it is strong. Unnamed until it is exposed.
    private static func plot(_ game: Game) -> Warning? {
        guard let conspiracy = ConspiracyService.shared.activeConspiracy(in: game) else { return nil }
        let active = game.turnNumber - conspiracy.formedTurn
        let turnsLeft = BalanceConfig.conspiracyClimaxMaxTurns - active
        let strength = ConspiracyService.shared.strength(of: conspiracy, in: game)
        let strong = strength >= BalanceConfig.conspiracyEarlyClimaxStrength - 10
            && active >= BalanceConfig.conspiracyEarlyClimaxMinTurns - 2
        var danger = 45
        if conspiracy.whisperSent { danger = 60 }
        if turnsLeft <= 2 || strong { danger = 75 }
        if conspiracy.exposed { danger = max(danger, 80) }
        if turnsLeft <= 1 { danger = max(danger, 90) }

        let leader = conspiracy.exposed
            ? game.characters.first { $0.templateId == conspiracy.instigatorId }?.name
            : nil
        let who = leader.map { "\($0) leads a plot against you" } ?? "Senior figures are meeting without minutes"
        let count = conspiracy.exposed ? " \(conspiracy.memberIds.count) are in it." : ""
        return Warning(
            id: "plot", front: .rival, faceLabel: leader ?? "Sasha",
            short: leader.map { "\($0)'s plot" } ?? "A plot is forming",
            headline: "\(who).\(count)",
            detail: conspiracy.exposed
                ? "It moves within \(max(1, turnsLeft)) quarter\(max(1, turnsLeft) == 1 ? "" : "s"). Remove its leader from office and the plot unravels."
                : "No names yet. Pull the files of those against you, or put them under watch, before it moves.",
            danger: danger)
    }

    // MARK: The Street

    /// Two of stability, popular support and food supply under
    /// `stateCollapseCriticalStatThreshold`.
    private static func stateCollapse(_ game: Game) -> Warning? {
        let line = BalanceConfig.stateCollapseCriticalStatThreshold
        let needed = BalanceConfig.stateCollapseCriticalStatCount
        let stats = [("stability", game.stability), ("popular support", game.popularSupport), ("food supply", game.foodSupply)]
            .enumerated()
            .sorted { lhs, rhs in
                if lhs.element.1 != rhs.element.1 { return lhs.element.1 < rhs.element.1 }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
        guard needed >= 1, stats.count >= needed else { return nil }
        // The loss lands when the `needed`-th lowest goes under the line.
        let binding = stats[needed - 1]
        let lowest = stats.prefix(needed).map { "\($0.0) \($0.1)" }.joined(separator: ", ")
        return Warning(
            id: "collapse", front: .street, faceLabel: "The street",
            short: "\(stats[0].0.capitalized) \(stats[0].1) · collapse",
            headline: "The state is failing: \(lowest). When \(needed) of stability, popular support and food supply fall below \(line), it collapses.",
            detail: "Welfare and benefits (Country, Society) raise support. The economy's agriculture focus (Country, Economy) raises food.",
            danger: closeness(margin: binding.1 - line + 1, warnAt: 10))
    }

    /// At the top: `militaryLoyalty <= coupMilitaryLoyaltyThreshold` with
    /// `stability <= coupStabilityThreshold`.
    private static func armyCoup(_ game: Game) -> Warning? {
        guard game.currentPositionIndex >= 7 || game.flags.contains("reached_general_secretary") else { return nil }
        let loyaltyLine = BalanceConfig.coupMilitaryLoyaltyThreshold
        let stabilityLine = BalanceConfig.coupStabilityThreshold
        let margin = max(game.militaryLoyalty - loyaltyLine, game.stability - stabilityLine)
        return Warning(
            id: "army", front: .street, faceLabel: "The army",
            short: "Army loyalty \(game.militaryLoyalty) · coup",
            headline: "Military loyalty is \(game.militaryLoyalty) and stability is \(game.stability). At \(loyaltyLine) and \(stabilityLine), the tanks roll into the capital.",
            detail: "The army's loyalty follows its pay, its commanders and how you answer its requests. Keep the garrison's commander with you.",
            danger: closeness(margin: margin, warnAt: 12))
    }

    /// At the top: `popularSupport <= revolutionPopularSupportThreshold`
    /// with `stability <= revolutionStabilityThreshold`.
    private static func revolution(_ game: Game) -> Warning? {
        guard game.currentPositionIndex >= 7 || game.flags.contains("reached_general_secretary") else { return nil }
        let supportLine = BalanceConfig.revolutionPopularSupportThreshold
        let stabilityLine = BalanceConfig.revolutionStabilityThreshold
        let margin = max(game.popularSupport - supportLine, game.stability - stabilityLine)
        return Warning(
            id: "revolution", front: .street, faceLabel: "The street",
            short: "Support \(game.popularSupport) · revolution",
            headline: "Popular support is \(game.popularSupport) and stability is \(game.stability). At \(supportLine) and \(stabilityLine), the crowds take the palace.",
            detail: "Welfare, benefits and concessions raise support; force raises stability and costs support.",
            danger: closeness(margin: margin, warnAt: 10))
    }

    /// `territorialCollapseRegions` regions seceded, or the capital.
    private static func secession(_ game: Game) -> Warning? {
        let line = BalanceConfig.territorialCollapseRegions
        let seceded = game.regions.filter { $0.status == .seceded }
        let leaving = game.regions
            .filter { $0.status != .seceded && $0.secessionProgress >= 60 }
            .sorted { lhs, rhs in
                if lhs.secessionProgress != rhs.secessionProgress { return lhs.secessionProgress > rhs.secessionProgress }
                return lhs.regionId < rhs.regionId
            }
        let capital = leaving.first { $0.regionType == RegionType.capital.rawValue }
        guard !seceded.isEmpty || !leaving.isEmpty else { return nil }

        // Each lost region is a third of the way; a region on its way out is
        // most of the next step.
        var danger = line > 0 ? seceded.count * 80 / line : 0
        if let next = leaving.first {
            danger += (line > 0 ? 80 / line : 0) * next.secessionProgress / 100
            if seceded.count >= line - 1 { danger = max(danger, 60 + next.secessionProgress * 35 / 100) }
        }
        if let capital { danger = max(danger, 55 + capital.secessionProgress * 40 / 100) }

        let lost = seceded.isEmpty ? "" : "\(seceded.count) of \(line) regions gone. "
        let next = leaving.first.map { "\($0.name) is \($0.secessionProgress)% of the way out. " } ?? ""
        return Warning(
            id: "secession", front: .street, faceLabel: "The regions",
            short: seceded.isEmpty ? "\(leaving.first?.name ?? "A region") is leaving" : "\(seceded.count) of \(line) regions lost",
            headline: "\(lost)\(next)The union ends when \(line) regions leave, or the capital.",
            detail: "Open the region under Country, Society: troops and martial law hold it; its first secretary's loyalty decides how hard it pulls.",
            danger: min(100, danger))
    }

    // MARK: No front

    /// `worldTension >= 95`: the war nobody wins.
    private static func war(_ game: Game) -> Warning? {
        let line = 95
        return Warning(
            id: "world", front: nil, faceLabel: "The world",
            short: "World tension \(game.worldTension) · war at \(line)",
            headline: "World tension is \(game.worldTension). At \(line) the missiles fly, and nothing is left to govern.",
            detail: "Lower it from World, Embassy, Actions: summits, concessions and treaties cool it; shows of force raise it.",
            danger: closeness(margin: line - game.worldTension, warnAt: 15))
    }

    /// The Chairman's health reaches 0: death in office.
    private static func health(_ game: Game) -> Warning? {
        let health = game.chairmanHealth
        guard health < BalanceConfig.healthNoticeThresholdMild else { return nil }
        let danger: Int
        if health < BalanceConfig.healthNoticeThresholdTerminal {
            danger = 90
        } else if health < BalanceConfig.healthNoticeThresholdSerious {
            danger = 70
        } else {
            danger = 45
        }
        let heir = game.resolveHeirForContinuation() != nil
        return Warning(
            id: "health", front: nil, faceLabel: "Your physicians",
            short: "Your health \(health) of 100",
            headline: "Your health is \(health) of 100 and falling. At 0 you die in office.",
            detail: heir
                ? "The line passes to your heir when you die. Keep the heir with you."
                : "You have no heir. Seat a Deputy General Secretary (People, Board) so the line can pass.",
            danger: danger)
    }
}
