//
//  TurnLoop.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (docs/plans/CORE_LOOP_REDESIGN.md §2; plan
//  "the playable slice"). A game plays one of two turn loops:
//
//  - `.today`: the redesign's loop. Morning (what happened, and why) →
//    Agenda (2–4 decisions with named costs) → Moves (two Hours spent on
//    people) → End Turn (the existing night pipeline). Every player game
//    plays it (user decision 2026-10-19: replace the old loop now).
//  - `.classic`: the old phase loop (decision → outcome → directives →
//    personal actions). Kept only so the engine's regression harness and its
//    balance windows keep guarding the simulation underneath.
//
//  A save without the key is the new loop, so games started before the
//  redesign switch over. `GameBootstrapService.createNewGame` writes the key
//  explicitly; its default is `.classic`, which keeps every existing test
//  fixture on the loop its bounds were measured on, and the app passes
//  `.today`.
//

import Foundation

enum TurnLoop: String, Codable {
    case today
    case classic
}

enum TodayLoop {
    /// `game.variables` key holding the loop.
    static let variableKey = "turn_loop"
    /// Two Hours a turn (user decision 2026-10-19). Hours ARE `actionPoints`:
    /// the existing costs (board moves, rival counters, lobbying a plenum)
    /// already spend that pool, so they price themselves in Hours for free.
    static let hoursPerTurn = 2
    /// The turn `TodayService.startDay` last ran on (it must run once a turn).
    static let startedTurnKey = "today_started_turn"
    /// The turn the day's Standing Committee meeting was entered on (once a day).
    static let committeeTurnKey = "today_committee_turn"
    /// How many principals People lists.
    static let principalCount = 10
    /// The post id of the Capital Garrison commander (the Square's garrison).
    static let garrisonPostId = "capital_district"

    /// "1 Hour", "2 Hours".
    static func hoursText(_ hours: Int) -> String {
        "\(hours) \(hours == 1 ? "Hour" : "Hours")"
    }
}

extension Game {
    /// The loop this game plays. A missing value is the new loop.
    var turnLoop: TurnLoop {
        if let cached = turnLoopCache { return cached }
        let loop = TurnLoop(rawValue: variables[TodayLoop.variableKey] ?? "") ?? .today
        turnLoopCache = loop
        return loop
    }

    /// Whether this game plays the redesign's loop. Read on every stat
    /// change (the causal ledger), so it is cached.
    var isTodayLoop: Bool { turnLoop == .today }

    /// Set the loop. Entering the new loop trims the action points to the
    /// day's Hours.
    func setTurnLoop(_ loop: TurnLoop) {
        variables[TodayLoop.variableKey] = loop.rawValue
        turnLoopCache = loop
        if loop == .today {
            actionPoints = min(actionPoints, TodayLoop.hoursPerTurn)
        }
    }

    /// What signs an agency order or a bureau directive. The new loop never
    /// enters the directive phase, so its directive and Grid points never
    /// regenerate and nothing could be signed: there an order is signed on
    /// the spot for Hours (CORE_LOOP_REDESIGN.md §8: AP, DP, decree charges
    /// and Grid points become Hours). The classic loop keeps directive points.
    var signingPoints: Int { isTodayLoop ? actionPoints : directivePoints }

    /// Spend signing points from the loop's pool; a negative amount gives
    /// them back (a refused order's refund).
    func spendSigningPoints(_ amount: Int) {
        if isTodayLoop {
            actionPoints -= amount
        } else {
            directivePoints -= amount
        }
    }

    /// The price of signing, in the loop's words: "1 Hour" or "1 DP".
    func signingPriceText(_ points: Int = 1) -> String {
        isTodayLoop ? TodayLoop.hoursText(points) : "\(points) DP"
    }

    /// The principals People lists and the opinion recorder watches, in the
    /// cast's order (never templateId or UUID order): the patron, the
    /// primary rival, the Standing Committee's members and candidates, the
    /// Capital Garrison's commander, then the most senior others, alive and
    /// active, up to `TodayLoop.principalCount`.
    @MainActor
    func todayPrincipals() -> [GameCharacter] {
        let alive = characters.filter { $0.isAlive && $0.isActive }
        var picked: [GameCharacter] = []
        var seen = Set<UUID>()
        func take(_ character: GameCharacter?) {
            guard let character, character.isAlive, character.isActive,
                  !seen.contains(character.id), picked.count < TodayLoop.principalCount else { return }
            seen.insert(character.id)
            picked.append(character)
        }
        take(patron)
        take(primaryRival)
        if let committee = standingCommittee {
            for templateId in committee.fullMemberIds + committee.candidateMemberIds {
                take(alive.first { $0.templateId == templateId })
            }
        }
        take(NomenklaturaService.shared.holder(of: TodayLoop.garrisonPostId, in: self))
        let order = NomenklaturaService.shared.castOrder(self)
        let rest = alive
            .filter { !seen.contains($0.id) }
            .sorted { lhs, rhs in
                let left = lhs.positionIndex ?? 0, right = rhs.positionIndex ?? 0
                if left != right { return left > right }
                return (order[lhs.id] ?? .max) < (order[rhs.id] ?? .max)
            }
        for character in rest { take(character) }
        return picked.sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }
    }
}
