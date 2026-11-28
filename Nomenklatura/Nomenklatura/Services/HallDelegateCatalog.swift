//
//  HallDelegateCatalog.swift
//  Nomenklatura
//

import Foundation
import SwiftData

/// A campaign's Hall occupants are ordinary GameCharacters. The list only
/// remembers their home seat and art assignment. It grants no office votes.
@MainActor
enum HallDelegateCatalog {
    struct Attendee {
        let seatID: String
        let character: GameCharacter
        let appearanceIndex: Int
        let postID: String
        let postTitle: String
    }

    private struct Entry: Codable {
        let characterID: UUID
        let homeSeatID: String
        let appearanceIndex: Int
        let initialRank: Int
    }

    private struct Occupant {
        let entry: Entry
        let character: GameCharacter
        let postID: String
        let postTitle: String
        let boardRank: Int?
    }

    private static let storageKey = "hall_delegate_catalog_v1"
    private static let sides = ["Left", "Right"]
    private static let frontSeats = sides.flatMap { side in
        (1...3).map { "Plenum_FrontDelegate_\(side)_\($0)" }
    }
    static let seatIDs = frontSeats + benchSeats("Inner", rows: 3, columns: 3)
        + benchSeats("Wing", rows: 4, columns: 4)

    /// These positions have a dedicated cutout whose original person may be
    /// taking the chair instead. The open spot is then filled by another member.
    private static let authoredSeats = [
        "Plenum_InnerDelegate_Left_2_2": "edwards",
        "Plenum_InnerDelegate_Left_3_1": "marshall",
        "Plenum_InnerDelegate_Left_3_2": "wallace",
        "Plenum_InnerDelegate_Left_3_3": "crawford",
        "Plenum_InnerDelegate_Right_3_1": "ozols",
        "Plenum_InnerDelegate_Right_3_2": "morozova",
        "Plenum_InnerDelegate_Right_3_3": "kadaris"
    ]

    private static func benchSeats(_ section: String, rows: Int, columns: Int) -> [String] {
        sides.flatMap { side in
            (1...rows).flatMap { row in
                (1...columns).map { "Plenum_\(section)Delegate_\(side)_\(row)_\($0)" }
            }
        }
    }

    private static func load(for game: Game) -> [Entry]? {
        guard let raw = game.variables[storageKey] else { return nil }
        return try? JSONDecoder().decode([Entry].self, from: Data(raw.utf8))
    }

    private static func eligible(_ character: GameCharacter, game: Game, factionIDs: Set<String>) -> Bool {
        character.isActive && character.templateId != game.playerCharacterTemplateId
            && NomenklaturaService.shared.isPoliticalActor(character)
            && character.factionId.map(factionIDs.contains) == true
            && character.positionIndex != nil
    }

    /// This is the mutating save/publish step. Running a pure snapshot never
    /// generates a new person, consumes RNG or rearranges the permanent list.
    static func ensureRoster(for game: Game) {
        guard game.playerCharacterTemplateId != nil, game.variables[storageKey] == nil,
              !game.factions.isEmpty else { return }
        let service = NomenklaturaService.shared
        guard var board = service.ensureBoard(game: game) else { return }
        let factionIDs = Set(game.factions.map(\.factionId))
        let order = service.castOrder(game)
        let existing = game.characters.filter { eligible($0, game: game, factionIDs: factionIDs) }.sorted {
            (-($0.positionIndex ?? 0), order[$0.id] ?? Int.max)
                < (-($1.positionIndex ?? 0), order[$1.id] ?? Int.max)
        }

        var seated: [String: GameCharacter] = [:]
        var selected: Set<UUID> = []
        for seat in seatIDs {
            guard let templateID = authoredSeats[seat],
                  let character = existing.first(where: { $0.templateId == templateID }) else { continue }
            seated[seat] = character
            selected.insert(character.id)
        }

        var remaining = existing.filter { !selected.contains($0.id) }
        let open = seatIDs.filter { seated[$0] == nil }
        if remaining.count < open.count {
            let juniors = ladder(for: game).filter { $0.index == 2 && $0.expandedTrack != .foreignAffairs }
            if !juniors.isEmpty {
                let shortfall = open.count - remaining.count
                let reserveIDs = Set(board.reserveIds)
                let availableReserves = game.characters.filter { character in
                    reserveIDs.contains(character.id.uuidString) && character.isActive
                        && character.positionIndex == nil
                        && character.factionId.map(factionIDs.contains) == true
                }.sorted { (order[$0.id] ?? Int.max) < (order[$1.id] ?? Int.max) }
                let existingRecruits = Array(availableReserves.prefix(shortfall))
                let generated = service.generateReserveCadres(count: shortfall - existingRecruits.count,
                                                              for: nil, board: &board, game: game)
                let recruits = existingRecruits + generated
                for (index, recruit) in recruits.enumerated() {
                    let post = juniors[index % juniors.count]
                    recruit.title = post.title
                    recruit.positionIndex = post.index
                    recruit.positionTrack = post.expandedTrack.rawValue
                    recruit.ageCategory = index.isMultiple(of: 3) ? "elderly" : "middle-aged"
                    if recruit.modelContext == nil { game.modelContext?.insert(recruit) }
                }
                if !recruits.isEmpty {
                    service.save(board, in: game)
                    service.recordCastOrder(game)
                    remaining.append(contentsOf: recruits)
                }
            }
        }

        for (seat, character) in zip(open, remaining) {
            seated[seat] = character
        }
        let entries = seatIDs.enumerated().compactMap { index, seat in
            seated[seat].map { character in
                Entry(characterID: character.id, homeSeatID: seat, appearanceIndex: index,
                      initialRank: character.positionIndex ?? 0)
            }
        }
        guard !entries.isEmpty, let data = try? JSONEncoder().encode(entries) else { return }
        game.variables[storageKey] = String(decoding: data, as: UTF8.self)
    }

    /// Read the occupied seats from current career state. Skipped occupants
    /// retain their saved appearance and can return after rehabilitation.
    static func attendees(for game: Game) -> [Attendee] {
        let service = NomenklaturaService.shared
        guard let entries = load(for: game), let board = service.board(in: game) else { return [] }
        let factionIDs = Set(game.factions.map(\.factionId))
        let people = Dictionary(game.characters.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let careerLadder = ladder(for: game)
        var seats: [String: Occupant] = [:]
        for entry in entries {
            guard let character = people[entry.characterID],
                  eligible(character, game: game, factionIDs: factionIDs),
                  let rank = character.positionIndex else { continue }
            let post = service.postId(heldBy: character, board: board, game: game).flatMap(NomenklaturaCatalog.post)
            let ladderID = "\(character.positionTrack ?? "shared")_\(rank)"
            let fallback = careerLadder.first { $0.id == ladderID }
            seats[entry.homeSeatID] = Occupant(
                entry: entry, character: character,
                postID: post?.id ?? fallback?.id ?? ladderID,
                postTitle: post?.title ?? character.title ?? fallback?.title ?? "Party Delegate",
                boardRank: post?.rank
            )
        }

        // A newly promoted official can be seen moving up to the front bench.
        // Their previous seat is taken by the delegate they displace.
        let promoted = seatIDs.compactMap { seats[$0] }.filter { occupant in
            guard let rank = occupant.boardRank else { return false }
            return rank >= 4 && rank > occupant.entry.initialRank
        }.sorted {
            (-($0.boardRank ?? 0), $0.entry.appearanceIndex)
                < (-($1.boardRank ?? 0), $1.entry.appearanceIndex)
        }
        let promotedIDs = Set(promoted.map { $0.character.id })
        let destinations = frontSeats.filter { seat in
            seats[seat].map { !promotedIDs.contains($0.character.id) } ?? true
        }
        let moving = promoted.filter { !frontSeats.contains($0.entry.homeSeatID) }
        for (occupant, destination) in zip(moving, destinations) {
            seats[occupant.entry.homeSeatID] = seats[destination]
            seats[destination] = occupant
        }

        return seatIDs.compactMap { seat in
            seats[seat].map { occupant in
                Attendee(seatID: seat, character: occupant.character,
                         appearanceIndex: occupant.entry.appearanceIndex,
                         postID: occupant.postID, postTitle: occupant.postTitle)
            }
        }
    }

    static func appearanceIndex(for character: GameCharacter, in game: Game) -> Int? {
        load(for: game)?.first { $0.characterID == character.id }?.appearanceIndex
    }

    private static func ladder(for game: Game) -> [LadderPosition] {
        (CampaignLoader.shared.loadCampaign(id: game.campaignId) ?? CampaignLoader.shared.currentCampaign()).ladder
    }
}
