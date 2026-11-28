import Foundation
import OSLog
import SwiftData

/// The seats the Unreal cast prototype follows. SwiftData remains the source of truth.
struct CastPrototypeRoster: Codable, Equatable {
    struct Seat: Codable, Equatable {
        let postID: String
        let postTitle: String
        let occupancy: String
        let acting: Bool
        let person: Person?
    }

    struct Person: Codable, Equatable {
        let id: String
        let templateID: String
        let name: String
        let appearance: Appearance
    }

    struct OfficeVisitor: Codable, Equatable {
        enum Rig: String, Codable {
            case valesk
            case vessa
            case generated
        }

        let person: Person
        let postTitle: String?
        let rank: SCRank?
        let rig: Rig
    }

    struct CommitteeMember: Codable, Equatable {
        let person: Person
        let rank: SCRank
        let postID: String?
        let postTitle: String?

        init(person: Person, rank: SCRank, postID: String? = nil, postTitle: String? = nil) {
            self.person = person
            self.rank = rank
            self.postID = postID
            self.postTitle = postTitle
        }
    }

    struct Appearance: Codable, Equatable {
        let version: Int
        let variant: Int
        let face: Int?
        let body: Int?
        let portraitIndex: Int?
        let authoredArt: Bool?

        init(version: Int, variant: Int, face: Int?, body: Int?,
             portraitIndex: Int? = nil, authoredArt: Bool? = nil) {
            self.version = version
            self.variant = variant
            self.face = face
            self.body = body
            self.portraitIndex = portraitIndex
            self.authoredArt = authoredArt
        }
    }

    struct HallAttendee: Codable, Equatable {
        let seatID: String
        let personID: String
        let templateID: String
        let name: String
        let factionID: String?
        let factionName: String
        let postID: String
        let postTitle: String
        let appearanceIndex: Int
        let appearanceVersion: Int?
        let portraitIndex: Int?
        let authoredArt: Bool?
    }

    struct Hall: Codable, Equatable {
        let session: HallSessionPresentation
        let attendees: [HallAttendee]
    }

    let version: Int
    let gameID: String
    let turn: Int
    let seats: [String: Seat]
    let hall: Hall?
    let committee: [CommitteeMember]?

    static let liveURL = URL.documentsDirectory
        .appendingPathComponent("CastPrototype", isDirectory: true)
        .appendingPathComponent("StandingCommitteeRoster.json")

    private static let logger = Logger(subsystem: "com.ryanrudat.Nomenklatura", category: "UnrealRoster")

    @MainActor
    static func snapshot(
        for game: Game, rehearsing: Bool = HallSessionPresentation.rehearsalEnabled
    ) -> CastPrototypeRoster? {
        var appearances = AppearanceCatalog(variables: game.variables)
        let session = HallSessionPresentation.snapshot(for: game, rehearsing: rehearsing)
        return makeSnapshot(for: game, appearances: &appearances, session: session)
    }

    /// The player uses a synthetic roster ID because the opening chairman
    /// is represented by the campaign, outside its NPC roster.
    @MainActor
    static func playerIdentity(for game: Game) -> String {
        playerIdentity(gameID: game.id.uuidString,
                       templateID: game.playerCharacterTemplateId ?? "unreal_preview_comrade")
    }

    private static func playerIdentity(gameID: String, templateID: String) -> String {
        "player:\(gameID):\(templateID)"
    }

    /// Resolves what publish would commit without mutating the game or its roster.
    @MainActor
    static func resolvedAppearances(
        for game: Game, rehearsing: Bool = HallSessionPresentation.rehearsalEnabled
    ) -> [String: Appearance] {
        var catalog = AppearanceCatalog(variables: game.variables)
        let session = HallSessionPresentation.snapshot(for: game, rehearsing: rehearsing)
        let roster = makeSnapshot(for: game, appearances: &catalog, session: session, allowUnnamedPlayer: true, allowBoardless: true)
        var result = catalog.resolved
        if let player = roster?.seats["plenum.chair"]?.person {
            result[player.id] = player.appearance
        }
        return result
    }

    @MainActor
    private static func makeSnapshot(
        for game: Game, appearances: inout AppearanceCatalog, session: HallSessionPresentation,
        allowUnnamedPlayer: Bool = false, allowBoardless: Bool = false
    ) -> CastPrototypeRoster? {
        let authoredTemplateID = game.playerCharacterTemplateId
        guard authoredTemplateID != nil || allowUnnamedPlayer else { return nil }
        let service = NomenklaturaService.shared
        let board = service.board(in: game)
        if board == nil && !allowBoardless { return nil }

        let id = game.id.uuidString
        let templateID = authoredTemplateID ?? "unreal_preview_comrade"
        let playerID = playerIdentity(gameID: id, templateID: templateID)
        let rulerName = SuccessionHandoverService.shared.record(in: game).currentRulerName
        let successor = game.characters.first {
            $0.templateId == templateID && $0.name == rulerName
                && $0.statusDetails == "Succeeded to the General Secretaryship"
        }
        let playerLook = AppearanceCatalog.Identity(id: successor?.id.uuidString ?? playerID, templateID: templateID)

        let posts = [
            ("committee.central_plan", "gosplan_chair"),
            ("committee.second_secretary", "second_secretary")
        ]
        var offices: [(seatID: String, postID: String, title: String, status: String, holder: GameCharacter?)] = []
        for (seatID, postID) in posts {
            guard let board else { continue }
            guard let post = NomenklaturaCatalog.post(postID) else { return nil }
            let holder: GameCharacter?
            let status: String
            switch service.occupancy(of: postID, board: board, game: game) {
            case .held(let character):
                status = "held"
                holder = character
            case .suspended(let character):
                status = "suspended"
                holder = character
            case .vacant:
                status = "vacant"
                holder = nil
            }
            offices.append((seatID, postID, post.title, status, holder))
        }

        let officeHolders = offices.compactMap(\.holder).map(appearanceIdentity)
        let heldOfficeIDs = offices.compactMap { office in
            office.status == "held" ? office.holder?.id.uuidString : nil
        }
        let officials = game.standingCommittee?.seatedOfficials(in: game) ?? []
        let delegates = session.phase == .inSession ? HallDelegateCatalog.attendees(for: game) : []
        let council = PolitburoService.members(game: game).compactMap { member in
            member.postId.flatMap { service.holder(of: $0, in: game) }
                ?? game.characters.first { $0.templateId == member.id && $0.isAlive }
        }
        // Office and seated members get priority over the large Hall crowd. A
        // change to a room's seat order cannot change the order of allocation.
        appearances.prepare([playerLook], avoiding: heldOfficeIDs)
        appearances.prepare(officeHolders, avoiding: heldOfficeIDs)
        appearances.prepare((officials.map(\.character) + council).map(appearanceIdentity), avoiding: heldOfficeIDs)
        appearances.prepare(delegates.map(\.character).map(appearanceIdentity), avoiding: heldOfficeIDs)

        let player = Person(id: playerID, templateID: templateID, name: rulerName,
                            appearance: appearances[playerLook])
        let chair = Seat(postID: "general_secretary", postTitle: "General Secretary", occupancy: "held",
                         acting: false, person: player)
        var seats = ["plenum.chair": chair]
        for office in offices {
            seats[office.seatID] = Seat(
                postID: office.postID,
                postTitle: office.title,
                occupancy: office.status,
                acting: office.status == "held" && (board.map { service.isActing(postId: office.postID, board: $0) } ?? false),
                person: office.holder.map { makePerson(for: $0, appearances: appearances) }
            )
        }
        var committee = officials.map { entry in
            let post = service.post(heldBy: entry.character, in: game)
            return CommitteeMember(person: makePerson(for: entry.character, appearances: appearances),
                                   rank: entry.rank, postID: post?.id, postTitle: post?.title ?? entry.character.title)
        }
        if let rank = game.standingCommittee?.playerSCRank {
            let seat = committee.firstIndex { $0.rank <= rank } ?? committee.endIndex
            committee.insert(CommitteeMember(person: player, rank: rank, postID: chair.postID,
                                             postTitle: chair.postTitle), at: seat)
        }
        let attending = delegates.map { entry in
            let person = entry.character
            let look = appearances[appearanceIdentity(for: person)]
            let factionName = game.factions.first { $0.factionId == person.factionId }?.name ?? "Unaffiliated"
            return HallAttendee(
                seatID: entry.seatID, personID: person.id.uuidString, templateID: person.templateId,
                name: person.name, factionID: person.factionId, factionName: factionName,
                postID: entry.postID, postTitle: entry.postTitle, appearanceIndex: entry.appearanceIndex,
                appearanceVersion: look.version, portraitIndex: look.portraitIndex, authoredArt: look.authoredArt
            )
        }
        let hall = Hall(session: session, attendees: attending)
        return CastPrototypeRoster(version: 1, gameID: id, turn: game.turnNumber,
                                   seats: seats, hall: hall, committee: committee)
    }

    /// The visitor picker projects saved NPC state without assigning new appearances
    /// or generating candidates. The third entry is available when the save has a
    /// physically summonable reserve with a saved identity and compatible artwork.
    @MainActor
    static func officeVisitors(for game: Game) -> [OfficeVisitor] {
        guard game.currentStatus == .active else { return [] }

        let appearances = AppearanceCatalog(variables: game.variables)
        let service = NomenklaturaService.shared
        let committee = game.standingCommittee?.seatedOfficials(in: game) ?? []
        let active = game.characters.filter {
            $0.isActive && $0.isAlive && $0.templateId != game.playerCharacterTemplateId
        }

        func row(_ character: GameCharacter, look: Appearance, rig: OfficeVisitor.Rig) -> OfficeVisitor {
            let person = Person(id: character.id.uuidString, templateID: character.templateId,
                                name: character.name, appearance: look)
            let post = service.post(heldBy: character, in: game)?.title ?? character.title
            let rank = committee.first(where: { $0.character.id == character.id })?.rank
            return OfficeVisitor(person: person, postTitle: post, rank: rank, rig: rig)
        }

        let named: [(String, OfficeVisitor.Rig)] = [("wallace", .valesk), ("kirillova", .vessa)]
        var visitors = named.compactMap { template, rig -> OfficeVisitor? in
            let matches = active.filter { $0.templateId == template }.sorted {
                ($0.introducedTurn, $0.id.uuidString) < ($1.introducedTurn, $1.id.uuidString)
            }
            guard let character = matches.first(where: {
                appearances.storedAppearance(for: $0.id.uuidString)?.authoredArt != false
            }) else { return nil }
            let look = appearances.storedAppearance(for: character.id.uuidString)
                ?? Appearance(version: 3, variant: 0, face: nil, body: nil, authoredArt: true)
            return row(character, look: look, rig: rig)
        }

        let generated = active.compactMap { character -> (GameCharacter, Int, Appearance)? in
            let prefix = "reserve_"
            guard character.templateId.hasPrefix(prefix),
                  let serial = Int(character.templateId.dropFirst(prefix.count)),
                  let look = appearances.storedAppearance(for: character.id.uuidString),
                  look.portraitIndex != nil || (look.face != nil && look.body != nil) else { return nil }
            return (character, serial, look)
        }.min {
            ($0.0.introducedTurn, $0.1, $0.0.id.uuidString) < ($1.0.introducedTurn, $1.1, $1.0.id.uuidString)
        }
        if let (character, _, look) = generated {
            visitors.append(row(character, look: look, rig: .generated))
        }
        return visitors
    }

    private static func appearanceIdentity(for character: GameCharacter) -> AppearanceCatalog.Identity {
        AppearanceCatalog.Identity(id: character.id.uuidString, templateID: character.templateId)
    }

    private static func makePerson(for character: GameCharacter, appearances: AppearanceCatalog) -> Person {
        let identity = appearanceIdentity(for: character)
        return Person(id: identity.id, templateID: identity.templateID, name: character.name,
                      appearance: appearances[identity])
    }

    @MainActor
    @discardableResult
    static func publish(
        for game: Game, to url: URL, rehearsing: Bool = HallSessionPresentation.rehearsalEnabled
    ) throws -> Bool {
        try publish(for: game, context: game.modelContext, to: url, rehearsing: rehearsing)
    }

    @MainActor
    private static func publish(
        for game: Game, context: ModelContext?, to url: URL?, rehearsing: Bool,
        allowUnnamedPlayer: Bool = false
    ) throws -> Bool {
        guard game.playerCharacterTemplateId != nil || allowUnnamedPlayer else { return false }
        let session = HallSessionPresentation.snapshot(for: game, rehearsing: rehearsing)
        if session.phase == .inSession || (rehearsing && session.phase == .called) {
            HallDelegateCatalog.ensureRoster(for: game)
        }
        var appearances = AppearanceCatalog(variables: game.variables)
        guard let roster = makeSnapshot(for: game, appearances: &appearances, session: session,
                                        allowUnnamedPlayer: allowUnnamedPlayer, allowBoardless: url == nil) else { return false }

        if appearances.changed {
            game.variables[AppearanceCatalog.storageKey] = try appearances.encoded()
        }
        try context?.save()
        guard let url else { return true }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(roster)

        if (try? Data(contentsOf: url)) != data {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        }
        return true
    }

    #if DEBUG && targetEnvironment(simulator)
    @MainActor
    static func prepareSharedWalkFixtureAppearance(for visitor: GameCharacter, in game: Game) throws {
        var catalog = AppearanceCatalog(variables: game.variables)
        // Index 37 has a matching side rig in the shared-walk rehearsal.
        catalog.prepare([appearanceIdentity(for: visitor)], avoiding: [], preferredPortrait: 37)
        if catalog.changed {
            game.variables[AppearanceCatalog.storageKey] = try catalog.encoded()
        }
    }

    @MainActor
    static func publishStartupPreview(for game: Game, to url: URL) throws -> Bool {
        try publish(for: game, context: game.modelContext, to: url, rehearsing: false,
                    allowUnnamedPlayer: true)
    }
    #endif

    @MainActor
    @discardableResult
    static func publishCommitted(for game: Game, context: ModelContext) -> Bool {
        do {
            // Unnamed campaigns keep the same visual identities in their save.
            // The live Unreal bridge still follows the opted-in named campaign.
            let liveExport = game.playerCharacterTemplateId != nil
            return try publish(
                for: game, context: context, to: liveExport ? liveURL : nil,
                rehearsing: HallSessionPresentation.rehearsalEnabled, allowUnnamedPlayer: !liveExport
            )
        } catch {
            logger.error("Could not save cast appearances: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

}

/// Persist once per person, independent of their office, room and seat. A
/// reserved authored portrait is never available to generated characters.
private struct AppearanceCatalog {
    typealias Appearance = CastPrototypeRoster.Appearance

    struct Identity {
        let id: String
        let templateID: String
    }

    private struct Entry: Codable {
        let templateID: String
        let appearance: Appearance
    }

    static let storageKey = "cast_prototype_appearances_v3"
    private static let legacyStorageKey = "cast_prototype_appearances_v2"
    private static let portraitCount = 56
    private static let authoredPortraits = [
        "fletcher": 0, "steinmetz": 1, "graham": 5, "lincoln": 8, "sheridan": 31
    ]
    private static let dedicatedArt: Set<String> = [
        "ozols", "wallace", "marshall", "morozova", "polzin", "crawford", "kowalski",
        "edwards", "kadaris", "brenner", "kirillova", "bodine"
    ]
    private static let reservedPortraits = Set(authoredPortraits.values).union([3, 20, 26, 32])
    private static let faceCount = 4
    private static let bodyCount = 4

    private var assignments: [String: Entry]
    private let legacy: [String: Appearance]
    private var usedPortraits: Set<Int>
    private var usedAuthoredArt: Set<String>
    private(set) var changed = false

    init(variables: [String: String]) {
        assignments = Self.decode([String: Entry].self, from: variables[Self.storageKey]) ?? [:]
        legacy = Self.decode([String: Appearance].self, from: variables[Self.legacyStorageKey]) ?? [:]
        usedPortraits = Set(assignments.values.compactMap { $0.appearance.portraitIndex })
        usedAuthoredArt = Set(assignments.values.filter { $0.appearance.authoredArt == true }.map(\.templateID))
    }

    var resolved: [String: Appearance] { assignments.mapValues(\.appearance) }

    func storedAppearance(for id: String) -> Appearance? {
        assignments[id]?.appearance ?? legacy[id]
    }

    subscript(identity: Identity) -> Appearance {
        assignments[identity.id]?.appearance
            ?? Appearance(version: 3, variant: 0, face: nil, body: nil, authoredArt: false)
    }

    mutating func prepare(
        _ identities: [Identity], avoiding officeIDs: [String], preferredPortrait: Int? = nil
    ) {
        for identity in identities.sorted(by: { $0.id < $1.id }) where assignments[identity.id] == nil {
            let fixedPortrait = Self.authoredPortraits[identity.templateID]
            let hasAuthoredArt = fixedPortrait != nil || Self.dedicatedArt.contains(identity.templateID)
            let authored = hasAuthoredArt && usedAuthoredArt.insert(identity.templateID).inserted
            let preferred = preferredPortrait.flatMap { index in
                (0..<Self.portraitCount).contains(index)
                    && !Self.reservedPortraits.contains(index)
                    && !usedPortraits.contains(index) ? index : nil
            }
            let portrait = authored ? fixedPortrait : (preferred ?? nextPortrait(for: identity.id))
            if let portrait { usedPortraits.insert(portrait) }

            let fallback = legacy[identity.id] ?? legacyAppearance(for: identity.id, avoiding: officeIDs)
            let look = Appearance(version: 3, variant: fallback.variant, face: fallback.face, body: fallback.body,
                                  portraitIndex: portrait, authoredArt: authored)
            assignments[identity.id] = Entry(templateID: identity.templateID, appearance: look)
            changed = true
        }
    }

    private func nextPortrait(for id: String) -> Int? {
        let start = Int(stableHash(id + ":portrait") % UInt64(Self.portraitCount))
        return (0..<Self.portraitCount)
            .map { (start + $0) % Self.portraitCount }
            .first { !Self.reservedPortraits.contains($0) && !usedPortraits.contains($0) }
    }

    private func legacyAppearance(for id: String, avoiding officeIDs: [String]) -> Appearance {
        // Retain version-two face and body metadata for earlier readers and saves.
        let startFace = Int((stableHash(id + ":face") >> 32) % UInt64(Self.faceCount))
        let startBody = Int((stableHash(id + ":body") >> 32) % UInt64(Self.bodyCount))
        let prior = legacy.merging(resolved) { _, upgraded in upgraded }
        let officeLooks = officeIDs.compactMap { prior[$0] }
        let option = (0..<Self.faceCount).flatMap { faceOffset in
            (0..<Self.bodyCount).map { bodyOffset in
                (face: (startFace + faceOffset) % Self.faceCount,
                 body: (startBody + bodyOffset) % Self.bodyCount)
            }
        }.min { lhs, rhs in
            Self.usage(face: lhs.face, body: lhs.body, in: prior.values, avoiding: officeLooks)
                < Self.usage(face: rhs.face, body: rhs.body, in: prior.values, avoiding: officeLooks)
        } ?? (face: startFace, body: startBody)
        return Appearance(version: 2, variant: Int(stableHash(id) % 3), face: option.face, body: option.body)
    }

    private static func usage(
        face: Int, body: Int, in appearances: Dictionary<String, Appearance>.Values,
        avoiding officeLooks: [Appearance]
    ) -> (combination: Int, sharedOfficeFeatures: Int, face: Int, body: Int) {
        let shared = officeLooks.reduce(0) { count, look in
            count + (look.face == face ? 1 : 0) + (look.body == body ? 1 : 0)
        }
        var counts = (combination: 0, sharedOfficeFeatures: shared, face: 0, body: 0)
        for appearance in appearances {
            let sameFace = appearance.face == face
            let sameBody = appearance.body == body
            if sameFace { counts.face += 1 }
            if sameBody { counts.body += 1 }
            if sameFace && sameBody { counts.combination += 1 }
        }
        return counts
    }

    private static func decode<T: Decodable>(_ type: T.Type, from value: String?) -> T? {
        value.flatMap { try? JSONDecoder().decode(type, from: Data($0.utf8)) }
    }

    func encoded() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(assignments), as: UTF8.self)
    }
}

private func stableHash(_ value: String) -> UInt64 {
    // Swift's Hasher uses a process-specific seed.
    value.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { hash, byte in
        (hash ^ UInt64(byte)) &* 1_099_511_628_211
    }
}
