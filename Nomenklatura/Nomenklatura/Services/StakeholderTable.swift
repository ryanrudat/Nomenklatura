//
//  StakeholderTable.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): who gains and who loses by an
//  adapted Agenda answer (CORE_LOOP_REDESIGN.md §1 pillar 2, "every choice
//  has a named cost").
//
//  An answer's stakeholders follow what it does: each faction has
//  interests (weights on stats), the faction the answer serves most
//  approves and the one it hurts most objects (`factions(forEffects:)`).
//  An answer that touches no faction's interests falls back to the
//  archetype → faction table, the one ReactionsSection's
//  `getAffectedFactions` used, with a loser for every archetype (see
//  `factions(for:)`). Archetypes describe an answer's manner ("appease the
//  general"), not whose side it takes, so they come second.
//
//  A listed faction is represented by its most senior principal
//  (`Game.todayPrincipals`): the people People lists and the opinion
//  recorder watches. The presenter, when a character, is a stakeholder too.
//
//  Two parts make up a stakeholder's predicted change:
//  - the table's own stance change, which TodayService applies when the
//    answer is given, as disposition ×2 (the feeling term F moves by
//    disposition/2, so a stance point is two disposition points);
//  - what the engine applies itself on the same answer: an AI scenario's
//    character interactions (`TurnCoordinator.calculateDispositionChange`)
//    and a document option's character reaction.
//  The prediction is the change in F both make together, clamps included,
//  so it equals what the opinion recorder remembers.
//
//  Draws no RNG.
//

import Foundation

/// How a faction takes an answer. Neutral factions are not stakeholders.
enum StakeholderStance: String {
    case approve
    case concerned
    case disapprove

    /// The stance change, in stanceScore points.
    var stanceDelta: Int {
        switch self {
        case .approve: return StakeholderTable.approveStance
        case .concerned: return StakeholderTable.concernedStance
        case .disapprove: return StakeholderTable.disapproveStance
        }
    }
}

/// One stakeholder of one answer, before rounding.
struct StakeholderShare {
    let character: GameCharacter
    /// Stance points the table applies (TodayService applies disposition ×2).
    var tableStance: Int
    /// Disposition the engine applies itself on the same answer.
    var engineDisposition: Int
    var notes: [String]
}

@MainActor
enum StakeholderTable {
    // MARK: Magnitudes (stance points; disposition is twice these)

    static let approveStance = 4
    static let concernedStance = -2
    static let disapproveStance = -4
    /// The presenter whose matter you took up.
    static let presenterHeardStance = 2
    /// The presenter whose matter you shelved (delay, deflect).
    static let presenterShelvedStance = -2
    /// The principal who loses when nobody else does (no pure upside).
    static let fallbackLoserStance = -2

    // MARK: Interests

    /// What each faction wants, as weights on stat changes: a rise in the
    /// stat pleases a faction with a positive weight, displeases one with a
    /// negative weight. From the factions' own descriptions: the Old Guard
    /// keeps order and the line, the Reform Circle wants growth and the
    /// world's good opinion, the Red Families' firms build arms and run the
    /// state plants, the Provincials answer to their regions, the League
    /// to the dashboards.
    static let interests: [String: [String: Int]] = [
        "old_guard": ["stability": 2, "eliteLoyalty": 1, "reputationLoyal": 2, "reputationRuthless": 1,
                      "internationalStanding": -1],
        "reformists": ["gdpIndex": 2, "industrialOutput": 1, "internationalStanding": 2, "treasury": 1,
                       "worldTension": -1, "reputationRuthless": -1],
        "princelings": ["militaryLoyalty": 2, "militaryReadiness": 1, "industrialOutput": 1],
        "regional": ["popularSupport": 2, "foodSupply": 2],
        "youth_league": ["reputationCompetent": 2, "gdpIndex": 1],
    ]

    /// The factions in a fixed order, for ties (never dictionary order).
    static let factionOrder = ["old_guard", "reformists", "princelings", "regional", "youth_league"]

    /// Interest scores: approve at or above this.
    static let interestApprove = 5
    /// Object at or below this; between it and `interestUneasy`, uneasy.
    static let interestObject = -10
    static let interestUneasy = -3

    /// One faction's take on an answer, with the stat that decided it.
    struct InterestStance {
        let factionId: String
        let stance: StakeholderStance
        let reason: String
    }

    /// The factions an answer moves by what it does: the one it serves most
    /// approves, the one it hurts most objects (uneasy, for a small loss).
    /// Nil when it touches no faction's interests enough to matter.
    static func factions(forEffects effects: [String: Int]) -> [InterestStance]? {
        let keys = effects.keys.sorted()
        let scored = factionOrder.map { faction -> (faction: String, score: Int, reason: String) in
            let weights = interests[faction] ?? [:]
            let parts = keys.compactMap { key -> (key: String, value: Int)? in
                guard let weight = weights[key], let delta = effects[key], delta != 0 else { return nil }
                return (key, weight * delta)
            }
            let score = parts.reduce(0) { $0 + $1.value }
            // The reason: the change that pulled hardest the way the score went.
            let lead = parts
                .filter { score >= 0 ? $0.value > 0 : $0.value < 0 }
                .max { abs($0.value) < abs($1.value) }
            let reason = lead.map { StatDescriptions.changeList([$0.key: effects[$0.key] ?? 0]) } ?? ""
            return (faction, score, reason)
        }
        var result: [InterestStance] = []
        if let best = scored.filter({ $0.score >= interestApprove }).max(by: { lhs, rhs in
            lhs.score < rhs.score || (lhs.score == rhs.score && order(lhs.faction) > order(rhs.faction))
        }) {
            result.append(InterestStance(factionId: best.faction, stance: .approve, reason: best.reason))
        }
        if let worst = scored.filter({ $0.score <= interestUneasy }).min(by: { lhs, rhs in
            lhs.score < rhs.score || (lhs.score == rhs.score && order(lhs.faction) < order(rhs.faction))
        }) {
            let stance: StakeholderStance = worst.score <= interestObject ? .disapprove : .concerned
            result.append(InterestStance(factionId: worst.faction, stance: stance, reason: worst.reason))
        }
        return result.isEmpty ? nil : result
    }

    private static func order(_ faction: String) -> Int {
        factionOrder.firstIndex(of: faction) ?? factionOrder.count
    }

    // MARK: The table

    /// The factions an answer of this archetype moves, and how. The old
    /// table (ReactionsSection.getAffectedFactions) with these changes:
    /// - ideological/orthodox and loyalty: the Reform Circle objects;
    /// - personnel: the League gains, the Red Families lose their claim on posts;
    /// - production: the Plan's Old Guard approves, the Provincials carry the quota;
    /// - trade: the Reform Circle approves, the Old Guard objects;
    /// - allocate: the Provincials gain, the Red Families' state firms lose their share;
    /// - investigate: the Old Guard approves, the Red Families fear for their networks;
    /// - surveil: the League's watchers approve, the Reform Circle is uneasy.
    /// Neutral entries are left out: they move nobody.
    static func factions(for archetype: OptionArchetype) -> [(factionId: String, stance: StakeholderStance)] {
        switch archetype {
        case .repress:
            return [("old_guard", .approve), ("reformists", .disapprove)]
        case .investigate:
            return [("old_guard", .approve), ("princelings", .concerned)]
        case .surveil:
            return [("youth_league", .approve), ("reformists", .concerned)]
        case .reform, .appease:
            return [("reformists", .approve), ("old_guard", .disapprove)]
        case .military, .mobilize, .attack:
            return [("princelings", .approve), ("reformists", .concerned)]
        case .production:
            return [("old_guard", .approve), ("regional", .disapprove)]
        case .trade:
            return [("reformists", .approve), ("old_guard", .disapprove)]
        case .allocate:
            return [("regional", .approve), ("princelings", .disapprove)]
        case .administrative, .governance:
            return [("youth_league", .approve), ("regional", .disapprove)]
        case .ideological, .orthodox:
            return [("old_guard", .approve), ("reformists", .disapprove)]
        case .personnel:
            return [("youth_league", .approve), ("princelings", .disapprove)]
        case .loyalty:
            return [("old_guard", .approve), ("reformists", .disapprove)]
        case .negotiate, .international:
            return [("reformists", .approve), ("old_guard", .concerned)]
        case .sacrifice:
            return [("old_guard", .approve), ("regional", .disapprove)]
        case .delay, .deflect:
            return [("old_guard", .disapprove)]
        case .regulate:
            return [("youth_league", .approve), ("regional", .concerned)]
        }
    }

    /// The faction's name for a note ("The Old Guard").
    static func factionName(_ factionId: String) -> String {
        PlayerFactionConfig.faction(withId: factionId)?.name ?? StatDescriptions.displayName(for: factionId)
    }

    // MARK: Who

    /// The most senior principal of a faction: highest office, then the
    /// cast's order (never templateId or UUID).
    static func seniorPrincipal(of factionId: String, principals: [GameCharacter], game: Game) -> GameCharacter? {
        let order = NomenklaturaService.shared.castOrder(game)
        return principals
            .filter { $0.factionId == factionId }
            .min { lhs, rhs in
                let left = lhs.positionIndex ?? 0, right = rhs.positionIndex ?? 0
                if left != right { return left > right }
                return (order[lhs.id] ?? .max) < (order[rhs.id] ?? .max)
            }
    }

    /// The table's stakeholders for one answer: each listed faction's most
    /// senior principal, then the presenter. A character named twice adds up.
    /// An answer that moves patron favor moves the patron by it instead,
    /// as the engine's own interactions do (`calculateDispositionChange`).
    static func tableShares(archetype: OptionArchetype, presenter: GameCharacter?,
                            statEffects: [String: Int] = [:], game: Game) -> [StakeholderShare] {
        var shares = factionShares(archetype: archetype, presenter: presenter, statEffects: statEffects, game: game)
        if let favor = statEffects["patronFavor"], favor != 0,
           let patron = game.patron, patron.isAlive, patron.isActive {
            let stance = favor / patronFavorPerStance != 0 ? favor / patronFavorPerStance : (favor > 0 ? 1 : -1)
            let note = favor > 0 ? "your patron is repaid" : "your patron is slighted"
            if let index = shares.firstIndex(where: { $0.character.id == patron.id }) {
                shares[index].tableStance = stance
                shares[index].notes = [note]
            } else {
                shares.append(StakeholderShare(character: patron, tableStance: stance, engineDisposition: 0, notes: [note]))
            }
        }
        return shares
    }

    /// Patron favor per stance point: the engine moves the patron's
    /// disposition by favor/2, which is favor/4 in stance.
    static let patronFavorPerStance = 4

    private static func factionShares(archetype: OptionArchetype, presenter: GameCharacter?,
                                      statEffects: [String: Int], game: Game) -> [StakeholderShare] {
        let principals = game.todayPrincipals()
        var shares: [StakeholderShare] = []

        func add(_ character: GameCharacter, _ stance: Int, _ note: String) {
            if let index = shares.firstIndex(where: { $0.character.id == character.id }) {
                shares[index].tableStance += stance
                shares[index].notes.append(note)
            } else {
                shares.append(StakeholderShare(character: character, tableStance: stance, engineDisposition: 0, notes: [note]))
            }
        }

        let byInterest = factions(forEffects: statEffects)
        let stances = byInterest ?? factions(for: archetype).map {
            InterestStance(factionId: $0.factionId, stance: $0.stance, reason: "")
        }
        for entry in stances {
            guard let principal = seniorPrincipal(of: entry.factionId, principals: principals, game: game) else { continue }
            let base = note(for: entry.stance, factionId: entry.factionId)
            add(principal, entry.stance.stanceDelta, entry.reason.isEmpty ? base : "\(base) (\(entry.reason))")
        }

        if let presenter, presenter.isAlive, presenter.isActive {
            switch archetype {
            case .delay, .deflect:
                add(presenter, presenterShelvedStance, "you shelved the matter")
            default:
                add(presenter, presenterHeardStance, "you took up the matter")
            }
        }
        return shares
    }

    /// Factions whose names take a plural verb ("The Provincials object").
    private static let pluralFactions: Set<String> = ["princelings", "regional"]

    private static func note(for stance: StakeholderStance, factionId: String) -> String {
        let name = factionName(factionId)
        let plural = pluralFactions.contains(factionId)
        switch stance {
        case .approve: return "\(name) \(plural ? "approve" : "approves")"
        case .concerned: return "\(name) \(plural ? "are" : "is") uneasy"
        case .disapprove: return "\(name) \(plural ? "object" : "objects")"
        }
    }

    /// Fold in what the engine applies to characters itself (disposition,
    /// by character id), adding anyone it moves who is a principal.
    static func merge(engine: [UUID: Int], into shares: [StakeholderShare], game: Game) -> [StakeholderShare] {
        var merged = shares
        let order = NomenklaturaService.shared.castOrder(game)
        let principals = game.todayPrincipals()
        let principalIds = Set(principals.map(\.id))
        // Engine-moved characters in the cast's order, so the list is stable.
        let moved = engine.keys
            .compactMap { id in game.characters.first { $0.id == id } }
            .sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }
        for character in moved {
            guard let disposition = engine[character.id], disposition != 0 else { continue }
            if let index = merged.firstIndex(where: { $0.character.id == character.id }) {
                merged[index].engineDisposition += disposition
            } else if principalIds.contains(character.id) {
                merged.append(StakeholderShare(character: character, tableStance: 0, engineDisposition: disposition,
                                               notes: [disposition > 0 ? "pleased by the answer" : "displeased by the answer"]))
            }
        }
        return merged
    }

    /// When nobody loses and no stat falls, the first principal not already
    /// gaining takes the loss: there is no pure upside.
    static func ensureLoser(_ shares: [StakeholderShare], hasStatCost: Bool, game: Game) -> [StakeholderShare] {
        guard !hasStatCost, !shares.contains(where: { predictedStance($0) < 0 }) else { return shares }
        let taken = Set(shares.map(\.character.id))
        var result = shares
        // The rival first: whatever strengthens you weakens the rival's case.
        if let rival = game.primaryRival, rival.isAlive, rival.isActive, !taken.contains(rival.id) {
            result.append(StakeholderShare(character: rival, tableStance: fallbackLoserStance, engineDisposition: 0,
                                           notes: ["resents your gain"]))
            return result
        }
        if let other = game.todayPrincipals().first(where: { !taken.contains($0.id) }) {
            result.append(StakeholderShare(character: other, tableStance: fallbackLoserStance, engineDisposition: 0,
                                           notes: ["passed over"]))
        }
        return result
    }

    // MARK: The prediction

    /// The change in the character's feeling term F when the engine's and
    /// then the table's disposition changes land, each clamped to −100…100
    /// as the writers clamp. In stance points, unrounded.
    static func predictedStanceExact(_ share: StakeholderShare) -> Double {
        let start = share.character.disposition
        let afterEngine = max(-100, min(100, start + share.engineDisposition))
        let afterTable = max(-100, min(100, afterEngine + share.tableStance * 2))
        return Double(afterTable - start) / 2
    }

    /// The prediction rounded to whole stance points.
    static func predictedStance(_ share: StakeholderShare) -> Int {
        Int(predictedStanceExact(share).rounded())
    }

    /// The shares as the Agenda shows them: every non-zero change, losers
    /// and gainers by size.
    static func effects(_ shares: [StakeholderShare]) -> [StakeholderEffect] {
        shares
            .map { share in
                StakeholderEffect(characterId: share.character.templateId,
                                  stanceDelta: predictedStance(share),
                                  note: share.notes.joined(separator: "; "))
            }
            .filter { $0.stanceDelta != 0 }
    }

    /// Apply the table's part of an answer: disposition ×2 on each share.
    /// The engine's part is applied by the engine.
    static func apply(_ shares: [StakeholderShare]) {
        for share in shares where share.tableStance != 0 {
            let character = share.character
            character.disposition = max(-100, min(100, character.disposition + share.tableStance * 2))
        }
    }

    // MARK: Costs

    /// Stats where a rise is bad for the Chairman.
    static let higherIsWorse: Set<String> = [
        "rivalThreat", "worldTension", "corruptionEvidence", "wealthVisibility",
        "coalitionStrength", "resistanceAccumulation", "diplomaticTension",
    ]

    /// A stat key under its canonical name (aliases resolved).
    static func canonical(_ key: String) -> String {
        if key == "reputation" { return "internationalStanding" }
        return Game.statKeyAliases[key] ?? key
    }

    /// Whether this change costs the Chairman something.
    static func isCost(stat: String, delta: Int) -> Bool {
        guard delta != 0 else { return false }
        return higherIsWorse.contains(canonical(stat)) ? delta > 0 : delta < 0
    }

    /// Effects merged under canonical keys, zeros dropped.
    static func canonicalEffects(_ effects: [String: Int]...) -> [String: Int] {
        var merged: [String: Int] = [:]
        for set in effects {
            for key in set.keys.sorted() {
                merged[canonical(key), default: 0] += set[key] ?? 0
            }
        }
        return merged.filter { $0.value != 0 }
    }
}
