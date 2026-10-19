//
//  OpinionService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: opinions built on memories (Opinion.swift).
//  Owned by lane B.
//
//  A character's opinion of the player IS `NomenklaturaService.stanceScore`,
//  so People and the votes always agree. `breakdown` itemizes it:
//
//    54 baseline
//    + the structural terms (client or patron, faction, loyalty, ambition, rival)
//    + where they started (their feelings when the recorder first saw them)
//    + every remembered change since
//    + "Older history": whatever rounding, clamping and unrecorded drift
//      leave over,
//
//  and the lines sum to the score exactly. It also says what a person wants
//  and what they are doing, as far as the player can know.
//

import Foundation

/// What a character wants, as the player can see it.
struct PersonWant: Equatable {
    /// "Wants a higher post.", "Unknown — pull their file".
    var text: String
    /// False when the want is hidden from the player.
    var isKnown: Bool
}

@MainActor
final class OpinionService {
    static let shared = OpinionService()
    private init() {}

    static let unknownWant = "Unknown — pull their file"

    // MARK: - Opinion

    /// A character's opinion of the player (their stanceScore) with every
    /// reason, the lines summing exactly to the score.
    func breakdown(of character: GameCharacter, game: Game) -> OpinionBreakdown {
        let nomenklatura = NomenklaturaService.shared
        let board = nomenklatura.board(in: game) ?? NomenklaturaBoard()
        let score = nomenklatura.stanceScore(of: character, board: board, game: game)

        /// A line with its exact (unrounded) value. Lines that `absorb` may
        /// give up their rounding to make the whole come out exact.
        struct Entry {
            var id: String
            var label: String
            var exact: Double
            var value: Int
            var kind: OpinionLineKind
            var turn: Int?
            var keepZero: Bool
            var absorbs: Bool
        }
        var entries: [Entry] = []
        func add(_ id: String, _ label: String, _ exact: Double, _ kind: OpinionLineKind,
                 turn: Int? = nil, keepZero: Bool = false, absorbs: Bool = false) {
            entries.append(Entry(id: id, label: label, exact: exact, value: Self.points(exact), kind: kind,
                                 turn: turn, keepZero: keepZero, absorbs: absorbs))
        }

        // The office's due (stanceScore's 50 + ccOfficeBaseline).
        add("baseline", "Baseline", 50 + BalanceConfig.ccOfficeBaseline, .structural, keepZero: true)

        // The structural terms, in stanceScore's order.
        if let patronId = board.patronOf[character.id.uuidString] {
            if patronId == NomenklaturaService.playerPatron {
                add("client", "Your client", BalanceConfig.ccPlayerClientBonus, .structural)
            } else if let patron = game.characters.first(where: { $0.id.uuidString == patronId }),
                      patron.isActive, patron.id != character.id {
                add("patron", "Patron \(patron.name)'s view", Double(patron.disposition - 50) / 3, .structural, absorbs: true)
                if patron.isRival {
                    add("rivalClient", "Client of your rival", -BalanceConfig.ccRivalClientPenalty, .structural)
                }
            }
        }
        if let faction = character.factionId {
            if faction == game.playerFactionId {
                add("faction", "Same faction", BalanceConfig.ccSameFactionBonus, .structural)
            } else {
                add("faction", "Different faction", 0, .structural, keepZero: true)
            }
        }
        add("loyalty", "Loyal by nature", Double(character.personalityLoyal - 50) / 5, .structural, absorbs: true)
        if character.personalityAmbitious > 70 && (character.positionIndex ?? 0) >= 6 {
            add("ambition", "Ambitious and senior", -BalanceConfig.ccContenderPenalty, .structural)
        }
        if character.isRival {
            add("rival", "Your rival", -BalanceConfig.ccRivalPenalty, .structural)
        }

        // Where they started. A character the recorder has never seen starts
        // where they stand now: nothing since has been recorded.
        let memories = OpinionRecorder.memories(of: character.templateId, game: game)
        if let start = OpinionRecorder.baseline(of: character.templateId, game: game)
            ?? (memories.isEmpty ? OpinionRecorder.feelingTerm(of: character) : nil) {
            add("start", "Where they started", start, .structural, absorbs: true)
        }

        // What they remember, newest first, each rounded as the answered card
        // shows it. The night's lines fold into one.
        var night = 0.0
        var hasNight = false
        for memory in memories.reversed() {
            if memory.cause.kind == .night {
                night += memory.stanceDelta
                hasNight = true
            } else {
                add("memory:\(memory.id)", memory.cause.label, memory.stanceDelta, .memory, turn: memory.turn)
            }
        }
        if hasNight {
            add("night", OpinionRecorder.nightLabel, night, .memory)
        }

        // Older history: what the lines do not explain (clamping, changes
        // made with no frame open, memories past the kept forty). Half a
        // point or less is the score's own rounding, not history.
        let unexplained = Double(score) - entries.reduce(0) { $0 + $1.exact }
        add("remainder", "Older history", unexplained, .remainder)
        if abs(unexplained) <= 0.5 + 1e-9 { entries[entries.count - 1].value = 0 }

        // Rounding. The absorbing lines (where they started, a patron's view,
        // loyalty) take the shortfall, each at most a point toward its exact
        // value, the widest gap first (the first line on a tie); whatever is
        // left goes to older history. So the lines sum to the score exactly,
        // and older history shows what no line explains, not a stray
        // rounding point. Memory lines keep their own rounding, so they match
        // the answered card (`stanceChanges`).
        var shortfall = score - entries.reduce(0) { $0 + $1.value }
        var adjusted = Set<Int>()
        while shortfall != 0 {
            let step = shortfall > 0 ? 1 : -1
            func gap(_ index: Int) -> Double { (entries[index].exact - Double(entries[index].value)) * Double(step) }
            var best: Int?
            for index in entries.indices where entries[index].absorbs && !adjusted.contains(index) && gap(index) > 1e-9 {
                if best.map({ gap(index) > gap($0) + 1e-9 }) ?? true { best = index }
            }
            guard let index = best else {
                entries[entries.count - 1].value += shortfall
                break
            }
            entries[index].value += step
            adjusted.insert(index)
            shortfall -= step
        }

        let lines = entries
            .filter { $0.value != 0 || $0.keepZero }
            .map { entry in
                OpinionLine(id: entry.id,
                            label: entry.id == "loyalty" && entry.value < 0 ? "Disloyal by nature" : entry.label,
                            value: entry.value, kind: entry.kind, turn: entry.turn)
            }
        return OpinionBreakdown(characterId: character.templateId, score: score,
                                band: OpinionBand(score: score), lines: lines)
    }

    /// The character's remembered changes, newest first.
    func memories(of character: GameCharacter, game: Game) -> [OpinionMemory] {
        OpinionRecorder.memories(of: character.templateId, game: game).reversed()
    }

    /// The opinion changes recorded under one cause (templateId → stance
    /// points, rounded), for an answered card. Characters whose change
    /// rounds to zero are left out. A night step's cause reads the night's
    /// folded memory for that turn.
    func stanceChanges(cause: Cause, game: Game) -> [String: Int] {
        let target = cause.kind == .night ? OpinionRecorder.nightCause(turn: cause.turn) : cause
        var result: [String: Int] = [:]
        let all = OpinionRecorder.allMemories(game: game)
        for characterId in all.keys.sorted() {
            let total = (all[characterId] ?? [])
                .filter { $0.cause.kind == target.kind && $0.cause.id == target.id && $0.cause.turn == target.turn }
                .reduce(0.0) { $0 + $1.stanceDelta }
            let rounded = Self.points(total)
            if rounded != 0 { result[characterId] = rounded }
        }
        return result
    }

    /// stanceScore's rounding (half away from zero).
    private static func points(_ value: Double) -> Int {
        Int(value.rounded())
    }

    // MARK: - Wants

    /// What the character wants, in plain words, as far as the player can
    /// know. The rival's want and an office's public duty are plain to see;
    /// anything else needs their file pulled or a watch on them.
    func want(of character: GameCharacter, game: Game) -> PersonWant {
        if character.isRival {
            return PersonWant(text: "Wants your chair.", isKnown: true)
        }
        let known = game.knowsIntentions(of: character.templateId)
        guard let goal = Self.shownGoal(of: character) else {
            if character.isPatron {
                return PersonWant(text: "Expects your loyalty.", isKnown: true)
            }
            guard known else { return PersonWant(text: Self.unknownWant, isKnown: false) }
            // No goal on file: the file still shows the appetite.
            return PersonWant(text: character.personalityAmbitious > 70 ? "Wants a higher post." : "Wants to keep the post.",
                              isKnown: true)
        }
        guard known || Self.isPublicDuty(goal.goalType) else {
            return PersonWant(text: Self.unknownWant, isKnown: false)
        }
        return PersonWant(text: "Wants \(Self.phrase(for: goal, game: game)).", isKnown: true)
    }

    /// The goal a want line shows: the highest-priority active goal, the
    /// first on file breaking ties. A foreign agent's real task never shows
    /// here; their cover does.
    private static func shownGoal(of character: GameCharacter) -> NPCGoal? {
        var best: NPCGoal?
        for goal in character.npcGoals where goal.isActive && !goal.goalType.isEspionageGoal {
            if best == nil || goal.priority > best!.priority { best = goal }
        }
        return best
    }

    /// Duties an office carries in public: anyone can see them.
    private static func isPublicDuty(_ type: NPCGoalType) -> Bool {
        switch type {
        case .investigateCorruption, .huntForeignSpies, .meetProductionQuotas, .expandIndustrialOutput,
             .modernizeSector, .ensurePartyCommand, .conductPoliticalWork, .improveAllyRelations,
             .expandTradeNetwork, .defuseInternationalCrisis, .negotiateTreaty, .enforcePropagandaLine,
             .runPartySchool, .achieveAdministrativeExcellence, .implementStatePolicy,
             .coordinateAcrossMinistries, .advanceMajorProject, .serveTheParty, .strengthenTheState:
            return true
        default:
            return false
        }
    }

    /// The want, as what follows "Wants".
    private static func phrase(for goal: NPCGoal, game: Game) -> String {
        let target = targetName(goal.targetCharacterId, game: game)
        switch goal.goalType {
        case .seekPromotion: return "a higher post"
        case .becomeTrackHead: return "to head the branch"
        case .joinPolitburo: return "a seat on the Standing Committee"
        case .protectPosition: return "to keep the post"
        case .destroyRival: return target.map { "\($0) brought down" } ?? "an enemy brought down"
        case .elevateAlly: return target.map { "\($0) raised up" } ?? "an ally raised up"
        case .avengeBetrayal: return target.map { "revenge on \($0)" } ?? "revenge"
        case .repayDebt: return target.map { "to repay a debt to \($0)" } ?? "to repay a debt"
        case .buildFaction: return "a stronger faction"
        case .accumulateWealth: return "money"
        case .expandInfluence: return "a wider network"
        case .implementReform: return "reform"
        case .maintainOrthodoxy: return "nothing to change"
        case .purgeEnemies: return "opponents purged"
        case .serveTheParty: return "the Party kept safe"
        case .defendPartyOrthodoxy: return "a pure line"
        case .rootOutTraitors: return "traitors found and named"
        case .strengthenTheState: return "a stronger state"
        case .spyForForeignPower, .recruitAssets, .sabotageFromWithin, .avoidDetection:
            return "to keep the post"
        case .avoidPurge: return "to survive the next purge"
        case .clearName: return "a clean name"
        case .escapeDetention: return "release"
        case .findProtector: return "a protector"
        case .investigateCorruption: return "corruption cases opened"
        case .expandSurveillance: return "more cameras and more files"
        case .conductPurge: return "a cleansing campaign"
        case .buildDossiers: return "a file on everyone"
        case .protectPatron: return "the patron shielded"
        case .protectRegime: return "the leadership kept in place"
        case .eliminateRivals: return "enemies handed to the organs"
        case .huntForeignSpies: return "foreign agents caught"
        case .meetProductionQuotas: return "the plan met"
        case .exceedException: return "the plan beaten, and the credit for it"
        case .expandIndustrialOutput: return "more output"
        case .modernizeSector: return "new machines for the sector"
        case .acquireResources: return "a bigger allocation"
        case .protectBudgetAllocation, .secureBudgetAllocation: return "the budget kept whole"
        case .buildEconomicNetwork: return "friends in the planning offices"
        case .advanceEconomicReform: return "market reform"
        case .ensurePartyCommand: return "the army under Party command"
        case .conductPoliticalWork: return "sound morale in the ranks"
        case .evaluateOfficerLoyalty: return "the officers vetted"
        case .purgeDisloyal: return "disloyal officers removed"
        case .enforcePartyDiscipline, .maintainPartyDiscipline: return "discipline"
        case .buildCommissarNetwork: return "a network of commissars"
        case .advanceMilitaryReform: return "a modern army"
        case .preventMilitaryCoup: return "the army kept out of politics"
        case .improveAllyRelations: return "closer allies abroad"
        case .containCapitalistThreat: return "the rival bloc contained"
        case .expandTradeNetwork: return "more trade"
        case .defuseInternationalCrisis: return "calm on the borders"
        case .advanceIdeologicalGoals: return "the line carried abroad"
        case .proposeForeignPolicy: return "a say in foreign policy"
        case .negotiateTreaty: return "a treaty signed"
        case .controlNomenklatura: return "control of appointments"
        case .enforcePropagandaLine: return "one line in every feed"
        case .conductUnitedFrontWork: return "allies outside the Party"
        case .runPartySchool: return "cadres trained to the line"
        case .expandPartyInfluence: return "the Party in every office"
        case .buildCadreNetwork: return "a network of cadres"
        case .purgeDeviationists: return "deviationists removed"
        case .achieveAdministrativeExcellence: return "a ministry that works"
        case .advanceMajorProject: return "the big project built"
        case .coordinateAcrossMinistries: return "the ministries in step"
        case .implementStatePolicy: return "policy carried out"
        case .auditSubordinateUnits: return "the offices below audited"
        case .modernizeAdministration: return "a modern apparatus"
        case .buildBureaucraticNetwork: return "friends across the ministries"
        }
    }

    /// A goal's target by name: "you" for the player.
    private static func targetName(_ id: String?, game: Game) -> String? {
        guard let id else { return nil }
        if id == "player" || id == NomenklaturaService.playerPatron { return "you" }
        return game.characters.first { $0.templateId == id || $0.id.uuidString == id }?.name
    }

    // MARK: - What they are doing

    /// The character's moves against the player still waiting on an answer,
    /// soonest deadline first. The Desk telegraphs these, so they are known.
    func pendingMoves(by character: GameCharacter, game: Game) -> [RivalMove] {
        game.activeRivalMoves
            .enumerated()
            .filter { $0.element.rivalCharacterId == character.id && !$0.element.resolution.isResolved }
            .sorted { lhs, rhs in
                lhs.element.deadlineTurn != rhs.element.deadlineTurn
                    ? lhs.element.deadlineTurn < rhs.element.deadlineTurn : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// The character's part in a plot against the player, when the player
    /// can see it (the plot is exposed, or their file is pulled or they are
    /// under watch). Nil when unknown.
    func schemeLine(of character: GameCharacter, game: Game) -> String? {
        let known = game.knowsIntentions(of: character.templateId)
        guard let plot = ConspiracyService.shared.activeConspiracy(in: game),
              plot.memberIds.contains(character.templateId) else {
            return known ? "No plot on file." : nil
        }
        guard known || plot.exposed else { return nil }
        if plot.instigatorId == character.templateId {
            let others = plot.memberIds.count - 1
            return others > 0 ? "Leads a plot against you. \(others) others in it." : "Leads a plot against you. No others yet."
        }
        let leader = game.characters.first { $0.templateId == plot.instigatorId }?.name ?? "an unknown hand"
        return "In a plot against you, led by \(leader)."
    }

    /// The title a person is known by: their post on the board, else their
    /// own title.
    func title(of character: GameCharacter, game: Game) -> String? {
        NomenklaturaService.shared.post(heldBy: character, in: game)?.title ?? character.title
    }
}
