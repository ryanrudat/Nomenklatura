//
//  StandingCommitteeMeetingService.swift
//  Nomenklatura
//
//  Service for managing Standing Committee meeting phase gameplay.
//  Generates agenda items from current game state, resolves votes,
//  and handles vote-of-no-confidence challenges.
//

import Foundation
import os.log

private let meetingLogger = Logger(subsystem: "com.ryanrudat.Nomenklatura", category: "SCMeeting")

// MARK: - Standing Committee Meeting Service

@MainActor
final class StandingCommitteeMeetingService {
    static let shared = StandingCommitteeMeetingService()

    private init() {}

    // MARK: - Meeting Scheduling

    /// Check if a Standing Committee meeting should occur this turn
    func shouldHaveMeeting(game: Game) -> Bool {
        guard let committee = game.standingCommittee else { return false }

        let config = CampaignLoader.shared.currentCampaign()
        let frequency = config.leadershipConfig?.meetingFrequency ?? 4
        let turnsSinceLastMeeting = game.turnNumber - committee.lastMeetingTurn

        // Crisis override: always meet if stability is critical
        if game.stability < BalanceConfig.scCrisisMeetingStabilityThreshold && turnsSinceLastMeeting >= BalanceConfig.scCrisisMeetingMinGapTurns {
            return true
        }

        // Regular schedule
        return turnsSinceLastMeeting >= frequency
    }

    // MARK: - Agenda Generation

    /// Generate agenda items based on the current game state.
    /// This supplements any pending agenda already on the committee.
    func generateStateBasedAgenda(game: Game) -> [CommitteeAgendaItem] {
        var items: [CommitteeAgendaItem] = []
        let turn = game.turnNumber

        // Economic crisis -> budget/reform proposal
        // NOTE: treasury is a clamped 0-100 stat, so thresholds/effects use that scale.
        if game.treasury < BalanceConfig.scEconomicCrisisAgendaThreshold || game.industrialOutput < BalanceConfig.scEconomicCrisisAgendaThreshold {
            items.append(CommitteeAgendaItem(
                title: "Emergency Economic Measures",
                description: "The State Planning Commission reports critical shortfalls. Industrial output and treasury reserves demand urgent intervention from the Standing Committee.",
                category: .economic,
                priority: game.treasury < 15 ? .critical : .urgent,
                sponsorId: findEconomicSponsor(game: game),
                turnSubmitted: turn,
                effects: ["treasury": 15, "industrialOutput": 5, "popularSupport": -3]
            ))
        }

        // Food crisis
        if game.foodSupply < BalanceConfig.scFoodCrisisAgendaThreshold {
            items.append(CommitteeAgendaItem(
                title: "Food Supply Emergency",
                description: "Collective farm output has fallen below acceptable levels. Rationing may be necessary. The Agricultural Ministry requests emergency procurement authority.",
                category: .economic,
                priority: .critical,
                sponsorId: findEconomicSponsor(game: game),
                turnSubmitted: turn,
                effects: ["foodSupply": 8, "treasury": -10, "popularSupport": -5]
            ))
        }

        // Military threat -> defense proposal
        if game.militaryLoyalty < BalanceConfig.scMilitaryCrisisAgendaThreshold {
            items.append(CommitteeAgendaItem(
                title: "Military Readiness Review",
                description: "Reports of declining discipline and loyalty within the armed forces require committee attention. The General Staff requests increased funding and political commissar reinforcements.",
                category: .security,
                priority: .urgent,
                sponsorId: findMilitarySponsor(game: game),
                turnSubmitted: turn,
                effects: ["militaryLoyalty": 8, "treasury": -15]
            ))
        }

        // Low stability -> order restoration
        if game.stability < BalanceConfig.scOrderAgendaStabilityThreshold {
            items.append(CommitteeAgendaItem(
                title: "Restoration of Public Order",
                description: "Unrest and dissatisfaction threaten the stability of the state. The Security Ministry proposes expanded surveillance and public reassurance campaigns.",
                category: .security,
                priority: game.stability < 25 ? .critical : .important,
                sponsorId: findSecuritySponsor(game: game),
                turnSubmitted: turn,
                effects: ["stability": 6, "popularSupport": -4]
            ))
        }

        // Low international standing -> diplomatic initiative
        if game.internationalStanding < BalanceConfig.scDiplomaticAgendaThreshold {
            items.append(CommitteeAgendaItem(
                title: "Diplomatic Offensive",
                description: "Our international position has weakened considerably. The Foreign Ministry proposes a new round of bilateral negotiations and cultural exchanges to restore our standing among nations.",
                category: .foreign,
                priority: .important,
                sponsorId: findDiplomaticSponsor(game: game),
                turnSubmitted: turn,
                effects: ["internationalStanding": 7, "treasury": -8]
            ))
        }

        // Low popular support -> populist measures
        if game.popularSupport < BalanceConfig.scPopulistAgendaThreshold {
            items.append(CommitteeAgendaItem(
                title: "Consumer Goods Initiative",
                description: "Public dissatisfaction is growing. The Council of Ministers proposes redirecting resources to consumer goods production to demonstrate the Party's commitment to the people's welfare.",
                category: .policy,
                priority: .important,
                sponsorId: nil,
                turnSubmitted: turn,
                effects: ["popularSupport": 8, "industrialOutput": -3, "treasury": -10]
            ))
        }

        // Low elite loyalty -> patronage/promotion measures
        if game.eliteLoyalty < BalanceConfig.scEliteLoyaltyAgendaThreshold {
            items.append(CommitteeAgendaItem(
                title: "Cadre Rotation and Appointments",
                description: "Loyalty among the Party elite has declined. The Organizational Department proposes a rotation of key appointments to reinforce patronage networks and reward faithful service.",
                category: .personnel,
                priority: .important,
                sponsorId: findChairSponsor(game: game),
                turnSubmitted: turn,
                effects: ["eliteLoyalty": 7, "stability": -2]
            ))
        }

        // Limit to max 3 state-based items per meeting
        return Array(items.sorted { priorityValue($0.priority) > priorityValue($1.priority) }.prefix(BalanceConfig.scMaxStateAgendaItems))
    }

    // MARK: - Player Actions

    /// Create a player-proposed agenda item
    func createPlayerProposal(
        title: String,
        description: String,
        category: CommitteeAgendaItem.AgendaCategory,
        effects: [String: Int],
        game: Game
    ) -> CommitteeAgendaItem {
        CommitteeAgendaItem(
            title: title,
            description: description,
            category: category,
            priority: .important,
            sponsorId: "player",
            turnSubmitted: game.turnNumber,
            effects: effects
        )
    }

    // MARK: - Vote Resolution

    /// Resolve a vote on an agenda item, returning the result.
    /// The player's influence is weighted by powerConsolidationScore.
    func resolveVote(
        item: CommitteeAgendaItem,
        playerVote: PlayerVote,
        game: Game
    ) -> SCMeetingVoteResult {
        guard let committee = game.standingCommittee else {
            return SCMeetingVoteResult(
                item: item,
                passed: false,
                votesFor: [],
                votesAgainst: [],
                abstentions: [],
                playerInfluenceApplied: false
            )
        }

        let config = CampaignLoader.shared.currentCampaign()
        let leadershipConfig = config.leadershipConfig ?? LeadershipConfig()

        // Get all SC members as characters
        let members = committee.memberIds.compactMap { memberId in
            game.characters.first { $0.templateId == memberId && $0.isAlive }
        }

        var votesFor: [SCMemberVote] = []
        var votesAgainst: [SCMemberVote] = []
        var abstentions: [SCMemberVote] = []

        // One RNG copy for the whole vote: each member's variance draw and the
        // ceremonial roll advance it, and it is written back once at the end,
        // so the stream moves across items in a meeting. (A nested copy in
        // determineMemberVote used to be overwritten by this write-back, so
        // every item replayed the same variance per member.)
        var rng = game.rng
        defer { game.rng = rng }

        // Determine each member's vote
        for member in members {
            var vote = determineMemberVote(
                member: member,
                item: item,
                playerVote: playerVote,
                committee: committee,
                game: game,
                rng: &rng
            )

            // CEREMONIAL ROLE: A character co-opted via "Promote Sideways"
            // still attends meetings but their vote barely counts. Multiplier
            // is 0.3 — modeled as a 70% chance their actual preference is
            // downgraded to an abstention ("going through the motions").
            // The remaining 30% of the time their vote registers normally.
            // Net effect: ceremonial members contribute ~0.3 vote weight.
            if member.hasCeremonialRole(in: game) && vote != .abstain {
                if Double.random(in: 0..<1, using: &rng) >= BalanceConfig.ceremonialVoteWeight {
                    vote = .abstain
                }
            }

            // CANDIDATE MEMBERS: per SCRank, candidate votes are advisory —
            // they attend and speak, but only full members (and the chair)
            // carry weight in the tally. Record their preference as an
            // abstention so the UI shows attendance without letting a
            // probationary member swing the outcome.
            let isWeightedVoter = committee.fullMemberIds.contains(member.templateId)
                || member.templateId == committee.chairId
            if !isWeightedVoter {
                vote = .abstain
            }

            let memberVote = SCMemberVote(
                characterId: member.templateId,
                characterName: member.name,
                factionId: member.factionId,
                isChair: member.templateId == committee.chairId
            )

            switch vote {
            case .for:
                votesFor.append(memberVote)
            case .against:
                votesAgainst.append(memberVote)
            case .abstain:
                abstentions.append(memberVote)
            }
        }

        // Apply player's vote weight (influenced by chairmanship tier)
        var playerInfluenceApplied = false
        if committee.playerIsOnCommittee {
            let playerMemberVote = SCMemberVote(
                characterId: "player",
                characterName: "You",
                factionId: game.playerFactionId,
                isChair: committee.playerIsChair
            )

            // Player's effective vote weight scales with chairmanship tier — the
            // mechanical face of committee deference: a Compromise Chairman gets a
            // single vote the others can outvote; a Supreme Chairman's vote is
            // ceremonial-strength. Floored by the leadership config's base weight so
            // the existing GS double-vote is never reduced. (Tiers 2026-06.)
            let baseWeight = max(1, leadershipConfig.gsVoteWeight)
            let totalWeight = max(baseWeight, game.chairmanshipTier.voteWeight)

            for _ in 0..<totalWeight {
                switch playerVote {
                case .for:
                    votesFor.append(playerMemberVote)
                case .against:
                    votesAgainst.append(playerMemberVote)
                case .abstain:
                    abstentions.append(playerMemberVote)
                }
            }

            playerInfluenceApplied = totalWeight > 1
        }

        let passed = votesFor.count > votesAgainst.count

        return SCMeetingVoteResult(
            item: item,
            passed: passed,
            votesFor: votesFor,
            votesAgainst: votesAgainst,
            abstentions: abstentions,
            playerInfluenceApplied: playerInfluenceApplied
        )
    }

    /// Apply the effects of a passed agenda item to the game
    func applyItemEffects(item: CommitteeAgendaItem, game: Game) {
        for (stat, change) in item.effects.sorted(by: { $0.key < $1.key }) {
            game.applyStat(stat, change: change)
        }
    }

    // MARK: - Vote of No Confidence

    /// Check if hostile SC members will propose a vote of no confidence.
    /// This triggers when enough members have low disposition toward the player.
    func checkNoConfidenceRisk(game: Game) -> NoConfidenceCheck {
        guard let committee = game.standingCommittee,
              committee.playerIsOnCommittee else {
            return NoConfidenceCheck(isTriggered: false, hostileMembers: [], hostileCount: 0, threshold: 0)
        }

        let members = committee.memberIds.compactMap { memberId in
            game.characters.first { $0.templateId == memberId && $0.isActive }
        }

        // Count hostile members (board stance "against"; legacy: low disposition)
        let hostileMembers = members.filter { isHostileToChair($0, game: game) }
        let votingMembers = members.filter { committee.fullMemberIds.contains($0.templateId) }
        let threshold = (votingMembers.count / 2) + 1

        // Need a majority of full members hostile to trigger
        let hostileFullMembers = hostileMembers.filter { committee.fullMemberIds.contains($0.templateId) }

        return NoConfidenceCheck(
            isTriggered: hostileFullMembers.count >= threshold,
            hostileMembers: hostileMembers,
            hostileCount: hostileFullMembers.count,
            threshold: threshold
        )
    }

    /// Resolve a vote of no confidence against the player
    func resolveNoConfidenceVote(game: Game) -> NoConfidenceResult {
        var rng = game.rng
        defer { game.rng = rng }
        guard let committee = game.standingCommittee else {
            return NoConfidenceResult(passed: false, votesFor: 0, votesAgainst: 0, narrative: "", removalVoters: [])
        }

        let members = committee.fullMemberIds.compactMap { memberId in
            game.characters.first { $0.templateId == memberId && $0.isActive }
        }
        let seated = NomenklaturaService.shared.board(in: game)

        var votesForRemoval = 0
        var votesAgainstRemoval = 0
        var removalVoters: [GameCharacter] = []

        for member in members {
            var voteScore: Int
            if let seated {
                // The board's stance score: the same loyalty the plenum counts.
                voteScore = NomenklaturaService.shared.stanceScore(of: member, board: seated, game: game)
            } else {
                voteScore = member.disposition + member.personalityLoyal / 4
                if member.factionId == game.playerFactionId {
                    voteScore += BalanceConfig.noConfidenceSameFactionBonus
                }
                if member.personalityAmbitious > BalanceConfig.noConfidenceAmbitionThreshold {
                    voteScore -= BalanceConfig.noConfidenceAmbitionPenalty
                }
            }

            // Random variance
            voteScore += Int.random(in: -10...10, using: &rng)

            if voteScore >= BalanceConfig.noConfidenceDefendCutoff {
                votesAgainstRemoval += 1  // Defend player
            } else {
                votesForRemoval += 1      // Remove player
                removalVoters.append(member)
            }
        }

        let passed = votesForRemoval > votesAgainstRemoval

        let narrative: String
        if passed {
            narrative = "The Standing Committee has voted to remove you from your position. The vote was \(votesForRemoval) to \(votesAgainstRemoval). Your allies were insufficient to prevent the motion."
        } else {
            narrative = "The vote of no confidence failed \(votesForRemoval) to \(votesAgainstRemoval). Your position is secure for now, but the challenge has exposed dangerous fractures within the Committee."
        }

        return NoConfidenceResult(
            passed: passed,
            votesFor: votesForRemoval,
            votesAgainst: votesAgainstRemoval,
            narrative: narrative,
            removalVoters: removalVoters
        )
    }

    // MARK: - Meeting Completion

    /// Record the meeting results and update committee state
    func completeMeeting(results: [SCMeetingVoteResult], game: Game) {
        guard let committee = game.standingCommittee else { return }
        // Recorded under the meeting, and each item under its own title:
        // "The Standing Committee: <item>" (Cause.swift).
        game.pushCause(.committeeMeeting(game: game))
        defer { game.popCause() }

        // Record the meeting
        let atmosphere = determineAtmosphere(results: results, game: game)
        let meeting = CommitteeMeeting(
            turnHeld: game.turnNumber,
            attendeeIds: committee.memberIds,
            itemsDiscussed: results.map { $0.item.id },
            decisionsReached: results.map { result in
                let outcome: CommitteeDecision.DecisionOutcome = result.passed ? .approved : .rejected
                return CommitteeDecision(
                    agendaItemId: result.item.id,
                    outcome: outcome,
                    votingRecord: VotingRecord(
                        votesFor: result.votesFor.count,
                        votesAgainst: result.votesAgainst.count,
                        abstentions: result.abstentions.count,
                        isUnanimous: result.votesAgainst.isEmpty && result.abstentions.isEmpty
                    ),
                    dissenterIds: result.votesAgainst.map { $0.characterId },
                    narrativeSummary: result.passed ? "Motion carried." : "Motion defeated."
                )
            },
            atmosphere: atmosphere
        )

        var minutes = committee.meetingMinutes
        minutes.append(meeting)
        committee.meetingMinutes = minutes

        committee.lastMeetingTurn = game.turnNumber

        // Clear pending agenda
        committee.pendingAgenda = []

        // The law decisions, for the next Morning and the law board: kept
        // before any law changes, so each keeps the state the law was in.
        LawDeskService.recordVerdicts(results, game: game)

        // Apply effects of passed items
        for result in results where result.passed {
            game.pushCause(.committeeItem(result.item, game: game))
            defer { game.popCause() }
            applyItemEffects(item: result.item, game: game)
            StandingCommitteeService.shared.resolveLawChangeIfNeeded(item: result.item, passed: true, game: game)
        }

        // Bureau actions put to the vote (ruling R21): an item whose id or
        // relatedLeverId reads `lever:<bureau>.<actionId>:<target>:<turn>`
        // goes back to the bureau that queued it, passed or not, so a carried
        // order executes with no toll and a defeated one closes its books.
        BureauActionRegistry.ensureRegistered()
        // `lever:society.*` items (the welfare vote, the Year 99
        // reassessment) resolve through SocietyService's registered owner.
        SocietyService.ensureRegistered()
        for result in results {
            game.pushCause(.committeeItem(result.item, game: game))
            defer { game.popCause() }
            let leverIds = [result.item.relatedLeverId, result.item.id].compactMap { $0 }
            if let leverId = leverIds.first(where: { LeverAgendaId.parse($0) != nil }) {
                guard let owner = BureauActionRegistry.owner(forAgendaItemId: leverId) else {
                    // Every owner was just touched, so this fires only for a
                    // bureau with no service: the order was paid for at queue
                    // time and is now dropped. Kept loud.
                    meetingLogger.warning("SC meeting: no bureau owner registered for \(leverId, privacy: .public); the item is not resolved")
                    continue
                }
                owner.resolveAgendaItem(result.item, passed: result.passed, game: game)
                continue
            }
            // Control-state levers (society, surveillance, thought work, credit,
            // firms) resolve through the owner registered for their prefix.
            if let leverId = leverIds.first(where: { LeverAgendaId.parseAny($0) != nil }),
               let parsed = LeverAgendaId.parseAny(leverId) {
                if let resolve = LeverOwnerRegistry.resolver(for: parsed.prefix) {
                    resolve(result.item, result.passed, game)
                } else {
                    meetingLogger.warning("SC meeting: no owner registered for lever prefix \(parsed.prefix, privacy: .public); the item is not resolved")
                }
            }
        }

        // What the committee blocked over your support can go to a plenum.
        NomenklaturaService.shared.recordBlockedPolicies(results: results, game: game)

        // Update faction balance
        StandingCommitteeService.shared.updateFactionBalance(committee: committee, game: game)

        meetingLogger.info("SC meeting completed: \(results.count) items, \(results.filter { $0.passed }.count) passed")
    }

    // MARK: - Private Helpers

    private func determineMemberVote(
        member: GameCharacter,
        item: CommitteeAgendaItem,
        playerVote: PlayerVote,
        committee: StandingCommittee,
        game: Game,
        rng: inout SeededRNG
    ) -> PlayerVote {
        let voteScore = memberVoteScore(
            member: member,
            item: item,
            playerVote: playerVote,
            committee: committee,
            game: game
        )

        // Random variance — wider for early game uncertainty
        // audit-tuning: prior variance was so wide outcomes felt chaotic rather than strategic
        let halfWidth = voteVarianceHalfWidth(game: game)
        let variance = Int.random(in: -halfWidth...halfWidth, using: &rng)

        return vote(forScore: voteScore + variance)
    }

    /// Half-width of the variance `determineMemberVote` adds to the score.
    /// Tunable so a test can zero it and check `projectVote` against
    /// `resolveVote` (design §7.8 GridTests #7).
    private func voteVarianceHalfWidth(game: Game) -> Int {
        game.turnNumber < 5
            ? BalanceConfig.scVoteVarianceEarlyHalfWidth
            : BalanceConfig.scVoteVarianceHalfWidth
    }

    private func vote(forScore voteScore: Int) -> PlayerVote {
        if voteScore > BalanceConfig.scVoteForThreshold {
            return .for
        } else if voteScore < BalanceConfig.scVoteAgainstThreshold {
            return .against
        } else {
            return .abstain
        }
    }

    /// Whether a carried plenum report's mandate is live (design 10.3 item 3;
    /// the Party lane writes `plenum_mandate_until`).
    private func plenumMandateActive(game: Game) -> Bool {
        game.intVariable("plenum_mandate_until") > game.turnNumber
    }

    /// The deterministic part of a member's vote: everything
    /// `determineMemberVote` scores except the variance. Draws nothing, so
    /// `projectVote` can show it before the vote without touching `game.rng`.
    private func memberVoteScore(
        member: GameCharacter,
        item: CommitteeAgendaItem,
        playerVote: PlayerVote,
        committee: StandingCommittee,
        game: Game
    ) -> Int {
        var voteScore = 50  // Neutral starting point

        // Alignment with the chair. With the nomenklatura board seated this is
        // the board's stance score — disposition, appointment debt, fear,
        // grudge, patron, faction, loyalty, rivalry — the same number the
        // Central Committee projection uses, so a client you appointed backs
        // you here too. Without a board, the legacy personal terms apply.
        let alignment = chairAlignment(of: member, committee: committee, playerVote: playerVote, game: game)
        switch playerVote {
        case .for:
            voteScore += alignment
        case .against:
            voteScore -= alignment
        case .abstain:
            break
        }

        // Same faction as sponsor? Strong support
        if let sponsorId = item.sponsorId,
           let sponsor = game.characters.first(where: { $0.templateId == sponsorId }),
           sponsor.factionId == member.factionId {
            voteScore += BalanceConfig.scSponsorFactionVoteBonus
        }

        // OPPOSING faction to sponsor? Push against
        if let sponsorId = item.sponsorId,
           let sponsor = game.characters.first(where: { $0.templateId == sponsorId }),
           sponsor.factionId != member.factionId && sponsor.factionId != nil {
            voteScore -= BalanceConfig.scRivalFactionVotePenalty  // Inter-faction rivalry creates opposition
        }

        // Category alignment with personality — also creates opposition for misaligned members
        switch item.category {
        case .security:
            voteScore += (member.personalityRuthless - 50) / 4  // Can go negative if not ruthless
        case .personnel:
            voteScore += (member.personalityAmbitious - 50) / 4
        case .economic:
            voteScore += (member.personalityCompetent - 50) / 4
        case .ideological:
            voteScore += (member.personalityLoyal - 50) / 4
        default:
            break
        }

        // The plenum mandate: a carried report backs the items you sponsor
        // for a few turns (design 10.3 item 3).
        if item.sponsorId == "player", plenumMandateActive(game: game) {
            voteScore += BalanceConfig.partyPlenumMandateBonus
        }

        // Paranoid members hedge — wider abstention range
        if member.personalityParanoid > 60 {
            voteScore = max(30, min(70, voteScore))
        }

        return voteScore
    }

    // MARK: - Vote Projection

    /// What the chair can read before calling the vote (design §7.1.7): each
    /// member's stance from `determineMemberVote`'s score with the variance
    /// left out. A member whose score sits within the variance of a threshold
    /// is uncertain, as is a ceremonial member whose vote may be downgraded.
    /// Nothing here draws from `game.rng`.
    func projectVote(item: CommitteeAgendaItem, playerVote: PlayerVote, game: Game) -> VoteProjection {
        guard let committee = game.standingCommittee else {
            return VoteProjection(item: item, playerVote: playerVote, members: [], playerVoteWeight: 0)
        }

        let halfWidth = voteVarianceHalfWidth(game: game)
        let forThreshold = BalanceConfig.scVoteForThreshold
        let againstThreshold = BalanceConfig.scVoteAgainstThreshold

        let members = committee.memberIds.compactMap { memberId in
            game.characters.first { $0.templateId == memberId && $0.isAlive }
        }

        let projections = members.map { member -> VoteProjection.Member in
            let score = memberVoteScore(
                member: member,
                item: item,
                playerVote: playerVote,
                committee: committee,
                game: game
            )
            let ceremonial = member.hasCeremonialRole(in: game)
            let stance: VoteProjection.Stance
            if score - halfWidth > forThreshold {
                stance = ceremonial ? .uncertain : .likelyFor
            } else if score + halfWidth < againstThreshold {
                stance = ceremonial ? .uncertain : .likelyAgainst
            } else if score + halfWidth <= forThreshold && score - halfWidth >= againstThreshold {
                stance = .abstains
            } else {
                stance = .uncertain
            }
            return VoteProjection.Member(
                characterId: member.templateId,
                characterName: member.name,
                factionId: member.factionId,
                isChair: member.templateId == committee.chairId,
                score: score,
                stance: stance,
                countsInTally: committee.fullMemberIds.contains(member.templateId)
                    || member.templateId == committee.chairId
            )
        }

        // The player's weight, as resolveVote counts it.
        var playerVoteWeight = 0
        if committee.playerIsOnCommittee {
            let leadershipConfig = CampaignLoader.shared.currentCampaign().leadershipConfig ?? LeadershipConfig()
            playerVoteWeight = max(max(1, leadershipConfig.gsVoteWeight), game.chairmanshipTier.voteWeight)
        }

        return VoteProjection(item: item, playerVote: playerVote, members: projections, playerVoteWeight: playerVoteWeight)
    }

    /// How strongly a member follows the chair's vote (signed; negative =
    /// works against it). Board stance when seated; legacy terms otherwise.
    private func chairAlignment(of member: GameCharacter, committee: StandingCommittee,
                                playerVote: PlayerVote, game: Game) -> Int {
        let board = NomenklaturaService.shared
        if let seated = board.board(in: game) {
            return (board.stanceScore(of: member, board: seated, game: game) - 50) * 3 / 4
        }
        var alignment = (member.disposition - 50) / 2
        if member.personalityAmbitious > 65 && member.disposition < 30 { alignment -= 12 }
        if member.templateId != committee.chairId && playerVote != .abstain {
            alignment += max(0, member.personalityLoyal - 40) / 5
        }
        if member.grudgeLevel < -40 { alignment -= abs(member.grudgeLevel) / 5 }
        return alignment
    }

    /// Hostile = the board stance score at or below "against" (legacy: low disposition).
    private func isHostileToChair(_ member: GameCharacter, game: Game) -> Bool {
        let board = NomenklaturaService.shared
        if let seated = board.board(in: game) {
            return board.stanceScore(of: member, board: seated, game: game) <= BalanceConfig.ccAgainstThreshold
        }
        return member.disposition < BalanceConfig.noConfidenceHostileDispositionThreshold
    }

    private func determineAtmosphere(results: [SCMeetingVoteResult], game: Game) -> CommitteeMeeting.MeetingAtmosphere {
        let rejectedCount = results.filter { !$0.passed }.count
        let totalDissent = results.reduce(0) { $0 + $1.votesAgainst.count }

        if game.stability < 30 || rejectedCount > results.count / 2 {
            return .confrontational
        } else if totalDissent > results.count * 2 || game.stability < 50 {
            return .tense
        } else if rejectedCount == 0 && totalDissent == 0 {
            return .harmonious
        }
        return .performative
    }

    private func priorityValue(_ priority: CommitteeAgendaItem.AgendaPriority) -> Int {
        switch priority {
        case .routine: return 1
        case .important: return 2
        case .urgent: return 3
        case .critical: return 4
        }
    }

    // MARK: - Sponsor Finders

    private func findEconomicSponsor(game: Game) -> String? {
        game.characters
            .filter { $0.isAlive && ($0.factionId == "reformists" || $0.factionId == "youth_league") }
            .max(by: { ($0.positionIndex ?? 0) < ($1.positionIndex ?? 0) })?
            .templateId
    }

    private func findMilitarySponsor(game: Game) -> String? {
        game.characters
            .filter { $0.isAlive && ($0.positionIndex ?? 0) >= 5 }
            .first(where: { $0.factionId == "old_guard" })?
            .templateId
    }

    private func findSecuritySponsor(game: Game) -> String? {
        game.characters
            .filter { $0.isAlive && ($0.positionIndex ?? 0) >= 5 }
            .first(where: { $0.personalityRuthless > 60 })?
            .templateId
    }

    private func findDiplomaticSponsor(game: Game) -> String? {
        game.characters
            .filter { $0.isAlive && ($0.positionIndex ?? 0) >= 5 }
            .first(where: { $0.factionId == "reformists" })?
            .templateId
    }

    private func findChairSponsor(game: Game) -> String? {
        game.standingCommittee?.chairId
    }
}

// MARK: - Meeting Result Types

enum PlayerVote: String {
    case `for`
    case against
    case abstain
}

struct SCMemberVote: Identifiable {
    let id = UUID()
    let characterId: String
    let characterName: String
    let factionId: String?
    let isChair: Bool
}

struct SCMeetingVoteResult: Identifiable {
    let id = UUID()
    let item: CommitteeAgendaItem
    let passed: Bool
    let votesFor: [SCMemberVote]
    let votesAgainst: [SCMemberVote]
    let abstentions: [SCMemberVote]
    let playerInfluenceApplied: Bool
}

/// The projected vote on an agenda item before it is called (§7.1.7).
struct VoteProjection {
    enum Stance {
        case likelyFor
        case likelyAgainst
        case abstains
        case uncertain
    }

    struct Member: Identifiable {
        var id: String { characterId }
        let characterId: String
        let characterName: String
        let factionId: String?
        let isChair: Bool
        /// `determineMemberVote`'s score without the variance.
        let score: Int
        let stance: Stance
        /// Full members and the chair carry weight; candidates' votes are advisory.
        let countsInTally: Bool
    }

    let item: CommitteeAgendaItem
    let playerVote: PlayerVote
    let members: [Member]
    /// How many votes the player casts (0 when not on the committee).
    let playerVoteWeight: Int

    private func weighted(_ stance: Stance) -> Int {
        members.filter { $0.countsInTally && $0.stance == stance }.count
    }

    var likelyFor: Int { weighted(.likelyFor) + (playerVote == .for ? playerVoteWeight : 0) }
    var likelyAgainst: Int { weighted(.likelyAgainst) + (playerVote == .against ? playerVoteWeight : 0) }
    var uncertain: Int { weighted(.uncertain) }

    /// true or false when the uncertain votes cannot change it; nil when they can.
    var projectedPassed: Bool? {
        if likelyFor > likelyAgainst + uncertain { return true }
        if likelyFor + uncertain <= likelyAgainst { return false }
        return nil
    }
}

struct NoConfidenceCheck {
    let isTriggered: Bool
    let hostileMembers: [GameCharacter]
    let hostileCount: Int
    let threshold: Int
}

struct NoConfidenceResult {
    let passed: Bool
    let votesFor: Int
    let votesAgainst: Int
    let narrative: String
    /// The full members who actually voted to remove you — the plotters the
    /// plenum exposes if it backs you.
    let removalVoters: [GameCharacter]
}
