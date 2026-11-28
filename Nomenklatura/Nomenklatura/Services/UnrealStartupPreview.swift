#if DEBUG && targetEnvironment(simulator)
import Foundation
import SwiftData
import SwiftUI

/// Runs the local Unreal Editor's preview term in a separate SwiftData store.
@MainActor
final class UnrealStartupPreview {
    static let launchArgument = "-unreal-startup-preview"
    private static let protocolVersion = 1
    private static let requestKey = "unreal_startup_preview_request_id"
    private static let appointmentReceiptsKey = "unreal_organization_appointment_receipts"
    private static let rosterName = "StandingCommitteeRoster.json"
    private static let profileVariable = "NOMENKLATURA_PREVIEW_PROFILE"
    private static let sharedWalkProfile = "shared-walk-test"
    private static let sharedWalkSeedVariable = "NOMENKLATURA_SHARED_WALK_SEED"

    private struct Request: Decodable {
        let version: Int
        let id: UUID
        let action: String
        let templateID: String?
        let factionID: String?
        let gameID: UUID?
        let turn: Int?
        let postID: String?
        let candidateID: UUID?
    }

    private struct Report: Encodable {
        let version = UnrealStartupPreview.protocolVersion
        let id: UUID?
        let action: String?
        let state: String
        let term: Term?
        let error: String?
        var factions: [FactionBrief]? = nil
        var candidates: [CandidateBrief]? = nil
        var board: OrganizationBoard? = nil
        var appointment: AppointmentReceipt? = nil
        var committee: CommitteeDisplay? = nil
        var officeVisitors: [CastPrototypeRoster.OfficeVisitor]? = nil
    }

    private struct CommitteeDisplay: Encodable {
        enum State: String, Encodable {
            case idle
            case agenda
            case result
        }

        let gameID: UUID
        let turn: Int
        let state: State
        let voteRule = "Weighted AYE must exceed NAY. Ties fail. Abstentions count for neither side."
        var title: String? = nil
        var motionBody: String? = nil
        var motionEffect: String? = nil
        var recordDate: String? = nil
        var minutesText: String? = nil
        var votesFor: Int? = nil
        var votesAgainst: Int? = nil
        var abstentions: Int? = nil
        var passed: Bool? = nil
    }

    private struct OrganizationBoard: Encodable {
        let gameID: UUID
        let turn: Int
        let hours: Int
        let posts: [OrganizationPost]
        let selectedPostID: String?
        let candidates: [OrganizationCandidate]
    }

    private struct OrganizationPost: Encodable {
        let id: String
        let title: String
        let group: String
        let occupancy: String
        let acting: Bool
        let holderID: UUID?
        let holderName: String?
        let hoursCost: Int
        let committeeBypass: Bool
        let ccVotes: Int
        let canAppoint: Bool
    }

    private struct OrganizationCandidate: Encodable {
        let id: UUID
        let templateID: String
        let name: String
        let kind: String
        let factionName: String
        let currentPostID: String?
        let currentPostTitle: String?
        let competence: Int
        let stanceAfter: Int
        let votesNow: Int
        let votesAfterCongress: Int
    }

    /// Stored in the same save as the move so retrying after an editor or
    /// simulator restart never spends the player's Hours a second time.
    private struct AppointmentReceipt: Codable {
        let turn: Int
        let postID: String
        let candidateID: UUID
        let message: String
    }

    private struct Term: Encodable {
        let gameID: UUID
        let turn: Int
        let templateID: String?
        let factionID: String
        let name: String
        let date: String
        let roster = UnrealStartupPreview.rosterName
    }

    private struct FactionBrief: Encodable {
        let id: String
        let name: String
        let subtitle: String
        let ability: String?
        let vulnerability: String?

        init(_ faction: PlayerFactionConfig) {
            id = faction.id
            name = faction.name
            subtitle = faction.subtitle
            ability = faction.specialAbility?.name
            vulnerability = faction.vulnerability?.name
        }
    }

    private struct CandidateBrief: Encodable {
        let templateID: String
        let name: String
        let office: String
        let factionID: String
        let pitch: String
        let vacates: String?
        let patron: String?
        let officialPortrait: String?

        init(_ candidate: LeaderCandidate) {
            templateID = candidate.id
            name = candidate.name
            office = candidate.office
            factionID = candidate.factionId
            pitch = candidate.pitch
            vacates = candidate.vacates
            patron = candidate.patron
            officialPortrait = candidate.officialPortrait
        }
    }

    private enum MailboxError: LocalizedError {
        case unsupportedVersion
        case invalidAction
        case unavailableLeader
        case wrongLeaderFaction
        case unavailableFaction
        case noSavedTerm
        case mismatchedRequest
        case incompleteRoster
        case mismatchedOrganizationTerm
        case mismatchedOrganizationTurn
        case unavailablePost
        case unavailableAppointee
        case repeatedAppointmentID
        case appointmentRejected(String)
        case invalidProfile

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion: "The startup preview protocol version differs."
            case .invalidAction: "This action is unavailable in the preview."
            case .unavailableLeader: "This candidate is unavailable in the current campaign."
            case .wrongLeaderFaction: "This candidate starts with their own faction."
            case .unavailableFaction: "Choose one of the campaign's factions."
            case .noSavedTerm: "There is no preview term to resume."
            case .mismatchedRequest: "This request ID already belongs to a different term."
            case .incompleteRoster: "Swift could not export the preview term's roster."
            case .mismatchedOrganizationTerm: "This register belongs to another term. Reopen the Organization Department."
            case .mismatchedOrganizationTurn: "This register is out of date. Reopen the post before appointing."
            case .unavailablePost: "This post is unavailable in the Organization Department."
            case .unavailableAppointee: "This candidate is no longer eligible for the post."
            case .repeatedAppointmentID: "This request ID already belongs to a different appointment."
            case .appointmentRejected(let message): message
            case .invalidProfile: "The preview profile must use 1–64 ASCII letters, digits, or hyphens."
            }
        }
    }

    let directory: URL
    private let container: ModelContainer
    private var lastRequest: Data?

    init(directory: URL? = nil) throws {
        let directory = try directory ?? Self.defaultDirectory()
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let schema = Schema(versionedSchema: NomenklaturaSchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, url: directory.appendingPathComponent("PreviewTerm.store"))
        container = try ModelContainer(for: schema, migrationPlan: NomenklaturaMigrationPlan.self,
                                       configurations: [configuration])
        container.mainContext.autosaveEnabled = false
    }

    private static func defaultDirectory() throws -> URL {
        let root = URL.documentsDirectory.appendingPathComponent("CastStartupPreview", isDirectory: true)
        guard let profile = ProcessInfo.processInfo.environment[profileVariable] else { return root }
        let chars = profile.utf8
        guard (1...64).contains(chars.count), chars.allSatisfy({
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
        }) else { throw MailboxError.invalidProfile }
        return root.appendingPathComponent("profiles", isDirectory: true)
            .appendingPathComponent(profile, isDirectory: true)
    }

    func run() async throws {
        let game = try latestGame()
        if let game {
            try seedSharedWalkFixture(in: game)
        }
        try reportStatus(term: game.map(publish), board: game.flatMap(organizationBoard(for:)),
                         committee: game.flatMap(committeeDisplay(for:)),
                         officeVisitors: game.map(CastPrototypeRoster.officeVisitors(for:)))
        while !Task.isCancelled {
            try processRequest()
            try await Task.sleep(for: .milliseconds(275))
        }
    }

    private func seedSharedWalkFixture(in game: Game) throws {
        let environment = ProcessInfo.processInfo.environment
        let fixtureDirectory = URL.documentsDirectory.appendingPathComponent("CastStartupPreview/profiles")
            .appendingPathComponent(Self.sharedWalkProfile)
        guard environment[Self.profileVariable] == Self.sharedWalkProfile,
              environment[Self.sharedWalkSeedVariable] == "1",
              directory.standardizedFileURL.path == fixtureDirectory.standardizedFileURL.path,
              game.currentStatus == .active,
              !game.characters.contains(where: { $0.templateId.hasPrefix("reserve_") }) else { return }

        let service = NomenklaturaService.shared
        guard var board = service.board(in: game),
              let cadre = service.generateReserveCadres(count: 1, for: nil, board: &board, game: game).first else { return }
        service.save(board, in: game)
        try CastPrototypeRoster.prepareSharedWalkFixtureAppearance(for: cadre, in: game)
        // The roster publisher commits this together with the saved look.
    }

    private func processRequest() throws {
        let url = directory.appendingPathComponent("Request.json")
        guard let data = try? Data(contentsOf: url), data.count <= 4_096, data != lastRequest,
              let request = try? JSONDecoder().decode(Request.self, from: data) else { return }
        let result: Report
        do {
            guard request.version == Self.protocolVersion else { throw MailboxError.unsupportedVersion }
            switch request.action {
            case "organization_post", "organization_appoint":
                result = try organize(request)
            default:
                result = try ready(request, game: requestedGame(request))
            }
        } catch {
            container.mainContext.rollback()
            result = Report(id: request.id, action: request.action, state: "error", term: nil,
                            error: error.localizedDescription)
        }
        try write(result, named: "Response.json")
        lastRequest = data
    }

    private func requestedGame(_ request: Request) throws -> Game {
        switch request.action {
        case "continue":
            guard let game = try latestGame() else { throw MailboxError.noSavedTerm }
            return game
        case "start":
            return try startGame(request)
        default:
            throw MailboxError.invalidAction
        }
    }

    private func ready(
        _ request: Request, game: Game, postID: String? = nil, appointment: AppointmentReceipt? = nil
    ) throws -> Report {
        let term = try publish(game)
        let summary = organizationBoard(for: game)
        let committee = committeeDisplay(for: game)
        let officeVisitors = CastPrototypeRoster.officeVisitors(for: game)
        try reportStatus(term: term, board: summary, committee: committee, officeVisitors: officeVisitors)
        let board = postID.flatMap { organizationBoard(for: game, postID: $0) } ?? summary
        return Report(id: request.id, action: request.action, state: "ready", term: term, error: nil,
                      board: board, appointment: appointment, committee: committee, officeVisitors: officeVisitors)
    }

    private func organize(_ request: Request) throws -> Report {
        guard let game = try latestGame(), request.gameID == game.id, game.currentStatus == .active else {
            throw MailboxError.mismatchedOrganizationTerm
        }
        guard let postID = request.postID, let post = NomenklaturaCatalog.post(postID) else {
            throw MailboxError.unavailablePost
        }

        if request.action == "organization_appoint" {
            let receipt = try appoint(request, to: post, game: game)
            return try ready(request, game: game, postID: postID, appointment: receipt)
        }
        guard request.turn == game.turnNumber else { throw MailboxError.mismatchedOrganizationTurn }
        NomenklaturaService.shared.prepareCandidates(for: postID, game: game)
        return try ready(request, game: game, postID: postID)
    }

    private func appoint(_ request: Request, to post: PostDefinition, game: Game) throws -> AppointmentReceipt {
        guard let candidateID = request.candidateID else { throw MailboxError.unavailableAppointee }
        let receipts = game.variables[Self.appointmentReceiptsKey]
        var ledger = try receipts.map {
            try JSONDecoder().decode([String: AppointmentReceipt].self, from: Data($0.utf8))
        } ?? [:]
        let key = request.id.uuidString
        if let receipt = ledger[key] {
            guard receipt.turn == request.turn, receipt.postID == post.id, receipt.candidateID == candidateID else {
                throw MailboxError.repeatedAppointmentID
            }
            return receipt
        }
        guard request.turn == game.turnNumber else { throw MailboxError.mismatchedOrganizationTurn }
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game), organizationPost(post, board: board, game: game).canAppoint else {
            throw MailboxError.unavailablePost
        }
        guard let character = service.candidatePool(for: post, board: board, game: game).first(where: {
            $0.id == candidateID
        }) else { throw MailboxError.unavailableAppointee }

        let result = service.appoint(character, to: post.id, game: game)
        guard result.success else { throw MailboxError.appointmentRejected(result.message) }
        let receipt = AppointmentReceipt(turn: game.turnNumber, postID: post.id, candidateID: character.id,
                                         message: result.message)
        ledger[key] = receipt
        game.variables[Self.appointmentReceiptsKey] = String(decoding: try JSONEncoder().encode(ledger), as: UTF8.self)
        return receipt
    }

    private func organizationBoard(for game: Game) -> OrganizationBoard? {
        organizationBoard(for: game, postID: nil)
    }

    private func organizationBoard(for game: Game, postID: String?) -> OrganizationBoard? {
        let service = NomenklaturaService.shared
        guard let board = service.board(in: game) else { return nil }
        let posts = NomenklaturaCatalog.posts.map { organizationPost($0, board: board, game: game) }
        let candidates: [OrganizationCandidate]
        if let postID, posts.contains(where: { $0.id == postID && $0.canAppoint }) {
            candidates = service.candidates(for: postID, board: board, game: game).map { candidate in
                let character = candidate.character
                let currentPost = candidate.currentPostId.flatMap(NomenklaturaCatalog.post)
                return OrganizationCandidate(
                    id: character.id, templateID: character.templateId, name: character.name, kind: candidate.kind.displayName,
                    factionName: game.factions.first(where: { $0.factionId == character.factionId })?.name ?? "Unaffiliated",
                    currentPostID: currentPost?.id, currentPostTitle: currentPost?.title,
                    competence: character.personalityCompetent, stanceAfter: candidate.stanceAfter,
                    votesNow: candidate.deltaNow, votesAfterCongress: candidate.deltaAfterCongress
                )
            }
        } else {
            candidates = []
        }
        return OrganizationBoard(gameID: game.id, turn: game.turnNumber, hours: game.actionPoints,
                                 posts: posts, selectedPostID: postID, candidates: candidates)
    }

    private func organizationPost(_ post: PostDefinition, board: NomenklaturaBoard, game: Game) -> OrganizationPost {
        let service = NomenklaturaService.shared
        let occupancy: String
        let holder: GameCharacter?
        switch service.occupancy(of: post.id, board: board, game: game) {
        case .held(let character):
            occupancy = "held"
            holder = character
        case .suspended(let character):
            occupancy = "suspended"
            holder = character
        case .vacant:
            occupancy = "vacant"
            holder = nil
        }
        let acting = occupancy == "held" && service.isActing(postId: post.id, board: board)
        return OrganizationPost(id: post.id, title: post.title, group: post.group.rawValue, occupancy: occupancy,
                                acting: acting, holderID: holder?.id, holderName: holder?.name,
                                hoursCost: service.apCost(forAppointingTo: post),
                                committeeBypass: service.appointmentBypassesCommittee(post, game: game),
                                ccVotes: post.ccVotes, canAppoint: !post.isSidelining && (occupancy != "held" || acting))
    }

    private func startGame(_ request: Request) throws -> Game {
        let campaign = CampaignLoader.shared.currentCampaign()
        let factions = campaign.playerFactions ?? PlayerFactionConfig.allFactions
        let factionID: String
        if let id = request.templateID {
            let candidates = LeaderCandidate.candidates(PlayableChair.allCases.map(\.rawValue),
                                                        in: campaign, factions: factions)
            guard let candidate = candidates.first(where: { $0.id == id }) else {
                throw MailboxError.unavailableLeader
            }
            guard request.factionID == nil || request.factionID == candidate.factionId else {
                throw MailboxError.wrongLeaderFaction
            }
            factionID = candidate.factionId
        } else {
            guard let id = request.factionID, factions.contains(where: { $0.id == id }) else {
                throw MailboxError.unavailableFaction
            }
            factionID = id
        }

        if let existing = try previewGames().first(where: { $0.variables[Self.requestKey] == request.id.uuidString }) {
            guard existing.startingPlayerCharacterTemplateId == request.templateID,
                  existing.playerFactionId == factionID else { throw MailboxError.mismatchedRequest }
            return existing
        }

        let game = GameBootstrapService.shared.createNewGame(
            campaignId: RepublicContent.campaignId, factionId: factionID, modelContext: container.mainContext,
            generateCodexWelcome: false, turnLoop: .today, playerCharacterTemplateId: request.templateID
        )
        game.variables[Self.requestKey] = request.id.uuidString
        try container.mainContext.save()
        return game
    }

    private func previewGames() throws -> [Game] {
        let games = try container.mainContext.fetch(FetchDescriptor<Game>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
        return games.filter { $0.variables[Self.requestKey] != nil && RepublicContent.isCurrent($0) }
    }

    private func latestGame() throws -> Game? {
        try previewGames().first
    }

    private func publish(_ game: Game) throws -> Term {
        guard let factionID = game.playerFactionId,
              try CastPrototypeRoster.publishStartupPreview(for: game, to: directory.appendingPathComponent(Self.rosterName)) else {
            throw MailboxError.incompleteRoster
        }
        return Term(gameID: game.id, turn: game.turnNumber, templateID: game.playerCharacterTemplateId,
                    factionID: factionID, name: SuccessionHandoverService.shared.record(in: game).currentRulerName,
                    date: RevolutionaryCalendar.formatTurnWithQuarter(game.turnNumber))
    }

    private func committeeDisplay(for game: Game) -> CommitteeDisplay? {
        guard let committee = game.standingCommittee else { return nil }
        let pending = committee.pendingAgenda.filter { !$0.hasBeenVoted }
        if let item = pending.max(by: { committeePriority($0.priority) < committeePriority($1.priority) }) {
            return CommitteeDisplay(gameID: game.id, turn: game.turnNumber, state: .agenda, title: item.title,
                                    motionBody: item.description, motionEffect: committeeMotionEffect(item, game: game))
        }

        let idle = CommitteeDisplay(gameID: game.id, turn: game.turnNumber, state: .idle)
        let minutes = committee.meetingMinutes
        // Minutes hold the counts and outcome, while the law verdict holds
        // a display name. Old saves have no shared agenda identifier.
        guard let latest = minutes.last,
              let verdict = LawDeskService.verdicts(game: game).last,
              verdict.turn == latest.turnHeld,
              minutes.lazy.filter({ $0.turnHeld == latest.turnHeld }).prefix(2).count == 1 else {
            return idle
        }

        let outcome: CommitteeDecision.DecisionOutcome = verdict.passed ? .approved : .rejected
        let matches = latest.decisionsReached.filter {
            $0.outcome == outcome &&
            $0.votingRecord.votesFor == verdict.votesFor &&
            $0.votingRecord.votesAgainst == verdict.votesAgainst
        }
        guard !matches.isEmpty else { return idle }

        // Several items can receive the same Aye/Nay count. A unique match is
        // required to attribute any supporting detail to this archived vote.
        let decision = matches.count == 1 ? matches.first : nil
        return CommitteeDisplay(gameID: game.id, turn: game.turnNumber, state: .result, title: verdict.lawName,
                                recordDate: RevolutionaryCalendar.formatTurnWithQuarter(latest.turnHeld),
                                minutesText: decision?.narrativeSummary,
                                votesFor: verdict.votesFor, votesAgainst: verdict.votesAgainst,
                                abstentions: decision?.votingRecord.abstentions, passed: verdict.passed)
    }

    private func committeeMotionEffect(_ item: CommitteeAgendaItem, game: Game) -> String? {
        let direct = item.effects.filter { $0.value != 0 }
        if !direct.isEmpty {
            return "If adopted, \(StatDescriptions.changeList(direct))."
        }
        guard let lawID = item.relatedLawId, let rawState = item.proposedLawState,
              let state = LawState(rawValue: rawState),
              let law = game.laws.first(where: { $0.lawId == lawID }) else {
            return nil
        }
        if let effect = LawDeskService.ruleChange(law: law, newState: state, game: game) {
            return effect
        }
        let sitting = LawDeskService.nextSittingTurn(game: game) ?? game.turnNumber
        let consequences = StandingCommitteeService.shared.scheduledLawConsequences(
            law: law, newState: state, chairmanSponsored: item.sponsorId == nil, turn: sitting, game: game
        )
        guard let effect = consequences.first else { return nil }
        let delay = LawDeskService.quartersText(effect.triggerTurn - sitting)
        let changes = (effect.statEffects ?? [:]).filter { $0.value != 0 }
        let schedule = "\(effect.description) after \(delay)."
        return changes.isEmpty ? schedule : "\(schedule) \(StatDescriptions.changeList(changes))."
    }

    private func committeePriority(_ priority: CommitteeAgendaItem.AgendaPriority) -> Int {
        switch priority {
        case .routine: 1
        case .important: 2
        case .urgent: 3
        case .critical: 4
        }
    }

    private func reportStatus(term: Term?, board: OrganizationBoard?, committee: CommitteeDisplay?,
                              officeVisitors: [CastPrototypeRoster.OfficeVisitor]? = nil) throws {
        let campaign = CampaignLoader.shared.currentCampaign()
        let factions = campaign.playerFactions ?? PlayerFactionConfig.allFactions
        let candidates = LeaderCandidate.candidates(PlayableChair.allCases.map(\.rawValue),
                                                    in: campaign, factions: factions)
        try write(Report(id: nil, action: nil, state: "ready", term: term, error: nil,
                         factions: factions.map(FactionBrief.init),
                         candidates: candidates.map(CandidateBrief.init), board: board,
                         committee: committee, officeVisitors: officeVisitors), named: "Status.json")
    }

    private func write(_ report: Report, named filename: String) throws {
        let data = try JSONEncoder().encode(report)
        try data.write(to: directory.appendingPathComponent(filename), options: .atomic)
    }
}

struct UnrealStartupPreviewView: View {
    @State private var message = "Waiting for the Unreal Editor."

    var body: some View {
        Text(message)
            .padding()
            .task {
                do {
                    try await UnrealStartupPreview().run()
                } catch is CancellationError {
                    return
                } catch {
                    message = error.localizedDescription
                }
            }
    }
}
#endif
