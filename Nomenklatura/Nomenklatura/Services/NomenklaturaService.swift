//
//  NomenklaturaService.swift
//  Nomenklatura
//
//  The appointments board: who holds each named post, whom they owe, and
//  how the Central Committee would vote. Phase 1 of
//  docs/plans/NOMENKLATURA_BOARD_DESIGN.md — the board, the moves, and a
//  projected vote count. No new ways to lose yet.
//
//  The board is the source of truth for posts. Holders have their
//  positionIndex / positionTrack / title mirrored from the post, so every
//  existing reader of those fields keeps working. Characters removed by any
//  other system (purges, deaths, demotions) are caught by a per-turn
//  reconcile rather than by hooks in each of the many removal paths.
//
//  Deliberately schema-free: JSON in game.variables["nomenklatura_board"]
//  (the Conspiracy / RivalMove pattern). No RNG is consumed.
//

import Foundation

// MARK: - Storage

struct PostAssignment: Codable, Equatable {
    var holderId: String?          // GameCharacter.id.uuidString
    var appointedTurn: Int
    var appointedBy: String?       // "player" | patron character uuid | "bootstrap"
    var alignment: Double          // 0...1 — share of the delegation that follows the holder
    var vacantSince: Int?
}

struct NomenklaturaBoard: Codable, Equatable {
    var version: Int = 1
    var assignments: [String: PostAssignment] = [:]
    /// Client character uuid → patron ("player" or a character uuid).
    var patronOf: [String: String] = [:]
}

// MARK: - Query Types

enum PostOccupancy {
    case held(GameCharacter)
    case suspended(GameCharacter)   // detained / under investigation / disappeared
    case vacant
}

enum CCStance: String {
    case withYou
    case undecided
    case against

    var displayName: String {
        switch self {
        case .withYou: return "WITH YOU"
        case .undecided: return "UNDECIDED"
        case .against: return "AGAINST"
        }
    }
}

enum CCBand: String {
    case secure, working, contested, lost

    static func band(forVotesWithYou votes: Int) -> CCBand {
        switch votes {
        case 90...: return .secure
        case NomenklaturaCatalog.majority...: return .working
        case 60...: return .contested
        default: return .lost
        }
    }

    var displayName: String {
        switch self {
        case .secure: return "SECURE"
        case .working: return "WORKING MAJORITY"
        case .contested: return "CONTESTED"
        case .lost: return "LOST"
        }
    }
}

struct CCProjection: Equatable {
    let withYou: Int
    let undecided: Int
    let against: Int

    var band: CCBand { CCBand.band(forVotesWithYou: withYou) }
    var hasMajority: Bool { withYou >= NomenklaturaCatalog.majority }
}

/// Fractional votes one post contributes to each side.
struct PostVoteShare {
    var withYou: Double = 0
    var undecided: Double = 0
    var against: Double = 0
}

struct AppointmentCandidate: Identifiable {
    enum Kind: String {
        case promotedFromBelow
        case loyalist
        case cooption
        case noBase
        case other

        var displayName: String {
            switch self {
            case .promotedFromBelow: return "PROMOTE FROM BELOW"
            case .loyalist: return "YOUR LOYALIST"
            case .cooption: return "CO-OPT A RIVAL BLOC"
            case .noBase: return "A CADRE WITH NO BASE"
            case .other: return "ALSO CONSIDERED"
            }
        }

        var explanation: String {
            switch self {
            case .promotedFromBelow: return "The next in line. The apparatus expects this."
            case .loyalist: return "Owes you already, and will owe you more."
            case .cooption: return "Buys a hostile bloc a stake — but they keep their own patron."
            case .noBase: return "Cannot turn on you: no one else would have them. Cannot do much, either."
            case .other: return ""
            }
        }
    }

    let character: GameCharacter
    let kind: Kind
    let stanceAfter: Int
    let currentPostId: String?
    let deltaNow: Int
    let deltaAfterCongress: Int

    var id: UUID { character.id }
}

struct NomenklaturaMoveResult {
    let success: Bool
    let message: String
}

// MARK: - Service

@MainActor
final class NomenklaturaService {
    static let shared = NomenklaturaService()
    private init() {}

    static let storageKey = "nomenklatura_board"
    static let playerPatron = "player"
    static let bootstrapAppointer = "bootstrap"

    private static let removalStatuses: Set<CharacterStatus> = [.dead, .executed, .imprisoned, .exiled, .retired]
    private static let suspendedStatuses: Set<CharacterStatus> = [.detained, .underInvestigation, .disappeared]

    // Decode cache — the board is read from view bodies and per bureau action.
    private var cachedRaw: String?
    private var cachedBoard: NomenklaturaBoard?

    // MARK: - Persistence

    func board(in game: Game) -> NomenklaturaBoard? {
        guard let raw = game.variables[Self.storageKey] else { return nil }
        if raw == cachedRaw, let cachedBoard { return cachedBoard }
        guard let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(NomenklaturaBoard.self, from: data) else { return nil }
        cachedRaw = raw
        cachedBoard = decoded
        return decoded
    }

    func save(_ board: NomenklaturaBoard, in game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys   // stable bytes → stable saves
        guard let data = try? encoder.encode(board),
              let raw = String(data: data, encoding: .utf8) else { return }
        game.variables[Self.storageKey] = raw
        cachedRaw = raw
        cachedBoard = board
    }

    /// The board, seating one lazily for saves that predate it. Never call
    /// from a view body — seating mutates the game.
    @discardableResult
    func ensureBoard(game: Game) -> NomenklaturaBoard? {
        if let existing = board(in: game) { return existing }
        guard !game.characters.isEmpty else { return nil }
        return bootstrap(game: game)
    }

    // MARK: - Bootstrap

    /// Seats the cast into the catalog. New games get the designed opening
    /// (three regional committees vacant); older saves and unknown
    /// characters fall back to track-based seating.
    @discardableResult
    func bootstrap(game: Game) -> NomenklaturaBoard {
        var board = NomenklaturaBoard()
        for post in NomenklaturaCatalog.posts {
            board.assignments[post.id] = PostAssignment(
                holderId: nil, appointedTurn: game.turnNumber, appointedBy: nil,
                alignment: 0, vacantSince: game.turnNumber
            )
        }

        // Stable order: SwiftData relationship arrays carry no order guarantee.
        let seatable = game.characters
            .filter { isSeatable($0) }
            .sorted { ($0.templateId, $0.id.uuidString) < ($1.templateId, $1.id.uuidString) }
        var seated = Set<UUID>()

        // 1. Designed seating.
        for character in seatable {
            guard let postId = NomenklaturaCatalog.openingSeating[character.templateId],
                  board.assignments[postId]?.holderId == nil else { continue }
            seatAtBootstrap(character, postId: postId, board: &board, game: game)
            seated.insert(character.id)
        }

        // 2. Track-based fallback for everyone else who holds a rank.
        let unseated = seatable
            .filter { !seated.contains($0.id) && ($0.positionIndex ?? 0) >= 2 }
            .sorted {
                let a = ($0.positionIndex ?? 0, $0.personalityCompetent)
                let b = ($1.positionIndex ?? 0, $1.personalityCompetent)
                return a != b ? a > b : $0.templateId < $1.templateId
            }
        for character in unseated {
            if let postId = fallbackPost(for: character, board: board) {
                seatAtBootstrap(character, postId: postId, board: &board, game: game)
                seated.insert(character.id)
            }
        }

        // 3. Patronage: explicit history first, then the Predecessor's faction.
        let byTemplate = Dictionary(game.characters.map { ($0.templateId, $0) }, uniquingKeysWith: { first, _ in first })
        let predecessor = byTemplate[NomenklaturaCatalog.predecessorTemplateId]
        for character in game.characters where character.isAlive {
            let key = character.id.uuidString
            if let patronTemplate = NomenklaturaCatalog.openingPatrons[character.templateId],
               let patron = byTemplate[patronTemplate], patron.isAlive, patron.id != character.id {
                board.patronOf[key] = patron.id.uuidString
            } else if let predecessor, predecessor.isAlive, predecessor.id != character.id,
                      character.factionId != nil, character.factionId == predecessor.factionId {
                board.patronOf[key] = predecessor.id.uuidString
            }
        }

        // The player chairs the committee; the old NPC chair pointer (the
        // former General Secretary) must not steer patronage any longer.
        game.standingCommittee?.chairId = nil

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)
        return board
    }

    private func seatAtBootstrap(_ character: GameCharacter, postId: String, board: inout NomenklaturaBoard, game: Game) {
        guard let post = NomenklaturaCatalog.post(postId) else { return }
        board.assignments[postId] = PostAssignment(
            holderId: character.id.uuidString,
            appointedTurn: game.turnNumber - seededTenure(for: character),
            appointedBy: Self.bootstrapAppointer,
            alignment: BalanceConfig.ccBootstrapAlignment,
            vacantSince: nil
        )
        mirror(post: post, onto: character, game: game)
    }

    /// 5–12 turns already in post, deterministic per character (no RNG draw,
    /// no per-process hashing).
    private func seededTenure(for character: GameCharacter) -> Int {
        let sum = character.templateId.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return 5 + sum % 8
    }

    private func fallbackPost(for character: GameCharacter, board: NomenklaturaBoard) -> String? {
        let rank = character.positionIndex ?? 0
        let open = NomenklaturaCatalog.posts.filter {
            board.assignments[$0.id]?.holderId == nil && $0.rank <= rank + 1 && !$0.isHonorary
        }
        let ranked = open.sorted { ($0.rank, $0.ccVotes) > ($1.rank, $1.ccVotes) }
        let sameTrack = ranked.filter { $0.track == character.positionTrack }
        return (sameTrack.first(where: { !$0.isSidelining }) ?? sameTrack.first)?.id
    }

    // MARK: - Queries

    func occupancy(of postId: String, board: NomenklaturaBoard, game: Game) -> PostOccupancy {
        guard let post = NomenklaturaCatalog.post(postId),
              let holderId = board.assignments[postId]?.holderId,
              let character = game.characters.first(where: { $0.id.uuidString == holderId }) else {
            return .vacant
        }
        let status = character.currentStatus
        if !character.isAlive || Self.removalStatuses.contains(status) { return .vacant }
        // Moved by another system (demotion, dismissal, trial sentence).
        if character.positionIndex != post.rank { return .vacant }
        if Self.suspendedStatuses.contains(status) { return .suspended(character) }
        return .held(character)
    }

    /// The present holder of a post, or nil if vacant or suspended.
    func holder(of postId: String, in game: Game) -> GameCharacter? {
        guard let board = board(in: game),
              case .held(let character) = occupancy(of: postId, board: board, game: game) else { return nil }
        return character
    }

    /// The Leadership post holder for a bureau track (the bureau chief).
    func leadershipHolder(forTrack track: String, in game: Game) -> GameCharacter? {
        guard let post = NomenklaturaCatalog.posts.first(where: { $0.group == .leadership && $0.track == track }) else {
            return nil
        }
        return holder(of: post.id, in: game)
    }

    /// The post a character holds (or holds while suspended).
    func postId(heldBy character: GameCharacter, board: NomenklaturaBoard, game: Game) -> String? {
        let key = character.id.uuidString
        for post in NomenklaturaCatalog.posts where board.assignments[post.id]?.holderId == key {
            switch occupancy(of: post.id, board: board, game: game) {
            case .held, .suspended: return post.id
            case .vacant: return nil
            }
        }
        return nil
    }

    func post(heldBy character: GameCharacter, in game: Game) -> PostDefinition? {
        guard let board = board(in: game),
              let postId = postId(heldBy: character, board: board, game: game) else { return nil }
        return NomenklaturaCatalog.post(postId)
    }

    /// Whom a character owes: "player", a character, or nil (their own faction).
    func patronId(of character: GameCharacter, board: NomenklaturaBoard) -> String? {
        board.patronOf[character.id.uuidString]
    }

    func patronName(of character: GameCharacter, in game: Game) -> String {
        guard let board = board(in: game), let patronId = patronId(of: character, board: board) else {
            return "No patron"
        }
        if patronId == Self.playerPatron { return "You" }
        return game.characters.first { $0.id.uuidString == patronId }?.name ?? "A fallen patron"
    }

    /// Central Committee votes carried by posts whose holders are this
    /// character's clients — the size of their tail.
    func tailVotes(of character: GameCharacter, board: NomenklaturaBoard, game: Game) -> Int {
        let key = character.id.uuidString
        var total = 0
        for post in NomenklaturaCatalog.posts where post.ccVotes > 0 {
            if case .held(let holder) = occupancy(of: post.id, board: board, game: game),
               board.patronOf[holder.id.uuidString] == key {
                total += post.ccVotes
            }
        }
        return total
    }

    func vacantPosts(in game: Game, includeSidelining: Bool = false) -> [PostDefinition] {
        guard let board = board(in: game) else { return [] }
        return NomenklaturaCatalog.posts.filter { post in
            guard includeSidelining || !post.isSidelining else { return false }
            if case .vacant = occupancy(of: post.id, board: board, game: game) { return true }
            return false
        }
    }

    // MARK: - Stance and Vote Projection

    /// How strongly a holder would back you in a Central Committee vote on
    /// your leadership. ≥55 delivers their delegation to you, ≤45 against.
    func stanceScore(
        of character: GameCharacter,
        board: NomenklaturaBoard,
        game: Game,
        dispositionDelta: Int = 0,
        gratitudeDelta: Int = 0,
        patronOverride: String? = nil
    ) -> Int {
        var score = 50.0 + BalanceConfig.ccOfficeBaseline
        score += Double(clamp(character.disposition + dispositionDelta, -100, 100) - 50) / 2
        score += Double(clamp(character.gratitudeLevel + gratitudeDelta, 0, 100)) / 2
        score += Double(character.fearLevel) / 4
        score -= Double(max(0, -character.grudgeLevel)) / 3

        if let patronId = patronOverride ?? board.patronOf[character.id.uuidString] {
            if patronId == Self.playerPatron {
                score += BalanceConfig.ccPlayerClientBonus
            } else if let patron = game.characters.first(where: { $0.id.uuidString == patronId }),
                      patron.isAlive, patron.id != character.id {
                score += Double(patron.disposition - 50) / 3
                if patron.isRival { score -= BalanceConfig.ccRivalClientPenalty }
            }
        }
        if let faction = character.factionId, faction == game.playerFactionId {
            score += BalanceConfig.ccSameFactionBonus
        }
        score += Double(character.personalityLoyal - 50) / 5
        if character.personalityAmbitious > 70 && (character.positionIndex ?? 0) >= 6 {
            score -= BalanceConfig.ccContenderPenalty
        }
        if character.isRival { score -= BalanceConfig.ccRivalPenalty }
        return clamp(Int(score.rounded()), 0, 100)
    }

    func stance(forScore score: Int) -> CCStance {
        if score >= BalanceConfig.ccWithYouThreshold { return .withYou }
        if score <= BalanceConfig.ccAgainstThreshold { return .against }
        return .undecided
    }

    /// One post's contribution: the aligned share follows the holder, the
    /// rest follows the elite's general mood (eliteLoyalty). Leaderless
    /// delegations follow mood alone.
    func voteShare(for post: PostDefinition, board: NomenklaturaBoard, game: Game) -> PostVoteShare {
        let weight = Double(post.ccVotes)
        guard weight > 0 else { return PostVoteShare() }
        let mood = eliteMood(game)
        guard case .held(let holder) = occupancy(of: post.id, board: board, game: game) else {
            return share(weight: weight, alignment: 0, mood: mood, stance: .undecided)
        }
        let alignment = board.assignments[post.id]?.alignment ?? 0
        return share(weight: weight, alignment: alignment, mood: mood,
                     stance: stance(forScore: stanceScore(of: holder, board: board, game: game)))
    }

    /// Delegates who follow no one lean with the elite's mood, but only a
    /// confident mood commits them: with = m², against = (1−m)², the rest
    /// undecided. At a neutral 0.5 mood half the floor is up for grabs.
    private func share(weight: Double, alignment: Double, mood: Double, stance: CCStance) -> PostVoteShare {
        let floor = weight * (1 - alignment)
        var result = PostVoteShare(
            withYou: floor * mood * mood,
            undecided: floor * 2 * mood * (1 - mood),
            against: floor * (1 - mood) * (1 - mood)
        )
        switch stance {
        case .withYou: result.withYou += weight * alignment
        case .undecided: result.undecided += weight * alignment
        case .against: result.against += weight * alignment
        }
        return result
    }

    func projection(game: Game) -> CCProjection? {
        guard let board = board(in: game) else { return nil }
        return projection(board: board, game: game)
    }

    func projection(board: NomenklaturaBoard, game: Game) -> CCProjection {
        var total = PostVoteShare()
        for post in NomenklaturaCatalog.posts where post.ccVotes > 0 {
            let share = voteShare(for: post, board: board, game: game)
            total.withYou += share.withYou
            total.undecided += share.undecided
            total.against += share.against
        }
        let withYou = Int(total.withYou.rounded())
        let against = Int(total.against.rounded())
        return CCProjection(
            withYou: withYou,
            undecided: max(0, NomenklaturaCatalog.totalVotes - withYou - against),
            against: against
        )
    }

    // MARK: - Candidates

    func candidates(for postId: String, game: Game) -> [AppointmentCandidate] {
        guard let board = board(in: game), let post = NomenklaturaCatalog.post(postId) else { return [] }

        let pool = game.characters
            .filter { character in
                guard character.isActive, character.isAlive, character.currentRole != .leader else { return false }
                guard let currentId = self.postId(heldBy: character, board: board, game: game) else { return true }
                guard currentId != postId, let current = NomenklaturaCatalog.post(currentId) else { return false }
                // Sidelined officials stay sidelined; demotions go through Rotate.
                return !current.isHonorary && current.rank <= post.rank
            }
            .sorted { $0.templateId < $1.templateId }

        var chosen: [(GameCharacter, AppointmentCandidate.Kind)] = []
        func take(_ character: GameCharacter?, _ kind: AppointmentCandidate.Kind) {
            guard let character, !chosen.contains(where: { $0.0.id == character.id }) else { return }
            chosen.append((character, kind))
        }
        func remaining() -> [GameCharacter] { pool.filter { c in !chosen.contains { $0.0.id == c.id } } }

        // 1. The next in line: highest-ranked below the post, same track first.
        let below = remaining().filter { ($0.positionIndex ?? 0) < post.rank }
        let fromBelow = below.filter { $0.positionTrack == post.track }.max(by: rankOrder)
            ?? below.max(by: rankOrder)
        take(fromBelow, .promotedFromBelow)

        // 2. Whoever backs you most.
        take(remaining().max { stanceScore(of: $0, board: board, game: game) < stanceScore(of: $1, board: board, game: game) }, .loyalist)

        // 3. The senior figure from the bloc least friendly to you.
        let coldestFaction = game.factions
            .filter { $0.factionId != game.playerFactionId }
            .min { ($0.playerStanding, $0.factionId) < ($1.playerStanding, $1.factionId) }?
            .factionId
        take(remaining().filter { $0.factionId == coldestFaction }.max(by: rankOrder), .cooption)

        // 4. A cadre with no patron and no tail: the lowest-ranked, most pliant.
        let baseless = remaining().filter { candidate in
            tailVotes(of: candidate, board: board, game: game) == 0 && board.patronOf[candidate.id.uuidString] == nil
        }
        take(baseless.min { ($0.positionIndex ?? 0, -$0.personalityLoyal) < ($1.positionIndex ?? 0, -$1.personalityLoyal) }, .noBase)

        // Fill to four by stance.
        for character in remaining()
            .sorted(by: { stanceScore(of: $0, board: board, game: game) > stanceScore(of: $1, board: board, game: game) })
            .prefix(max(0, 4 - chosen.count)) {
            take(character, .other)
        }

        return chosen.map { character, kind in
            let after = stanceScore(
                of: character, board: board, game: game,
                dispositionDelta: BalanceConfig.boardAppointmentDispositionGain,
                gratitudeDelta: BalanceConfig.boardAppointmentGratitudeGain,
                patronOverride: Self.playerPatron
            )
            let leaving = self.postId(heldBy: character, board: board, game: game)
            return AppointmentCandidate(
                character: character,
                kind: kind,
                stanceAfter: after,
                currentPostId: leaving,
                deltaNow: appointmentDelta(post: post, stanceAfter: after, alignment: BalanceConfig.ccNewAppointeeAlignment,
                                           leavingPostId: leaving, board: board, game: game),
                deltaAfterCongress: appointmentDelta(post: post, stanceAfter: after, alignment: 0.8,
                                                     leavingPostId: leaving, board: board, game: game)
            )
        }
    }

    private func rankOrder(_ a: GameCharacter, _ b: GameCharacter) -> Bool {
        ((a.positionIndex ?? 0), a.personalityCompetent, b.templateId) < ((b.positionIndex ?? 0), b.personalityCompetent, a.templateId)
    }

    /// Change in votes-with-you from filling `post` with a holder of the
    /// given post-appointment stance, net of any post they leave empty.
    private func appointmentDelta(post: PostDefinition, stanceAfter: Int, alignment: Double,
                                  leavingPostId: String?, board: NomenklaturaBoard, game: Game) -> Int {
        let mood = eliteMood(game)
        let weight = Double(post.ccVotes)
        let before = voteShare(for: post, board: board, game: game).withYou
        let after = share(weight: weight, alignment: alignment, mood: mood, stance: stance(forScore: stanceAfter)).withYou
        var delta = after - before
        if let leavingPostId, let leaving = NomenklaturaCatalog.post(leavingPostId), leaving.ccVotes > 0 {
            let leaderless = share(weight: Double(leaving.ccVotes), alignment: 0, mood: mood, stance: .undecided).withYou
            delta -= voteShare(for: leaving, board: board, game: game).withYou - leaderless
        }
        return Int(delta.rounded())
    }

    // MARK: - Moves

    func apCost(forAppointingTo post: PostDefinition) -> Int {
        post.isSenior ? BalanceConfig.boardSeniorAppointmentAPCost : BalanceConfig.boardMoveAPCost
    }

    /// Appoint a candidate to a vacant (or suspended) post.
    @discardableResult
    func appoint(_ character: GameCharacter, to postId: String, game: Game) -> NomenklaturaMoveResult {
        guard var board = ensureBoard(game: game), let post = NomenklaturaCatalog.post(postId) else {
            return NomenklaturaMoveResult(success: false, message: "The board is not in session.")
        }
        guard !post.isSidelining else {
            return NomenklaturaMoveResult(success: false, message: "Honorary posts and embassies are filled by sidelining, not appointment.")
        }
        let seat = self.occupancy(of: postId, board: board, game: game)
        if case .held = seat {
            return NomenklaturaMoveResult(success: false, message: "\(post.title) is occupied.")
        }
        guard character.isActive else {
            return NomenklaturaMoveResult(success: false, message: "\(character.name) is not available for appointment.")
        }
        let cost = apCost(forAppointingTo: post)
        guard game.actionPoints >= cost else {
            return NomenklaturaMoveResult(success: false, message: "Requires \(cost) action point\(cost == 1 ? "" : "s").")
        }

        game.actionPoints -= cost
        if post.isSenior {
            _ = game.applyCommitteeBypassCost(actionTitle: "Appointment of the \(post.title)")
        }

        // A suspended holder loses the post for good.
        if case .suspended(let displaced) = seat {
            displaced.previousPositionIndex = post.rank
            displaced.positionIndex = nil
            displaced.positionTrack = nil
        }
        vacatePost(heldBy: character, board: &board, game: game)

        board.assignments[postId] = PostAssignment(
            holderId: character.id.uuidString,
            appointedTurn: game.turnNumber,
            appointedBy: Self.playerPatron,
            alignment: BalanceConfig.ccNewAppointeeAlignment,
            vacantSince: nil
        )
        board.patronOf[character.id.uuidString] = Self.playerPatron
        mirror(post: post, onto: character, game: game)
        character.disposition = min(100, character.disposition + BalanceConfig.boardAppointmentDispositionGain)
        character.gratitudeLevel = min(100, character.gratitudeLevel + BalanceConfig.boardAppointmentGratitudeGain)

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)
        PositionHistoryService.shared.recordNPCPromotion(
            game: game, character: character, toPositionIndex: post.rank, positionTitle: post.title
        )

        let message = "\(character.name) is appointed \(post.title). The appointment is entered in the nomenklatura register under your name."
        record(message, title: "Appointment: \(post.title)", character: character, game: game, kind: "appointment_made")
        return NomenklaturaMoveResult(success: true, message: message)
    }

    /// Move a holder from their post to another vacant, vote-bearing post.
    @discardableResult
    func rotate(_ character: GameCharacter, to postId: String, game: Game) -> NomenklaturaMoveResult {
        guard var board = ensureBoard(game: game),
              let target = NomenklaturaCatalog.post(postId),
              let currentId = self.postId(heldBy: character, board: board, game: game),
              let current = NomenklaturaCatalog.post(currentId) else {
            return NomenklaturaMoveResult(success: false, message: "Only a serving official can be rotated.")
        }
        guard !target.isSidelining, !current.isHonorary else {
            return NomenklaturaMoveResult(success: false, message: "Rotation moves officials between working posts.")
        }
        guard case .vacant = occupancy(of: postId, board: board, game: game) else {
            return NomenklaturaMoveResult(success: false, message: "\(target.title) is not vacant.")
        }
        guard character.isActive else {
            return NomenklaturaMoveResult(success: false, message: "\(character.name) cannot be moved while suspended.")
        }
        guard game.actionPoints >= BalanceConfig.boardMoveAPCost else {
            return NomenklaturaMoveResult(success: false, message: "Requires \(BalanceConfig.boardMoveAPCost) action point.")
        }

        game.actionPoints -= BalanceConfig.boardMoveAPCost
        vacatePost(heldBy: character, board: &board, game: game)
        board.assignments[postId] = PostAssignment(
            holderId: character.id.uuidString,
            appointedTurn: game.turnNumber,
            appointedBy: Self.playerPatron,
            alignment: BalanceConfig.ccNewAppointeeAlignment,
            vacantSince: nil
        )
        mirror(post: target, onto: character, game: game)
        character.gratitudeLevel = min(100, character.gratitudeLevel + BalanceConfig.boardRotationGratitudeGain)

        let demotion = target.ccVotes < current.ccVotes || target.rank < current.rank
        if demotion {
            character.grudgeLevel = max(-100, character.grudgeLevel + BalanceConfig.boardDemotionGrudge)
            character.disposition = max(-100, character.disposition + BalanceConfig.boardDemotionDispositionHit)
        }

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)

        let message = demotion
            ? "\(character.name) is transferred from \(current.title) to \(target.title). It is a step down, and everyone knows it."
            : "\(character.name) is transferred from \(current.title) to \(target.title). The old machine is left behind."
        record(message, title: "Rotation: \(character.name)", character: character, game: game, kind: "appointment")
        return NomenklaturaMoveResult(success: true, message: message)
    }

    /// Send a holder to a vacant honorary post or embassy — out of the way
    /// without a purge.
    @discardableResult
    func kickUpstairs(_ character: GameCharacter, to postId: String, game: Game) -> NomenklaturaMoveResult {
        guard var board = ensureBoard(game: game),
              let target = NomenklaturaCatalog.post(postId),
              let currentId = self.postId(heldBy: character, board: board, game: game),
              let current = NomenklaturaCatalog.post(currentId) else {
            return NomenklaturaMoveResult(success: false, message: "Only a serving official can be sidelined.")
        }
        guard target.isSidelining, !current.isSidelining else {
            return NomenklaturaMoveResult(success: false, message: "Choose an honorary post or an embassy.")
        }
        guard case .vacant = occupancy(of: postId, board: board, game: game) else {
            return NomenklaturaMoveResult(success: false, message: "\(target.title) is not vacant.")
        }
        guard character.isActive else {
            return NomenklaturaMoveResult(success: false, message: "\(character.name) cannot be moved while suspended.")
        }
        guard game.actionPoints >= BalanceConfig.boardMoveAPCost else {
            return NomenklaturaMoveResult(success: false, message: "Requires \(BalanceConfig.boardMoveAPCost) action point.")
        }

        game.actionPoints -= BalanceConfig.boardMoveAPCost
        game.applyStat("network", change: BalanceConfig.boardSidelineNetworkCost)
        seatSidelined(character, in: target, board: &board, game: game)
        character.grudgeLevel = max(-100, character.grudgeLevel
            + (target.isHonorary ? BalanceConfig.boardHonoraryGrudge : BalanceConfig.boardEmbassyGrudge))

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)

        let message = target.isHonorary
            ? "\(character.name) leaves \(current.title) for \(target.title). The title is grander. The telephone no longer rings."
            : "\(character.name) leaves \(current.title) to become \(target.title). The capital will be quieter without them."
        record(message, title: "Sidelined: \(character.name)", character: character, game: game, kind: "sidelined")
        return NomenklaturaMoveResult(success: true, message: message)
    }

    /// Relieve a holder of their post. They join the cadre reserve — and
    /// remember it.
    @discardableResult
    func dismiss(_ character: GameCharacter, game: Game) -> NomenklaturaMoveResult {
        guard var board = ensureBoard(game: game),
              let currentId = self.postId(heldBy: character, board: board, game: game),
              let current = NomenklaturaCatalog.post(currentId) else {
            return NomenklaturaMoveResult(success: false, message: "Only a serving official can be dismissed.")
        }
        guard !current.isHonorary, character.currentRole != .leader else {
            return NomenklaturaMoveResult(success: false, message: "Honorary office is not dismissed; it simply fades.")
        }
        guard game.actionPoints >= BalanceConfig.boardMoveAPCost else {
            return NomenklaturaMoveResult(success: false, message: "Requires \(BalanceConfig.boardMoveAPCost) action point.")
        }

        game.actionPoints -= BalanceConfig.boardMoveAPCost
        vacatePost(heldBy: character, board: &board, game: game)
        character.previousPositionIndex = current.rank
        character.positionIndex = nil
        character.positionTrack = nil
        character.title = "Relieved of Duties"
        character.grudgeLevel = max(-100, character.grudgeLevel + BalanceConfig.boardDismissalGrudge)
        character.disposition = max(-100, character.disposition + BalanceConfig.boardDismissalDispositionHit)
        if current.rank >= 5 {
            game.setIntVariable("elite_resentment",
                                min(100, game.intVariable("elite_resentment") + BalanceConfig.boardSeniorDismissalResentment))
        }

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)

        let message = "\(character.name) is relieved of the post of \(current.title). The decree gives no reason. None is needed."
        record(message, title: "Dismissal: \(character.name)", character: character, game: game, kind: "dismissal")
        return NomenklaturaMoveResult(success: true, message: message)
    }

    // MARK: - Hooks for Existing Systems

    /// Bureau promotion actions (Party cadre approval, Military
    /// recommendations): move the character one step up into a vacant,
    /// vote-bearing post — same track first. Returns nil when no post is
    /// open; the action's other effects still apply.
    @discardableResult
    func promote(_ character: GameCharacter, game: Game) -> PostDefinition? {
        guard var board = ensureBoard(game: game), character.isActive else { return nil }
        let rank = character.positionIndex ?? 0
        let open = NomenklaturaCatalog.posts.filter { post in
            guard !post.isSidelining, post.rank > rank, post.rank <= max(rank + 2, 3) else { return false }
            if case .vacant = occupancy(of: post.id, board: board, game: game) { return true }
            return false
        }
        let ordered = open.sorted { ($0.rank, -$0.ccVotes, $0.id) < ($1.rank, -$1.ccVotes, $1.id) }
        guard let target = ordered.first(where: { $0.track == character.positionTrack }) ?? ordered.first else { return nil }

        vacatePost(heldBy: character, board: &board, game: game)
        board.assignments[target.id] = PostAssignment(
            holderId: character.id.uuidString,
            appointedTurn: game.turnNumber,
            appointedBy: Self.playerPatron,
            alignment: BalanceConfig.ccNewAppointeeAlignment,
            vacantSince: nil
        )
        board.patronOf[character.id.uuidString] = Self.playerPatron
        mirror(post: target, onto: character, game: game)
        save(board, in: game)
        syncRegionGovernors(game: game, board: board)
        return target
    }

    /// Co-opt "Promote Sideways": a prestigious post with no power. Prefers
    /// an honorary seat, then an embassy. Returns nil when none is open.
    @discardableResult
    func elevateCeremonially(_ character: GameCharacter, game: Game) -> PostDefinition? {
        guard var board = ensureBoard(game: game) else { return nil }
        let open = NomenklaturaCatalog.posts.filter { post in
            guard post.isSidelining else { return false }
            if case .vacant = occupancy(of: post.id, board: board, game: game) { return true }
            return false
        }
        guard let target = open.first(where: { $0.isHonorary }) ?? open.first else { return nil }
        seatSidelined(character, in: target, board: &board, game: game)
        save(board, in: game)
        syncRegionGovernors(game: game, board: board)
        return target
    }

    /// The turn-1 hook: point the new General Secretary at the vacancies
    /// they inherited (Dossier → BOARD).
    func announceOpeningVacancies(game: Game) {
        let vacancies = vacantPosts(in: game)
        guard !vacancies.isEmpty else { return }
        let votes = vacancies.reduce(0) { $0 + $1.ccVotes }
        let names = vacancies.map(\.title).joined(separator: "; ")
        JournalService.shared.addEntry(
            to: game,
            category: .plotDevelopment,
            title: "\(vacancies.count) Posts Await Your Signature",
            content: "The Organization Department reports \(vacancies.count) vacant posts: \(names). Together they carry \(votes) Central Committee votes that follow no one. You inherited your predecessor's Central Committee; whoever you appoint will owe the post to you. The nomenklatura register is in your Dossier, under BOARD.",
            importance: 7,
            showToast: true
        )
    }

    // MARK: - Turn Processing

    /// Reconcile the board with everything the rest of the turn did:
    /// vacate posts of the dead, purged and demoted; keep holders' fields
    /// mirrored; grow holders' grip on their delegations; sync governors.
    func processTurn(game: Game) {
        guard var board = ensureBoard(game: game) else { return }

        for post in NomenklaturaCatalog.posts {
            guard var assignment = board.assignments[post.id], let holderId = assignment.holderId else { continue }
            switch occupancy(of: post.id, board: board, game: game) {
            case .vacant:
                let former = game.characters.first { $0.id.uuidString == holderId }
                assignment.holderId = nil
                assignment.alignment = 0
                assignment.vacantSince = game.turnNumber
                board.assignments[post.id] = assignment
                if !post.isSidelining {
                    let who = former?.name ?? "its holder"
                    logEvent("\(post.title) is vacant: \(who) no longer holds it. \(post.ccVotes) Central Committee votes are leaderless.",
                             game: game, kind: "post_vacated", importance: 6)
                }
            case .held(let character):
                mirror(post: post, onto: character, game: game)
                assignment.alignment = min(BalanceConfig.ccAlignmentCap, assignment.alignment + BalanceConfig.ccAlignmentGrowthPerTurn)
                board.assignments[post.id] = assignment
            case .suspended:
                break
            }
        }

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)
    }

    /// Region governors are the regional first secretaries.
    func syncRegionGovernors(game: Game, board: NomenklaturaBoard? = nil) {
        guard let board = board ?? self.board(in: game) else { return }
        for post in NomenklaturaCatalog.posts(in: .regions) {
            guard let regionId = post.regionId,
                  let region = game.regions.first(where: { $0.regionId == regionId }) else { continue }
            guard case .held(let holder) = occupancy(of: post.id, board: board, game: game),
                  let assignment = board.assignments[post.id] else {
                if region.governorData != nil { region.governor = nil }
                continue
            }
            let governor = RegionGovernor(
                characterId: holder.id.uuidString,
                appointedTurn: assignment.appointedTurn,
                loyaltyToPlayer: clamp(holder.disposition, -100, 100),
                competence: clamp(holder.personalityCompetent, 1, 100),
                corruption: clamp(holder.personalityCorrupt, 1, 100),
                localPopularity: clamp(40 + holder.personalityCompetent / 5, 1, 100),
                isPlayerAppointed: assignment.appointedBy == Self.playerPatron
            )
            if region.governor != governor { region.governor = governor }
        }
    }

    // MARK: - Helpers

    private func eliteMood(_ game: Game) -> Double {
        Double(clamp(game.eliteLoyalty, 0, 100)) / 100
    }

    private func isSeatable(_ character: GameCharacter) -> Bool {
        character.isAlive && !Self.removalStatuses.contains(character.currentStatus)
    }

    private func mirror(post: PostDefinition, onto character: GameCharacter, game: Game) {
        if character.positionIndex != post.rank { character.positionIndex = post.rank }
        if character.positionTrack != post.track { character.positionTrack = post.track }
        if character.title != post.title { character.title = post.title }
        if post.isHonorary {
            let flag = "ceremonial_role_\(character.id.uuidString)"
            if !game.flags.contains(flag) { game.flags.append(flag) }
        }
    }

    private func vacatePost(heldBy character: GameCharacter, board: inout NomenklaturaBoard, game: Game) {
        let key = character.id.uuidString
        for (postId, var assignment) in board.assignments where assignment.holderId == key {
            assignment.holderId = nil
            assignment.alignment = 0
            assignment.vacantSince = game.turnNumber
            board.assignments[postId] = assignment
        }
    }

    private func seatSidelined(_ character: GameCharacter, in target: PostDefinition, board: inout NomenklaturaBoard, game: Game) {
        vacatePost(heldBy: character, board: &board, game: game)
        board.assignments[target.id] = PostAssignment(
            holderId: character.id.uuidString,
            appointedTurn: game.turnNumber,
            appointedBy: Self.playerPatron,
            alignment: 0,
            vacantSince: nil
        )
        mirror(post: target, onto: character, game: game)
    }

    private func record(_ message: String, title: String, character: GameCharacter, game: Game, kind: String) {
        logEvent(message, game: game, kind: kind, importance: 6, characterId: character.id.uuidString)
        JournalService.shared.addEntry(
            to: game,
            category: .fateChange,
            title: title,
            content: message,
            relatedCharacterId: character.id.uuidString,
            importance: 6,
            showToast: false
        )
    }

    private func logEvent(_ summary: String, game: Game, kind: String, importance: Int, characterId: String? = nil) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .personalAction, summary: summary)
        event.importance = importance
        var details = ["kind": kind]
        if let characterId { details["characterId"] = characterId }
        event.details = details
        event.game = game
        game.events.append(event)
    }

    private func clamp(_ value: Int, _ low: Int, _ high: Int) -> Int {
        min(high, max(low, value))
    }
}
