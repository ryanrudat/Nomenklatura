//
//  SettingScrubTests.swift
//  NomenklaturaTests
//
//  The Year 104 setting's catalogs agree with each other and with the spine
//  (§1.6): every bordering region is a zone, every starter partner and cast
//  id resolves to a country and back, the segment mix reproduces the spine's
//  shares, and no catalog, cast or codex name is on the denylist.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class SettingScrubTests: XCTestCase {

    private static let aiKey = "settings.ai.enabled"
    private var previousAISetting: Any?
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUp() async throws {
        let schema = Schema([
            Game.self, GameCharacter.self, GameFaction.self, GameEvent.self, Policy.self,
            PositionHolder.self, SuccessionRelationship.self, PurgeCampaign.self,
            UnlockedAchievement.self, Region.self, ForeignCountry.self, Law.self,
            PositionOffer.self, TradeAgreement.self, NPCRelationship.self, CongressSession.self,
            WorldEventRecord.self, HistoricalSession.self, DeskDocument.self,
        ])
        container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        context = ModelContext(container)
        previousAISetting = UserDefaults.standard.object(forKey: Self.aiKey)
        UserDefaults.standard.set(false, forKey: Self.aiKey)
    }

    override func tearDown() async throws {
        if let previousAISetting {
            UserDefaults.standard.set(previousAISetting, forKey: Self.aiKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.aiKey)
        }
        context = nil
        container = nil
    }

    // MARK: - Regions

    func testTheSevenZonesMatchTheSpine() {
        let ids = RegionCatalog.all.map(\.regionId)
        XCTAssertEqual(ids, (1...7).map { "zone_\($0)" }, "zone ids are logic keys, in order")
        XCTAssertEqual(RegionCatalog.totalPopulation, 140)
        for entry in RegionCatalog.all {
            XCTAssertEqual(entry.segmentMix.total, 100, "\(entry.regionId)'s mix sums to 100")
            XCTAssertFalse(entry.name.hasPrefix("Zone "), "display names drop the Zone N: prefix")
            XCTAssertTrue(NomenklaturaCatalog.post(entry.postId) != nil, "\(entry.regionId)'s post \(entry.postId) exists")
            XCTAssertEqual(NomenklaturaCatalog.post(entry.postId)?.regionId, entry.regionId)
        }
        XCTAssertTrue(RegionCatalog.entry(for: "zone_7")!.hasDistinctLanguage, "the March speaks its own language")
        XCTAssertFalse(RegionCatalog.entry(for: "zone_6")!.hasDistinctLanguage, "the Highlands keep a dialect, not a language")
        XCTAssertEqual(RegionCatalog.all.map { $0.grievances.count }, [0, 2, 4, 3, 3, 4, 3], "grievance counts are a mechanic input and stay")
    }

    func testTheSegmentMixReproducesTheSpineWithinATenth() {
        let spine: [String: Double] = [
            "urbanMiddle": 18, "workers": 27, "rural": 24, "youth": 12,
            "entrepreneurs": 6, "retirees": 9, "periphery": 4,
        ]
        let national = RegionCatalog.nationalSegmentShares
        for (segment, share) in spine {
            XCTAssertEqual(national[segment] ?? -1, share, accuracy: 0.1, segment)
        }
    }

    func testEndowmentsKeepTheNationalTotals() {
        var totals: [StrategicResource: Int] = [:]
        for entry in RegionCatalog.all {
            for (resource, amount) in entry.endowments { totals[resource, default: 0] += amount }
        }
        XCTAssertEqual(totals[.grain], 12)
        XCTAssertEqual(totals[.energy], 29)
        XCTAssertEqual(totals[.components], 9)
        let regions = Region.createDefaultRegions()
        for region in regions {
            XCTAssertEqual(region.endowments, RegionCatalog.entry(for: region.regionId)?.endowments, region.regionId)
        }
    }

    // MARK: - The world

    func testEveryCountryAndStarterPartnerResolvesBothWays() {
        let countries = ForeignCountry.createDefaultCountries()
        let countryIds = Set(countries.map(\.countryId))
        let castIds = Set(WorldCast.all.map(\.countryId))
        XCTAssertEqual(countryIds, castIds, "WorldCast and the default countries name the same twelve")
        XCTAssertEqual(countries.count, 12)

        let zoneIds = Set(RegionCatalog.all.map(\.regionId))
        for country in countries {
            if let border = country.borderingRegionId {
                XCTAssertTrue(zoneIds.contains(border), "\(country.countryId) borders \(border), which must be a zone")
            }
            XCTAssertFalse(country.name.isEmpty)
            XCTAssertFalse(country.countryDescription.isEmpty, "\(country.countryId) has prose")
        }
        XCTAssertTrue(countryIds.contains(WorldCast.superpowerId))
        XCTAssertTrue(countryIds.contains(WorldCast.borderRivalId))
        XCTAssertEqual(countries.first { $0.countryId == WorldCast.borderRivalId }?.politicalBloc, .rival)
        XCTAssertEqual(countries.first { $0.countryId == WorldCast.borderRivalId }?.borderingRegionId, "zone_7")

        let agreements = TradeAgreement.createStarterAgreements(countries: countries)
        XCTAssertEqual(agreements.map(\.partnerCountryId), ["brechtland", "zimograd", "korvath"])
        for agreement in agreements {
            XCTAssertTrue(countryIds.contains(agreement.partnerCountryId))
        }
        XCTAssertEqual(countries.filter(\.hasOurMilitaryBases).map(\.countryId), ["velmora"])
        for role in WorldRole.allCases {
            XCTAssertFalse(WorldCast.countries(with: role).isEmpty, "someone plays \(role)")
        }
        XCTAssertEqual(WorldCast.primaryDiasporaHavenId, "atlantic_union", "ties by countryId among the weight-3 havens")
    }

    func testTheEnemyRuleReadsRelationsNotBloc() {
        let countries = ForeignCountry.createDefaultCountries()
        let brechtland = countries.first { $0.countryId == "brechtland" }!
        XCTAssertFalse(brechtland.isEnemy, "a Concord state we trade with is not an enemy")
        let union = countries.first { $0.countryId == "atlantic_union" }!
        XCTAssertTrue(union.isEnemy, "a Concord state below 0 is")
        let korvath = countries.first { $0.countryId == "korvath" }!
        XCTAssertFalse(korvath.isEnemy)
        korvath.relationshipScore = -60
        XCTAssertTrue(korvath.isEnemy)
    }

    // MARK: - The guard

    func testTheDenylistIsInTheBundleAndCatchesTheOldSetting() {
        XCTAssertTrue(SettingGuard.denylistLoaded, "Resources/setting_denylist.txt must ship in the bundle")
        XCTAssertGreaterThan(SettingGuard.denylist.count, 1000)
        XCTAssertEqual(SettingGuard.violations(in: "The Soviet Union sends greetings from Moscow in 1952.").map(\.term), ["Soviet Union", "Moscow", "1952"])
        XCTAssertTrue(SettingGuard.isClean("The Fraternal Compact sends greetings from Zimograd in Year 104."))
        XCTAssertTrue(SettingGuard.isClean("The Politburo met at Kestrane; the warden filed 2,000 reports."), "Politburo stays; a comma-grouped count is not a year")
        XCTAssertFalse(SettingGuard.isClean("trumped-up charges against a real person"), "the content terms survive")
        XCTAssertTrue(SettingGuard.isClean("trumped-up charges"), "word boundaries, not substrings")
        XCTAssertTrue(SettingGuard.isClean("Chad crossed the Jordan into Georgia"), "ordinary English words are allowed")
    }

    func testNoCatalogOrCodexNameIsOnTheDenylist() {
        var texts: [(String, String)] = []
        for entry in RegionCatalog.all {
            texts.append(("region \(entry.regionId)", [entry.name, entry.city, entry.description, entry.lore.story, entry.lore.secret,
                                                      entry.lore.underground, entry.lore.grievances, entry.lore.figure,
                                                      entry.economicRole, entry.climate, entry.terrain] .joined(separator: " ")
                          + entry.grievances.joined(separator: " ")))
        }
        for entry in WorldCast.all {
            texts.append(("country \(entry.countryId)", [entry.name, entry.officialName, entry.capital, entry.region, entry.function,
                                                        entry.leaderName, entry.description, entry.history, entry.relationship,
                                                        entry.importance].joined(separator: " ") + entry.strategicResources.joined(separator: " ")))
        }
        for bloc in WorldCast.blocs {
            texts.append(("bloc \(bloc.codexId)", bloc.name + " " + bloc.shortDescription + " " + bloc.fullDescription))
        }
        for entry in RegionCatalog.codexEntries + WorldCast.codexEntries {
            texts.append(("codex \(entry.id)", entry.term + " " + entry.shortDescription + " " + entry.fullDescription))
        }
        for post in NomenklaturaCatalog.posts {
            texts.append(("post \(post.id)", post.title + " " + post.summary))
        }
        for era in RevolutionaryCalendar.HistoricalEra.allCases {
            texts.append(("era \(era.rawValue)", era.displayName + " " + era.description + " " + era.themes.joined(separator: " ")))
        }
        for (label, text) in texts {
            let hits = SettingGuard.violations(in: text).map(\.term)
            XCTAssertTrue(hits.isEmpty, "\(label): \(hits)")
        }
    }

    func testTheWorldPromptBlocksNameNothingReal() {
        for block in [RegionCatalog.promptBlock, WorldCast.promptBlock, ScenarioPromptBuilder.settingBlock] {
            let hits = SettingGuard.violations(in: block).map(\.term)
            XCTAssertTrue(hits.isEmpty, "\(hits)")
        }
    }

    func testABootstrappedWorldCarriesNoRealName() {
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "setting_scrub",
            factionId: "old_guard",
            modelContext: context,
            generateCodexWelcome: false,
            rngSeed: 7
        )
        for country in game.foreignCountries {
            let text = [country.name, country.officialName, country.region, country.leaderName, country.leaderTitle,
                        country.rulingParty ?? "", country.countryDescription, country.historySummary,
                        country.relationshipHistory, country.strategicImportance].joined(separator: " ")
            let hits = SettingGuard.violations(in: text).map(\.term)
            XCTAssertTrue(hits.isEmpty, "\(country.countryId): \(hits)")
        }
        for region in game.regions {
            let text = [region.name, region.regionDescription, region.climate, region.terrain].joined(separator: " ")
                + region.historicalGrievances.joined(separator: " ")
            let hits = SettingGuard.violations(in: text).map(\.term)
            XCTAssertTrue(hits.isEmpty, "\(region.regionId): \(hits)")
        }
        for agreement in game.tradeAgreements {
            let hits = SettingGuard.violations(in: agreement.agreementName + " " + agreement.agreementDescription).map(\.term)
            XCTAssertTrue(hits.isEmpty, "\(agreement.agreementId): \(hits)")
        }
        for session in game.historicalSessions {
            let text = [session.title, session.summary, session.secretSummary ?? ""].joined(separator: " ")
                + session.keyDecisions.joined(separator: " ") + session.secretDecisions.joined(separator: " ")
                + session.memberChanges.joined(separator: " ")
            let hits = SettingGuard.violations(in: text).map(\.term)
            XCTAssertTrue(hits.isEmpty, "\(session.title): \(hits)")
        }
    }
}
