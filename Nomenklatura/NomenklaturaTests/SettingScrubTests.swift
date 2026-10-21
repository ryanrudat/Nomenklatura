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

    /// The scenario schema sent as output_config.format stays inside the
    /// structured-outputs limits: every object closed, at most 24 optional
    /// properties, no union types, and the same bytes on every encode (a
    /// changed schema recompiles and invalidates the prompt cache).
    func testTheScenarioSchemaFitsStructuredOutputLimits() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let first = try encoder.encode(ScenarioOutputSchema.schema)
        let second = try encoder.encode(ScenarioOutputSchema.schema)
        XCTAssertEqual(first, second, "the schema encodes to the same bytes every time")

        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: first) as? [String: Any])
        var optional = 0
        var unions = 0
        var objects = 0
        func walk(_ node: Any) {
            if let list = node as? [Any] { list.forEach(walk); return }
            guard let dict = node as? [String: Any] else { return }
            if dict["anyOf"] != nil || dict["type"] is [Any] { unions += 1 }
            if dict["type"] as? String == "object" {
                objects += 1
                XCTAssertEqual(dict["additionalProperties"] as? Bool, false, "every object is closed")
                let properties = dict["properties"] as? [String: Any] ?? [:]
                let required = Set(dict["required"] as? [String] ?? [])
                XCTAssertTrue(required.isSubset(of: Set(properties.keys)), "required names only real properties")
                optional += properties.count - required.count
            }
            dict.values.forEach(walk)
        }
        walk(root)
        XCTAssertGreaterThan(objects, 5)
        XCTAssertLessThanOrEqual(optional, 24, "optional properties: \(optional)")
        XCTAssertLessThanOrEqual(unions, 16, "union-typed properties: \(unions)")

        let options = try XCTUnwrap((root["properties"] as? [String: Any])?["options"] as? [String: Any])
        let option = try XCTUnwrap(options["items"] as? [String: Any])
        let effects = try XCTUnwrap((option["properties"] as? [String: Any])?["statEffects"] as? [String: Any])
        XCTAssertEqual(Set(effects["required"] as? [String] ?? []), Set(ScenarioValidator.nationalStatKeys))
    }

    /// An AI option over the trade-off limits is scaled inside them, not
    /// discarded: signs hold, no value grows, and the limits are met.
    func testAnOverLimitOptionIsBroughtInsideTheTradeOffLimits() {
        let national = ["stability": 15, "treasury": 10, "foodSupply": 0]
        let personal = ["standing": 5, "rivalThreat": 3]
        let (fixedNational, fixedPersonal) = ScenarioValidator.rebalanced(national: national, personal: personal)

        var good = 0, bad = 0
        for (stat, value) in fixedNational.merging(fixedPersonal, uniquingKeysWith: +) {
            let forPlayer = stat == "rivalThreat" ? -value : value
            if forPlayer > 0 { good += forPlayer } else { bad -= forPlayer }
        }
        XCTAssertLessThanOrEqual(good, BalanceConfig.maxTotalPositiveEffects)
        XCTAssertLessThanOrEqual(bad, BalanceConfig.maxTotalNegativeEffects)
        XCTAssertLessThanOrEqual(abs(good - bad), BalanceConfig.maxNetImbalance, "net \(good - bad)")
        for (stat, value) in national.merging(personal, uniquingKeysWith: +) {
            let fixed = fixedNational[stat] ?? fixedPersonal[stat] ?? 0
            XCTAssertLessThanOrEqual(abs(fixed), abs(value), "\(stat) did not grow")
            XCTAssertTrue(fixed == 0 || (fixed > 0) == (value > 0), "\(stat) kept its sign")
        }

        let inside = (["stability": 6, "treasury": -4], ["standing": 2])
        let unchanged = ScenarioValidator.rebalanced(national: inside.0, personal: inside.1)
        XCTAssertEqual(unchanged.0, inside.0)
        XCTAssertEqual(unchanged.1, inside.1)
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

// MARK: - The cast

extension SettingScrubTests {

    /// All 38 starting characters carry Year 104 names that follow their
    /// culture's suffix rule (§1.4): a Republic surname is a stem and a home
    /// suffix; the one Varesh name in the cast is a house.
    func testTheStartingCastFollowsTheNamingCultures() {
        let templates = CampaignLoader.shared.currentCampaign().startingCharacters
        XCTAssertEqual(templates.count, 38)
        let expectedNames: [String: String] = [
            "brenner": "Teodar Brennane", "ozols": "Arvel Ozvane", "morozova": "Ilka Morvesk", "kadaris": "Doran Kadesk",
            "steinmetz": "Halvek Stennar", "polzin": "Joric Polvane", "kirillova": "Vessa Kirane", "crawford": "Kerran Corveth",
            "mason": "Mattis Marvane", "sullivan_i": "Senna Sulvar", "collins": "Pell Kolvesk", "wallace": "Edrik Valesk",
            "edwards": "Oskel Edrane", "strickland": "Brannek Strellar", "reynolds": "Rova Renesk", "marshall": "Sarel Marreth",
            "graham": "Tamsen Gravane", "roberts": "Lusan Robeth", "lawrence": "Velan Larrith", "sanchez": "Orsa Santar",
            "chambers": "Aurin Kammesk", "kowalski": "Vantor Kovarn", "carpenter": "Teslan Karpane", "thompson": "Oren Tolund",
            "erickson": "Liesa Erarn", "fletcher": "Haldor Fessane", "bellows": "Dovan Bellesk", "orlando": "Ostrel Orvar",
            "spencer": "Sevrin Spaneth", "sheridan": "Jaskel Sheresk", "armstrong": "Natan Armar", "lincoln": "Andrik Linvar",
            "bodine": "Samel Bodeth", "peterson": "Pavo Petresk", "walsh": "Teo Walvane", "sutton": "Ivel Suttar",
            "kowalczyk": "Edvan Zorvar", "kennedy": "Kenric Nedane",
        ]
        for template in templates {
            XCTAssertEqual(template.name, expectedNames[template.id], template.id)
            let surname = String(template.name.split(separator: " ").last ?? "")
            XCTAssertTrue(NameCulture.isRepublicSurname(surname), "\(template.id): \(surname) does not carry a Republic home suffix")
            let text = [template.name, template.title, template.backstory ?? "", template.originLocation ?? "",
                        template.familyBackground ?? "", template.speechPattern].joined(separator: " ")
                + (template.secrets ?? []).map { $0.title + " " + $0.content }.joined(separator: " ")
                + (template.relationships ?? []).map { $0.targetCharacterName + " " + $0.description }.joined(separator: " ")
            let hits = SettingGuard.violations(in: text).map(\.term)
            XCTAssertTrue(hits.isEmpty, "\(template.id): \(hits)")
        }
        XCTAssertEqual(Set(templates.map(\.name)).count, 38, "no two cast members share a name")
    }

    func testTheNamingCulturesDrawDeterministicallyAndFollowTheirRules() {
        var rng = SeededRNG(seed: 11)
        var again = SeededRNG(seed: 11)
        for culture in NameCulture.allCases {
            let a = NameCulture.draw(culture, gender: .masculine, region: "zone_2", using: &rng)
            let b = NameCulture.draw(culture, gender: .masculine, region: "zone_2", using: &again)
            XCTAssertEqual(a, b, "\(culture) draws the same name from the same seed")
            XCTAssertTrue(SettingGuard.isClean(a), "\(culture): \(a)")
        }
        for _ in 0..<40 {
            let republic = NameCulture.draw(.republic, gender: .feminine, region: "zone_5", using: &rng)
            XCTAssertTrue(republic.hasSuffix("eth") || republic.hasSuffix("ith"), "coast surnames end -eth/-ith: \(republic)")
            let varesh = NameCulture.draw(.varesh, gender: .masculine, using: &rng)
            XCTAssertTrue(NameCulture.isVareshHouse(String(varesh.split(separator: " ").last!)), varesh)
        }
        let used: Set<String> = ["Pavo Petresk"]
        let drawn = NameCulture.draw(.republic, gender: .masculine, avoiding: used, using: &rng)
        XCTAssertFalse(used.contains(drawn))
        for post in NomenklaturaCatalog.posts {
            XCTAssertFalse(post.title.contains("BPS") || post.title.contains("Gosplan"), post.id)
        }
    }

    /// Composed surnames never reach the source lint, so every stem + suffix
    /// pairing is checked here (one stem once composed a real surname).
    func testEveryComposedRepublicSurnameIsClean() {
        XCTAssertTrue(SettingGuard.denylistLoaded)
        for stem in NameCulture.republicStems {
            for suffix in NameCulture.allRepublicSuffixes {
                let surname = stem + suffix
                XCTAssertTrue(SettingGuard.isClean(surname), "composed surname \(surname) is on the denylist")
            }
        }
    }
}
