//
//  MoveService.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: the Chairman's moves (Move.swift), two Hours a
//  turn spent on people. Owned by lane C.
//
//  Four moves wrap an engine in CharacterInteractionSystem; three are direct:
//
//  | Move            | How                                                    |
//  |-----------------|--------------------------------------------------------|
//  | Meet            | `executeCultivation`: casual contact (Strengthen Bond  |
//  |                 | for the patron); network +3 when it goes well          |
//  | Reward          | treasury −3, gratitude +15, disposition +5             |
//  | Pull their file | `executeInvestigation`: a full investigation; on       |
//  |                 | success the file is marked pulled                      |
//  | Put under watch | watched for four turns, evidence +10; a paranoid       |
//  |                 | target may notice                                      |
//  | Warn            | fear +15, grudge +10, disposition −5                   |
//  | Expose          | `executeDenouncement`: a public accusation             |
//  | Offer a deal    | `cooptRival`, on the path with the best odds           |
//
//  **The organ and its head.** Each move names the organ that carries it out:
//  your office (the General Office) for Meet, Reward, Warn and Offer a deal;
//  the Data Administration for Pull their file; State Security for Put under
//  watch; the Discipline Commission for Expose. When the Data Administration
//  or State Security has no head, the other one stands in. The head's opinion
//  of the player (`stanceScore`) moves the odds: with you +10, against you
//  −15, and −25 when the head is the target of a hostile move.
//
//  **Odds.** The engines roll success as their first draw,
//  `Double.random(in: 0...1) < chance`, and know nothing of the organ. So a
//  move rolls its own odds (the engine's chance plus the organ), then steps
//  `game.rng` forward one state at a time until the engine's first draw lands
//  on the same side (`rollAligned`). Given the side, that draw is uniform, so
//  the engine's narrative and rolled amounts come out exactly as if it had
//  rolled alone, and the odds shown are the odds played. `EngineOdds` mirrors
//  each engine's chance without drawing; MoveServiceTests pins the mirrors to
//  the engines.
//
//  **Every move** costs exactly one Hour (`actionPoints`; the engines spend
//  none), runs inside its own `.move` cause, applies game stats through
//  `applyStatEffects`, and draws only from `game.rng`. Listing the moves
//  draws nothing.
//

import Foundation
import SwiftData

@MainActor
final class MoveService {
    static let shared = MoveService()
    private init() {}

    // MARK: - Tuning

    enum Tuning {
        /// Evidence an accusation needs. Matches the engine's own mark for a
        /// usable file on the rival (`rival_evidence_collected`).
        static let exposeEvidence = 40
        /// The engine's re-accusation cooldown (`getDenounceInteractions`).
        static let exposeCooldownTurns = 3
        static let rewardTreasury = 3
        /// A meeting that goes well opens another channel: the network the
        /// rival-move counters spend. The new loop's only steady source.
        static let meetNetwork = 3
        static let rewardGratitude = 15
        static let rewardDisposition = 5
        /// A watch holds this many turns past the current one: four in all.
        static let watchExtraTurns = 3
        static let watchEvidence = 10
        static let watchNoticedGrudge = 10
        static let watchNoticedDisposition = -10
        /// Paranoia above this makes a target look for watchers.
        static let watchParanoiaFloor = 40
        static let warnFear = 15
        static let warnGrudge = 10
        static let warnDisposition = -5
        /// What the organ head's stance does to the odds, in points.
        static let headWithYou = 10
        static let headAgainstYou = -15
        static let headIsTarget = -25
        /// The engine's standing gate for a co-opt (`getAvailableCooptPaths`).
        static let dealStanding = 60
        /// The engine's co-opt retry cooldown (`cooptFailedRecently`).
        static let dealCooldownTurns = 5
        /// The organ never pushes the odds past these.
        static let minOdds = 0.05
        static let maxOdds = 0.95
        /// How far `rollAligned` steps the stream looking for the engine's
        /// side. At the engines' worst odds (5%) a miss is under 1 in 10^11.
        static let alignmentSteps = 512
    }

    // MARK: - Organs

    /// Who carries a move out.
    enum Organ: String, CaseIterable {
        case office
        case stateSecurity
        case dataAdministration
        case disciplineCommission

        var name: String {
            switch self {
            case .office: return "Your office"
            case .stateSecurity: return "State Security"
            case .dataAdministration: return "The Data Administration"
            case .disciplineCommission: return "The Discipline Commission"
            }
        }

        /// The post whose holder heads it (NomenklaturaPosts.swift).
        var postId: String {
            switch self {
            case .office: return "general_department"
            case .stateSecurity: return "state_protection"
            case .dataAdministration: return "first_deputy_protection"
            case .disciplineCommission: return "party_control"
            }
        }

        /// Who stands in when this organ has no head.
        var standIn: Organ? {
            switch self {
            case .stateSecurity: return .dataAdministration
            case .dataAdministration: return .stateSecurity
            case .office, .disciplineCommission: return nil
            }
        }
    }

    static func organ(for kind: MoveKind) -> Organ {
        switch kind {
        case .meet, .reward, .warn, .offerDeal: return .office
        case .pullFile: return .dataAdministration
        case .watch: return .stateSecurity
        case .expose: return .disciplineCommission
        }
    }

    /// Moves made against the target. A head who is the target resists these.
    static func isHostile(_ kind: MoveKind) -> Bool {
        switch kind {
        case .pullFile, .watch, .warn, .expose: return true
        case .meet, .reward, .offerDeal: return false
        }
    }

    /// The organ that would carry a move out, its head, and what the head
    /// does to the odds.
    struct OrganReading: Equatable {
        var organ: Organ
        /// The head's templateId, nil when the post is empty.
        var headId: String?
        /// Odds points.
        var modifier: Int
        /// The detail line's sentence about the head.
        var note: String
    }

    func organReading(for kind: MoveKind, target: GameCharacter, game: Game) -> OrganReading {
        let service = NomenklaturaService.shared
        var organ = Self.organ(for: kind)
        var head = service.holder(of: organ.postId, in: game)
        if head == nil, let standIn = organ.standIn, let standInHead = service.holder(of: standIn.postId, in: game) {
            organ = standIn
            head = standInHead
        }
        guard let head else {
            let title = NomenklaturaCatalog.post(organ.postId)?.title ?? organ.name
            return OrganReading(organ: organ, headId: nil, modifier: 0, note: "The post of \(title) is vacant.")
        }
        if head.id == target.id {
            guard Self.isHostile(kind) else {
                return OrganReading(organ: organ, headId: head.templateId, modifier: 0, note: "You deal with \(head.name) directly.")
            }
            return OrganReading(organ: organ, headId: head.templateId, modifier: Tuning.headIsTarget,
                                note: "\(head.name) runs \(organ.name.lowercasedArticle) and is the target: \(Self.signed(Tuning.headIsTarget)).")
        }
        switch OpinionBand(score: opinion(of: head, game: game)) {
        case .with:
            return OrganReading(organ: organ, headId: head.templateId, modifier: Tuning.headWithYou,
                                note: "\(head.name) is with you: \(Self.signed(Tuning.headWithYou)).")
        case .against:
            return OrganReading(organ: organ, headId: head.templateId, modifier: Tuning.headAgainstYou,
                                note: "\(head.name) is against you: \(Self.signed(Tuning.headAgainstYou)).")
        case .undecided:
            return OrganReading(organ: organ, headId: head.templateId, modifier: 0,
                                note: "\(head.name) is undecided.")
        }
    }

    // MARK: - Listing

    /// The moves the player could make on this character now, priced, with
    /// odds. Every kind is listed, unavailable ones with their reason, except
    /// Offer a deal, which is listed only for the primary rival. Draws no RNG.
    func options(for character: GameCharacter, game: Game) -> [MoveOption] {
        MoveKind.allCases.compactMap { plan($0, for: character, game: game)?.option }
    }

    /// One move, worked out from the game as it stands.
    private struct Plan {
        var option: MoveOption
        /// The engine's own chance of success, for a move that rolls
        /// through an engine.
        var engineOdds: Double?
        /// The move's chance: of success for an engine move, of going
        /// unnoticed for a watch. Nil when the move cannot fail.
        var odds: Double?
        /// Offer a deal's leverage.
        var path: CooptPath?
    }

    private func plan(_ kind: MoveKind, for character: GameCharacter, game: Game) -> Plan? {
        if kind == .offerDeal && game.primaryRival?.id != character.id { return nil }

        let name = character.name
        let reading = organReading(for: kind, target: character, game: game)
        var detail: String
        var treasury = 0
        var engineOdds: Double?
        var odds: Double?
        var path: CooptPath?
        var blocker: String?

        switch kind {
        case .meet:
            engineOdds = EngineOdds.cultivation(patron: character.isPatron, target: character, game: game)
            detail = "Opinion up if it goes well, and your network +\(Tuning.meetNetwork). A cold meeting costs a little."
            if Self.heirBond(with: character, game: game) != nil {
                detail += " \(character.name) is your heir: a good meeting is the mentoring that keeps an heir loyal."
            }
        case .reward:
            treasury = Tuning.rewardTreasury
            detail = "A bonus from your office fund. Gratitude and opinion up. It always lands."
            if game.treasury < treasury { blocker = "The treasury cannot spare it" }
        case .pullFile:
            engineOdds = EngineOdds.investigation(target: character, game: game)
            detail = "Evidence and secrets, and what \(name) wants and plans. A failed pull may be noticed."
        case .watch:
            let notice = noticeChance(target: character, modifier: reading.modifier)
            odds = notice > 0 ? 1 - notice : nil
            detail = "Evidence +\(Tuning.watchEvidence), and \(name)'s moves show for four quarters."
            if notice > 0 { detail += " \(name) may spot the watchers." }
            if game.intVariable(Self.watchSetKey(character.templateId)) == game.turnNumber {
                blocker = "Already under watch this quarter"
            }
        case .warn:
            detail = "Fear up. \(name) will resent it: grudge up, opinion down."
        case .expose:
            engineOdds = EngineOdds.denouncement(target: character, game: game)
            detail = "A public accusation before the Committee. Success puts \(name) under investigation. Failure costs Standing and makes an enemy."
            if character.evidenceLevel < Tuning.exposeEvidence {
                blocker = "Needs evidence — pull their file or watch them"
            } else if let last = character.lastDenouncedTurn, game.turnNumber - last < Tuning.exposeCooldownTurns {
                blocker = "Accused too recently"
            }
        case .offerDeal:
            if let chosen = dealPath(for: character, game: game) {
                path = chosen
                engineOdds = EngineOdds.coopt(chosen, target: character)
                treasury = max(0, -(chosen.cost["treasury"] ?? 0))
                detail = "\(Self.dealPitch(chosen, name: name)) Success binds \(name) to you. Failure costs Standing \(Self.dealFailureStanding)."
                let otherCosts = Self.statLine(chosen.cost.filter { $0.key != "treasury" })
                if !otherCosts.isEmpty { detail += " Costs \(otherCosts) either way." }
            } else {
                detail = "A private deal that binds \(name) to you."
                blocker = dealBlocker(for: character, game: game)
            }
        }

        if let engineOdds { odds = Self.moveOdds(engine: engineOdds, modifier: reading.modifier) }
        if odds != nil { detail += " \(reading.note)" }

        // Who can be acted on comes first, then the move's own gate, then the Hours.
        if !character.isAlive || !character.isActive {
            blocker = "\(name) is \(character.currentStatus.displayText.lowercased())"
        }
        if blocker == nil && game.actionPoints < 1 { blocker = "No Hours left" }

        let option = MoveOption(
            kind: kind,
            targetId: character.templateId,
            title: kind.title,
            detail: detail,
            hours: 1,
            treasury: treasury,
            odds: odds.map { Int(($0 * 100).rounded()) },
            organ: reading.organ.name,
            organHeadId: reading.headId,
            isAvailable: blocker == nil,
            unavailableReason: blocker
        )
        return Plan(option: option, engineOdds: engineOdds, odds: odds, path: path)
    }

    /// The chance a watch is noticed: paranoia above the floor, plus a cool
    /// or careless organ.
    private func noticeChance(target: GameCharacter, modifier: Int) -> Double {
        let base = Double(max(0, target.personalityParanoid - Tuning.watchParanoiaFloor)) / 2
        return min(0.9, max(0, (base - Double(modifier)) / 100))
    }

    /// The engine's chance shifted by the organ, never past the bounds and
    /// never against the organ's direction. An engine that cannot fail (or
    /// cannot succeed) stays so.
    static func moveOdds(engine: Double, modifier: Int) -> Double {
        guard engine > 0, engine < 1, modifier != 0 else { return engine }
        let shifted = engine + Double(modifier) / 100
        if modifier > 0 { return max(engine, min(Tuning.maxOdds, shifted)) }
        return min(engine, max(Tuning.minOdds, shifted))
    }

    // MARK: - Offer a deal

    /// The leverage with the best odds that the treasury can pay for. When
    /// only an unaffordable path qualifies, general leverage.
    private func dealPath(for character: GameCharacter, game: Game) -> CooptPath? {
        let paths = CharacterInteractionSystem.shared.getAvailableCooptPaths(for: character, game: game)
        guard !paths.isEmpty else { return nil }
        var best: CooptPath?
        for path in paths where game.treasury >= -(path.cost["treasury"] ?? 0) {
            if best.map({ path.baseSuccessChance > $0.baseSuccessChance }) ?? true { best = path }
        }
        return best ?? .defaultLeverage
    }

    /// Why the engine will not deal (its own gates, `getAvailableCooptPaths`).
    private func dealBlocker(for character: GameCharacter, game: Game) -> String {
        if character.currentStatus != .active { return "\(character.name) cannot be dealt with now" }
        if game.standing < Tuning.dealStanding {
            return "Requires Standing \(Tuning.dealStanding)+ (you have \(game.standing))"
        }
        if CharacterInteractionSystem.shared.cooptFailedRecently(targetId: character.id, game: game) {
            return "\(character.name) refused a deal in the last \(Tuning.dealCooldownTurns) quarters"
        }
        return "No deal is on the table"
    }

    /// cooptRival's failure penalty.
    private static let dealFailureStanding = 10

    private static func dealPitch(_ path: CooptPath, name: String) -> String {
        switch path {
        case .bribe: return "A discreet envelope for \(name)."
        case .promoteSideways: return "A grand title with no power, in exchange for \(name)'s post."
        case .guaranteeSafety: return "Your word on \(name)'s safety."
        case .ideologicalAppeal: return "An appeal to the founding line."
        case .defaultLeverage: return "General leverage, with long odds."
        }
    }

    // MARK: - Making a move

    /// Make a move: spend its Hour, run it inside its cause, return what
    /// happened. Nil when the move is refused (no Hours, or not available).
    func perform(_ option: MoveOption, game: Game, context: ModelContext?) -> MoveResult? {
        // Once the day is closed for the night, the Hours are spent (lane D's request).
        guard !TodayService.shared.isDayClosed(game: game) else { return nil }
        guard let character = target(option.targetId, in: game),
              let plan = plan(option.kind, for: character, game: game),
              plan.option.isAvailable else { return nil }

        let turn = game.turnNumber
        let cause = Cause(
            kind: .move,
            id: "move:\(option.kind.rawValue):\(character.templateId):\(turn)",
            label: Self.causeLabel(option.kind, name: character.name),
            actorId: character.templateId,
            turn: turn
        )
        return game.withCause(cause) {
            game.actionPoints -= 1
            switch option.kind {
            case .meet: return meet(character, plan: plan, game: game)
            case .reward: return reward(character, game: game)
            case .pullFile: return pullFile(character, plan: plan, game: game)
            case .watch: return watch(character, plan: plan, game: game)
            case .warn: return warn(character, game: game)
            case .expose: return expose(character, plan: plan, game: game)
            case .offerDeal: return offerDeal(character, plan: plan, game: game)
            }
        }
    }

    /// "You met Kirane", the label every change the move makes is filed under.
    static func causeLabel(_ kind: MoveKind, name: String) -> String {
        switch kind {
        case .meet: return "You met \(name)"
        case .reward: return "You rewarded \(name)"
        case .pullFile: return "You pulled \(name)'s file"
        case .watch: return "You put \(name) under watch"
        case .warn: return "You warned \(name)"
        case .expose: return "You exposed \(name)"
        case .offerDeal: return "You offered \(name) a deal"
        }
    }

    private func target(_ templateId: String, in game: Game) -> GameCharacter? {
        game.characters.first { $0.templateId == templateId && $0.isAlive }
            ?? game.characters.first { $0.templateId == templateId }
    }

    /// The live mentoring bond when `character` is the Chairman's heir.
    static func heirBond(with character: GameCharacter, game: Game) -> SuccessionRelationship? {
        game.successorRelationships.first { $0.isActive && $0.protegeId == character.id }
    }

    private func meet(_ character: GameCharacter, plan: Plan, game: Game) -> MoveResult {
        let name = character.name
        let before = opinion(of: character, game: game)
        let stats = StatSnapshot(game)
        let interaction = CharacterInteraction(
            id: character.isPatron ? EngineId.meetPatron : EngineId.meet,
            title: MoveKind.meet.title,
            description: "A meeting with \(name).",
            category: .diplomatic,
            riskLevel: .low,
            costAP: 1,
            effects: [:],
            successNarratives: [
                "\(name) talks freely for an hour. The tone is warm.",
                "\(name) stays past the hour and asks to meet again.",
                "\(name) leaves your office in better spirits.",
            ],
            failureNarratives: [
                "\(name) keeps it short and gives nothing.",
                "\(name) arrives late and leaves early.",
                "\(name) answers every question with a question.",
            ]
        )
        alignEngine(plan, game: game)
        let result = CharacterInteractionSystem.shared.executeCultivation(interaction, target: character, game: game)
        var effects = result.effects
        if result.success { effects["network", default: 0] += Tuning.meetNetwork }
        game.applyStatEffects(effects)
        // A good meeting with your heir is the mentoring the succession
        // counts. `SuccessionRelationship.mentor` had no caller in either
        // loop, so an heir's loyalty fell 5 a turn whatever the Chairman did.
        var mentoring: String?
        if result.success, let bond = Self.heirBond(with: character, game: game) {
            bond.mentor(turn: game.turnNumber)
            mentoring = "Your heir is mentored: loyalty \(bond.protegeLoyalty)."
        }
        let lines = [result.narrative, opinionLine(before, opinion(of: character, game: game)), mentoring ?? "", stats.changes(game)]
        return MoveResult(
            kind: .meet,
            targetId: character.templateId,
            succeeded: result.success,
            headline: result.success ? "\(name) warmed to you." : "\(name) gave you nothing.",
            detail: Self.join(lines)
        )
    }

    private func reward(_ character: GameCharacter, game: Game) -> MoveResult {
        let name = character.name
        let before = opinion(of: character, game: game)
        let stats = StatSnapshot(game)
        game.applyStatEffects(["treasury": -Tuning.rewardTreasury])
        character.gratitudeLevel = min(100, character.gratitudeLevel + Tuning.rewardGratitude)
        character.disposition = min(100, character.disposition + Tuning.rewardDisposition)
        character.lastFavorTurn = game.turnNumber
        character.recordInteraction(turn: game.turnNumber, scenario: "Rewarded by the General Secretary",
                                    choice: "move_reward", outcome: "positive",
                                    dispositionChange: Tuning.rewardDisposition)
        let lines = ["A bonus from your office fund, and a word of thanks.",
                     opinionLine(before, opinion(of: character, game: game)), stats.changes(game)]
        return MoveResult(kind: .reward, targetId: character.templateId, succeeded: true,
                          headline: "\(name) is in your debt.", detail: Self.join(lines))
    }

    private func pullFile(_ character: GameCharacter, plan: Plan, game: Game) -> MoveResult {
        let name = character.name
        let before = opinion(of: character, game: game)
        let evidenceBefore = character.evidenceLevel
        let interaction = CharacterInteraction(
            id: EngineId.pullFile,
            title: MoveKind.pullFile.title,
            description: "Pull \(name)'s full file.",
            category: .intelligence,
            riskLevel: .medium,
            costAP: 1,
            effects: [:],
            successNarratives: [
                "\(name)'s file arrives sealed. Travel, payments, contacts: all of it.",
                "The file on \(name) runs to forty pages. Some of them matter.",
                "\(name)'s file is thicker than anyone expected.",
            ],
            failureNarratives: [
                "The file on \(name) comes back thin. Someone has tidied it.",
                "The request for \(name)'s file stalls in a queue.",
                "\(name)'s file is marked restricted, and the request is logged.",
            ]
        )
        alignEngine(plan, game: game)
        let result = CharacterInteractionSystem.shared.executeInvestigation(interaction, target: character, game: game)
        var lines = [result.narrative]
        let headline: String
        if result.success {
            game.markFilePulled(character.templateId)
            headline = "\(name)'s file is on your desk."
            lines.append("Evidence \(evidenceBefore) → \(character.evidenceLevel).")
            if !result.secretsRevealed.isEmpty {
                lines.append("Found: \(result.secretsRevealed.joined(separator: "; ")).")
            }
            if result.personalityRevealed { lines.append("\(name)'s character is now known.") }
            lines.append("\(name)'s want and scheme are now on file.")
        } else if result.alertedTarget {
            headline = "\(name) noticed the request."
            lines.append("Word reached \(name) that someone asked for the file.")
            lines.append(opinionLine(before, opinion(of: character, game: game)))
        } else {
            headline = "The file came back thin."
        }
        return MoveResult(kind: .pullFile, targetId: character.templateId, succeeded: result.success,
                          headline: headline, detail: Self.join(lines))
    }

    private func watch(_ character: GameCharacter, plan: Plan, game: Game) -> MoveResult {
        let name = character.name
        let before = opinion(of: character, game: game)
        let evidenceBefore = character.evidenceLevel
        game.setWatched(character.templateId, untilTurn: game.turnNumber + Tuning.watchExtraTurns)
        game.setIntVariable(Self.watchSetKey(character.templateId), game.turnNumber)
        character.evidenceLevel = min(100, character.evidenceLevel + Tuning.watchEvidence)
        // The engine's mark for a usable file on the rival (executeInvestigation).
        if character.isRival && character.evidenceLevel >= Tuning.exposeEvidence
            && !game.flags.contains("rival_evidence_collected") {
            game.flags.append("rival_evidence_collected")
        }

        var noticed = false
        if let unnoticed = plan.odds {
            var rng = game.rng
            noticed = Double.random(in: 0..<1, using: &rng) >= unnoticed
            game.rng = rng
        }
        if noticed {
            deepenGrudge(character, by: Tuning.watchNoticedGrudge)
            character.disposition = max(-100, character.disposition + Tuning.watchNoticedDisposition)
        }
        character.recordInteraction(turn: game.turnNumber, scenario: "Put under watch",
                                    choice: "move_watch", outcome: noticed ? "negative" : "positive",
                                    dispositionChange: noticed ? Tuning.watchNoticedDisposition : 0)

        var lines = ["Watched this quarter and the next three.",
                     "Evidence \(evidenceBefore) → \(character.evidenceLevel)."]
        if noticed {
            lines.append("\(name) spotted the watchers and will remember it.")
            lines.append(opinionLine(before, opinion(of: character, game: game)))
        }
        return MoveResult(kind: .watch, targetId: character.templateId, succeeded: !noticed,
                          headline: noticed ? "\(name) spotted the watchers." : "\(name) is under watch.",
                          detail: Self.join(lines))
    }

    private func warn(_ character: GameCharacter, game: Game) -> MoveResult {
        let name = character.name
        let before = opinion(of: character, game: game)
        character.fearLevel = min(100, character.fearLevel + Tuning.warnFear)
        deepenGrudge(character, by: Tuning.warnGrudge)
        character.disposition = max(-100, character.disposition + Tuning.warnDisposition)
        character.recordInteraction(turn: game.turnNumber, scenario: "Warned by the General Secretary",
                                    choice: "move_warn", outcome: "negative",
                                    dispositionChange: Tuning.warnDisposition)
        let lines = ["A quiet word from your office. \(name) is afraid now, and resentful.",
                     opinionLine(before, opinion(of: character, game: game))]
        return MoveResult(kind: .warn, targetId: character.templateId, succeeded: true,
                          headline: "\(name) has been warned.", detail: Self.join(lines))
    }

    private func expose(_ character: GameCharacter, plan: Plan, game: Game) -> MoveResult {
        let name = character.name
        let wasRival = character.isRival
        let stats = StatSnapshot(game)
        let interaction = CharacterInteraction(
            id: EngineId.expose,
            title: MoveKind.expose.title,
            description: "Accuse \(name) before the Committee.",
            category: .hostile,
            riskLevel: .high,
            costAP: 1,
            effects: [:],
            successNarratives: [
                "You read the charges to the Committee. \(name) has no answer.",
                "The evidence is laid out page by page. The room turns from \(name).",
            ],
            failureNarratives: [
                "\(name) calls it slander, and the room agrees.",
                "\(name) answers every charge. The accusation collapses.",
            ]
        )
        alignEngine(plan, game: game)
        let result = CharacterInteractionSystem.shared.executeDenouncement(interaction, target: character, game: game)
        game.applyStatEffects(result.repercussions)
        if let status = result.newTargetStatus {
            character.status = status.rawValue
            character.statusChangedTurn = game.turnNumber
        }
        var lines = [result.narrative, stats.changes(game)]
        if result.success && result.newTargetStatus == .underInvestigation {
            lines.append("\(name) is suspended from office while the Discipline Commission investigates.")
        }
        if !wasRival && character.isRival { lines.append("\(name) is now your rival.") }
        return MoveResult(kind: .expose, targetId: character.templateId, succeeded: result.success,
                          headline: result.success ? "\(name) is under investigation." : "The accusation against \(name) failed.",
                          detail: Self.join(lines))
    }

    private func offerDeal(_ character: GameCharacter, plan: Plan, game: Game) -> MoveResult {
        let name = character.name
        let stats = StatSnapshot(game)
        let path = plan.path ?? .defaultLeverage
        alignEngine(plan, game: game)
        let result = CharacterInteractionSystem.shared.cooptRival(targetId: character.id, path: path, in: game)
        var lines = [result.narrative, stats.changes(game)]
        if let lock = result.lockInUntilTurn {
            lines.append("\(name) is bound to you for \(lock - game.turnNumber) quarters.")
        } else if !result.success {
            lines.append("No new offer for \(Tuning.dealCooldownTurns) quarters.")
        }
        return MoveResult(kind: .offerDeal, targetId: character.templateId, succeeded: result.success,
                          headline: result.success ? "\(name) took the deal." : "\(name) turned down the deal.",
                          detail: Self.join(lines))
    }

    // MARK: - Rolling

    /// Roll an engine move at its odds and line the engine's own roll up
    /// with the outcome (see the file header).
    private func alignEngine(_ plan: Plan, game: Game) {
        guard let odds = plan.odds, let engineOdds = plan.engineOdds else { return }
        rollAligned(odds: odds, engineOdds: engineOdds, game: game)
    }

    /// Decide success at `odds`, then step `game.rng` until the engine's
    /// first draw, `Double.random(in: 0...1) < engineOdds`, agrees. Returns
    /// the decision.
    @discardableResult
    func rollAligned(odds: Double, engineOdds: Double, game: Game) -> Bool {
        var rng = game.rng
        let succeeds = Double.random(in: 0..<1, using: &rng) < odds
        if engineOdds > 0 && engineOdds < 1 {
            for _ in 0..<Tuning.alignmentSteps {
                var probe = rng
                if (Double.random(in: 0...1, using: &probe) < engineOdds) == succeeds { break }
                _ = rng.next()
            }
        }
        game.rng = rng
        return succeeds
    }

    // MARK: - Helpers

    /// The interaction ids handed to the engines. The engines read flavor
    /// from substrings of the id ("casual", "full", "public"), so the ids
    /// carry no templateId, which could contain one of those words.
    enum EngineId {
        static let meet = "cultivate_casual_move"
        static let meetPatron = "cultivate_patron_move"
        static let pullFile = "investigate_full_move"
        static let expose = "denounce_public_move"
    }

    /// The turn a move last put this character under watch.
    private static func watchSetKey(_ templateId: String) -> String { "today_move_watch_turn_\(templateId)" }

    /// A character's opinion of the player: `stanceScore`, the number People
    /// shows and the Committee votes on. Disposition when no board is seated.
    func opinion(of character: GameCharacter, game: Game) -> Int {
        guard let board = NomenklaturaService.shared.board(in: game) else { return character.disposition }
        return NomenklaturaService.shared.stanceScore(of: character, board: board, game: game)
    }

    /// A deeper grudge. grudgeLevel runs −100…100 with negative a grudge,
    /// the engines' own convention.
    private func deepenGrudge(_ character: GameCharacter, by amount: Int) {
        character.grudgeLevel = max(-100, character.grudgeLevel - amount)
    }

    private func opinionLine(_ before: Int, _ after: Int) -> String {
        before == after ? "Opinion of you unchanged at \(before)." : "Opinion of you \(before) → \(after)."
    }

    /// "+10" or "−15".
    static func signed(_ value: Int) -> String {
        value < 0 ? "\u{2212}\(-value)" : "+\(value)"
    }

    private static let statLabels: [String: String] = [
        "network": "Network",
        "patronFavor": "Patron favor",
        "reputationCunning": "Cunning",
        "reputationLoyal": "Loyalty",
        "rivalThreat": "Rival threat",
        "standing": "Standing",
        "treasury": "Treasury",
    ]

    /// "Standing +5, Treasury −3", in sorted key order.
    static func statLine(_ changes: [String: Int]) -> String {
        changes.keys.sorted().compactMap { key in
            guard let value = changes[key], value != 0 else { return nil }
            return "\(statLabels[key] ?? key) \(signed(value))"
        }.joined(separator: ", ")
    }

    private static func join(_ lines: [String]) -> String {
        lines.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The game stats a move can touch, read before and after it.
    private struct StatSnapshot {
        private static let keys: [(String, KeyPath<Game, Int>)] = [
            ("network", \.network),
            ("patronFavor", \.patronFavor),
            ("reputationCunning", \.reputationCunning),
            ("reputationLoyal", \.reputationLoyal),
            ("rivalThreat", \.rivalThreat),
            ("standing", \.standing),
            ("treasury", \.treasury),
        ]
        private let values: [Int]

        init(_ game: Game) { values = Self.keys.map { game[keyPath: $0.1] } }

        /// "Standing +5, Cunning +5." or empty.
        func changes(_ game: Game) -> String {
            var changes: [String: Int] = [:]
            for (index, entry) in Self.keys.enumerated() {
                let delta = game[keyPath: entry.1] - values[index]
                if delta != 0 { changes[entry.0] = delta }
            }
            let line = MoveService.statLine(changes)
            return line.isEmpty ? "" : "\(line)."
        }
    }
}

// MARK: - The engines' odds

extension MoveService {
    /// The engines' chances of success, read without drawing. Each mirrors
    /// the chance worked out at the top of its engine in
    /// CharacterInteractionSystem, term for term and in the same order, for
    /// the interaction ids in `EngineId`. If an engine's chance changes,
    /// change its mirror: MoveServiceTests.testEngineOddsMatchTheEngines
    /// fails until they agree.
    enum EngineOdds {
        /// `executeCultivation` for casual contact, or Strengthen Bond with the patron.
        static func cultivation(patron: Bool, target character: GameCharacter, game: Game) -> Double {
            var chance = 0.6
            if character.disposition >= 60 {
                chance += 0.15
            } else if character.disposition >= 40 {
                chance += 0.05
            } else if character.disposition < 20 {
                chance -= 0.15
            }
            if !patron { chance += 0.1 } // casual contact is easy
            if character.isRival { chance -= 0.2 }
            if game.network > 50 { chance += 0.1 }
            if character.personalityParanoid > 70 { chance -= 0.15 }
            if character.personalityAmbitious > 60 && game.currentPositionIndex >= 4 { chance += 0.1 }
            return max(0.15, min(0.9, chance))
        }

        /// `executeInvestigation` for a full investigation.
        static func investigation(target character: GameCharacter, game: Game) -> Double {
            let position = game.currentPositionIndex
            var chance = 0.65
            chance -= 0.1 // a full investigation is harder
            if game.network >= 60 { chance += 0.15 } // the engine's State Security bonus
            if position >= 5 { chance += 0.1 }
            if (character.positionIndex ?? 0) > position { chance -= 0.15 }
            if character.hasProtection { chance -= 0.2 }
            if character.personalityParanoid > 70 { chance -= 0.1 }
            if game.network > 50 { chance += 0.1 }
            return max(0.2, min(0.9, chance))
        }

        /// `executeDenouncement` for a public accusation.
        static func denouncement(target character: GameCharacter, game: Game) -> Double {
            let position = game.currentPositionIndex
            var chance = 0.5
            if character.evidenceLevel >= 60 {
                chance += 0.3
            } else if character.evidenceLevel >= 30 {
                chance += 0.15
            } else {
                chance -= 0.2
            }
            if (character.positionIndex ?? 0) > position { chance -= 0.2 }
            if position >= 5 { chance += 0.15 }
            if character.hasProtection { chance -= 0.25 }
            if isProtectedByPatron(character, game: game) { chance -= 0.15 }
            if character.denouncementCount > 0 { chance += Double(character.denouncementCount) * 0.1 }
            if game.network > 60 { chance += 0.1 }
            return max(0.1, min(0.9, chance))
        }

        /// `cooptRival` on a path.
        static func coopt(_ path: CooptPath, target character: GameCharacter) -> Double {
            min(1.0, max(0.05, path.baseSuccessChance / character.paranoidResistanceMultiplier))
        }

        /// The denouncement engine's private `isProtectedByPatron`.
        private static func isProtectedByPatron(_ character: GameCharacter, game: Game) -> Bool {
            guard let patron = game.characters.first(where: { $0.isPatron }) else { return false }
            if let faction = character.factionId, let patronFaction = patron.factionId, faction == patronFaction {
                return true
            }
            return character.hasProtection && character.protectorId == patron.id.uuidString
        }
    }
}

private extension String {
    /// "The Data Administration" → "the Data Administration"; "Your office" → "your office".
    var lowercasedArticle: String {
        for article in ["The ", "Your "] where hasPrefix(article) {
            return article.lowercased() + dropFirst(article.count)
        }
        return self
    }
}
