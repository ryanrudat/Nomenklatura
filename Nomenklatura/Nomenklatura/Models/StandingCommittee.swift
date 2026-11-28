//
//  StandingCommittee.swift
//  Nomenklatura
//
//  The Standing Committee (Politburo Standing Committee / Presidium)
//  The inner circle of power that makes major decisions
//

import Foundation
import SwiftData

// MARK: - Standing Committee Rank

/// Hierarchical ranks within the Standing Committee
/// Note: SC membership is separate from administrative position.
/// A member can hold any position while serving on the Standing Committee.
enum SCRank: String, Codable, CaseIterable, Comparable {
    case candidateMember = "Candidate Member"     // Probationary, advisory vote only
    case fullMember = "Full Member"               // Full voting rights
    case chairman = "Chairman"                    // General Secretary, chairs the committee

    var displayName: String { rawValue }

    var abbreviation: String {
        switch self {
        case .candidateMember: return "SC-C"
        case .fullMember: return "SC"
        case .chairman: return "GS"
        }
    }

    var description: String {
        switch self {
        case .candidateMember:
            return "Candidate Members attend meetings and may speak, but their votes are advisory. They are being evaluated for full membership."
        case .fullMember:
            return "Full Members have equal voting rights on all matters before the Committee. They form the inner circle of power."
        case .chairman:
            return "The Chairman sets the agenda, breaks ties, and speaks for the Committee. First among equals—in theory."
        }
    }

    /// Seniority order for comparison
    var seniority: Int {
        switch self {
        case .candidateMember: return 1
        case .fullMember: return 2
        case .chairman: return 3
        }
    }

    static func < (lhs: SCRank, rhs: SCRank) -> Bool {
        lhs.seniority < rhs.seniority
    }
}

// MARK: - Standing Committee Model

@Model
final class StandingCommittee {
    var id: UUID = UUID()

    // Committee composition - membership is SEPARATE from administrative position
    // A minister, party secretary, or anyone can be on the SC regardless of their job title
    var fullMemberIds: [String]      // Full members with voting rights (character template IDs)
    var candidateMemberIds: [String] // Candidate members with advisory votes
    var chairId: String?             // General Secretary / Chairman
    var secretaryId: String?         // Committee Secretary (procedural)

    // Player SC status (tracked separately since player isn't in characters array)
    var playerIsOnCommittee: Bool = false
    var playerRank: String?          // "candidateMember", "fullMember", or "chairman"

    // Committee state
    var lastMeetingTurn: Int         // When committee last convened
    var pendingAgendaData: Data?     // Encoded [CommitteeAgendaItem]
    var meetingMinutesData: Data?    // Encoded [CommitteeMeeting]

    // Power dynamics
    var factionBalanceData: Data?    // Encoded [String: Int] faction power on committee

    // Relationship back to game
    @Relationship var game: Game?

    init() {
        self.fullMemberIds = []
        self.candidateMemberIds = []
        self.lastMeetingTurn = 0
    }

    /// All member IDs (full + candidate)
    var memberIds: [String] {
        fullMemberIds + candidateMemberIds
    }

    /// The ordered NPC cast of the committee. The player is tracked separately.
    func seatedOfficials(in game: Game) -> [(character: GameCharacter, rank: SCRank)] {
        let livingByTemplate = Dictionary(
            game.characters.lazy.filter(\.isAlive).map { ($0.templateId, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var rankedIDs: [(String, SCRank)] = []
        if let chairId {
            rankedIDs.append((chairId, .chairman))
        }
        rankedIDs += fullMemberIds.map { ($0, .fullMember) }
        rankedIDs += candidateMemberIds.map { ($0, .candidateMember) }

        var seatedIDs = Set<UUID>()
        return rankedIDs.compactMap { id, rank in
            guard id != game.playerCharacterTemplateId,
                  let character = livingByTemplate[id],
                  seatedIDs.insert(character.id).inserted else { return nil }
            return (character, rank)
        }
    }

    // MARK: - Computed Properties

    var pendingAgenda: [CommitteeAgendaItem] {
        get {
            guard let data = pendingAgendaData else { return [] }
            return (try? JSONDecoder().decode([CommitteeAgendaItem].self, from: data)) ?? []
        }
        set {
            pendingAgendaData = try? JSONEncoder().encode(newValue)
        }
    }

    var meetingMinutes: [CommitteeMeeting] {
        get {
            guard let data = meetingMinutesData else { return [] }
            return (try? JSONDecoder().decode([CommitteeMeeting].self, from: data)) ?? []
        }
        set {
            meetingMinutesData = try? JSONEncoder().encode(newValue)
        }
    }

    var factionBalance: [String: Int] {
        get {
            guard let data = factionBalanceData else { return [:] }
            return (try? JSONDecoder().decode([String: Int].self, from: data)) ?? [:]
        }
        set {
            factionBalanceData = try? JSONEncoder().encode(newValue)
        }
    }

    /// Number of seats on the committee (typically 5-9)
    var seatCount: Int {
        fullMemberIds.count + candidateMemberIds.count + (playerIsOnCommittee ? 1 : 0)
    }

    /// Check if player is a full member (not just candidate)
    var playerIsFullMember: Bool {
        guard let rank = playerRank else { return false }
        return rank == SCRank.fullMember.rawValue || rank == SCRank.chairman.rawValue
    }

    /// Check if player is committee chair
    var playerIsChair: Bool {
        playerRank == SCRank.chairman.rawValue
    }

    /// Get the player's Standing Committee rank
    var playerSCRank: SCRank? {
        guard playerIsOnCommittee, let rank = playerRank else { return nil }
        return SCRank(rawValue: rank)
    }

    /// Get the SC rank for a character
    func getRank(for characterId: String) -> SCRank? {
        if characterId == chairId {
            return .chairman
        } else if fullMemberIds.contains(characterId) {
            return .fullMember
        } else if candidateMemberIds.contains(characterId) {
            return .candidateMember
        }
        return nil
    }

    /// Check if a character is on the committee
    func isMember(_ characterId: String) -> Bool {
        fullMemberIds.contains(characterId) ||
        candidateMemberIds.contains(characterId) ||
        characterId == chairId
    }

    // MARK: - Player Membership Management

    /// Promote player to Standing Committee
    func addPlayer(as rank: SCRank) {
        playerIsOnCommittee = true
        playerRank = rank.rawValue
    }

    /// Remove player from Standing Committee
    func removePlayer() {
        playerIsOnCommittee = false
        playerRank = nil
    }

    /// Promote player to a higher rank
    func promotePlayer(to rank: SCRank) {
        guard playerIsOnCommittee else { return }
        playerRank = rank.rawValue
    }
}

// MARK: - Committee Agenda Item

struct CommitteeAgendaItem: Codable, Identifiable {
    var id: String = UUID().uuidString
    var title: String
    var description: String
    var category: AgendaCategory
    var priority: AgendaPriority
    var sponsorId: String?           // Who submitted this item
    var turnSubmitted: Int
    var effects: [String: Int] = [:] // Game state effects when passed (e.g., ["stability": 5, "popularSupport": -3])

    // Law-change proposals carry the target so vote resolution can apply
    // the change via processLawChangeVote (optionals: old saves decode as nil).
    var relatedLawId: String? = nil
    var proposedLawState: String? = nil   // LawState rawValue

    // Control-state levers put to the vote (design §7.1.7, ruling R21):
    // `lever:<bureau>.<actionId>:<target|none>:<turn>`, resolved by the owner
    // from completeMeeting; and per-member pulls on the vote (member id → ±).
    var relatedLeverId: String? = nil
    var memberVotePull: [String: Int]? = nil

    // Voting tracking
    var hasBeenVoted: Bool = false
    var votesFor: [String] = []      // Member IDs who voted for
    var votesAgainst: [String] = []  // Member IDs who voted against
    var abstentions: [String] = []   // Member IDs who abstained

    var passed: Bool {
        votesFor.count > votesAgainst.count
    }

    var wasUnanimous: Bool {
        votesAgainst.isEmpty && abstentions.isEmpty
    }

    enum AgendaCategory: String, Codable {
        case personnel          // Appointments, dismissals
        case policy             // Major policy decisions
        case economic           // Economic planning
        case foreign            // Foreign policy
        case security           // Security matters
        case ideological        // Ideological campaigns
        case crisis             // Emergency matters
        case succession         // Leadership succession
    }

    enum AgendaPriority: String, Codable {
        case routine
        case important
        case urgent
        case critical
    }
}

// MARK: - Committee Meeting

struct CommitteeMeeting: Codable, Identifiable {
    var id: String = UUID().uuidString
    var turnHeld: Int
    var attendeeIds: [String]        // Who was present
    var itemsDiscussed: [String]     // Agenda item IDs
    var decisionsReached: [CommitteeDecision]
    var atmosphere: MeetingAtmosphere

    enum MeetingAtmosphere: String, Codable {
        case harmonious      // Unity, consensus
        case tense           // Disagreements present
        case confrontational // Open conflict
        case performative    // Going through motions
    }
}

struct CommitteeDecision: Codable, Identifiable {
    var id: String = UUID().uuidString
    var agendaItemId: String
    var outcome: DecisionOutcome
    var votingRecord: VotingRecord
    var dissenterIds: [String]       // Who opposed (may face consequences)
    var narrativeSummary: String

    enum DecisionOutcome: String, Codable {
        case approved
        case rejected
        case deferred
        case amendedAndApproved
        case referredToSubcommittee
    }
}

struct VotingRecord: Codable {
    var votesFor: Int
    var votesAgainst: Int
    var abstentions: Int
    var isUnanimous: Bool

    var totalVotes: Int {
        votesFor + votesAgainst + abstentions
    }

    var passedByMajority: Bool {
        votesFor > votesAgainst
    }
}

// MARK: - Standing Committee Service

final class StandingCommitteeService {
    static let shared = StandingCommitteeService()

    private init() {}

    // MARK: - Committee Initialization

    /// Initialize the Standing Committee with the most powerful characters
    /// Note: SC membership is NOT tied to administrative position.
    /// A minister, regional leader, or party secretary can all serve on the SC.
    func initializeCommittee(for game: Game) -> StandingCommittee {
        let committee = StandingCommittee()
        committee.game = game

        // Find the most powerful characters to be committee members
        // Selection criteria: influence (standing), faction leadership, experience
        // Honorary office holders (the Predecessor, the velvet coffin) are
        // not seated on the working committee.
        let eligibleMembers = game.characters
            .filter { $0.isAlive && $0.positionIndex != nil && !$0.hasCeremonialRole(in: game) }
            .sorted { characterPower($0) > characterPower($1) }

        // Take top members for the committee
        let fullMembers = eligibleMembers.prefix(5)  // 5 full members
        let candidateMembers = eligibleMembers.dropFirst(5).prefix(2)  // 2 candidate members

        committee.fullMemberIds = fullMembers.map { $0.templateId }
        committee.candidateMemberIds = candidateMembers.map { $0.templateId }

        // The player chairs (addPlayer(as: .chairman) at bootstrap); no NPC
        // chair pointer, so patronage follows the player's faction.
        committee.chairId = nil

        // Calculate faction balance
        updateFactionBalance(committee: committee, game: game)

        return committee
    }

    /// Calculate a character's power for SC selection
    /// This determines who gets on the committee - not their job title
    private func characterPower(_ character: GameCharacter) -> Int {
        var power = 0

        // Influence is primary factor
        power += character.remainingInfluence * 2

        // Position does contribute but isn't sole factor
        power += (character.positionIndex ?? 0) * 10

        // Faction loyalty indicates political clout
        power += character.factionLoyalty / 2

        // Disposition toward player matters for political alignments
        power += max(0, character.disposition / 5)

        // Veteran bonus (senior experience = more connections)
        power += min(character.turnsAtSeniorPosition, 20) * 2

        // Competence bonus
        power += character.personalityCompetent / 5

        return power
    }

    /// Update faction balance on the committee
    func updateFactionBalance(committee: StandingCommittee, game: Game) {
        var balance: [String: Int] = [:]

        for memberId in committee.memberIds {
            if let member = game.characters.first(where: { $0.templateId == memberId }),
               let factionId = member.factionId {
                balance[factionId, default: 0] += 1
            }
        }

        committee.factionBalance = balance
    }

    // MARK: - Eligibility and Elections

    /// Check if a character is eligible for Standing Committee membership
    func isEligibleForStandingCommittee(_ character: GameCharacter, game: Game) -> SCEligibilityResult {
        var failureReasons: [String] = []

        // Must be in active service — exiled/imprisoned/disappeared characters
        // are "alive" (they can return someday) but cannot hold a seat.
        guard character.isAlive, character.isActive else {
            return SCEligibilityResult(isEligible: false, reasons: ["Not in active service"])
        }

        // Position Level 5+ (Senior Politburo)
        let position = character.positionIndex ?? 0
        if position < 5 {
            failureReasons.append("Position must be Senior Politburo (5+), currently \(position)")
        }

        // Senior Tenure 12+ turns at position 4+ (3+ years in senior positions)
        if character.turnsAtSeniorPosition < 12 {
            failureReasons.append("Need 12+ turns at senior level, have \(character.turnsAtSeniorPosition)")
        }

        // Not under active investigation or detained
        if character.currentStatus == .underInvestigation || character.currentStatus == .detained {
            failureReasons.append("Under active investigation or detention")
        }

        // Competence 50+
        if character.personalityCompetent < 50 {
            failureReasons.append("Competence must be 50+, currently \(character.personalityCompetent)")
        }

        // Loyalty 40+
        if character.personalityLoyal < 40 {
            failureReasons.append("Loyalty must be 40+, currently \(character.personalityLoyal)")
        }

        // Must have faction alignment
        if character.factionId == nil || character.factionId?.isEmpty == true {
            failureReasons.append("Must be aligned with a major faction")
        }

        return SCEligibilityResult(
            isEligible: failureReasons.isEmpty,
            reasons: failureReasons.isEmpty ? ["Meets all eligibility criteria"] : failureReasons
        )
    }

    /// Get all eligible candidates for Standing Committee
    func getEligibleCandidates(for game: Game) -> [GameCharacter] {
        game.characters.filter { character in
            isEligibleForStandingCommittee(character, game: game).isEligible
        }.sorted { ($0.positionIndex ?? 0) > ($1.positionIndex ?? 0) }
    }

    /// Run Standing Committee election at Party Congress (every 20 turns).
    /// The Central Committee elects the committee seat by seat: eligible
    /// post holders stand, the General Secretary endorses a slate, and each
    /// seat goes to whoever carries the projected Central Committee vote
    /// (NomenklaturaService.projectCongress). No dice — the count the board
    /// shows is the count the Congress delivers.
    func runPartyCongressElection(game: Game) -> SCElectionResult {
        guard let committee = game.standingCommittee else {
            return SCElectionResult(
                newMembers: [],
                removedMembers: [],
                narrative: "No Standing Committee exists."
            )
        }

        let outcome = NomenklaturaService.shared.runCongressElection(game: game)
        let elected = outcome?.seats.map(\.winner) ?? []

        // Determine who was removed and who is new
        let previousMemberIds = Set(committee.memberIds)
        let newMemberIds = Set(elected.map { $0.templateId })

        let removedMemberIds = previousMemberIds.subtracting(newMemberIds)
        let addedMemberIds = newMemberIds.subtracting(previousMemberIds)

        let removedMembers = removedMemberIds.compactMap { id in
            game.characters.first { $0.templateId == id }
        }
        let addedMembers = addedMemberIds.compactMap { id in
            game.characters.first { $0.templateId == id }
        }

        // Losing a seat stings; gaining one is owed to the chairman's order.
        // (GameCharacter.grudgeLevel: -100..100, NEGATIVE = grudge)
        for member in removedMembers {
            member.disposition = max(-100, member.disposition - 10)
            member.grudgeLevel = max(-100, member.grudgeLevel - 15)
        }
        for member in addedMembers {
            member.disposition = min(100, member.disposition + 5)
            member.gratitudeLevel = min(100, member.gratitudeLevel + 10)
        }

        // Update committee composition - split into full and candidate members
        let fullMemberCount = BalanceConfig.congressFullMemberSeats
        committee.fullMemberIds = elected.prefix(fullMemberCount).map { $0.templateId }
        committee.candidateMemberIds = elected.dropFirst(fullMemberCount).map { $0.templateId }

        // Update faction balance
        updateFactionBalance(committee: committee, game: game)

        // Generate narrative
        let narrative = generateElectionNarrative(
            addedMembers: addedMembers,
            removedMembers: removedMembers,
            outcome: outcome
        )

        return SCElectionResult(
            newMembers: addedMembers,
            removedMembers: removedMembers,
            narrative: narrative
        )
    }

    /// Generate narrative for election results
    private func generateElectionNarrative(
        addedMembers: [GameCharacter],
        removedMembers: [GameCharacter],
        outcome: CongressProjection?
    ) -> String {
        var narrative = "The Party Congress has concluded its deliberations on Standing Committee composition. The Central Committee voted seat by seat."

        if let outcome, !outcome.seats.isEmpty {
            narrative += " Your slate carried \(outcome.slateSeats) of \(outcome.seats.count) seats"
            narrative += outcome.slateSeats < outcome.seats.count ? "; the rest went to candidates you did not endorse." : "."
            if !outcome.defeated.isEmpty {
                narrative += " Defeated despite your endorsement: \(outcome.defeated.map(\.name).joined(separator: ", "))."
            }
        }
        narrative += "\n\n"

        if addedMembers.isEmpty && removedMembers.isEmpty {
            narrative += "The existing committee was reconfirmed in its entirety—a vote of confidence in the current leadership."
        } else {
            if !addedMembers.isEmpty {
                let names = addedMembers.map { $0.name }.joined(separator: ", ")
                narrative += "Newly elected to the Standing Committee: \(names).\n"
            }

            if !removedMembers.isEmpty {
                let names = removedMembers.map { $0.name }.joined(separator: ", ")
                narrative += "\nDeparting the Standing Committee: \(names). Their contributions to the Party are acknowledged."
            }
        }

        return narrative
    }

    /// Fill a vacant seat on the Standing Committee (between Congress sessions)
    /// The General Secretary appoints replacements
    func fillVacancy(committee: StandingCommittee, game: Game) -> GameCharacter? {
        guard committee.memberIds.count < 7 else { return nil }

        // Get eligible candidates not already on committee
        let candidates = getEligibleCandidates(for: game)
            .filter { !committee.memberIds.contains($0.templateId) }

        // The chairman's (player's) faction gets preference
        let chairFactionId = game.playerFactionId

        // Prefer the chairman's faction members
        let preferredCandidates = candidates.filter { $0.factionId == chairFactionId }
        let appointee = preferredCandidates.first ?? candidates.first

        if let appointee = appointee {
            // New appointments start as candidate members
            committee.candidateMemberIds.append(appointee.templateId)
            updateFactionBalance(committee: committee, game: game)
            return appointee
        }

        return nil
    }

    /// Per-turn roster upkeep: prune members no longer in active service,
    /// promote candidate members into vacated full seats, and refill the
    /// bench by patronage appointment. This is what makes purges, deaths,
    /// and exiles actually reshape the committee between Party Congress
    /// elections. Returns player-facing change descriptions for the journal.
    func processVacancies(committee: StandingCommittee, game: Game) -> [String] {
        var changes: [String] = []

        // A member keeps their seat through temporary statuses (detention,
        // investigation — nominally still in role); removal statuses and
        // vanished characters vacate it.
        func holdsSeat(_ id: String) -> Bool {
            guard let character = game.characters.first(where: { $0.templateId == id }) else { return false }
            switch character.currentStatus {
            case .active, .detained, .underInvestigation, .rehabilitated:
                // A seat rides on a working post: an official dismissed, or
                // sidelined to an honorary chair or embassy, leaves the
                // committee too (a suspended holder keeps both until replaced).
                return NomenklaturaService.shared.holdsWorkingPost(character, in: game)
            default:
                return false
            }
        }

        let vacated = committee.memberIds.filter { !holdsSeat($0) }
        for id in vacated {
            let name = game.characters.first(where: { $0.templateId == id })?.name ?? "A member"
            changes.append("\(name)'s seat on the Standing Committee stands vacant.")
        }
        committee.fullMemberIds.removeAll { !holdsSeat($0) }
        committee.candidateMemberIds.removeAll { !holdsSeat($0) }

        // Candidate members exist precisely as the bench — step them up.
        while committee.fullMemberIds.count < 5, !committee.candidateMemberIds.isEmpty {
            let promotedId = committee.candidateMemberIds.removeFirst()
            committee.fullMemberIds.append(promotedId)
            if let promoted = game.characters.first(where: { $0.templateId == promotedId }) {
                changes.append("\(promoted.name) elevated to full membership of the Standing Committee.")
            }
        }

        // Refill the bench (stops quietly if no one is eligible).
        while committee.memberIds.count < 7 {
            guard let appointee = fillVacancy(committee: committee, game: game) else { break }
            changes.append("\(appointee.name) appointed candidate member of the Standing Committee.")
        }

        if !changes.isEmpty {
            updateFactionBalance(committee: committee, game: game)
        }
        return changes
    }

    /// Update senior tenure for all characters (call at end of each turn)
    func updateSeniorTenure(game: Game) {
        for character in game.characters where character.isAlive {
            let position = character.positionIndex ?? 0
            if position >= 4 {
                character.turnsAtSeniorPosition += 1
            }
        }
    }

    // MARK: - Law Proposals

    /// Submit a law change proposal to the Standing Committee agenda
    func proposeLawChange(
        law: Law,
        newState: LawState,
        sponsor: GameCharacter?,
        game: Game
    ) -> Bool {
        guard let committee = game.standingCommittee else { return false }

        // Check if sponsor is on committee
        if let sponsor = sponsor, !committee.memberIds.contains(sponsor.templateId) {
            return false
        }

        // One pending proposal per law — no stacking before the next meeting
        if committee.pendingAgenda.contains(where: { $0.relatedLawId == law.lawId }) {
            return false
        }

        // Reform-axis laws move one stage at a time and carry structural
        // preconditions (army acquiescence, elite pact) beyond power gates.
        if ReformLaws.blockReason(law: law, to: newState, game: game) != nil {
            return false
        }

        // Create agenda item for the law change
        let item = lawChangeItem(law: law, newState: newState, sponsor: sponsor, game: game)

        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda

        return true
    }

    /// The agenda item a law change goes to the Committee as. The law desk
    /// projects the vote on this same item before it is filed.
    func lawChangeItem(law: Law, newState: LawState, sponsor: GameCharacter?, game: Game) -> CommitteeAgendaItem {
        var item = CommitteeAgendaItem(
            title: "Modify: \(law.name)",
            description: "Proposal to change \(law.name) from \(law.lawCurrentState.displayName) to \(newState.displayName)",
            category: .policy,
            priority: law.lawCategory == .institutional ? .critical : .important,
            sponsorId: sponsor?.templateId,
            turnSubmitted: game.turnNumber
        )
        item.relatedLawId = law.lawId
        item.proposedLawState = newState.rawValue
        return item
    }

    /// If an agenda item is a law-change proposal, resolve it: on pass the
    /// law is modified, consequences scheduled, and gates (term limits)
    /// updated. Called from the interactive meeting path
    /// (StandingCommitteeMeetingService.completeMeeting).
    /// No-op for ordinary agenda items.
    func resolveLawChangeIfNeeded(item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard let lawId = item.relatedLawId,
              let rawState = item.proposedLawState,
              let newState = LawState(rawValue: rawState),
              let law = game.laws.first(where: { $0.lawId == lawId }) else { return }

        let sponsorName = game.characters.first(where: { $0.templateId == item.sponsorId })?.name ?? "The Chairman"
        processLawChangeVote(
            item: item,
            law: law,
            newState: newState,
            passed: passed,
            sponsorName: sponsorName,
            game: game
        )
    }

    /// Process a law change vote result
    func processLawChangeVote(
        item: CommitteeAgendaItem,
        law: Law,
        newState: LawState,
        passed: Bool,
        sponsorName: String,
        game: Game
    ) {
        if passed {
            // Reform-axis laws reshape the regime itself. Must run BEFORE
            // law.modify — it reads the pre-modification state to determine
            // the reform's direction.
            ReformLaws.applyAxisChange(law: law, newState: newState, game: game)

            law.modify(
                to: newState,
                by: sponsorName,
                forced: false,
                turn: game.turnNumber
            )

            game.lawsModifiedCount += 1

            // Check for term limits abolition
            if law.lawId == "term_limits" && newState == .abolished {
                game.termLimitsAbolished = true
            }

            // Generate consequences for law changes. A change the Chairman
            // filed (no sponsor on the item) is the one the elite resents.
            generateLawConsequences(law: law, newState: newState, chairmanSponsored: item.sponsorId == nil, game: game)
        }
    }

    /// How hard a change lands: more severe changes, more consequences.
    static func lawChangeSeverity(_ newState: LawState) -> Int {
        switch newState {
        case .abolished: return 3
        case .modifiedStrong: return 2
        case .strengthened, .modifiedWeak: return 1
        case .defaultState: return 0
        }
    }

    /// Faction standing with the Chairman when the change passes, by faction id:
    /// the law's beneficiaries gain, its losers lose.
    static func lawChangeStanding(law: Law, newState: LawState) -> [String: Int] {
        let severity = lawChangeSeverity(newState)
        guard severity > 0 else { return [:] }
        var standing: [String: Int] = [:]
        for loserId in law.losers { standing[loserId, default: 0] -= 10 * severity }
        for beneficiaryId in law.beneficiaries { standing[beneficiaryId, default: 0] += 5 * severity }
        return standing
    }

    /// What passing the change schedules, from `turn` (the sitting). The
    /// law desk shows this before the change is filed; the sitting
    /// schedules exactly this.
    func scheduledLawConsequences(law: Law, newState: LawState, chairmanSponsored: Bool,
                                  turn currentTurn: Int, game: Game) -> [ScheduledConsequence] {
        let severity = Self.lawChangeSeverity(newState)
        guard severity > 0 else { return [] }
        var consequences: [ScheduledConsequence] = []

        // Institutional laws generate elite backlash. In the new loop the
        // backlash against the Chairman's own change costs elite loyalty
        // (pillar 2: no option is pure upside); before, it only told a story.
        if law.lawCategory == .institutional {
            let eliteCost = chairmanSponsored && game.isTodayLoop
                ? BalanceConfig.chairmanLawBacklashElitePerSeverity * severity : 0
            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + 2,
                type: .eliteBacklash,
                magnitude: 20 * severity,
                description: "Elite backlash to \(law.name) changes",
                relatedLawId: law.lawId,
                statEffects: eliteCost != 0 ? ["eliteLoyalty": eliteCost] : nil
            ))
        }

        // Economic laws affect treasury/output
        if law.lawCategory == .economic {
            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + 3,
                type: .economicEffect,
                magnitude: 15 * severity,
                description: "Economic effects of \(law.name) changes",
                relatedLawId: law.lawId,
                statEffects: ["treasury": -5 * severity, "industrialOutput": -3 * severity]
            ))
        }

        // Political laws may cause popular unrest
        if law.lawCategory == .political {
            consequences.append(ScheduledConsequence(
                triggerTurn: currentTurn + 2,
                type: .popularUnrest,
                magnitude: 10 * severity,
                description: "Popular reaction to \(law.name) changes",
                relatedLawId: law.lawId
            ))
        }
        return consequences
    }

    /// Generate consequences for changing a law
    private func generateLawConsequences(law: Law, newState: LawState, chairmanSponsored: Bool, game: Game) {
        for consequence in scheduledLawConsequences(law: law, newState: newState, chairmanSponsored: chairmanSponsored,
                                                    turn: game.turnNumber, game: game) {
            law.addConsequence(consequence)
        }

        // Faction-related consequences
        for (factionId, change) in Self.lawChangeStanding(law: law, newState: newState) {
            if let faction = game.factions.first(where: { $0.factionId == factionId }) {
                faction.playerStanding = max(0, min(100, faction.playerStanding + change))
            }
        }
    }

    // MARK: - Agenda Management

    /// Add an item to the committee's agenda
    func submitAgendaItem(
        to committee: StandingCommittee,
        title: String,
        description: String,
        category: CommitteeAgendaItem.AgendaCategory,
        priority: CommitteeAgendaItem.AgendaPriority,
        sponsor: GameCharacter?,
        game: Game,
        effects: [String: Int] = [:]
    ) {
        var item = CommitteeAgendaItem(
            title: title,
            description: description,
            category: category,
            priority: priority,
            sponsorId: sponsor?.templateId,
            turnSubmitted: game.turnNumber
        )
        item.effects = effects

        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda
    }

}

// MARK: - Election Result Types

struct SCEligibilityResult {
    let isEligible: Bool
    let reasons: [String]
}

struct SCElectionResult {
    let newMembers: [GameCharacter]
    let removedMembers: [GameCharacter]
    let narrative: String
}
