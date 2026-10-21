//
//  FrontsService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): the five pressures the Chairman
//  watches (CORE_LOOP_REDESIGN.md §3), replacing the stat bar.
//
//  Each reading has a face, a status in plain words, a clock when something
//  is coming, a danger from 0 to 100 for the strip's color, and lines:
//  first where it stands (no turn), then why it moved (the causal ledger's
//  causes for the front's stats over the last two turns).
//
//  | Front     | Status                                         | Clock                  |
//  |-----------|------------------------------------------------|------------------------|
//  | Committee | Standing Committee with you; CC votes against   | a plenum, when called  |
//  | Rival     | the storyline's reading, else threat and stance | the move's deadline    |
//  | Street    | the cascade's stage and the risk band           | the Square's uprising  |
//  | Purse     | the treasury and what falls due                 | the next due item      |
//  | Patron    | favor and the patron's stance                   |                        |
//
//  Reads only; no RNG.
//

import Foundation

@MainActor
enum FrontsService {
    /// Turns of causes a breakdown reaches back (this one and the last).
    static let turnsOfCauses = 2
    static let maxCauseLines = 8
    /// How far ahead the Purse looks for what falls due.
    static let dueHorizon = 4

    /// The stats whose causes explain each front.
    static func stats(for kind: FrontKind) -> [String] {
        switch kind {
        case .committee: return ["eliteLoyalty", "standing"]
        case .rival: return ["rivalThreat"]
        case .street: return ["stability", "popularSupport"]
        case .purse: return ["treasury"]
        case .patron: return ["patronFavor"]
        }
    }

    /// The five readings, in FrontKind order.
    static func fronts(game: Game) -> [FrontReading] {
        FrontKind.allCases.map { reading($0, game: game) }
    }

    static func reading(_ kind: FrontKind, game: Game) -> FrontReading {
        var reading: FrontReading
        switch kind {
        case .committee: reading = committee(game: game)
        case .rival: reading = StorylineService.shared.rivalFront(game: game) ?? rival(game: game)
        case .street: reading = street(game: game)
        case .purse: reading = purse(game: game)
        case .patron: reading = patron(game: game)
        }
        reading.kind = kind
        reading.danger = max(0, min(100, reading.danger))
        // The storyline's rival reading brings its own lines; every other
        // front (and a storyline reading without causes) gets the ledger's.
        let causeLines = self.causeLines(for: kind, game: game)
        let existing = Set(reading.lines.map(\.id))
        reading.lines += causeLines.filter { !existing.contains($0.id) }
        return reading
    }

    // MARK: Why it moved

    /// The ledger's causes for the front's stats over the last two turns,
    /// newest turn first, then the biggest.
    static func causeLines(for kind: FrontKind, game: Game) -> [FrontLine] {
        let stats = self.stats(for: kind)
        let ledger = game.causalLedger
        let oldest = game.turnNumber - turnsOfCauses + 1
        var lines: [FrontLine] = []
        for turn in stride(from: game.turnNumber, through: max(0, oldest), by: -1) {
            for (cause, changes) in ledger.changesByCause(turn: turn) {
                for stat in stats {
                    guard let delta = changes[stat], delta != 0 else { continue }
                    let name = cause.kind == .other ? "Causes not on the record" : cause.label
                    let label = stats.count > 1
                        ? "\(name) (\(StatDescriptions.displayName(for: stat)))"
                        : name
                    lines.append(FrontLine(id: "cause:\(turn):\(cause.kind.rawValue):\(cause.id):\(stat)",
                                           label: label, value: delta, turn: turn))
                }
            }
        }
        let sorted = lines.enumerated().sorted { lhs, rhs in
            let left = lhs.element, right = rhs.element
            if left.turn != right.turn { return (left.turn ?? 0) > (right.turn ?? 0) }
            let leftSize = abs(left.value ?? 0), rightSize = abs(right.value ?? 0)
            if leftSize != rightSize { return leftSize > rightSize }
            return lhs.offset < rhs.offset
        }
        return Array(sorted.prefix(maxCauseLines).map(\.element))
    }

    // MARK: The Committee

    static func committee(game: Game) -> FrontReading {
        let board = NomenklaturaService.shared.board(in: game)
        let members = standingCommitteeMembers(game: game)
        var lines: [FrontLine] = []
        var withYou = 0
        if let board {
            for member in members {
                let score = NomenklaturaService.shared.stanceScore(of: member, board: board, game: game)
                if score >= BalanceConfig.ccWithYouThreshold { withYou += 1 }
                lines.append(FrontLine(id: "member:\(member.templateId)",
                                       label: "\(member.name): \(OpinionBand(score: score).label.lowercased())",
                                       value: score, turn: nil))
            }
        }
        let projection = NomenklaturaService.shared.projection(game: game)
        let against = projection?.against ?? 0
        let majority = NomenklaturaCatalog.majority
        if let projection {
            lines.append(FrontLine(id: "cc:with", label: "Central Committee votes with you", value: projection.withYou, turn: nil))
            lines.append(FrontLine(id: "cc:against", label: "Votes against you (\(majority) remove you)", value: against, turn: nil))
        }

        var clock: String?
        var danger = 0
        if !members.isEmpty {
            danger = Int((1 - Double(withYou) / Double(members.count)) * 70)
        }
        danger = max(danger, Int(Double(against) / Double(majority) * 90))
        if let plenum = board?.scheduledPlenum {
            let left = plenum.convenesTurn - game.turnNumber
            clock = left <= 0 ? "Plenum this quarter" : "Plenum in \(left) quarter\(left == 1 ? "" : "s")"
            let organizer = plenum.organizerIds.first.flatMap { id in game.characters.first { $0.id.uuidString == id } }
            lines.insert(FrontLine(id: "plenum",
                                   label: "Plenum called\(organizer.map { " by \($0.name)" } ?? ""): \(plenum.projectedAgainst) counted against you",
                                   value: nil, turn: nil), at: 0)
            danger = max(danger, left <= 1 ? 85 : 70)
        }

        let status = members.isEmpty
            ? "CC \(against) against"
            : "\(withYou) of \(members.count) with you · CC \(against) against"
        return FrontReading(kind: .committee, faceId: nil, status: status, clock: clock, danger: danger, lines: lines,
                            figure: members.isEmpty ? nil : "\(withYou)/\(members.count)")
    }

    /// The Standing Committee's full members, in the committee's order.
    static func standingCommitteeMembers(game: Game) -> [GameCharacter] {
        guard let committee = game.standingCommittee else { return [] }
        return committee.fullMemberIds.compactMap { templateId in
            game.characters.first { $0.templateId == templateId && $0.isAlive && $0.isActive }
        }
    }

    // MARK: The Rival

    static func rival(game: Game) -> FrontReading {
        guard let rival = game.primaryRival else {
            return FrontReading(kind: .rival, faceId: nil, status: "No declared rival",
                                clock: nil, danger: game.rivalThreat / 2, lines: [])
        }
        var lines: [FrontLine] = [FrontLine(id: "threat", label: "Rival threat", value: game.rivalThreat, turn: nil)]
        var stanceWord = ""
        if let board = NomenklaturaService.shared.board(in: game) {
            let score = NomenklaturaService.shared.stanceScore(of: rival, board: board, game: game)
            stanceWord = OpinionBand(score: score).label.lowercased()
            lines.append(FrontLine(id: "stance", label: "\(rival.name): \(stanceWord)", value: score, turn: nil))
        }
        let pending = game.activeRivalMoves
            .filter { $0.rivalCharacterId == rival.id && !$0.resolution.isResolved }
            .sorted { lhs, rhs in
                if lhs.deadlineTurn != rhs.deadlineTurn { return lhs.deadlineTurn < rhs.deadlineTurn }
                return lhs.createdTurn < rhs.createdTurn
            }
        for (index, move) in pending.enumerated() {
            lines.append(FrontLine(id: "move:\(index)", label: move.headline, value: nil, turn: nil))
        }

        var clock: String?
        var danger = game.rivalThreat
        let status: String
        if let move = pending.first {
            let left = max(0, move.deadlineTurn - game.turnNumber)
            clock = left == 0 ? "Deadline this quarter" : "Deadline in \(left) quarter\(left == 1 ? "" : "s")"
            status = "Moving: \(move.kind.shortName)"
            danger += 15 * pending.count
        } else {
            status = "Threat \(game.rivalThreat)" + (stanceWord.isEmpty ? "" : " · \(stanceWord)")
        }
        return FrontReading(kind: .rival, faceId: rival.templateId, status: status, clock: clock, danger: danger, lines: lines,
                            figure: "\(game.rivalThreat)")
    }

    // MARK: The Street

    static func street(game: Game) -> FrontReading {
        var lines: [FrontLine] = [
            FrontLine(id: "stability", label: "Stability", value: game.stability, turn: nil),
            FrontLine(id: "popular", label: "Popular support", value: game.popularSupport, turn: nil),
        ]
        guard let state = SocietyService.shared.peekState(in: game) else {
            let danger = max(0, 60 - game.stability)
            return FrontReading(kind: .street, faceId: nil, status: "Stability \(game.stability)",
                                clock: nil, danger: danger, lines: lines)
        }
        let readings = GridReadings(game: game)
        let risk = readings.riskEstimate
        let word = readings.tippingWord
        lines.insert(FrontLine(id: "stage", label: "On the street: \(state.stage.displayName.lowercased())", value: nil, turn: nil), at: 0)
        if let risk {
            lines.insert(FrontLine(id: "risk",
                                   label: "Tipping risk, estimated (±\(Int(risk.halfWidth.rounded())))",
                                   value: Int(risk.value.rounded()), turn: nil), at: 1)
        }

        var clock: String?
        var danger: Int
        switch state.stage {
        case .quiet: danger = 10
        case .stirring: danger = 30
        case .spreading: danger = 50
        case .mass: danger = 70
        case .uprising: danger = 90
        }
        if let risk { danger = max(danger, Int(risk.value.rounded())) }
        danger = max(danger, 60 - game.stability)
        if state.stage == .uprising {
            clock = "Uprising turn \(state.uprisingTurns) of \(BalanceConfig.societyTurnsToCollapse)"
            danger = max(danger, 90)
        }
        let status = state.stage.displayName + (word.map { " · risk \($0.lowercased())" } ?? "")
        return FrontReading(kind: .street, faceId: nil, status: status, clock: clock, danger: danger, lines: lines,
                            figure: (word ?? state.stage.displayName).uppercased())
    }

    // MARK: The Purse

    /// A scheduled consequence that moves the treasury.
    struct DueItem {
        let turn: Int
        let treasury: Int
        let label: String
    }

    static func dueItems(game: Game) -> [DueItem] {
        let horizon = game.turnNumber + dueHorizon
        var items: [DueItem] = []
        func consider(_ consequence: ScheduledConsequence) {
            guard !consequence.hasTriggered, consequence.triggerTurn <= horizon,
                  let effects = consequence.statEffects else { return }
            let treasury = StakeholderTable.canonicalEffects(effects)["treasury"] ?? 0
            guard treasury != 0 else { return }
            items.append(DueItem(turn: max(consequence.triggerTurn, game.turnNumber), treasury: treasury,
                                 label: consequence.type.displayName))
        }
        for (_, consequence) in game.allPendingConsequences { consider(consequence) }
        for consequence in game.documentConsequences { consider(consequence) }
        return items.sorted { lhs, rhs in
            if lhs.turn != rhs.turn { return lhs.turn < rhs.turn }
            if lhs.treasury != rhs.treasury { return lhs.treasury < rhs.treasury }
            return lhs.label < rhs.label
        }
    }

    static func purse(game: Game) -> FrontReading {
        let due = dueItems(game: game)
        var lines: [FrontLine] = [FrontLine(id: "treasury", label: "Treasury", value: game.treasury, turn: nil)]
        for (index, item) in due.enumerated() {
            let left = item.turn - game.turnNumber
            let when = left <= 0 ? "this quarter" : "in \(left) quarter\(left == 1 ? "" : "s")"
            lines.append(FrontLine(id: "due:\(index)", label: "Falls due \(when): \(item.label)", value: item.treasury, turn: nil))
        }
        let owed = due.map(\.treasury).filter { $0 < 0 }.reduce(0, +)
        var clock: String?
        if let next = due.first(where: { $0.treasury < 0 }) {
            let left = next.turn - game.turnNumber
            clock = left <= 0 ? "Due this quarter" : "Due in \(left) quarter\(left == 1 ? "" : "s")"
        }
        let danger = max(0, 70 - game.treasury) * 100 / 70 + abs(owed) * 2
        let status = "Treasury \(game.treasury)" + (owed < 0 ? " · \(owed) due" : "")
        return FrontReading(kind: .purse, faceId: nil, status: status, clock: clock, danger: danger, lines: lines,
                            figure: "\(game.treasury)")
    }

    // MARK: The Patron

    static func patron(game: Game) -> FrontReading {
        var lines: [FrontLine] = [FrontLine(id: "favor", label: "Patron favor", value: game.patronFavor, turn: nil)]
        guard let patron = game.patron else {
            return FrontReading(kind: .patron, faceId: nil, status: "Favor \(game.patronFavor)", clock: nil,
                                danger: 100 - game.patronFavor, lines: lines)
        }
        var stanceWord = ""
        var danger = 100 - game.patronFavor
        if let board = NomenklaturaService.shared.board(in: game) {
            let score = NomenklaturaService.shared.stanceScore(of: patron, board: board, game: game)
            let band = OpinionBand(score: score)
            stanceWord = band.label.lowercased()
            lines.append(FrontLine(id: "stance", label: "\(patron.name): \(stanceWord)", value: score, turn: nil))
            if band == .against { danger += 15 }
        }
        let status = "Favor \(game.patronFavor)" + (stanceWord.isEmpty ? "" : " · \(stanceWord)")
        return FrontReading(kind: .patron, faceId: patron.templateId, status: status, clock: nil, danger: danger, lines: lines,
                            figure: "\(game.patronFavor)")
    }
}

private extension RivalMoveKind {
    /// Two or three words for the strip.
    var shortName: String {
        switch self {
        case .factionWhisperCampaign: return "a whisper campaign"
        case .militaryCircleApproach: return "the officers' mess"
        case .publicCriticism: return "a public attack"
        case .foreignContact: return "foreign contacts"
        case .patronUnderminding: return "against your patron"
        case .rivalConsolidation: return "building a bloc"
        }
    }
}
