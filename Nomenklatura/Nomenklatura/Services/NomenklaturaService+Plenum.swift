//
//  NomenklaturaService+Plenum.swift
//  Nomenklatura
//
//  The Central Committee acts: the Party Congress elects the Standing
//  Committee seat by seat, and a plenum votes on motions — carrying a
//  policy the Standing Committee blocked, removing a member, censuring an
//  official, or deciding the Standing Committee's motion of no confidence.
//  Phase 2 of docs/plans/NOMENKLATURA_BOARD_DESIGN.md (§5–§7).
//
//  Every vote uses the board's model: a delegation's aligned share follows
//  its holder, the rest follows the elite's mood. At a real show of hands
//  nobody abstains — undecided delegates split evenly, so the unaligned
//  floor goes your way with probability `mood`. Plenum votes add seeded
//  per-holder noise (game.rng); the Congress is decided on projected votes.
//

import Foundation

// MARK: - Plenum Types

enum PlenumMotionKind: String, Codable {
    /// The routine motion: endorse the General Secretary's report.
    case endorseReport
    /// Carry a policy the Standing Committee voted down.
    case passBlockedPolicy
    /// Remove a member from the Standing Committee.
    case removeFromCommittee
    /// Censure an official: a grudge, and a prosecution opened.
    case censure
    /// The Standing Committee's motion to relieve you — referred to the plenum.
    case noConfidence
    /// Confirm your designated heir as General Secretary when you hand over
    /// power (SuccessionHandoverService). Counted as support for the heir.
    case confirmHeir
    /// Elect you to a third term against the two-term convention, at the
    /// Congress that ends your second (TermLimitService).
    case thirdTerm
}

struct PlenumMotion: Identifiable, Equatable {
    let kind: PlenumMotionKind
    /// Character uuids (removal, censure, the plotters) or a blocked policy id.
    let targetIds: [String]
    let title: String
    let detail: String

    var id: String { "\(kind.rawValue):\(targetIds.joined(separator: ","))" }
}

struct PlenumResult {
    let motion: PlenumMotion
    let withYou: Int
    let against: Int
    /// Your side won: a motion you moved carried, or the motion against you failed.
    let sustained: Bool
    let narrative: String
}

struct CongressSeat: Identifiable {
    let seat: Int
    let winner: GameCharacter
    let slateCandidate: GameCharacter?
    let challenger: GameCharacter?
    /// Votes the slate candidate drew in this contest (nil if uncontested).
    let slateVotes: Int?
    let wonBySlate: Bool

    var id: Int { seat }
}

struct CongressProjection {
    let seats: [CongressSeat]
    /// Slate candidates beaten for a seat.
    let defeated: [GameCharacter]

    var slateSeats: Int { seats.filter(\.wonBySlate).count }
}

// MARK: - Party Congress

extension NomenklaturaService {

    /// The Congress re-elects every delegation behind its holder.
    func applyCongressRealignment(game: Game) {
        guard var board = ensureBoard(game: game) else { return }
        for post in NomenklaturaCatalog.posts where post.ccVotes > 0 {
            guard var assignment = board.assignments[post.id], assignment.holderId != nil else { continue }
            assignment.alignment = max(assignment.alignment, BalanceConfig.ccCongressAlignmentFloor)
            board.assignments[post.id] = assignment
        }
        save(board, in: game)
    }

    /// Standing Committee candidates: eligible officials who hold a working post.
    func congressCandidates(board: NomenklaturaBoard, game: Game) -> [GameCharacter] {
        StandingCommitteeService.shared.getEligibleCandidates(for: game)
            .filter { character in
                guard isCadre(character),
                      let postId = postId(heldBy: character, board: board, game: game),
                      let post = NomenklaturaCatalog.post(postId), !post.isSidelining,
                      case .held = occupancy(of: postId, board: board, game: game) else { return false }
                return true
            }
    }

    /// The slate you endorse: your own picks, or your strongest supporters.
    func congressSlate(board: NomenklaturaBoard, game: Game) -> [GameCharacter] {
        let candidates = congressCandidates(board: board, game: game)
        if let chosen = board.congressSlate {
            return candidates.filter { chosen.contains($0.id.uuidString) }
        }
        let order = castOrder(game)
        return Array(candidates
            .map { (character: $0, key: (-stanceScore(of: $0, board: board, game: game), order[$0.id] ?? Int.max)) }
            .sorted { $0.key < $1.key }
            .map(\.character)
            .prefix(BalanceConfig.congressSeats))
    }

    /// Add or drop a candidate from your slate (at most one per seat).
    @discardableResult
    func setEndorsement(_ character: GameCharacter, endorsed: Bool, game: Game) -> Bool {
        guard var board = ensureBoard(game: game) else { return false }
        var slate = congressSlate(board: board, game: game).map(\.id.uuidString)
        let key = character.id.uuidString
        if endorsed {
            guard !slate.contains(key), slate.count < BalanceConfig.congressSeats,
                  congressCandidates(board: board, game: game).contains(where: { $0.id == character.id }) else { return false }
            slate.append(key)
        } else {
            guard slate.contains(key) else { return false }
            slate.removeAll { $0 == key }
        }
        board.congressSlate = slate
        save(board, in: game)
        return true
    }

    func projectCongress(game: Game) -> CongressProjection? {
        guard let board = board(in: game) else { return nil }
        return projectCongress(board: board, game: game)
    }

    /// Seat by seat: your slate's strongest remaining candidate against the
    /// strongest candidate off it. A slate candidate who loses is out; a
    /// challenger who loses may contest the next seat. Seats nobody contests
    /// go to whoever is left.
    func projectCongress(board: NomenklaturaBoard, game: Game) -> CongressProjection {
        let candidates = congressCandidates(board: board, game: game)
        let slateIds = Set(congressSlate(board: board, game: game).map(\.id))
        let order = castOrder(game)
        func ranked(_ group: [GameCharacter], slate: Bool) -> [GameCharacter] {
            group.map { (character: $0, key: (-seatVotes(for: $0, against: nil, slate: slate, board: board, game: game), order[$0.id] ?? Int.max)) }
                .sorted { $0.key < $1.key }
                .map(\.character)
        }
        var slate = ranked(candidates.filter { slateIds.contains($0.id) }, slate: true)
        var offSlate = ranked(candidates.filter { !slateIds.contains($0.id) }, slate: false)

        var seats: [CongressSeat] = []
        var defeated: [GameCharacter] = []
        let half = Double(NomenklaturaCatalog.totalVotes) / 2
        while seats.count < BalanceConfig.congressSeats, !(slate.isEmpty && offSlate.isEmpty) {
            let number = seats.count + 1
            switch (slate.first, offSlate.first) {
            case let (candidate?, challenger?):
                let votes = seatVotes(for: candidate, against: challenger, slate: true, board: board, game: game)
                let slateWins = votes > half
                seats.append(CongressSeat(seat: number, winner: slateWins ? candidate : challenger,
                                          slateCandidate: candidate, challenger: challenger,
                                          slateVotes: Int(votes.rounded()), wonBySlate: slateWins))
                slate.removeFirst()
                if slateWins {
                    // The challenger may try again for the next seat.
                } else {
                    offSlate.removeFirst()
                    defeated.append(candidate)
                }
            case let (candidate?, nil):
                seats.append(CongressSeat(seat: number, winner: candidate, slateCandidate: candidate,
                                          challenger: nil, slateVotes: nil, wonBySlate: true))
                slate.removeFirst()
            case let (nil, challenger?):
                seats.append(CongressSeat(seat: number, winner: challenger, slateCandidate: nil,
                                          challenger: challenger, slateVotes: nil, wonBySlate: false))
                offSlate.removeFirst()
            case (nil, nil):
                break
            }
        }
        return CongressProjection(seats: seats, defeated: defeated)
    }

    /// Hold the Congress's Standing Committee election. The slate is spent.
    func runCongressElection(game: Game) -> CongressProjection? {
        guard var board = ensureBoard(game: game) else { return nil }
        let outcome = projectCongress(board: board, game: game)
        board.congressSlate = nil
        save(board, in: game)
        return outcome
    }

    /// Votes for `candidate` in a contest with `opponent` (nil = against a
    /// generic opponent, for ranking). Holders back themselves and their
    /// patron; everyone else votes your slate if they are with you, against
    /// it if they are against you, and splits if undecided.
    private func seatVotes(for candidate: GameCharacter, against opponent: GameCharacter?, slate: Bool,
                           board: NomenklaturaBoard, game: Game) -> Double {
        let mood = eliteMood(game)
        let floorShare = slate ? mood : 1 - mood
        let candidateKey = candidate.id.uuidString
        let opponentKey = opponent?.id.uuidString
        return tally(board: board, game: game, floorShare: floorShare) { holder in
            let key = holder.id.uuidString
            let patron = board.patronOf[key]
            if key == candidateKey || patron == candidateKey { return 1 }
            if let opponentKey, key == opponentKey || patron == opponentKey { return 0 }
            let backsYou: Double
            switch stance(forScore: stanceScore(of: holder, board: board, game: game)) {
            case .withYou: backsYou = 1
            case .undecided: backsYou = 0.5
            case .against: backsYou = 0
            }
            return slate ? backsYou : 1 - backsYou
        }
    }

    /// Sum a Central Committee vote: each held delegation's aligned share
    /// goes with its holder's `leaning` (0...1 toward the side being
    /// counted); unaligned and leaderless delegates give `floorShare`.
    func tally(board: NomenklaturaBoard, game: Game, floorShare: Double,
               leaning: (GameCharacter) -> Double) -> Double {
        var total = 0.0
        for post in NomenklaturaCatalog.posts where post.ccVotes > 0 {
            let weight = Double(post.ccVotes)
            if case .held(let holder) = occupancy(of: post.id, board: board, game: game) {
                let alignment = board.assignments[post.id]?.alignment ?? 0
                total += weight * alignment * leaning(holder) + weight * (1 - alignment) * floorShare
            } else {
                total += weight * floorShare
            }
        }
        return total
    }
}

// MARK: - Plenum

extension NomenklaturaService {

    /// What you can put before a plenum right now.
    func availableMotions(game: Game) -> [PlenumMotion] {
        guard let board = board(in: game) else { return [] }
        var motions = [reportMotion]

        for policy in liveBlockedPolicies(board: board, game: game) {
            motions.append(PlenumMotion(
                kind: .passBlockedPolicy, targetIds: [policy.id],
                title: "Carry \"\(policy.title)\"",
                detail: "The Standing Committee voted it down on turn \(policy.blockedTurn). The plenum can carry it over their heads; the members who blocked it will be asked to overrule themselves."
            ))
        }

        if let committee = game.standingCommittee {
            for templateId in committee.memberIds {
                guard let member = game.characters.first(where: { $0.templateId == templateId && $0.isAlive && $0.isActive }) else { continue }
                motions.append(PlenumMotion(
                    kind: .removeFromCommittee, targetIds: [member.id.uuidString],
                    title: "Remove \(member.name) from the Standing Committee",
                    detail: "Their clients will defend them, and every member will wonder who is next."
                ))
            }
        }

        for post in NomenklaturaCatalog.posts where !post.isSidelining {
            guard case .held(let holder) = occupancy(of: post.id, board: board, game: game) else { continue }
            motions.append(PlenumMotion(
                kind: .censure, targetIds: [holder.id.uuidString],
                title: "Censure \(holder.name)",
                detail: "\(post.title). A carried censure opens an investigation and leaves a grudge."
            ))
        }
        return motions
    }

    /// With no motion chosen (a directive, a bureau task): a blocked policy
    /// if there is one, otherwise the report.
    func defaultMotion(game: Game) -> PlenumMotion? {
        guard board(in: game) != nil else { return nil }
        return availableMotions(game: game).first { $0.kind == .passBlockedPolicy } ?? reportMotion
    }

    private var reportMotion: PlenumMotion {
        PlenumMotion(
            kind: .endorseReport, targetIds: [],
            title: "Endorse the General Secretary's report",
            detail: "The routine motion: the plenum approves your report on the work of the Central Committee. A display of authority — if the hands go up."
        )
    }

    private func liveBlockedPolicies(board: NomenklaturaBoard, game: Game) -> [BlockedPolicy] {
        board.blockedPolicies.filter { game.turnNumber - $0.blockedTurn <= BalanceConfig.plenumBlockedPolicyTurns }
    }

    /// Projected votes with you on a motion, with no noise (for the UI).
    func projectedVotes(on motion: PlenumMotion, game: Game) -> Int? {
        guard let board = board(in: game) else { return nil }
        return projectedVotes(on: motion, board: board, game: game)
    }

    func projectedVotes(on motion: PlenumMotion, board: NomenklaturaBoard, game: Game) -> Int {
        let withYou = tally(board: board, game: game, floorShare: eliteMood(game)) { holder in
            let score = Double(stanceScore(of: holder, board: board, game: game))
                + motionModifier(for: holder, motion: motion, board: board, game: game)
            if score >= Double(BalanceConfig.ccWithYouThreshold) { return 1 }
            if score <= Double(BalanceConfig.ccAgainstThreshold) { return 0 }
            return 0.5
        }
        return Int(withYou.rounded())
    }

    /// One delegation at a show of hands: its votes, how many follow the
    /// holder, and the holder's stance on this motion (nil = leaderless).
    private struct Delegation {
        let weight: Double
        let alignment: Double
        let score: Double?
    }

    private func delegations(on motion: PlenumMotion, board: NomenklaturaBoard, game: Game) -> [Delegation] {
        NomenklaturaCatalog.posts.filter { $0.ccVotes > 0 }.map { post in
            let weight = Double(post.ccVotes)
            guard case .held(let holder) = occupancy(of: post.id, board: board, game: game) else {
                return Delegation(weight: weight, alignment: 0, score: nil)
            }
            return Delegation(
                weight: weight,
                alignment: board.assignments[post.id]?.alignment ?? 0,
                score: Double(stanceScore(of: holder, board: board, game: game))
                    + motionModifier(for: holder, motion: motion, board: board, game: game)
            )
        }
    }

    /// The show of hands: each holder's stance plus seeded noise decides
    /// their bloc (one draw per holder, catalog order); the unaligned floor
    /// goes your way with the mood.
    private func count(_ delegations: [Delegation], mood: Double, using rng: inout SeededRNG) -> (withYou: Int, against: Int) {
        let noise = BalanceConfig.plenumStanceNoise
        var withYou = 0.0
        for delegation in delegations {
            var leaning = 0.0
            if let score = delegation.score {
                let cast = score + Double(Int.random(in: -noise...noise, using: &rng))
                leaning = cast >= Double(BalanceConfig.plenumVoteThreshold) ? 1 : 0
            }
            withYou += delegation.weight * (delegation.alignment * leaning + (1 - delegation.alignment) * mood)
        }
        let rounded = Int(withYou.rounded())
        return (rounded, NomenklaturaCatalog.totalVotes - rounded)
    }

    func castVotes(on motion: PlenumMotion, board: NomenklaturaBoard, game: Game) -> (withYou: Int, against: Int) {
        var rng = game.rng
        defer { game.rng = rng }
        return count(delegations(on: motion, board: board, game: game), mood: eliteMood(game), using: &rng)
    }

    /// Chance (0–100) the motion carries, from repeated counts on a private
    /// RNG — the game's stream is untouched. For confirmation screens.
    func carryChance(on motion: PlenumMotion, game: Game, samples: Int = 200) -> Int? {
        guard let board = board(in: game), samples > 0 else { return nil }
        let delegations = delegations(on: motion, board: board, game: game)
        let mood = eliteMood(game)
        var rng = SeededRNG(seed: UInt64(max(0, game.turnNumber)) &* 0x9E3779B97F4A7C15 &+ 0x5EED)
        var carried = 0
        for _ in 0..<samples where count(delegations, mood: mood, using: &rng).withYou >= NomenklaturaCatalog.majority {
            carried += 1
        }
        return carried * 100 / samples
    }

    private func motionModifier(for holder: GameCharacter, motion: PlenumMotion, board: NomenklaturaBoard, game: Game) -> Double {
        let key = holder.id.uuidString
        switch motion.kind {
        case .confirmHeir:
            // Support for the heir: your endorsement carries part of each
            // holder's stance toward you, plus their own ties to the heir.
            // score = stance + modifier = 50 + w·(stance − 50) + affinity.
            guard let heirId = motion.targetIds.first,
                  let heir = game.characters.first(where: { $0.id.uuidString == heirId }) else { return 0 }
            let stance = Double(stanceScore(of: holder, board: board, game: game))
            let weight = BalanceConfig.handoverEndorsementWeight
            return (weight - 1) * (stance - 50) + heirAffinity(of: holder, toward: heir, board: board, game: game)
        case .endorseReport:
            return BalanceConfig.plenumReportBonus
        case .thirdTerm:
            // Every delegation is uneasy at breaking the convention; its
            // beneficiaries lose their turnover, and the heir their turn.
            let consolidation = Double(min(100, max(0, game.powerConsolidationScore))) / 100
            var modifier = -BalanceConfig.thirdTermConventionPenalty * (1 - consolidation)
            if let faction = holder.factionId, game.termLimitsLaw?.beneficiaries.contains(faction) == true {
                modifier -= BalanceConfig.thirdTermBeneficiaryPenalty
            }
            if self.holder(of: Self.heirPostId, in: game)?.id == holder.id {
                modifier -= BalanceConfig.thirdTermHeirPenalty
            }
            return modifier
        case .passBlockedPolicy:
            guard let policy = board.blockedPolicies.first(where: { motion.targetIds.contains($0.id) }) else { return 0 }
            return policy.blockerIds.contains(holder.templateId) ? -BalanceConfig.plenumOverrulePenalty : 0
        case .removeFromCommittee, .censure, .noConfidence:
            if motion.targetIds.contains(key) { return -100 }
            if let patron = board.patronOf[key], motion.targetIds.contains(patron) {
                return -BalanceConfig.plenumClientDefensePenalty
            }
            return motion.kind == .removeFromCommittee ? -BalanceConfig.plenumRemovalUnease : 0
        }
    }

    /// A holder's own tie to the heir, independent of you.
    private func heirAffinity(of holder: GameCharacter, toward heir: GameCharacter,
                              board: NomenklaturaBoard, game: Game) -> Double {
        if holder.id == heir.id { return 100 }
        var affinity = 0.0
        let key = holder.id.uuidString
        if board.patronOf[key] == heir.id.uuidString { affinity += BalanceConfig.handoverHeirClientBonus }
        if let faction = holder.factionId, faction == heir.factionId { affinity += BalanceConfig.handoverHeirFactionBonus }
        if let patronId = board.patronOf[key], patronId != Self.playerPatron,
           game.characters.first(where: { $0.id.uuidString == patronId })?.isRival == true {
            affinity -= BalanceConfig.handoverRivalClientPenalty
        }
        if holder.isRival { affinity -= BalanceConfig.handoverRivalPenalty }
        // NPCRelationship grudge runs 0–100, positive = grudge.
        if let relationship = game.npcRelationships.first(where: {
            $0.sourceCharacterId == holder.templateId && $0.targetCharacterId == heir.templateId
        }) {
            affinity -= Double(relationship.grudgeLevel) / 5
        }
        return affinity
    }

    /// Convene a plenum on one of your motions and live with the count.
    /// Returns nil when there is no board (no cast to vote).
    @discardableResult
    func convenePlenum(motion: PlenumMotion, game: Game) -> PlenumResult? {
        guard motion.kind != .noConfidence, motion.kind != .confirmHeir, motion.kind != .thirdTerm,
              var board = ensureBoard(game: game) else { return nil }
        let (withYou, against) = castVotes(on: motion, board: board, game: game)
        let carried = withYou >= NomenklaturaCatalog.majority
        let targets = motion.targetIds.compactMap { id in game.characters.first { $0.id.uuidString == id } }

        var narrative = carried
            ? "The plenum carries your motion (\(motion.title)), \(withYou) to \(against)."
            : "The plenum rejects your motion (\(motion.title)), \(withYou) to \(against). The Central Committee has said no to the General Secretary, and everyone in the hall heard it."

        switch (motion.kind, carried) {
        case (.endorseReport, true):
            // The report buys a mandate, not stats (10.3.2 hook 3): elite mood
            // is a real input to the count; the Committee's members lean your
            // way on your items while the mandate is live.
            game.applyStat("eliteLoyalty", change: BalanceConfig.plenumReportEliteGain)
            game.setIntVariable(PartyActionService.plenumMandateKey, game.turnNumber + BalanceConfig.partyPlenumMandateTurns)
            narrative += " The report is approved without amendment, and the applause runs long."

        case (.passBlockedPolicy, _):
            if let index = board.blockedPolicies.firstIndex(where: { motion.targetIds.contains($0.id) }) {
                let policy = board.blockedPolicies.remove(at: index)
                if carried {
                    enactBlockedPolicy(policy, game: game)
                    for blocker in game.characters where policy.blockerIds.contains(blocker.templateId) {
                        blocker.disposition = max(-100, blocker.disposition - 5)
                    }
                    narrative += " The Standing Committee is overruled by the body that elects it."
                }
            }

        case (.removeFromCommittee, true):
            if let target = targets.first, let committee = game.standingCommittee {
                committee.fullMemberIds.removeAll { $0 == target.templateId }
                committee.candidateMemberIds.removeAll { $0 == target.templateId }
                StandingCommitteeService.shared.updateFactionBalance(committee: committee, game: game)
                target.grudgeLevel = max(-100, target.grudgeLevel + BalanceConfig.plenumRemovalGrudge)
                target.disposition = max(-100, target.disposition - 15)
                game.setIntVariable("elite_resentment",
                                    min(100, game.intVariable("elite_resentment") + BalanceConfig.plenumRemovalResentment))
                narrative += " \(target.name) leaves the Standing Committee. Their office, for now, they keep."
            }

        case (.censure, true):
            if let target = targets.first {
                target.grudgeLevel = max(-100, target.grudgeLevel + BalanceConfig.plenumCensureGrudge)
                target.disposition = max(-100, target.disposition - 10)
                target.fearLevel = min(100, target.fearLevel + BalanceConfig.plenumCensureFear)
                let pipeline = ProsecutionPipelineService.shared
                if pipeline.initiate(kind: .bureauDirective, target: target, in: game) {
                    pipeline.updateStage(for: target.id, stage: .investigation,
                                         evidenceLevel: BalanceConfig.plenumCensureEvidence, in: game)
                }
                narrative += " \(target.name) is censured for conduct unbecoming a member of the Party. The Central Discipline Commission opens a file."
            }

        default:
            break
        }

        if !carried {
            game.applyStat("eliteLoyalty", change: BalanceConfig.plenumDefeatEliteCost)
            game.applyStat("standing", change: BalanceConfig.plenumDefeatStandingCost)
            for target in targets where motion.kind == .removeFromCommittee || motion.kind == .censure {
                target.disposition = max(-100, target.disposition - 10)
            }
        }

        board.lastPlenum = PlenumRecord(turn: game.turnNumber, title: motion.title, withYou: withYou, against: against, carried: carried)
        save(board, in: game)
        recordPlenum(narrative, title: carried ? "Plenum: Motion Carried" : "Plenum: Motion Defeated", game: game)
        return PlenumResult(motion: motion, withYou: withYou, against: against, sustained: carried, narrative: narrative)
    }

    private func enactBlockedPolicy(_ policy: BlockedPolicy, game: Game) {
        var item = CommitteeAgendaItem(
            title: policy.title,
            description: policy.summary,
            category: .policy,
            priority: .important,
            sponsorId: Self.playerPatron,
            turnSubmitted: game.turnNumber,
            effects: policy.effects
        )
        item.relatedLawId = policy.relatedLawId
        item.proposedLawState = policy.proposedLawState
        StandingCommitteeMeetingService.shared.applyItemEffects(item: item, game: game)
        StandingCommitteeService.shared.resolveLawChangeIfNeeded(item: item, passed: true, game: game)
    }

    /// Remember the policies the Standing Committee voted down over your
    /// support, so a plenum can carry them later.
    func recordBlockedPolicies(results: [SCMeetingVoteResult], game: Game) {
        guard var board = board(in: game) else { return }
        var policies = liveBlockedPolicies(board: board, game: game)
        for result in results where !result.passed {
            let item = result.item
            let backedByYou = item.sponsorId == Self.playerPatron
                || result.votesFor.contains { $0.characterId == Self.playerPatron }
            guard backedByYou, !item.effects.isEmpty || item.relatedLawId != nil,
                  !policies.contains(where: { $0.id == item.id }) else { continue }
            policies.append(BlockedPolicy(
                id: item.id,
                title: item.title,
                summary: item.description,
                effects: item.effects,
                relatedLawId: item.relatedLawId,
                proposedLawState: item.proposedLawState,
                blockedTurn: game.turnNumber,
                blockerIds: result.votesAgainst.map(\.characterId).filter { $0 != Self.playerPatron }
            ))
        }
        guard policies != board.blockedPolicies else { return }
        board.blockedPolicies = policies
        save(board, in: game)
    }

    // MARK: No Confidence

    /// The Standing Committee has voted to relieve you; the Central
    /// Committee decides. Removal needs a majority of the whole committee.
    /// Returns nil when there is no board — the caller falls back to the
    /// committee's verdict.
    func resolveNoConfidencePlenum(plotters: [GameCharacter], game: Game) -> PlenumResult? {
        guard var board = ensureBoard(game: game) else { return nil }
        let names = plotters.map(\.name).joined(separator: ", ")
        let motion = PlenumMotion(
            kind: .noConfidence, targetIds: plotters.map(\.id.uuidString),
            title: "Relieve the General Secretary of their duties",
            detail: "Moved in the Standing Committee by \(names.isEmpty ? "a hostile majority" : names)."
        )
        let (withYou, against) = castVotes(on: motion, board: board, game: game)
        let removed = against >= NomenklaturaCatalog.majority

        let narrative: String
        if removed {
            narrative = "The Central Committee votes \(against) to \(withYou) to relieve you of your duties \"for reasons of health.\" The Standing Committee moved; the plenum agreed."
        } else {
            board.exposedPlotters = plotters.map(\.id.uuidString)
            board.exposedTurn = game.turnNumber
            narrative = "The Central Committee rejects the Standing Committee's motion, \(withYou) to \(against). The plotters — \(names) — stand exposed as an anti-party group. For a day or two, the hall will let you do anything you like with them."
        }
        board.lastPlenum = PlenumRecord(turn: game.turnNumber, title: motion.title, withYou: withYou, against: against, carried: !removed)
        save(board, in: game)
        recordPlenum(narrative, title: removed ? "Plenum: The General Secretary Is Relieved" : "Plenum: Anti-Party Group Exposed", game: game)
        return PlenumResult(motion: motion, withYou: withYou, against: against, sustained: !removed, narrative: narrative)
    }

    /// Plotters exposed by a plenum that sustained you, while the window is open.
    func exposedPlotters(game: Game) -> [GameCharacter] {
        guard let board = board(in: game), let turn = board.exposedTurn,
              game.turnNumber - turn <= BalanceConfig.plenumSweepWindowTurns else { return [] }
        return board.exposedPlotters.compactMap { id in
            game.characters.first { $0.id.uuidString == id && $0.isAlive && $0.isActive }
        }
    }

    /// The one-time sweep: the exposed plotters lose their Standing
    /// Committee seats and their posts, at a small elite cost — the
    /// Central Committee has already condemned them.
    @discardableResult
    func sweepAntiPartyGroup(game: Game) -> String? {
        let plotters = exposedPlotters(game: game)
        guard var board = board(in: game), !plotters.isEmpty else { return nil }
        let committee = game.standingCommittee
        for plotter in plotters {
            committee?.fullMemberIds.removeAll { $0 == plotter.templateId }
            committee?.candidateMemberIds.removeAll { $0 == plotter.templateId }
            vacatePost(heldBy: plotter, board: &board, game: game)
            plotter.markRemovedFromPosition(reason: .retired, turn: game.turnNumber)
            plotter.title = "Expelled from the Central Committee"
            plotter.statusDetails = "Removed with the anti-party group exposed at the plenum."
            plotter.grudgeLevel = max(-100, plotter.grudgeLevel - 30)
        }
        if let committee { StandingCommitteeService.shared.updateFactionBalance(committee: committee, game: game) }
        game.applyStat("eliteLoyalty", change: BalanceConfig.plenumSweepEliteCost)
        board.exposedPlotters = []
        board.exposedTurn = nil
        save(board, in: game)
        syncRegionGovernors(game: game, board: board)

        let message = "The anti-party group — \(plotters.map(\.name).joined(separator: ", ")) — is removed from the Standing Committee and from every post they held. The Central Committee votes the expulsions without debate."
        recordPlenum(message, title: "The Anti-Party Group Is Swept Away", game: game)
        return message
    }

    /// Spare the exposed plotters: they keep their seats, and know you know.
    func spareAntiPartyGroup(game: Game) {
        let plotters = exposedPlotters(game: game)
        guard var board = board(in: game) else { return }
        for plotter in plotters {
            plotter.fearLevel = min(100, plotter.fearLevel + 15)
        }
        board.exposedPlotters = []
        board.exposedTurn = nil
        save(board, in: game)
    }

    func recordPlenum(_ message: String, title: String, game: Game) {
        logEvent(message, game: game, kind: "plenum", importance: 8)
        JournalService.shared.addEntry(
            to: game,
            category: .committeeActivity,
            title: title,
            content: message,
            importance: 8,
            showToast: true
        )
    }
}
