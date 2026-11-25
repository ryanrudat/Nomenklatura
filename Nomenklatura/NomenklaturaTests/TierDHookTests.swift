//
//  TierDHookTests.swift
//  NomenklaturaTests
//
//  Pinning tests for the Tier D pass, which gave ~29 formerly-cosmetic
//  actions real systemic hooks. Each test exercises one of the most
//  consequential hooks end-to-end through the same service entry points
//  the UI uses, so a future refactor that quietly disconnects a hook
//  (the exact failure mode Tier D existed to fix) fails CI.
//
//  Determinism: paths that roll consume Game.rng (SplitMix64). Seed 10's
//  first 1...100 draw is 4 (verified by RegressionTests'
//  testAbrogateTreatyRemovesTreatyOnSuccess), which succeeds against any
//  chance ≥ the 5% validation floor — so success-gated hooks are pinned
//  with variables["rng_seed"] = "10". All other tested paths draw no RNG.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class TierDHookTests: XCTestCase {

    private static let schemaTypes: [any PersistentModel.Type] = [
        Game.self,
        GameCharacter.self,
        GameFaction.self,
        GameEvent.self,
        Policy.self,
        PositionHolder.self,
        SuccessionRelationship.self,
        PurgeCampaign.self,
        UnlockedAchievement.self,
        Region.self,
        ForeignCountry.self,
        Law.self,
        PositionOffer.self,
        TradeAgreement.self,
        NPCRelationship.self,
        CongressSession.self,
        WorldEventRecord.self,
        HistoricalSession.self,
        StandingCommittee.self
    ]

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(Self.schemaTypes)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    private func makeGame(in context: ModelContext) -> Game {
        let game = Game(campaignId: "tier_d_hook_test")
        context.insert(game)
        return game
    }

    private func makeCharacter(
        _ templateId: String,
        name: String,
        position: Int? = nil,
        disposition: Int = 50,
        factionId: String? = nil
    ) -> GameCharacter {
        let character = GameCharacter(templateId: templateId, name: name, title: nil, role: .neutral)
        character.positionIndex = position
        character.disposition = disposition
        character.factionId = factionId
        return character
    }

    // MARK: - plant_evidence → launch_formal_investigation loop

    /// The evidence store (written by conduct_surveillance / plant_evidence)
    /// must be CONSUMED when a formal investigation opens, and its value must
    /// seed the canonical prosecution's evidence level — the loop that makes
    /// planting evidence matter. Guards both halves: no double-spend, no
    /// evidence lost in the handoff.
    func testLaunchInvestigationConsumesPlantedEvidence() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        let target = makeCharacter("suspect_minister", name: "Minister Volsky", position: 3)
        game.characters.append(target)

        let evidenceKey = "evidence_\(target.id.uuidString)"
        game.variables[evidenceKey] = "50"

        let action = try XCTUnwrap(SecurityAction.action(withId: "launch_formal_investigation"))
        let result = SecurityActionService.shared.executeAction(
            action,
            targetCharacter: target,
            targetFaction: nil,
            for: game,
            modelContext: context
        )

        XCTAssertTrue(result.succeeded, "Multi-turn investigation must initiate (was: \(result.description))")
        XCTAssertNil(game.variables[evidenceKey], "The evidence store must be consumed at initiation")

        let prosecution = try XCTUnwrap(
            ProsecutionPipelineService.shared.activeProsecution(for: target.id, in: game),
            "Opening a formal investigation must register a canonical prosecution"
        )
        XCTAssertEqual(prosecution.stage, .investigation, "Fresh case starts at the investigation stage")
        XCTAssertEqual(prosecution.evidenceLevel, 50, "Stored evidence (50) must seed the prosecution (was \(prosecution.evidenceLevel))")
        XCTAssertEqual(prosecution.initiator, .bureauDirective, "Security-bureau lane owns this prosecution")
        XCTAssertEqual(SecurityActionService.shared.getPendingActions(for: game).count, 1, "The 2-turn investigation must be on the pending books")
    }

    // MARK: - falsify_reports ↔ audit loop

    /// An audit within the window must surface fresh falsified reports as a
    /// scandal exactly once: standing drops, corruption evidence accrues
    /// (feeding the Discipline Commission pipeline), and the falsification is
    /// consumed so a second audit finds nothing.
    func testFalsifiedReportsAuditScandalFiresOnceWithinWindow() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)
        game.turnNumber = 6
        game.flags.append("falsified_reports")
        game.setIntVariable("falsified_reports_turn", 3)   // 3 turns old — inside the 8-turn window

        let standingBefore = game.standing
        let evidenceBefore = game.corruptionEvidence

        let scandal = EconomicActionService.shared.resolveFalsifiedReportsAudit(for: game)

        XCTAssertNotNil(scandal, "Fresh fraud inside the audit window must surface as a scandal")
        XCTAssertFalse(game.flags.contains("falsified_reports"), "The audit must consume the falsification flag")
        XCTAssertEqual(
            game.standing,
            standingBefore + BalanceConfig.falsifiedReportsScandalStandingPenalty,
            "Scandal must cost standing (was \(game.standing))"
        )
        XCTAssertEqual(
            game.corruptionEvidence,
            evidenceBefore + BalanceConfig.falsifiedReportsScandalEvidenceGain,
            "Scandal must add corruption evidence against the player (was \(game.corruptionEvidence))"
        )

        let standingAfterScandal = game.standing
        XCTAssertNil(EconomicActionService.shared.resolveFalsifiedReportsAudit(for: game), "A second audit must find nothing — the fraud was consumed")
        XCTAssertEqual(game.standing, standingAfterScandal, "A second audit must not double-charge")
    }

    // MARK: - five_year_plan cycle review

    /// When the plan cycle ends with every sector target met, the triumph
    /// band must apply its standing/elite-loyalty swings and clear the plan
    /// state so a new plan can be adopted.
    func testFiveYearPlanTriumphReviewAppliesSwingsAndClearsState() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)
        game.turnNumber = 10

        var targets: [String: Int] = [:]
        for sector in EconomicSector.allCases {
            targets[sector.rawValue] = 1   // every seeded sector output beats this
        }
        XCTAssertEqual(targets.count, 8, "Precondition: the plan fixes a target for all 8 sectors")
        let plan = FiveYearPlanState(startTurn: 1, endTurn: 10, ambitious: false, targets: targets)
        let planData = try JSONEncoder().encode(plan)
        game.variables["five_year_plan_state"] = String(data: planData, encoding: .utf8)

        let standingBefore = game.standing
        let eliteBefore = game.eliteLoyalty

        _ = EconomicActionService.shared.advanceProjects(for: game, modelContext: context)

        XCTAssertNil(game.variables["five_year_plan_state"], "The reviewed plan must be cleared")
        XCTAssertEqual(
            game.standing,
            standingBefore + BalanceConfig.fiveYearPlanTriumphStanding,
            "8/8 targets met is the triumph band (+\(BalanceConfig.fiveYearPlanTriumphStanding) standing, was \(game.standing))"
        )
        XCTAssertEqual(
            game.eliteLoyalty,
            eliteBefore + BalanceConfig.fiveYearPlanTriumphEliteLoyalty,
            "Triumph also pays elite loyalty (was \(game.eliteLoyalty))"
        )
        XCTAssertTrue(game.events.contains { $0.summary.contains("a triumph") }, "The review must be logged as a triumph")
    }

    // MARK: - purge_faction roster consequences

    /// A completed purge campaign must actually break the faction: every
    /// member takes disposition/grudge hits (conspiracy fuel), the faction
    /// loses power and standing, and the worst-disposed member becomes the
    /// centerpiece prosecution with seeded evidence.
    func testPurgeFactionCampaignBreaksFactionRoster() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        let faction = GameFaction(factionId: "opposition", name: "Opposition Bloc")
        context.insert(faction)
        game.factions.append(faction)

        let scapegoat = makeCharacter("opp_hardliner", name: "Secretary Brandt", position: 5, disposition: -30, factionId: "opposition")
        let waverer = makeCharacter("opp_waverer", name: "Deputy Okonkwo", position: 4, disposition: 10, factionId: "opposition")
        let careerist = makeCharacter("opp_careerist", name: "Director Feld", position: 3, disposition: 40, factionId: "opposition")
        game.characters.append(contentsOf: [scapegoat, waverer, careerist])

        let action = try XCTUnwrap(PartyAction.allActions.first { $0.id == "purge_faction" })
        let treasuryBefore = game.treasury
        let initiation = PartyActionService.shared.executeAction(
            action,
            target: .faction("opposition"),
            for: game,
            modelContext: context
        )
        XCTAssertEqual(game.treasury, treasuryBefore - action.treasuryCost, "The one-off treasury is charged at signing (R17)")
        XCTAssertTrue(initiation.succeeded, "Campaign must initiate (was: \(initiation.description))")
        let campaign = try XCTUnwrap(initiation.campaignStarted)
        XCTAssertEqual(campaign.targetFactionId, "opposition", "The campaign must lock onto the targeted faction")

        // Jump to the completion turn; advanceCampaigns resolves at turnNumber + 1.
        game.turnNumber = campaign.completionTurn - 1
        game.variables["rng_seed"] = "10"   // first draw 4 — beats any chance ≥ the 5% floor

        let completions = PartyActionService.shared.advanceCampaigns(for: game, modelContext: context)
        XCTAssertEqual(completions.count, 1, "The campaign must resolve")
        XCTAssertTrue(completions[0].succeeded, "Pinned seed must make the completion roll succeed")

        XCTAssertEqual(scapegoat.disposition, -30 - BalanceConfig.purgeFactionMemberDispositionHit, "Every member takes the disposition hit")
        XCTAssertEqual(waverer.disposition, 10 - BalanceConfig.purgeFactionMemberDispositionHit)
        XCTAssertEqual(careerist.disposition, 40 - BalanceConfig.purgeFactionMemberDispositionHit)
        XCTAssertEqual(scapegoat.grudgeLevel, -BalanceConfig.purgeFactionMemberGrudgeHit, "Members leave with a grudge (negative = grudge)")
        XCTAssertEqual(faction.power, 50 - BalanceConfig.purgeFactionPowerHit, "Faction power must be broken (was \(faction.power))")
        XCTAssertEqual(faction.playerStanding, 50 - BalanceConfig.purgeFactionStandingHit, "Faction standing toward the player must crater")
        XCTAssertTrue(game.flags.contains("faction_purged_opposition_turn_\(game.turnNumber)"), "The purge must be flagged for downstream systems")

        let pipeline = ProsecutionPipelineService.shared
        let prosecution = try XCTUnwrap(
            pipeline.activeProsecution(for: scapegoat.id, in: game),
            "The worst-disposed member must become the centerpiece case"
        )
        XCTAssertEqual(prosecution.stage, .investigation)
        XCTAssertEqual(prosecution.evidenceLevel, BalanceConfig.purgeFactionEvidenceLevel, "The purge seeds the prosecution's evidence")
        XCTAssertNil(pipeline.activeProsecution(for: waverer.id, in: game), "Only the scapegoat is prosecuted")
        XCTAssertTrue(PartyActionService.shared.getActiveCampaigns(for: game).isEmpty, "The completed campaign must leave the books")
    }

    // MARK: - pack_standing_committee roster mutation

    /// Packing the committee must be a REAL roster mutation: the most hostile
    /// member loses their seat, the best-disposed eligible loyalist inherits
    /// the exact seat type, and the ousted member leaves with the grudge that
    /// feeds the conspiracy system.
    func testPackStandingCommitteeSwapsHostileForLoyalist() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        let hostile = makeCharacter("hostile_member", name: "Comrade Weiss", position: 6, disposition: -40)
        let candidate = makeCharacter("candidate_member", name: "Comrade Duval", position: 5, disposition: 0)
        let loyalist = makeCharacter("loyal_outsider", name: "Comrade Sarno", position: 5, disposition: 60)
        game.characters.append(contentsOf: [hostile, candidate, loyalist])

        let committee = StandingCommittee()
        committee.fullMemberIds = ["hostile_member"]
        committee.candidateMemberIds = ["candidate_member"]
        context.insert(committee)
        game.standingCommittee = committee

        let narrative = PersonalActionGenerator.applyPackStandingCommittee(game: game)

        XCTAssertNotNil(narrative, "The swap must resolve and narrate")
        XCTAssertEqual(committee.fullMemberIds, ["loyal_outsider"], "The loyalist must inherit the FULL seat (was \(committee.fullMemberIds))")
        XCTAssertEqual(committee.candidateMemberIds, ["candidate_member"], "The candidate seat must be untouched")
        XCTAssertFalse(committee.isMember("hostile_member"), "The hostile member must be off the committee")
        XCTAssertEqual(hostile.disposition, -40 - BalanceConfig.packCommitteeOustedDispositionHit, "Losing a seat by the Chairman's hand cuts deep")
        XCTAssertEqual(hostile.grudgeLevel, -BalanceConfig.packCommitteeOustedGrudgeHit, "The ousted member must carry the grudge (negative = grudge)")
        XCTAssertEqual(loyalist.disposition, 60 + BalanceConfig.packCommitteeLoyalistDispositionGain, "The seated loyalist warms further")
        XCTAssertEqual(loyalist.gratitudeLevel, BalanceConfig.packCommitteeLoyalistGratitudeGain, "The seat is a debt the loyalist remembers")
    }

    // MARK: - modify_constitution amendment slate

    /// Each play of modify_constitution must force exactly the next
    /// un-amended law on the fixed slate through the Laws registry, in
    /// order, one move per law, with the delayed backlash scheduled — and
    /// the slate must exhaust after three amendments.
    func testModifyConstitutionWalksAmendmentSlateInOrder() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        for law in Law.createDefaultLaws() {
            context.insert(law)
            game.laws.append(law)
        }
        func law(_ id: String) -> Law? { game.laws.first { $0.lawId == id } }

        XCTAssertNotNil(PersonalActionGenerator.applyModifyConstitution(game: game), "First amendment must apply")
        XCTAssertEqual(law("collective_leadership")?.lawCurrentState, .abolished, "Slate order: collective leadership falls first")
        XCTAssertEqual(law("appointment_approval")?.lawCurrentState, .defaultState, "Only one law moves per play")

        XCTAssertNotNil(PersonalActionGenerator.applyModifyConstitution(game: game), "Second amendment must apply")
        XCTAssertEqual(law("appointment_approval")?.lawCurrentState, .abolished, "Slate order: appointment approval falls second")

        XCTAssertNotNil(PersonalActionGenerator.applyModifyConstitution(game: game), "Third amendment must apply")
        XCTAssertEqual(law("assembly_rights")?.lawCurrentState, .strengthened, "Slate order: assembly regulations entrench third")

        XCTAssertNil(PersonalActionGenerator.applyModifyConstitution(game: game), "The slate must exhaust after three amendments")
        XCTAssertEqual(law("collective_leadership")?.lawCurrentState, .abolished, "An already-moved law must never move again")
        XCTAssertEqual(game.lawsModifiedCount, 3, "Each amendment counts toward power consolidation")
        XCTAssertEqual(
            game.intVariable("elite_resentment"),
            3 * BalanceConfig.constitutionAmendmentEliteResentment,
            "Every amendment feeds elite resentment"
        )

        let backlash = try XCTUnwrap(law("collective_leadership")?.pendingConsequences.first, "An abolished institutional law must schedule backlash")
        XCTAssertEqual(backlash.type, .eliteBacklash)
        XCTAssertEqual(backlash.magnitude, 60, "Abolition is severity 3 → magnitude 20 × 3 (was \(backlash.magnitude))")
        XCTAssertEqual(law("assembly_rights")?.pendingConsequences.first?.type, .popularUnrest, "A political-law amendment schedules popular unrest instead")
    }

    // MARK: - nationalize_sector drag + skim

    /// Nationalizing a sector must apply the one-time efficiency hit at
    /// execution and then skim the sector's output into the treasury on
    /// every per-turn processing tick.
    func testNationalizeSectorAppliesEfficiencyDragAndTreasurySkim() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)
        // Seed 10's first 1...100 draw is 4 — succeeds at any chance ≥ the 5% floor.
        game.variables["rng_seed"] = "10"

        let action = try XCTUnwrap(EconomicAction.allActions.first { $0.id == "nationalize_sector" })
        let efficiencyBefore = game.sectorPerformance(for: .heavyIndustry).efficiency

        let result = EconomicActionService.shared.executeAction(
            action,
            targetSector: .heavyIndustry,
            for: game,
            modelContext: context
        )

        XCTAssertTrue(result.succeeded, "Pinned seed must make the nationalization roll succeed (was: \(result.description))")
        XCTAssertTrue(game.flags.contains("nationalized_heavyIndustry"), "The per-turn processor reads this flag")
        XCTAssertEqual(
            game.sectorPerformance(for: .heavyIndustry).efficiency,
            efficiencyBefore + BalanceConfig.nationalizedSectorEfficiencyPenalty,
            "One-time efficiency hit must land (was \(game.sectorPerformance(for: .heavyIndustry).efficiency))"
        )

        let treasuryBefore = game.treasury
        let output = game.sectorPerformance(for: .heavyIndustry).actualOutput
        let expectedSkim = max(1, output / BalanceConfig.nationalizedSectorTreasuryDivisor)

        _ = EconomicActionService.shared.advanceProjects(for: game, modelContext: context)

        XCTAssertEqual(
            game.treasury,
            treasuryBefore + expectedSkim,
            "Per-turn skim must be the sector's output ÷ \(BalanceConfig.nationalizedSectorTreasuryDivisor), floored at 1 (was +\(game.treasury - treasuryBefore))"
        )
    }

    // MARK: - Theater-scoped military purge directive

    /// Issuing nationwide_military_purge as a directive with a theater target
    /// must create a campaign scoped to that theater — shorter duration and
    /// the theater recorded on the campaign so completion applies the lighter
    /// theater profile — and spend a directive point.
    func testTheaterScopedMilitaryPurgeDirectiveCreatesScopedCampaign() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let game = makeGame(in: context)

        let task = BureauTask(
            id: "dir_nationwide_military_purge",
            bureauTrack: ExpandedCareerTrack.militaryPolitical.rawValue,
            name: "Nationwide Military Purge",
            briefDescription: "Launch military-wide anti-corruption purge",
            iconName: "flame.fill",
            actionId: "nationwide_military_purge",
            actionCategory: "military",
            minimumPosition: 7,
            cooldownTurns: 12,
            estimatedDuration: 4,
            riskLevel: .critical
        )
        // The directive point is the classic loop's price. A game with no
        // loop key plays the new loop, where the same directive costs an
        // Hour (`Game.signingPoints`; TodayDeadEndTests covers that side).
        game.setTurnLoop(.classic)
        let directivePointsBefore = game.directivePoints

        let result = TurnCoordinator.shared.executeDirective(
            task,
            game: game,
            modelContext: context,
            target: .region(TheaterCommand.eastern.rawValue)
        )

        XCTAssertTrue(result.succeeded, "Campaign directive must initiate (was: \(result.description))")

        let campaigns = MilitaryActionService.shared.getActiveCampaigns(for: game)
        XCTAssertEqual(campaigns.count, 1, "Exactly one campaign must be on the books")
        let campaign = try XCTUnwrap(campaigns.first)
        XCTAssertEqual(campaign.actionId, "nationwide_military_purge")
        XCTAssertEqual(campaign.targetTheater, .eastern, "The theater target must be recorded on the campaign — completion reads it for scope")
        XCTAssertEqual(
            campaign.completionTurn,
            game.turnNumber + MilitaryAction.theaterPurgeExecutionTurns,
            "A theater-scoped purge runs \(MilitaryAction.theaterPurgeExecutionTurns) turns, not the nationwide 4"
        )
        XCTAssertEqual(game.directivePoints, directivePointsBefore - 1, "Initiating the directive must spend a directive point")
    }
}
