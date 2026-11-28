//
//  NomenklaturaService.swift
//  Nomenklatura
//
//  The appointments board: who holds each named post, whom they owe, and
//  how the Central Committee would vote. Phases 1–2 of
//  docs/plans/NOMENKLATURA_BOARD_DESIGN.md — the board, the moves, the
//  projected vote count, and the circular flow: appointment debt that
//  decays, barons who entrench, acting holders the Organization Department
//  installs, a cadre reserve, and the heir's chair. The Party Congress and
//  plenum votes live in NomenklaturaService+Plenum.swift; phase 3's threat —
//  the extraordinary plenum an NPC challenger calls against you — in
//  NomenklaturaService+Gambit.swift.
//
//  The board is the source of truth for posts. Holders have their
//  positionIndex / positionTrack / title mirrored from the post, so every
//  existing reader of those fields keeps working. Characters removed by any
//  other system (purges, deaths, demotions) are caught by a per-turn
//  reconcile rather than by hooks in each of the many removal paths.
//
//  Deliberately schema-free: JSON in game.variables["nomenklatura_board"]
//  (the Conspiracy / RivalMove pattern). Randomness (reserve cadres,
//  plenum votes) is drawn from game.rng only.
//

import Foundation

// MARK: - Storage

struct PostAssignment: Codable, Equatable {
    var holderId: String?          // GameCharacter.id.uuidString
    var appointedTurn: Int
    var appointedBy: String?       // "player" | patron character uuid | "bootstrap"
    var alignment: Double          // 0...1 — share of the delegation that follows the holder
    var vacantSince: Int?
    /// Installed by the Organization Department after the post sat vacant.
    /// Your own appointee can displace an acting holder.
    var isActing: Bool = false
}

extension PostAssignment {
    private enum CodingKeys: String, CodingKey {
        case holderId, appointedTurn, appointedBy, alignment, vacantSince, isActing
    }

    // Phase 1 saves have no isActing key.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        holderId = try container.decodeIfPresent(String.self, forKey: .holderId)
        appointedTurn = try container.decode(Int.self, forKey: .appointedTurn)
        appointedBy = try container.decodeIfPresent(String.self, forKey: .appointedBy)
        alignment = try container.decode(Double.self, forKey: .alignment)
        vacantSince = try container.decodeIfPresent(Int.self, forKey: .vacantSince)
        isActing = try container.decodeIfPresent(Bool.self, forKey: .isActing) ?? false
    }
}

/// A policy the Standing Committee voted down over your support — eligible
/// to be carried over its head by a Central Committee plenum.
struct BlockedPolicy: Codable, Equatable, Identifiable {
    var id: String                 // the agenda item id
    var title: String
    var summary: String
    var effects: [String: Int]
    var relatedLawId: String?
    var proposedLawState: String?
    var blockedTurn: Int
    /// Template ids of the committee members who voted it down.
    var blockerIds: [String]
}

/// The last plenum's result, for the board header.
struct PlenumRecord: Codable, Equatable {
    var turn: Int
    var title: String
    var withYou: Int
    var against: Int
    var carried: Bool
}

/// An extraordinary plenum an NPC challenger has called to remove you
/// (phase 3, design §7). It convenes on `convenesTurn` unless the
/// challenger falls, withdraws, or is bought off.
struct PlenumGambit: Codable, Equatable {
    /// Character uuids: the challenger first, then any co-organizers.
    var organizerIds: [String]
    var calledTurn: Int
    var convenesTurn: Int
    /// The weakness the challenger saw ("while you are abroad", …).
    var opening: String
    /// Votes the organizers counted against you when they called it.
    var projectedAgainst: Int
    var leaked: Bool = false
    var postponed: Bool = false
    var lobbied: Bool = false
    /// The leak warning was offered again after a postponement.
    var reoffered: Bool = false
    /// Called by a storyline (the new loop's rival's challenge): the hall
    /// votes even if the organizers' eve-of-plenum recount comes up short.
    /// Optional so older saves decode.
    var storylineCalled: Bool? = nil
}

struct NomenklaturaBoard: Codable, Equatable {
    var version: Int = 1
    var assignments: [String: PostAssignment] = [:]
    /// Client character uuid → patron ("player" or a character uuid).
    var patronOf: [String: String] = [:]

    // Phase 2

    /// Generated reserve cadres who have never held a post. They get no
    /// NPCRelationship rows until they are seated.
    var reserveIds: [String] = []
    var reserveSerial: Int = 0
    /// Character uuids you endorse for the Standing Committee at the next
    /// Party Congress. nil = the default slate (your strongest supporters).
    var congressSlate: [String]? = nil
    var blockedPolicies: [BlockedPolicy] = []
    /// Standing Committee plotters exposed when a plenum sustained you.
    var exposedPlotters: [String] = []
    var exposedTurn: Int? = nil
    /// The SuccessionRelationship created when you named the heir.
    var heirRelationshipId: String? = nil
    var lastPlenum: PlenumRecord? = nil

    // Phase 3

    /// The extraordinary plenum a challenger has called, if any.
    var scheduledPlenum: PlenumGambit? = nil
    /// Challenger uuid → the turn they may call a plenum again.
    var gambitCooldowns: [String: Int] = [:]
}

extension NomenklaturaBoard {
    private enum CodingKeys: String, CodingKey {
        case version, assignments, patronOf
        case reserveIds, reserveSerial, congressSlate, blockedPolicies
        case exposedPlotters, exposedTurn, heirRelationshipId, lastPlenum
        case scheduledPlenum, gambitCooldowns
    }

    // Phase 1 saves carry only version / assignments / patronOf; phase 2
    // saves have no plenum gambit.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        assignments = try container.decode([String: PostAssignment].self, forKey: .assignments)
        patronOf = try container.decodeIfPresent([String: String].self, forKey: .patronOf) ?? [:]
        reserveIds = try container.decodeIfPresent([String].self, forKey: .reserveIds) ?? []
        reserveSerial = try container.decodeIfPresent(Int.self, forKey: .reserveSerial) ?? 0
        congressSlate = try container.decodeIfPresent([String].self, forKey: .congressSlate)
        blockedPolicies = try container.decodeIfPresent([BlockedPolicy].self, forKey: .blockedPolicies) ?? []
        exposedPlotters = try container.decodeIfPresent([String].self, forKey: .exposedPlotters) ?? []
        exposedTurn = try container.decodeIfPresent(Int.self, forKey: .exposedTurn)
        heirRelationshipId = try container.decodeIfPresent(String.self, forKey: .heirRelationshipId)
        lastPlenum = try container.decodeIfPresent(PlenumRecord.self, forKey: .lastPlenum)
        scheduledPlenum = try container.decodeIfPresent(PlenumGambit.self, forKey: .scheduledPlenum)
        gambitCooldowns = try container.decodeIfPresent([String: Int].self, forKey: .gambitCooldowns) ?? [:]
    }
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

    /// `castOrder`'s last reading, for the saved list and cast size it was
    /// built from (a saved list names its own game's ids).
    private var castOrderCache: (raw: String, count: Int, order: [UUID: Int])?
    private init() {}

    static let storageKey = "nomenklatura_board"
    static let playerPatron = "player"
    static let bootstrapAppointer = "bootstrap"
    /// The heir's chair: only the General Secretary names its holder.
    static let heirPostId = "deputy_gs"
    /// The cadres post: its holder picks acting holders for neglected vacancies.
    static let cadresPostId = "org_department"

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
        // A named start opens up the office the incoming General Secretary held.
        // Let the Board fill it after startup, as it would fill any vacancy.
        let incomingChairVacancy = game.playerFormerPostId

        // 1. Designed seating.
        for character in seatable {
            guard let postId = NomenklaturaCatalog.openingSeating[character.templateId],
                  postId != incomingChairVacancy,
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
            if let postId = fallbackPost(for: character, board: board, excluding: incomingChairVacancy) {
                seatAtBootstrap(character, postId: postId, board: &board, game: game)
                seated.insert(character.id)
            }
        }

        // 3. Patronage: explicit history first, then the Predecessor's faction.
        let byTemplate = Dictionary(game.characters.map { ($0.templateId, $0) }, uniquingKeysWith: { first, _ in first })
        let predecessor = byTemplate[NomenklaturaCatalog.predecessorTemplateId]
        for character in game.characters where character.isAlive {
            let key = character.id.uuidString
            let patronTemplate = NomenklaturaCatalog.openingPatrons[character.templateId]
            if let patronTemplate, patronTemplate == game.startingPlayerCharacterTemplateId {
                board.patronOf[key] = Self.playerPatron
            } else if let patronTemplate,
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

    private func fallbackPost(for character: GameCharacter, board: NomenklaturaBoard,
                              excluding reservedPostId: String?) -> String? {
        let rank = character.positionIndex ?? 0
        let open = NomenklaturaCatalog.posts.filter {
            $0.id != reservedPostId && board.assignments[$0.id]?.holderId == nil
                && $0.rank <= rank + 1 && !$0.isHonorary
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

    /// True when the character sits in a vote-bearing (non-sidelining) post —
    /// or, with no board seated (legacy saves, bare test games), whenever they
    /// hold any rank at all.
    func holdsWorkingPost(_ character: GameCharacter, in game: Game) -> Bool {
        guard let board = board(in: game) else { return character.positionIndex != nil }
        guard let postId = postId(heldBy: character, board: board, game: game),
              let post = NomenklaturaCatalog.post(postId) else { return false }
        return !post.isSidelining
    }

    /// Whether an honorary seat or embassy is free (true without a board).
    func hasVacantSideliningPost(in game: Game) -> Bool {
        guard board(in: game) != nil else { return true }
        return !vacantPosts(in: game, includeSidelining: true).filter(\.isSidelining).isEmpty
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

    /// Votes a character commands: their own post's delegation plus their
    /// tail. Sidelined officials carry no votes of their own, but their
    /// clients still answer to them.
    func commandedVotes(of character: GameCharacter, board: NomenklaturaBoard, game: Game) -> Int {
        var votes = tailVotes(of: character, board: board, game: game)
        if let postId = postId(heldBy: character, board: board, game: game),
           let post = NomenklaturaCatalog.post(postId),
           case .held = occupancy(of: postId, board: board, game: game) {
            votes += post.ccVotes
        }
        return votes
    }

    /// A sidelined official (honorary post or embassy) whose clients still
    /// carry enough votes to make them dangerous: patronage, not rank.
    func hasSidelinedVoice(_ character: GameCharacter, in game: Game) -> Bool {
        guard let board = board(in: game),
              let postId = postId(heldBy: character, board: board, game: game),
              NomenklaturaCatalog.post(postId)?.isSidelining == true else { return false }
        return tailVotes(of: character, board: board, game: game) >= BalanceConfig.conspiracySidelinedTailVotes
    }

    /// The rival's threat grows with the machine behind them: their post's
    /// votes plus their tail. nil without a board (the legacy flat roll).
    func rivalThreatGrowth(for rival: GameCharacter, game: Game) -> Int? {
        guard let board = board(in: game) else { return nil }
        let votes = commandedVotes(of: rival, board: board, game: game)
        return min(BalanceConfig.rivalThreatStructuralMax,
                   BalanceConfig.rivalThreatStructuralMin + votes / max(1, BalanceConfig.rivalThreatVotesPerPoint))
    }

    func vacantPosts(in game: Game, includeSidelining: Bool = false) -> [PostDefinition] {
        guard let board = board(in: game) else { return [] }
        return NomenklaturaCatalog.posts.filter { post in
            guard includeSidelining || !post.isSidelining else { return false }
            if case .vacant = occupancy(of: post.id, board: board, game: game) { return true }
            return false
        }
    }

    /// Turns the current holder has sat in this post.
    func tenure(of postId: String, board: NomenklaturaBoard, game: Game) -> Int {
        guard let assignment = board.assignments[postId], assignment.holderId != nil else { return 0 }
        return max(0, game.turnNumber - assignment.appointedTurn)
    }

    /// A holder entrenched in a working post long enough to have built a
    /// machine: their delegation follows them almost completely, their
    /// corruption climbs, and moving them unsettles every other boss.
    func isBaron(postId: String, board: NomenklaturaBoard, game: Game) -> Bool {
        guard let post = NomenklaturaCatalog.post(postId), !post.isSidelining,
              case .held = occupancy(of: postId, board: board, game: game) else { return false }
        return tenure(of: postId, board: board, game: game) >= BalanceConfig.boardBaronTenureTurns
    }

    func isActing(postId: String, board: NomenklaturaBoard) -> Bool {
        board.assignments[postId]?.isActing ?? false
    }

    /// The named heir: the Deputy General Secretary while the succession
    /// relationship you created stands.
    func heir(in game: Game) -> GameCharacter? {
        guard let board = board(in: game),
              let relationship = activeHeirRelationship(board: board, game: game),
              let holder = holder(of: Self.heirPostId, in: game),
              holder.id == relationship.protegeId else { return nil }
        return holder
    }

    func activeHeirRelationship(board: NomenklaturaBoard, game: Game) -> SuccessionRelationship? {
        guard let id = board.heirRelationshipId else { return nil }
        return game.successorRelationships.first { $0.id.uuidString == id && $0.isActive }
    }

    /// A generated cadre who has never held a post (no relationship rows yet).
    func isUnpostedReserve(_ character: GameCharacter, in game: Game) -> Bool {
        board(in: game)?.reserveIds.contains(character.id.uuidString) ?? false
    }

    /// While the Appointment Confirmation Process stands, senior
    /// appointments need the Standing Committee — or pay for bypassing it.
    func appointmentsNeedCommitteeApproval(game: Game) -> Bool {
        guard let law = game.laws.first(where: { $0.lawId == "appointment_approval" }) else { return true }
        return law.lawCurrentState != .abolished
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
                      patron.isActive, patron.id != character.id {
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
        // A seceded region's delegation is gone from the party: its votes can
        // no longer be with you (the majority is still 76 of 150).
        if isRegionLost(post, game: game) {
            return PostVoteShare(withYou: 0, undecided: 0, against: weight)
        }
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
        guard let board = board(in: game) else { return [] }
        return candidates(for: postId, board: board, game: game)
    }

    /// The nomenklatura deals in cadres: not you, and not your personal
    /// network of contacts and informants.
    func isCadre(_ character: GameCharacter) -> Bool {
        switch character.currentRole {
        case .leader, .contact, .informant: return false
        default: return true
        }
    }

    /// Anyone in the apparatus's politics: cadres and the Predecessor (the
    /// former General Secretary, role .leader), but not your personal
    /// network of contacts and informants.
    func isPoliticalActor(_ character: GameCharacter) -> Bool {
        switch character.currentRole {
        case .contact, .informant: return false
        default: return true
        }
    }

    /// `game.variables` key: the cast's ids in the order they joined the
    /// game, comma-separated (`recordCastOrder`).
    static let castOrderKey = "cast_order"

    /// A deterministic tiebreak: the cast's order, which is the order its
    /// members joined the game. (Spawned contacts and discovered characters
    /// carry random UUID templateIds, so templateId order must never decide
    /// game state.)
    ///
    /// Read from the saved list, not from the position in `game.characters`:
    /// SwiftData does not keep a to-many relationship's order, so on a
    /// device the array comes back in another order after a save. Every
    /// "cast order" tie-break then changed between two renders: the face a
    /// faction showed on a decision, who led the People list, a candidate
    /// list. (The in-memory harness never saw it.) A member who joined since
    /// the list was last saved follows it; a game with no list yet (one from
    /// before the list was kept) reads the array until the turn's start
    /// saves one.
    func castOrder(_ game: Game) -> [UUID: Int] {
        guard let raw = game.variables[Self.castOrderKey], !raw.isEmpty else {
            return Dictionary(game.characters.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        let count = game.characters.count
        if let cache = castOrderCache, cache.count == count, cache.raw == raw { return cache.order }
        var order: [UUID: Int] = [:]
        for part in raw.split(separator: ",") {
            guard let id = UUID(uuidString: String(part)), order[id] == nil else { continue }
            order[id] = order.count
        }
        for character in game.characters where order[character.id] == nil {
            order[character.id] = order.count
        }
        castOrderCache = (raw, count, order)
        return order
    }

    /// Save the cast's order: everyone not on the list yet joins its end, in
    /// the array's order (the order they were created in, while the array
    /// has not been through a save). Called when the cast is created and at
    /// the start of every turn; never from a view's body, since it writes.
    func recordCastOrder(_ game: Game) {
        var ids = (game.variables[Self.castOrderKey] ?? "").split(separator: ",").map(String.init)
        var known = Set(ids)
        for character in game.characters {
            let id = character.id.uuidString
            if known.insert(id).inserted { ids.append(id) }
        }
        let raw = ids.joined(separator: ",")
        if game.variables[Self.castOrderKey] != raw {
            game.variables[Self.castOrderKey] = raw
        }
    }

    /// Everyone who could be appointed to the post, before the four-card cut,
    /// in the cast's order (design §8.2.7: never templateId).
    func candidatePool(for post: PostDefinition, board: NomenklaturaBoard, game: Game) -> [GameCharacter] {
        let order = castOrder(game)
        return game.characters
            .filter { character in
                guard character.isActive, character.isAlive, isCadre(character) else { return false }
                // A Political Clearance Hold keeps the cadre out of the three
                // held army posts (10.5.3).
                if MilitaryActionService.shared.isVettingHeld(character.id, postId: post.id, game: game) { return false }
                guard let currentId = self.postId(heldBy: character, board: board, game: game) else { return true }
                guard currentId != post.id, let current = NomenklaturaCatalog.post(currentId) else { return false }
                // Sidelined officials stay sidelined; demotions go through Rotate.
                return !current.isHonorary && current.rank <= post.rank
            }
            .sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }
    }

    func candidates(for postId: String, board: NomenklaturaBoard, game: Game) -> [AppointmentCandidate] {
        guard let post = NomenklaturaCatalog.post(postId) else { return [] }

        let pool = candidatePool(for: post, board: board, game: game)
        let rankOrder = self.rankOrder(in: game)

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

    /// Rank, then competence; a tie goes to whoever comes first in the cast
    /// (the order is reversed so `max(by:)` picks the earliest; design §8.2.7).
    private func rankOrder(in game: Game) -> (GameCharacter, GameCharacter) -> Bool {
        let order = castOrder(game)
        return { a, b in
            ((a.positionIndex ?? 0), a.personalityCompetent, order[b.id] ?? .max)
                < ((b.positionIndex ?? 0), b.personalityCompetent, order[a.id] ?? .max)
        }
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

    /// Senior appointments go to the Standing Committee while the
    /// Appointment Confirmation Process stands; you sign them anyway and pay
    /// for not asking.
    func appointmentBypassesCommittee(_ post: PostDefinition, game: Game) -> Bool {
        post.isSenior && appointmentsNeedCommitteeApproval(game: game)
    }

    /// Appoint a candidate to a vacant, suspended or acting-held post.
    @discardableResult
    func appoint(_ character: GameCharacter, to postId: String, game: Game) -> NomenklaturaMoveResult {
        // Recorded under the move: "You appointed <name> to <post>" (Cause.swift).
        game.pushCause(.boardMove(.appoint, character, postTitle: NomenklaturaCatalog.post(postId)?.title, game: game))
        defer { game.popCause() }
        guard var board = ensureBoard(game: game), let post = NomenklaturaCatalog.post(postId) else {
            return NomenklaturaMoveResult(success: false, message: "The board is not in session.")
        }
        guard !post.isSidelining else {
            return NomenklaturaMoveResult(success: false, message: "Honorary posts and embassies are filled by sidelining, not appointment.")
        }
        let seat = self.occupancy(of: postId, board: board, game: game)
        // An acting holder can be displaced — or confirmed as your own.
        if case .held = seat, !isActing(postId: postId, board: board) {
            return NomenklaturaMoveResult(success: false, message: "\(post.title) is occupied.")
        }
        guard character.isActive else {
            return NomenklaturaMoveResult(success: false, message: "\(character.name) is not available for appointment.")
        }
        if MilitaryAction.vettingHeldPostIds.contains(postId),
           let until = MilitaryActionService.shared.vettingHoldUntil(character.id, game: game) {
            return NomenklaturaMoveResult(success: false, message: "Political clearance withheld until turn \(until).")
        }
        let cost = apCost(forAppointingTo: post)
        guard game.actionPoints >= cost else {
            return NomenklaturaMoveResult(success: false, message: "Requires \(LawDeskService.costText(cost, game: game)).")
        }

        game.actionPoints -= cost
        if appointmentBypassesCommittee(post, game: game) {
            _ = game.applyCommitteeBypassCost(actionTitle: "Appointment of the \(post.title)")
        }

        switch seat {
        case .suspended(let displaced):
            // A suspended holder loses the post for good.
            unseat(displaced, rank: post.rank)
        case .held(let acting) where acting.id != character.id:
            // The Organization Department's stopgap steps aside.
            unseat(acting, rank: post.rank)
            acting.title = "Cadre of the Reserve"
            acting.grudgeLevel = max(-100, acting.grudgeLevel + BalanceConfig.boardActingDisplacedGrudge)
        case .held, .vacant:
            break
        }
        chargeForMovingBaron(character, board: board, game: game)

        install(character, in: post, appointedBy: Self.playerPatron,
                alignment: BalanceConfig.ccNewAppointeeAlignment, board: &board, game: game)
        board.patronOf[character.id.uuidString] = Self.playerPatron
        character.disposition = min(100, character.disposition + BalanceConfig.boardAppointmentDispositionGain)
        character.gratitudeLevel = min(100, character.gratitudeLevel + BalanceConfig.boardAppointmentGratitudeGain)

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)
        PositionHistoryService.shared.recordNPCPromotion(
            game: game, character: character, toPositionIndex: post.rank, positionTitle: post.title
        )

        var message = "\(character.name) is appointed \(post.title). The appointment is entered in the nomenklatura register under your name."
        if post.id == Self.heirPostId {
            message += " The Republic has an heir, and everyone now knows whom to court."
        }
        record(message, title: "Appointment: \(post.title)", character: character, game: game, kind: "appointment_made")
        return NomenklaturaMoveResult(success: true, message: message)
    }

    /// Move a holder from their post to another vacant, vote-bearing post.
    @discardableResult
    func rotate(_ character: GameCharacter, to postId: String, game: Game) -> NomenklaturaMoveResult {
        // Recorded under the move: "You moved <name> to <post>" (Cause.swift).
        game.pushCause(.boardMove(.rotate, character, postTitle: NomenklaturaCatalog.post(postId)?.title, game: game))
        defer { game.popCause() }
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
        if MilitaryAction.vettingHeldPostIds.contains(postId),
           let until = MilitaryActionService.shared.vettingHoldUntil(character.id, game: game) {
            return NomenklaturaMoveResult(success: false, message: "Political clearance withheld until turn \(until).")
        }
        guard game.actionPoints >= BalanceConfig.boardMoveAPCost else {
            return NomenklaturaMoveResult(success: false, message: "Requires \(BalanceConfig.boardMoveAPCost) action point.")
        }

        game.actionPoints -= BalanceConfig.boardMoveAPCost
        let brokeMachine = chargeForMovingBaron(character, board: board, game: game)
        install(character, in: target, appointedBy: Self.playerPatron,
                alignment: BalanceConfig.ccNewAppointeeAlignment, board: &board, game: game)
        character.gratitudeLevel = min(100, character.gratitudeLevel + BalanceConfig.boardRotationGratitudeGain)

        let demotion = target.ccVotes < current.ccVotes || target.rank < current.rank
        if demotion {
            character.grudgeLevel = max(-100, character.grudgeLevel + BalanceConfig.boardDemotionGrudge)
            character.disposition = max(-100, character.disposition + BalanceConfig.boardDemotionDispositionHit)
        }

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)

        var message = demotion
            ? "\(character.name) is transferred from \(current.title) to \(target.title). It is a step down, and everyone knows it."
            : "\(character.name) is transferred from \(current.title) to \(target.title). The old machine is left behind."
        if brokeMachine {
            message += " Every other entrenched boss wonders whether they are next."
        }
        record(message, title: "Rotation: \(character.name)", character: character, game: game, kind: "appointment")
        return NomenklaturaMoveResult(success: true, message: message)
    }

    /// Send a holder to a vacant honorary post or embassy — out of the way
    /// without a purge.
    @discardableResult
    func kickUpstairs(_ character: GameCharacter, to postId: String, game: Game) -> NomenklaturaMoveResult {
        // Recorded under the move: "You sidelined <name>" (Cause.swift).
        game.pushCause(.boardMove(.sideline, character, postTitle: NomenklaturaCatalog.post(postId)?.title, game: game))
        defer { game.popCause() }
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
        chargeForMovingBaron(character, board: board, game: game)
        let wasRival = chargeForSideliningRival(character, game: game)
        seatSidelined(character, in: target, board: &board, game: game)
        character.grudgeLevel = max(-100, character.grudgeLevel
            + (target.isHonorary ? BalanceConfig.boardHonoraryGrudge : BalanceConfig.boardEmbassyGrudge))

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)

        var message = target.isHonorary
            ? "\(character.name) leaves \(current.title) for \(target.title). The title is grander. The telephone no longer rings."
            : "\(character.name) leaves \(current.title) to become \(target.title). The capital will be quieter without them."
        if wasRival {
            message += " Their faction takes it as a declaration, and the apparatus notes how you treat a contender."
        }
        record(message, title: "Sidelined: \(character.name)", character: character, game: game, kind: "sidelined")
        return NomenklaturaMoveResult(success: true, message: message)
    }

    /// Relieve a holder of their post. They join the cadre reserve — and
    /// remember it.
    @discardableResult
    func dismiss(_ character: GameCharacter, game: Game) -> NomenklaturaMoveResult {
        // Recorded under the move: "You dismissed <name>" (Cause.swift).
        game.pushCause(.boardMove(.dismiss, character, postTitle: nil, game: game))
        defer { game.popCause() }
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
        chargeForMovingBaron(character, board: board, game: game)
        vacatePost(heldBy: character, board: &board, game: game)
        unseat(character, rank: current.rank)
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
            guard !MilitaryActionService.shared.isVettingHeld(character.id, postId: post.id, game: game) else { return false }
            if case .vacant = occupancy(of: post.id, board: board, game: game) { return true }
            return false
        }
        let ordered = open.sorted { ($0.rank, -$0.ccVotes, $0.id) < ($1.rank, -$1.ccVotes, $1.id) }
        guard let target = ordered.first(where: { $0.track == character.positionTrack }) ?? ordered.first else { return nil }

        install(character, in: target, appointedBy: Self.playerPatron,
                alignment: BalanceConfig.ccNewAppointeeAlignment, board: &board, game: game)
        board.patronOf[character.id.uuidString] = Self.playerPatron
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
        chargeForSideliningRival(character, game: game)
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

    /// Reconcile the board with everything the rest of the turn did, then
    /// run the circular flow: vacate posts of the dead, purged and demoted;
    /// grow holders' grip on their delegations; entrench barons; let
    /// appointment debt fade; keep the heir's chair honest; let the
    /// Organization Department fill what you neglected; top up the reserve;
    /// and let the challengers count the votes against you.
    func processTurn(game: Game) {
        guard var board = ensureBoard(game: game) else { return }

        // 1. Reconcile.
        for post in NomenklaturaCatalog.posts {
            guard var assignment = board.assignments[post.id], let holderId = assignment.holderId else { continue }
            guard case .vacant = occupancy(of: post.id, board: board, game: game) else { continue }
            let former = game.characters.first { $0.id.uuidString == holderId }
            assignment.holderId = nil
            assignment.alignment = 0
            assignment.vacantSince = game.turnNumber
            assignment.isActing = false
            board.assignments[post.id] = assignment
            if post.id == Self.heirPostId { endHeir(board: &board, game: game) }
            if !post.isSidelining {
                let who = former?.name ?? "its holder"
                logEvent("\(post.title) is vacant: \(who) no longer holds it. \(post.ccVotes) Central Committee votes are leaderless.",
                         game: game, kind: "post_vacated", importance: 6)
            }
        }

        // 1b. A purged, jailed, exiled, retired or dead patron no longer
        //     commands a tail: their clients are on their own.
        let removed = Set(game.characters
            .filter { !$0.isAlive || Self.removalStatuses.contains($0.currentStatus) }
            .map { $0.id.uuidString })
        for (client, patron) in board.patronOf where patron != Self.playerPatron && removed.contains(patron) {
            board.patronOf[client] = nil
        }

        // 2. Holders: grip, entrenchment, appointment debt.
        let held: [(post: PostDefinition, holder: GameCharacter)] = NomenklaturaCatalog.posts.compactMap { post in
            if case .held(let holder) = occupancy(of: post.id, board: board, game: game) { return (post, holder) }
            return nil
        }
        var tails: [String: Int] = [:]
        for (post, holder) in held where post.ccVotes > 0 {
            if let patron = board.patronOf[holder.id.uuidString] { tails[patron, default: 0] += post.ccVotes }
        }
        for (post, holder) in held {
            guard var assignment = board.assignments[post.id] else { continue }
            mirror(post: post, onto: holder, game: game)

            let tenure = max(0, game.turnNumber - assignment.appointedTurn)
            let isBaron = !post.isSidelining && tenure >= BalanceConfig.boardBaronTenureTurns
            let cap = isBaron ? BalanceConfig.ccBaronAlignmentCap : BalanceConfig.ccAlignmentCap
            if assignment.alignment < cap {
                assignment.alignment = min(cap, assignment.alignment + BalanceConfig.ccAlignmentGrowthPerTurn)
            }
            board.assignments[post.id] = assignment

            if isBaron && !isRegionLost(post, game: game) {
                entrench(holder, in: post, game: game)
                if tenure == BalanceConfig.boardBaronTenureTurns {
                    logEvent("\(holder.name) has held the post of \(post.title) for \(tenure) turns. The machine there now answers to them before it answers to you.",
                             game: game, kind: "baron_entrenched", importance: 5, characterId: holder.id.uuidString)
                }
            }

            let patron = board.patronOf[holder.id.uuidString]
            let baseless = tails[holder.id.uuidString, default: 0] == 0 && (patron == nil || patron == Self.playerPatron)
            decayDebt(of: holder, baseless: baseless, game: game)

            // Fear fades without fresh terror.
            if holder.fearLevel > 0 {
                holder.fearLevel = max(0, holder.fearLevel - BalanceConfig.boardFearDecayPerTurn)
            }
        }

        // 3. The heir's chair: a relationship only lasts while they sit in it
        //    (a suspended heir keeps the claim until replaced).
        if let relationship = activeHeirRelationship(board: board, game: game),
           board.assignments[Self.heirPostId]?.holderId != relationship.protegeId.uuidString {
            endHeir(board: &board, game: game)
        }

        // 4. Neglect: the Organization Department fills what you left empty.
        appointActingHolders(board: &board, game: game)

        // 5. Thin candidate lists draw on the cadre reserve.
        for post in NomenklaturaCatalog.posts where !post.isSidelining {
            if case .vacant = occupancy(of: post.id, board: board, game: game) {
                replenishReserve(for: post, board: &board, game: game)
            }
        }

        save(board, in: game)
        syncRegionGovernors(game: game, board: board)

        // 6. The threat: an extraordinary plenum called, leaked or convened.
        processPlenumGambit(game: game)
    }

    /// Repression buys compliance, not affection. A purge, arrest or trial
    /// that once raised elite loyalty (the Central Committee's mood) now
    /// frightens the people who vote — stanceScore weighs fear — and feeds
    /// the apparatus's resentment. `intensity` is the old elite-loyalty gain.
    func applyRepressionFear(intensity: Int, game: Game) {
        guard intensity > 0 else { return }
        let fear = max(1, intensity / BalanceConfig.boardRepressionFearDivisor)
        if let board = board(in: game) {
            for post in NomenklaturaCatalog.posts where post.ccVotes > 0 {
                if case .held(let holder) = occupancy(of: post.id, board: board, game: game) {
                    holder.fearLevel = min(100, holder.fearLevel + fear)
                }
            }
        }
        game.setIntVariable("elite_resentment",
                            min(100, game.intVariable("elite_resentment") + max(1, intensity / BalanceConfig.boardRepressionResentmentDivisor)))
    }

    /// Debt is short; ambition is long. A cadre with no tail and no other
    /// patron has no one else to turn to, so their debt fades at half speed.
    private func decayDebt(of holder: GameCharacter, baseless: Bool, game: Game) {
        guard holder.gratitudeLevel > 0 else { return }
        let rate = holder.personalityAmbitious >= BalanceConfig.boardAmbitiousDecayThreshold
            ? BalanceConfig.boardAmbitiousDebtDecayPerTurn
            : BalanceConfig.boardDebtDecayPerTurn
        // Half speed: an odd rate's remainder lands on even turns.
        let decay = baseless ? (rate + (game.turnNumber % 2 == 0 ? 1 : 0)) / 2 : rate
        holder.gratitudeLevel = max(0, holder.gratitudeLevel - decay)
    }

    /// A baron's machine pays them, and a regional baron's books flatter them.
    private func entrench(_ holder: GameCharacter, in post: PostDefinition, game: Game) {
        holder.personalityCorrupt = min(100, holder.personalityCorrupt + BalanceConfig.boardBaronCorruptionPerTurn)
        if let regionId = post.regionId {
            game.setStatDistortion(game.statDistortion(for: regionId) + BalanceConfig.boardBaronDistortionPerTurn, for: regionId)
        }
    }

    // MARK: - Acting Holders

    /// A working post you leave empty long enough gets an acting holder,
    /// chosen by the Head of the Organization Department from the unposted
    /// cadres — their client, not yours. The heir's chair is yours alone.
    private func appointActingHolders(board: inout NomenklaturaBoard, game: Game) {
        guard case .held(let orgHead) = occupancy(of: Self.cadresPostId, board: board, game: game) else { return }
        for post in NomenklaturaCatalog.posts
        where !post.isSidelining && post.id != Self.heirPostId && post.id != Self.cadresPostId {
            guard case .vacant = occupancy(of: post.id, board: board, game: game),
                  let since = board.assignments[post.id]?.vacantSince,
                  game.turnNumber - since >= BalanceConfig.boardActingVacancyTurns,
                  let pick = actingPick(for: post, by: orgHead, board: &board, game: game) else { continue }

            install(pick, in: post, appointedBy: orgHead.id.uuidString,
                    alignment: BalanceConfig.ccActingAlignment, acting: true, board: &board, game: game)
            board.patronOf[pick.id.uuidString] = orgHead.id.uuidString

            let message = "With the post of \(post.title) vacant for \(game.turnNumber - since) turns, the Organization Department has named \(pick.name) to act in it. \(pick.name) owes the appointment to \(orgHead.name), not to you. Appoint your own candidate to replace them."
            record(message, title: "Acting Appointment: \(post.title)", character: pick, game: game, kind: "acting_appointment")
        }
    }

    /// The Organization Department looks after its own first: its head's
    /// clients, then their faction, then the most competent cadre available.
    func actingPick(for post: PostDefinition, by orgHead: GameCharacter,
                            board: inout NomenklaturaBoard, game: Game) -> GameCharacter? {
        let orgKey = orgHead.id.uuidString
        var pool = game.characters.filter { character in
            character.isActive && character.isAlive && isCadre(character)
                && character.id != orgHead.id
                && !MilitaryActionService.shared.isVettingHeld(character.id, postId: post.id, game: game)
                && postId(heldBy: character, board: board, game: game) == nil
        }
        if pool.isEmpty {
            pool = generateReserveCadres(count: 1, for: post, board: &board, game: game)
        }
        let order = castOrder(game)
        func key(_ character: GameCharacter) -> (Int, Int, Int, Int) {
            (board.patronOf[character.id.uuidString] == orgKey ? 0 : 1,
             character.factionId != nil && character.factionId == orgHead.factionId ? 0 : 1,
             -character.personalityCompetent,
             order[character.id] ?? Int.max)
        }
        return pool.min { key($0) < key($1) }
    }

    /// Region governors are the regional first secretaries.
    func syncRegionGovernors(game: Game, board: NomenklaturaBoard? = nil) {
        guard let board = board ?? self.board(in: game) else { return }
        for post in NomenklaturaCatalog.posts(in: .regions) {
            guard let regionId = post.regionId,
                  let region = game.regions.first(where: { $0.regionId == regionId }) else { continue }
            if region.status == .seceded {
                if region.governorData != nil { region.governor = nil }
                continue
            }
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

    /// True for a regional committee whose region has seceded.
    func isRegionLost(_ post: PostDefinition, game: Game) -> Bool {
        guard let regionId = post.regionId else { return false }
        return game.regions.first { $0.regionId == regionId }?.status == .seceded
    }

    func eliteMood(_ game: Game) -> Double {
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

    func vacatePost(heldBy character: GameCharacter, board: inout NomenklaturaBoard, game: Game) {
        let key = character.id.uuidString
        for (postId, var assignment) in board.assignments where assignment.holderId == key {
            assignment.holderId = nil
            assignment.alignment = 0
            assignment.vacantSince = game.turnNumber
            assignment.isActing = false
            board.assignments[postId] = assignment
            if postId == Self.heirPostId { endHeir(board: &board, game: game) }
        }
    }

    /// Seat a character: free their old post, record the assignment,
    /// mirror the post onto them, admit a reserve cadre to the relationship
    /// web, and — for the heir's chair, when you fill it — name the heir.
    func install(_ character: GameCharacter, in post: PostDefinition, appointedBy: String?,
                         alignment: Double, acting: Bool = false,
                         board: inout NomenklaturaBoard, game: Game) {
        vacatePost(heldBy: character, board: &board, game: game)
        board.assignments[post.id] = PostAssignment(
            holderId: character.id.uuidString,
            appointedTurn: game.turnNumber,
            appointedBy: appointedBy,
            alignment: alignment,
            vacantSince: nil,
            isActing: acting
        )
        mirror(post: post, onto: character, game: game)
        admitFromReserve(character, board: &board, game: game)
        if post.id == Self.heirPostId && appointedBy == Self.playerPatron {
            nameHeir(character, board: &board, game: game)
        }
    }

    /// Strip a character's office fields; the board seat is handled by the caller.
    func unseat(_ character: GameCharacter, rank: Int) {
        character.previousPositionIndex = rank
        character.positionIndex = nil
        character.positionTrack = nil
    }

    /// Moving a baron breaks a machine — and every other boss notices.
    @discardableResult
    private func chargeForMovingBaron(_ character: GameCharacter, board: NomenklaturaBoard, game: Game) -> Bool {
        guard let currentId = postId(heldBy: character, board: board, game: game),
              isBaron(postId: currentId, board: board, game: game) else { return false }
        game.setIntVariable("elite_resentment",
                            min(100, game.intVariable("elite_resentment") + BalanceConfig.boardBaronMoveResentment))
        return true
    }

    /// Sidelining the principal rival is a declaration: their faction cools
    /// toward you and the apparatus resents how a contender was handled.
    @discardableResult
    private func chargeForSideliningRival(_ character: GameCharacter, game: Game) -> Bool {
        guard character.isRival else { return false }
        if let faction = game.factions.first(where: { $0.factionId == character.factionId }) {
            faction.playerStanding = max(0, min(100, faction.playerStanding + BalanceConfig.boardSidelineRivalFactionStanding))
        }
        game.setIntVariable("elite_resentment",
                            min(100, game.intVariable("elite_resentment") + BalanceConfig.boardSidelineRivalResentment))
        return true
    }

    // MARK: - The Heir

    /// Name the heir: a real succession relationship for whoever you seat in
    /// the Deputy General Secretary's chair. The elite exhales — and now
    /// knows whom to court.
    private func nameHeir(_ character: GameCharacter, board: inout NomenklaturaBoard, game: Game) {
        endHeir(board: &board, game: game)
        // Re-seating someone who was already named restores their claim but
        // pays no second dividend (otherwise rotating the chair farmed elite loyalty).
        if let previous = game.successorRelationships.first(where: {
            $0.protegeId == character.id && $0.mentorshipType == MentorshipType.designated.rawValue
        }) {
            previous.isActive = true
            previous.lastMentoringTurn = game.turnNumber
            board.heirRelationshipId = previous.id.uuidString
            return
        }
        let relationship = SuccessionRelationship(
            mentorId: game.id,
            protegeId: character.id,
            protegeName: character.name,
            protegeTitle: NomenklaturaCatalog.post(Self.heirPostId)?.title,
            mentorshipType: .designated,
            protegeAmbition: character.personalityAmbitious,
            protegeCompetence: character.personalityCompetent,
            protegeLoyalty: character.personalityLoyal
        )
        relationship.lastMentoringTurn = game.turnNumber
        relationship.game = game
        game.successorRelationships.append(relationship)
        board.heirRelationshipId = relationship.id.uuidString
        game.applyStat("eliteLoyalty", change: BalanceConfig.boardHeirEliteGain)
    }

    /// A voluntary handover (SuccessionHandoverService): the retiring leader
    /// takes the Advisory Council seat — the incumbent elder steps aside — and
    /// keeps the network you built (your clients now owe the Predecessor); the
    /// heir's own clients become yours. Call before `heirAssumedLeadership`,
    /// which retires the heir's character and would orphan their tail.
    func installPredecessor(_ predecessor: GameCharacter, heir: GameCharacter, game: Game) {
        guard var board = ensureBoard(game: game) else { return }
        let seatId = Self.predecessorSeatId
        if let incumbentId = board.assignments[seatId]?.holderId,
           let incumbent = game.characters.first(where: { $0.id.uuidString == incumbentId }),
           incumbent.id != predecessor.id {
            vacatePost(heldBy: incumbent, board: &board, game: game)
            if incumbent.isAlive {
                incumbent.markRemovedFromPosition(reason: .retired, turn: game.turnNumber)
                incumbent.canReturnFlag = false
                incumbent.returnProbability = 0
                incumbent.statusDetails = "Stepped aside for a new elder"
            }
        }
        if let seat = NomenklaturaCatalog.post(seatId) {
            seatSidelined(predecessor, in: seat, board: &board, game: game)
        }
        let predecessorKey = predecessor.id.uuidString
        let heirKey = heir.id.uuidString
        for (client, patron) in board.patronOf {
            if patron == Self.playerPatron {
                board.patronOf[client] = predecessorKey
            } else if patron == heirKey {
                board.patronOf[client] = Self.playerPatron
            }
        }
        board.patronOf[predecessorKey] = nil
        save(board, in: game)
        syncRegionGovernors(game: game, board: board)
    }

    static let predecessorSeatId = "advisory_council"

    /// The heir has taken your place: they are you now. They leave the board,
    /// the committee and every candidate pool so they can neither hold a post
    /// nor be named heir — and inherit — a second time.
    func heirAssumedLeadership(_ heir: GameCharacter, game: Game) {
        if var board = board(in: game) {
            vacatePost(heldBy: heir, board: &board, game: game)
            endHeir(board: &board, game: game)
            board.patronOf[heir.id.uuidString] = nil
            save(board, in: game)
            syncRegionGovernors(game: game, board: board)
        }
        for relationship in game.successorRelationships where relationship.protegeId == heir.id {
            relationship.deactivate()
        }
        if let committee = game.standingCommittee {
            committee.fullMemberIds.removeAll { $0 == heir.templateId }
            committee.candidateMemberIds.removeAll { $0 == heir.templateId }
        }
        heir.markRemovedFromPosition(reason: .retired, turn: game.turnNumber)
        heir.canReturnFlag = false
        heir.returnProbability = 0
        heir.statusDetails = "Succeeded to the General Secretaryship"
        if game.startingPlayerCharacterTemplateId != nil {
            game.playerCharacterTemplateId = heir.templateId
        }
    }

    private func endHeir(board: inout NomenklaturaBoard, game: Game) {
        guard let id = board.heirRelationshipId else { return }
        game.successorRelationships.first { $0.id.uuidString == id }?.deactivate()
        board.heirRelationshipId = nil
    }

    // MARK: - The Cadre Reserve

    /// Top up a post's candidate list: when fewer than three people could
    /// take it, the Organization Department finds new names. Mutates the
    /// game — call from onAppear or turn processing, never a view body.
    func prepareCandidates(for postId: String, game: Game) {
        guard var board = ensureBoard(game: game),
              let post = NomenklaturaCatalog.post(postId), !post.isSidelining else { return }
        // Only a post you can fill: vacant, suspended, or held by an acting stopgap.
        if case .held = occupancy(of: postId, board: board, game: game), !isActing(postId: postId, board: board) { return }
        if !replenishReserve(for: post, board: &board, game: game).isEmpty {
            save(board, in: game)
        }
    }

    @discardableResult
    private func replenishReserve(for post: PostDefinition, board: inout NomenklaturaBoard, game: Game) -> [GameCharacter] {
        let shortfall = BalanceConfig.boardReserveMinCandidates - candidatePool(for: post, board: board, game: game).count
        guard shortfall > 0 else { return [] }
        return generateReserveCadres(count: shortfall, for: post, board: &board, game: game)
    }

    /// New cadres for the reserve: seeded names, a faction weighted toward
    /// the post's region, competence 30–80, no tail and no patron. They get
    /// no NPCRelationship rows until they hold a post (rows are N²).
    @discardableResult
    func generateReserveCadres(count: Int, for post: PostDefinition?,
                               board: inout NomenklaturaBoard, game: Game) -> [GameCharacter] {
        let room = BalanceConfig.boardReserveCharacterCap - game.characters.count
        let total = min(count, room)
        guard total > 0 else { return [] }

        var rng = game.rng
        defer { game.rng = rng }
        var usedNames = Set(game.characters.map(\.name))
        let usedTemplates = Set(game.characters.map(\.templateId))
        var created: [GameCharacter] = []

        for _ in 0..<total {
            repeat { board.reserveSerial += 1 } while usedTemplates.contains("reserve_\(board.reserveSerial)")
            let name = ReserveCadreNames.draw(avoiding: usedNames, using: &rng)
            usedNames.insert(name)

            let cadre = GameCharacter(templateId: "reserve_\(board.reserveSerial)", name: name,
                                      title: "Cadre of the Reserve", role: .neutral)
            cadre.positionTrack = post?.track
            cadre.personalityCompetent = Int.random(in: 30...80, using: &rng)
            cadre.personalityLoyal = Int.random(in: 40...75, using: &rng)
            cadre.personalityAmbitious = Int.random(in: 20...70, using: &rng)
            cadre.personalityParanoid = Int.random(in: 20...70, using: &rng)
            cadre.personalityRuthless = Int.random(in: 20...65, using: &rng)
            cadre.personalityCorrupt = Int.random(in: 10...60, using: &rng)
            cadre.disposition = Int.random(in: 40...60, using: &rng)
            cadre.aggressionLevel = Int.random(in: 20...50, using: &rng)
            cadre.factionId = reserveFaction(for: post, game: game, using: &rng)
            cadre.introducedTurn = game.turnNumber

            cadre.game = game
            game.characters.append(cadre)
            board.reserveIds.append(cadre.id.uuidString)
            created.append(cadre)
        }
        return created
    }

    /// Regional posts draw half their reserve from the regional bloc; the
    /// rest of the reserve follows faction strength.
    private func reserveFaction(for post: PostDefinition?, game: Game, using rng: inout SeededRNG) -> String? {
        let factions = game.factions.sorted { $0.factionId < $1.factionId }
        guard !factions.isEmpty else { return nil }
        if post?.group == .regions, factions.contains(where: { $0.factionId == "regional" }),
           Int.random(in: 1...100, using: &rng) <= 50 {
            return "regional"
        }
        let weights = factions.map { max(1, $0.power) }
        var roll = Int.random(in: 0..<weights.reduce(0, +), using: &rng)
        for (faction, weight) in zip(factions, weights) {
            if roll < weight { return faction.factionId }
            roll -= weight
        }
        return factions.last?.factionId
    }

    /// A reserve cadre who takes a post joins the relationship web.
    private func admitFromReserve(_ character: GameCharacter, board: inout NomenklaturaBoard, game: Game) {
        guard let index = board.reserveIds.firstIndex(of: character.id.uuidString) else { return }
        board.reserveIds.remove(at: index)
        // The in-memory reserve, not the saved one: cadres generated earlier
        // this turn are unsaved but still unposted.
        CharacterAgencyService.shared.initializeRelationships(for: character, excluding: Set(board.reserveIds), game: game)
    }

    private func seatSidelined(_ character: GameCharacter, in target: PostDefinition, board: inout NomenklaturaBoard, game: Game) {
        install(character, in: target, appointedBy: Self.playerPatron, alignment: 0, board: &board, game: game)
    }

    func record(_ message: String, title: String, character: GameCharacter, game: Game, kind: String) {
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

    func logEvent(_ summary: String, game: Game, kind: String, importance: Int, characterId: String? = nil) {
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
