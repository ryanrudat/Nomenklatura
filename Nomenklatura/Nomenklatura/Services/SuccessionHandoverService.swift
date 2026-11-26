//
//  SuccessionHandoverService.swift
//  Nomenklatura
//
//  Retire and continue as the heir (docs/plans/HEIR_HANDOVER_DESIGN.md).
//  Leninist systems never settled how power passes on; this makes the
//  handover playable. You name an heir (the Deputy General Secretary), the
//  Central Committee must confirm them, and on confirmation you become the
//  Predecessor — an elder on the Advisory Council whose clients still owe
//  them — while you carry on as the heir, inheriting a contested committee.
//
//  Also keeps the dynasty record: one chapter per ruler, appended on every
//  succession (voluntary or after a fall), read by the game-over epilogue.
//  Schema-free JSON in game.variables["dynasty_record"].
//

import Foundation

struct DynastyChapter: Codable, Equatable {
    var name: String
    var startTurn: Int
    var endTurn: Int
    var ending: String
    var finalStats: [String: Int]
    var ccWithYou: Int?
    /// Permanent History's Judgment entries, "<kind>@<turn>" (ruling R10).
    var judgmentEntries: [String]? = nil
    /// The verdict text once written (AI or template).
    var verdict: String? = nil
    /// How the reign ended (`ReignExit`), and what the Party granted it
    /// (LegacyService). Optional so older saves decode.
    var exit: String? = nil
    var honors: ReignHonors? = nil

    var turnsRuled: Int { max(0, endTurn - startTurn) }
}

struct DynastyRecord: Codable, Equatable {
    var chapters: [DynastyChapter] = []
    var currentRulerName: String
    var currentRulerStartTurn: Int
    /// The current ruler's judgment entries, moved into their chapter when it closes.
    var pendingJudgmentEntries: [String]? = nil
}

enum HandoverOutcome {
    case confirmed(heir: GameCharacter, predecessor: GameCharacter, withYou: Int, against: Int)
    case rejected(heir: GameCharacter, withYou: Int, against: Int)
    case unavailable
}

@MainActor
final class SuccessionHandoverService {
    static let shared = SuccessionHandoverService()
    private init() {}

    static let recordKey = "dynasty_record"
    static let rejectedHeirKey = "handover_rejected_heir"

    // MARK: - Dynasty Record

    /// The record, started lazily with the current ruler as chapter one's
    /// subject. The founder's name is what the official history calls you —
    /// picked deterministically from the cadre name pools (no RNG draw).
    func record(in game: Game) -> DynastyRecord {
        if let raw = game.variables[Self.recordKey],
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(DynastyRecord.self, from: data) {
            return decoded
        }
        return DynastyRecord(chapters: [], currentRulerName: founderName(for: game), currentRulerStartTurn: 1)
    }

    func save(_ record: DynastyRecord, in game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(record),
              let raw = String(data: data, encoding: .utf8) else { return }
        game.variables[Self.recordKey] = raw
    }

    private func founderName(for game: Game) -> String {
        let seed = game.id.uuidString.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        let given = ReserveCadreNames.givenNames
        let surnames = ReserveCadreNames.surnames
        guard !given.isEmpty, !surnames.isEmpty else { return "The First Secretary" }
        return "\(given[seed % given.count]) \(surnames[(seed / 7) % surnames.count])"
    }

    /// Close the current ruler's chapter, with the Party's honors for it,
    /// and open the successor's.
    func closeChapter(game: Game, ending: String, successorName: String, exit: ReignExit) {
        var record = record(in: game)
        record.chapters.append(chapter(for: record, game: game, ending: ending, exit: exit))
        record.currentRulerName = successorName
        record.currentRulerStartTurn = game.turnNumber
        record.pendingJudgmentEntries = nil
        save(record, in: game)
    }

    /// The line passed on `turn`: the fallen ruler's chapter and the heir
    /// who holds the chair now. Nil on any other turn.
    func succession(onTurn turn: Int, game: Game) -> (fallen: DynastyChapter, heirName: String)? {
        let record = record(in: game)
        guard let fallen = record.chapters.last, fallen.endTurn == turn,
              record.currentRulerStartTurn == turn else { return nil }
        return (fallen, record.currentRulerName)
    }

    /// Every chapter including the current ruler's, closed with the final
    /// ending — what the epilogue shows. `exit` defaults to how the game
    /// ended (`LegacyService.finalExit`).
    func epilogueChapters(game: Game, finalEnding: String, exit: ReignExit? = nil) -> [DynastyChapter] {
        let record = record(in: game)
        return record.chapters + [chapter(for: record, game: game, ending: finalEnding,
                                          exit: exit ?? LegacyService.finalExit(game: game))]
    }

    private func chapter(for record: DynastyRecord, game: Game, ending: String, exit: ReignExit) -> DynastyChapter {
        // What the people privately thought, beside what they said (design
        // §8.1.2): national real support, the falsification gap, and the
        // regime's own restricted and coverage figures, share-weighted and
        // rounded. The Archive's judgment reads the gap. The epilogue reaches
        // here from GameOverView's body, so a game with no society state
        // (none is seeded outside createNewGame and the step) leaves the
        // four out rather than seeding one during a view update.
        var finalStats: [String: Int] = [
            "stability": game.stability,
            "popularSupport": game.popularSupport,
            "eliteLoyalty": game.eliteLoyalty,
            "militaryLoyalty": game.militaryLoyalty,
            "treasury": game.treasury,
            "internationalStanding": game.internationalStanding,
        ]
        if game.variables[SocietyService.stateKey] != nil {
            let society = SocietyService.shared
            let state = society.state(in: game)
            finalStats["realSupport"] = Int(society.nationalReal(state).rounded())
            finalStats["gap"] = Int(society.nationalGap(state).rounded())
            finalStats["restricted"] = Int(society.weighted(state) { $0.restricted }.rounded())
            finalStats["coverage"] = Int(society.weighted(state) { $0.coverage }.rounded())
        }
        var chapter = DynastyChapter(
            name: record.currentRulerName,
            startTurn: record.currentRulerStartTurn,
            endTurn: game.turnNumber,
            ending: ending,
            finalStats: finalStats,
            ccWithYou: NomenklaturaService.shared.projection(game: game)?.withYou,
            judgmentEntries: record.pendingJudgmentEntries
        )
        chapter.exit = exit.rawValue
        chapter.honors = LegacyService.honors(for: chapter, exit: exit)
        return chapter
    }

    /// History's verdict, from the record alone (the epilogue may replace it
    /// with an AI-written one when AI is enabled).
    func templateJudgment(chapters: [DynastyChapter]) -> String {
        guard let first = chapters.first, let last = chapters.last else { return "" }
        let total = chapters.reduce(0) { $0 + $1.turnsRuled }
        let longest = chapters.max { $0.turnsRuled < $1.turnsRuled } ?? first
        let averages = ["stability", "popularSupport", "eliteLoyalty"].map { key in
            chapters.map { $0.finalStats[key] ?? 0 }.reduce(0, +) / max(1, chapters.count)
        }
        let order: String
        switch averages[0] {
        case 65...: order = "The order held, and was feared for holding."
        case 40..<65: order = "The order bent but did not break."
        default: order = "The order was kept by less each year."
        }
        let people = averages[1] >= 60
            ? "The people, by the end, believed more of what they were told than they had at the start."
            : "The people learned to say what was expected and to believe very little of it."
        let ruler = chapters.count == 1 ? "one ruler" : "\(chapters.count) rulers"
        return "Across \(total) turns and \(ruler), the line that began with \(first.name) ended with \(last.name). \(longest.name) ruled longest. \(order) \(people)"
    }

    /// One-line prompt input for an AI-written verdict (fictional names only).
    func judgmentPrompt(chapters: [DynastyChapter]) -> String {
        let lines = chapters.enumerated().map { index, chapter in
            "\(index + 1). \(chapter.name), turns \(chapter.startTurn)–\(chapter.endTurn): \(chapter.ending) (final stability \(chapter.finalStats["stability"] ?? 0), popular support \(chapter.finalStats["popularSupport"] ?? 0))"
        }.joined(separator: "\n")
        return """
        You are the official historian of a fictional one-party socialist republic. Write History's Judgment on this ruling line in three or four sentences: measured, ironic, specific to the record below. Use only the names given; never mention real-world countries, leaders or parties.

        \(lines)
        """
    }

    // MARK: - Handover

    /// The heir who can be handed power: seated in the Deputy General
    /// Secretary's chair, active, with a live designated succession.
    func handoverHeir(game: Game) -> GameCharacter? {
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game),
              let heir = service.holder(of: NomenklaturaService.heirPostId, in: game),
              heir.currentStatus == .active,
              service.activeHeirRelationship(board: board, game: game)?.protegeId == heir.id else { return nil }
        return heir
    }

    func handoverMotion(heir: GameCharacter) -> PlenumMotion {
        PlenumMotion(
            kind: .confirmHeir,
            targetIds: [heir.id.uuidString],
            title: "Confirm \(heir.name) as General Secretary",
            detail: "You step down; the Central Committee is asked to confirm your chosen successor."
        )
    }

    /// Projected confirmation votes and the chance the plenum confirms.
    func projectedConfirmation(game: Game) -> (votes: Int, carryChance: Int)? {
        guard let heir = handoverHeir(game: game) else { return nil }
        let motion = handoverMotion(heir: heir)
        let service = NomenklaturaService.shared
        guard let votes = service.projectedVotes(on: motion, game: game),
              let chance = service.carryChance(on: motion, game: game) else { return nil }
        return (votes, chance)
    }

    /// Convene the confirmation plenum and, if it carries, hand over power.
    /// A rejection leaves the game state untouched apart from the record —
    /// the caller ends the game as a Survival win.
    func performHandover(game: Game) -> HandoverOutcome {
        let service = NomenklaturaService.shared
        guard let heir = handoverHeir(game: game), let board = service.board(in: game) else { return .unavailable }
        let motion = handoverMotion(heir: heir)
        let (withYou, against) = service.castVotes(on: motion, board: board, game: game)

        guard withYou >= NomenklaturaCatalog.majority else {
            game.variables[Self.rejectedHeirKey] = heir.name
            service.recordPlenum(
                "The plenum refuses to confirm \(heir.name), \(withYou) to \(against). Your retirement stands; your choice of successor does not.",
                title: "Plenum: Succession Refused", game: game)
            return .rejected(heir: heir, withYou: withYou, against: against)
        }

        let outgoing = record(in: game).currentRulerName
        let reign = max(0, game.turnNumber - record(in: game).currentRulerStartTurn)

        // 1. The record.
        closeChapter(game: game,
                     ending: "Retired after \(reign) turns and handed power to \(heir.name)",
                     successorName: heir.name, exit: .handedOver)

        // 2. The outgoing leader becomes the Predecessor, with your network.
        let predecessor = GameCharacter(
            templateId: "dynasty_predecessor_\(record(in: game).chapters.count)",
            name: outgoing, title: nil, role: .leader
        )
        predecessor.factionId = game.playerFactionId
        predecessor.disposition = BalanceConfig.handoverPredecessorDisposition
        predecessor.personalityAmbitious = 25
        predecessor.personalityLoyal = 60
        predecessor.personalityCompetent = 60
        predecessor.personalityParanoid = 45
        predecessor.personalityRuthless = 40
        predecessor.personalityCorrupt = 30
        predecessor.introducedTurn = game.turnNumber
        predecessor.game = game
        game.characters.append(predecessor)
        service.installPredecessor(predecessor, heir: heir, game: game)

        // 3. The heir becomes you.
        service.heirAssumedLeadership(heir, game: game)

        // 4. A new reign starts weak.
        let multiplier = BalanceConfig.handoverInheritanceMultiplier
        game.applyStat("standing", change: max(15, Int(Double(game.standing) * multiplier)) - game.standing)
        game.applyStat("network", change: max(5, Int(Double(game.network) * multiplier)) - game.network)
        game.applyStat("patronFavor", change: 40 - game.patronFavor)
        game.applyStat("rivalThreat", change: max(20, game.rivalThreat - 30) - game.rivalThreat)
        game.turnsInCurrentPosition = 0
        game.setIntVariable("turns_as_leader", 0)
        game.variables.removeValue(forKey: "retirement_declined_turn")
        game.setIntVariable("elite_resentment", 0)
        game.variables.removeValue(forKey: "official_chairmanship_tier")
        game.dynastySuccessions += 1
        game.updatePowerConsolidation()
        game.decreeChargesRemaining = min(game.decreeChargesRemaining, game.chairmanshipTier.decreeMax)

        // 4b. The Party's honors for the reign that closed shape the new one.
        LegacyService.applyToHeir(game: game)

        // 5. A new leader draws a new challenger.
        _ = GameEngine.shared.designatePrimaryRival(game: game)

        // 6. The record of it.
        let event = GameEvent(
            turnNumber: game.turnNumber, eventType: .narrative,
            summary: "The Central Committee confirms \(heir.name) as General Secretary, \(withYou) to \(against). \(outgoing) retires to the Central Advisory Council."
        )
        event.importance = 9
        event.details = ["kind": "succession_handover"]
        event.game = game
        game.events.append(event)
        JournalService.shared.addEntry(
            to: game, category: .plotDevelopment,
            title: "Succession: \(heir.name)",
            content: "\(outgoing) steps down. The plenum confirms \(heir.name), \(withYou) to \(against). The officials \(outgoing) appointed still owe their posts to the old leader — now an elder on the Advisory Council — and the new General Secretary must win them over.",
            importance: 9, showToast: false
        )

        return .confirmed(heir: heir, predecessor: predecessor, withYou: withYou, against: against)
    }
}
