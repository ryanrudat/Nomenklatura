//
//  PolitburoService.swift
//  Nomenklatura
//
//  The Politburo: the 24 who run the Party between plenums. The Standing
//  Committee is its inner core, so everyone on the Standing Committee is on
//  the Politburo; most of the Politburo is not on the Standing Committee.
//
//  Seats follow offices. The 24 are:
//  - the Chairman (you);
//  - the Standing Committee's seven: five full members and two candidates;
//  - the holders of the sixteen most senior posts who are not already on
//    the Standing Committee, in `seatPosts` order.
//  Nothing is stored. The membership is read from the Standing Committee
//  and the nomenklatura board as they stand, so an appointment, a dismissal,
//  a vacancy filled or a Congress's election changes it at once, and every
//  screen that draws the Politburo draws the change. A post left empty
//  passes its seat to the next office down; with too few holders, seats
//  stand vacant.
//
//  It sits every quarter (a turn is a quarter, standing for that quarter's
//  monthly meetings). The First Quarter's sitting is collective study; the
//  other three turn on the economy (`sitting(at:)`). Reads only; no RNG.
//

import Foundation

@MainActor
enum PolitburoService {
    /// Seats, the Chairman's included.
    static let size = 24

    /// Seats beyond the Chairman's.
    static var memberSeats: Int { size - 1 }

    enum Role: Equatable {
        /// A full, voting member of the Standing Committee.
        case standingCommittee
        /// A candidate member of the Standing Committee.
        case standingCandidate
        /// A member by office, outside the Standing Committee.
        case member
    }

    struct Member: Identifiable, Equatable {
        /// The character's templateId.
        let id: String
        let name: String
        let role: Role
        /// The office that carries the seat, for a member by office.
        let postId: String?
        let postTitle: String?

        var isOnStandingCommittee: Bool { role != .member }
    }

    /// The offices that carry a Politburo seat, most senior first: the
    /// leadership, the heads of the central departments, the largest regions,
    /// the armed forces and the ministries that hold the purse and the police.
    static let seatPosts: [String] = [
        "deputy_gs", "second_secretary", "premier", "state_protection", "foreign_minister",
        "gosplan_chair", "mpd_head",
        "org_department", "ideology_secretary", "general_department", "party_control",
        "region_capital", "region_industrial", "general_staff", "region_agricultural", "region_coastal",
        "internal_affairs", "finance", "capital_district", "youth_league", "trade_unions",
        "region_northern", "region_mountain", "region_border",
        "heavy_industry", "energy", "agriculture", "defense_industry",
        "first_deputy_protection", "border_troops", "party_daily", "broadcasting", "party_school"
    ]

    // MARK: - Membership

    /// The Politburo as it stands, the Chairman aside: the Standing
    /// Committee's full members, its candidates, then the members by office.
    static func members(game: Game) -> [Member] {
        var members: [Member] = []
        var seated: Set<String> = []
        func character(_ templateId: String) -> GameCharacter? {
            game.characters.first { $0.templateId == templateId && $0.isAlive }
        }

        if let committee = game.standingCommittee {
            for (ids, role) in [(committee.fullMemberIds, Role.standingCommittee),
                                (committee.candidateMemberIds, Role.standingCandidate)] {
                for templateId in ids where !seated.contains(templateId) {
                    guard let person = character(templateId) else { continue }
                    seated.insert(templateId)
                    members.append(Member(id: templateId, name: person.name, role: role,
                                          postId: nil, postTitle: post(heldBy: person, game: game)?.title))
                }
            }
        }

        let service = NomenklaturaService.shared
        for postId in seatPosts where members.count < memberSeats {
            guard let post = NomenklaturaCatalog.post(postId),
                  let holder = service.holder(of: postId, in: game),
                  holder.isAlive, holder.isActive, !seated.contains(holder.templateId) else { continue }
            seated.insert(holder.templateId)
            members.append(Member(id: holder.templateId, name: holder.name, role: .member,
                                  postId: postId, postTitle: post.title))
        }
        return members
    }

    /// The seat-carrying office a person holds, if any.
    private static func post(heldBy person: GameCharacter, game: Game) -> PostDefinition? {
        let service = NomenklaturaService.shared
        return NomenklaturaCatalog.posts.first { service.holder(of: $0.id, in: game)?.id == person.id }
    }

    /// Seats with no one to fill them.
    static func vacantSeats(game: Game) -> Int {
        max(0, memberSeats - members(game: game).count)
    }

    static func isMember(_ character: GameCharacter, game: Game) -> Bool {
        members(game: game).contains { $0.id == character.templateId }
    }

    // MARK: - Where it stands

    /// How many of the Politburo are with you, as the Central Committee count
    /// reads each of them (`NomenklaturaService.stanceScore`).
    static func standing(game: Game) -> (withYou: Int, against: Int, total: Int) {
        let members = members(game: game)
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game) else { return (0, 0, members.count) }
        var withYou = 0
        var against = 0
        for member in members {
            guard let person = game.characters.first(where: { $0.templateId == member.id }) else { continue }
            let score = service.stanceScore(of: person, board: board, game: game)
            if score >= BalanceConfig.ccWithYouThreshold { withYou += 1 }
            if score <= BalanceConfig.ccAgainstThreshold { against += 1 }
        }
        return (withYou, against, members.count)
    }

    // MARK: - Its sittings

    struct Sitting: Equatable {
        enum Kind: Equatable { case study, economy }
        let kind: Kind
        let turn: Int
        /// "Collective study", "The economy".
        let title: String
        /// What the quarter's sitting takes up.
        let business: String
    }

    /// The quarter's sitting. The First Quarter is collective study; the
    /// Second, Third and Fourth turn on the economy.
    static func sitting(at turn: Int, game: Game? = nil) -> Sitting {
        switch RevolutionaryCalendar.quarterFromTurn(turn) {
        case 1:
            let thought = game.flatMap { studiedThought(game: $0) }
            return Sitting(kind: .study, turn: turn, title: "Collective study",
                           business: thought.map { "The Politburo studies \($0)." }
                               ?? "The Politburo studies the Party's line for the year.")
        case 2:
            return Sitting(kind: .economy, turn: turn, title: "The economy",
                           business: "The Politburo takes the First Quarter's returns from the regions.")
        case 3:
            return Sitting(kind: .economy, turn: turn, title: "The economy",
                           business: "The Politburo reviews the Plan at the half-year.")
        default:
            return Sitting(kind: .economy, turn: turn, title: "The economy",
                           business: "The Politburo sets next year's economic work.")
        }
    }

    /// The most recent Thought written into the Party Constitution
    /// (LegacyService), which the study sitting takes up.
    static func studiedThought(game: Game) -> String? {
        SuccessionHandoverService.shared.record(in: game).chapters
            .last { $0.honors?.thought != nil }?.honors?.thought
    }
}
