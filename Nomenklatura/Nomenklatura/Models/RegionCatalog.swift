//
//  RegionCatalog.swift
//  Nomenklatura
//
//  The seven zones of the People's Socialist Republic in Year 104: the single
//  source for each region's name, main city, party post, type, population,
//  flags, grievances, strategic endowments, society segment mix, surveillance
//  deployment seed and layer posture, and the lore seed the AI prompt and the
//  codex read. `Region.createDefaultRegions()` builds the SwiftData regions
//  from it; the society and surveillance services read the mix and the
//  deployment seeds directly. Zone ids and region post ids are logic keys and
//  never change.
//

import Foundation

// MARK: - Segment mix

/// Share of a region's population in each society segment, in whole points
/// summing to 100. Keyed by the society model's segment ids so the society
/// service can read it without a type dependency on this file.
struct SegmentMix: Codable, Equatable {
    /// Segment ids in the society model's fixed order.
    static let segmentIds = ["urbanMiddle", "workers", "rural", "youth", "entrepreneurs", "retirees", "periphery"]

    let urbanMiddle: Int
    let workers: Int
    let rural: Int
    let youth: Int
    let entrepreneurs: Int
    let retirees: Int
    let periphery: Int

    init(_ urbanMiddle: Int, _ workers: Int, _ rural: Int, _ youth: Int,
         _ entrepreneurs: Int, _ retirees: Int, _ periphery: Int) {
        self.urbanMiddle = urbanMiddle
        self.workers = workers
        self.rural = rural
        self.youth = youth
        self.entrepreneurs = entrepreneurs
        self.retirees = retirees
        self.periphery = periphery
    }

    /// The mix as a dictionary keyed by segment id.
    var shares: [String: Int] {
        [
            "urbanMiddle": urbanMiddle, "workers": workers, "rural": rural, "youth": youth,
            "entrepreneurs": entrepreneurs, "retirees": retirees, "periphery": periphery,
        ]
    }

    /// Share (0–100) of the named segment; 0 for an unknown id.
    func share(of segmentId: String) -> Int {
        shares[segmentId] ?? 0
    }

    var total: Int {
        urbanMiddle + workers + rural + youth + entrepreneurs + retirees + periphery
    }
}

// MARK: - Lore seed

/// Five strings per region, read by the system prompt's region block and the
/// codex region entries. The desk generators may quote them.
struct LoreSeed: Codable, Equatable {
    /// What the region is and how it got here.
    let story: String
    /// What the archive holds that the region's officials would rather it did not.
    let secret: String
    /// Who organizes outside the Party's sight.
    let underground: String
    /// What the region remembers against the center.
    let grievances: String
    /// A person on the receiving end of the system.
    let figure: String
}

// MARK: - Catalog entry

struct RegionCatalogEntry: Identifiable {
    var id: String { regionId }

    /// Zone id, a logic key ("zone_1" … "zone_7").
    let regionId: String
    /// Display name, without any "Zone N:" prefix.
    let name: String
    /// Compact name for stamps, cards and headlines.
    let shortName: String
    /// The main city, or the place that stands for the region.
    let city: String
    /// The regional first-secretary post that governs it (NomenklaturaCatalog).
    let postId: String
    /// The codex entry id, kept from the first edition.
    let codexId: String
    let type: RegionType
    /// In millions.
    let population: Int
    /// Years since the region came under the Republic (never read by mechanics).
    let yearsInUnion: Int
    /// One line for prompts and cards.
    let economicRole: String
    let climate: String
    let terrain: String
    let hasDistinctCulture: Bool
    let hasDistinctLanguage: Bool
    /// Past wrongs the region remembers. The count is a mechanic input.
    let grievances: [String]
    /// Per-turn strategic extraction capacity.
    let endowments: [StrategicResource: Int]
    let segmentMix: SegmentMix
    /// 0–100: the predecessor's deployment of the surveillance stack here.
    let deploymentSeed: Int
    /// Per regional layer multiplier on the seed; a missing layer reads 1.0.
    let layerPosture: [String: Double]
    let lore: LoreSeed
    /// Multi-paragraph prose for the region's detail view.
    let description: String

    /// Posture multiplier for a surveillance layer id; 1.0 when unset.
    func posture(for layerId: String) -> Double {
        layerPosture[layerId] ?? 1.0
    }
}

// MARK: - Catalog

enum RegionCatalog {

    /// Regional surveillance layers that take a per-zone posture.
    static let posturedLayers = ["sensors", "platforms", "finance", "mobility", "grid"]

    /// The predecessor's priority zones for the Grid.
    static let priorityZoneIds = ["zone_1", "zone_7"]

    /// The capital's zone id.
    static let capitalZoneId = "zone_1"

    /// The seven zones in zone-id order.
    static let all: [RegionCatalogEntry] = [kestrane, torvesk, dalmar, ulmark, selveth, teshar, varesh]

    private static let byId: [String: RegionCatalogEntry] = Dictionary(uniqueKeysWithValues: all.map { ($0.regionId, $0) })

    static func entry(for regionId: String) -> RegionCatalogEntry? {
        byId[regionId]
    }

    /// The entry governed by a regional post id ("region_capital" …).
    static func entry(forPost postId: String) -> RegionCatalogEntry? {
        all.first { $0.postId == postId }
    }

    /// Display name for a zone id, or the id itself when unknown.
    static func name(for regionId: String) -> String {
        entry(for: regionId)?.name ?? regionId
    }

    /// Main city for a zone id.
    static func city(for regionId: String) -> String {
        entry(for: regionId)?.city ?? "the district center"
    }

    /// Compact name for a zone id.
    static func shortName(for regionId: String) -> String {
        entry(for: regionId)?.shortName ?? "Central Zone"
    }

    /// Total population in millions.
    static var totalPopulation: Int {
        all.reduce(0) { $0 + $1.population }
    }

    /// Population-weighted national segment shares, in points (sum ≈ 100).
    static var nationalSegmentShares: [String: Double] {
        let total = Double(totalPopulation)
        var shares: [String: Double] = [:]
        for id in SegmentMix.segmentIds {
            let weighted = all.reduce(0.0) { $0 + Double($1.population) * Double($1.segmentMix.share(of: id)) }
            shares[id] = weighted / total
        }
        return shares
    }

    /// The region block of the AI system prompt.
    static var promptBlock: String {
        let lines = all.map { entry -> String in
            "- \(entry.name) (\(entry.city)): \(entry.economicRole). \(entry.lore.story)"
        }
        return "REGIONS:\n" + lines.joined(separator: "\n")
    }

    /// The codex's region entries, written from the lore seeds.
    static var codexEntries: [CodexEntry] {
        all.map { entry in
            let grievanceLine = entry.grievances.isEmpty
                ? "The district records no grievance against the center. The center records several against the district."
                : "What the region remembers: \(entry.lore.grievances)."
            let body = """
            \(entry.lore.story)

            \(grievanceLine) Outside the Party's sight: \(entry.lore.underground).

            On the receiving end: \(entry.lore.figure).

            What the archive holds: \(entry.lore.secret).
            """
            return CodexEntry(
                id: entry.codexId,
                term: entry.name,
                shortDescription: "\(entry.city): \(entry.economicRole)",
                fullDescription: body,
                category: .regions,
                relatedEntries: codexRelatedEntries[entry.regionId] ?? []
            )
        }
    }

    private static let codexRelatedEntries: [String: [String]] = [
        "zone_1": ["the_grid", "red_pass_spring", "politburo", "general_secretary", "state_protection"],
        "zone_2": ["red_pass_spring", "revolution", "five_year_plan", "industrial_output", "brechtland"],
        "zone_3": ["founding", "purge", "five_year_plan"],
        "zone_4": ["purge", "frontier_war", "zimograd", "state_protection"],
        "zone_5": ["the_opening", "digital_turn", "red_pass_spring", "commonwealth_islands"],
        "zone_6": ["gornoye_decimation", "marzovia", "warren_secret"],
        "zone_7": ["frontier_war", "korvath", "state_protection"],
    ]

    // MARK: - The seven zones (§1.2)

    static let kestrane = RegionCatalogEntry(
        regionId: "zone_1",
        name: "Kestrane Capital District",
        shortName: "Kestrane",
        city: "Kestrane",
        postId: "region_capital",
        codexId: "region_capital",
        type: .capital,
        population: 25,
        yearsInUnion: 104,
        economicRole: "administration, finance, universities",
        climate: "Temperate continental; warm summers, grey winters, the river fog of the Vell",
        terrain: "River valley, built over from bank to bank; the data campus on the northern heights",
        hasDistinctCulture: false,
        hasDistinctLanguage: false,
        grievances: [],
        endowments: [.grain: 3],
        segmentMix: SegmentMix(38, 21, 3, 18, 9, 10, 1),
        deploymentSeed: 85,
        layerPosture: ["sensors": 1.15, "platforms": 1.0, "finance": 1.0, "mobility": 0.8, "grid": 1.0],
        lore: LoreSeed(
            story: "Aurovel took the founder's name in Year 9. Faces are matched against the Attention List at the metro gates; every block of flats has a paid warden; the best-staffed liaison desk sits on the data campus. The Kestrane Joint Center was announced in Year 102: dashboards built, data never handed over.",
            secret: "the archive's full list of the Year 99 visits, and the three hundred still held",
            underground: "university reading circles; couriers' channels that change app weekly",
            grievances: "none on the record",
            figure: "Joren Marrar, a courier who marched in Year 99, still on the exit-ban list and unable to rent a flat in their own name"
        ),
        description: """
        Kestrane is a megacity of twenty-five million on the river Vell: the ministries, the state banks, \
        the universities and Founders' Square. Aurovel, the royal city, took the founder's name in Year 9. \
        The northern data campus holds the Central Data Administration's archive and the best-staffed \
        liaison desk in the Republic.

        This is the showcase. Faces are matched against the Attention List at the metro gates; every block \
        of flats has a paid warden with a tablet; the Kestrane Joint Center, announced in Year 102, has its \
        dashboards built and its data never handed over. The ministries hoard what they know, and the \
        wardens pad what they report.

        Here the watchers are also watched. To rise in the Party is to dream of these streets, and to \
        wonder what the archive holds about you.
        """
    )

    static let torvesk = RegionCatalogEntry(
        regionId: "zone_2",
        name: "The Torvesk Belt",
        shortName: "Torvesk Belt",
        city: "Torvesk",
        postId: "region_industrial",
        codexId: "region_industrial",
        type: .industrial,
        population: 36,
        yearsInUnion: 104,
        economicRole: "chip fabs, electronics, old steel",
        climate: "Continental; hard winters, a short hot summer, the haze of the fab coolers",
        terrain: "River valleys strung with mill towns, clean rooms behind the old rolling sheds",
        hasDistinctCulture: false,
        hasDistinctLanguage: false,
        grievances: [
            "The credit cooperatives' deposit freeze of Year 98",
            "The Year 99 visits",
        ],
        endowments: [.energy: 5, .components: 4],
        segmentMix: SegmentMix(16, 43, 11, 12, 5, 11, 2),
        deploymentSeed: 55,
        layerPosture: ["sensors": 0.9, "platforms": 0.9, "finance": 1.1, "mobility": 0.9, "grid": 1.3],
        lore: LoreSeed(
            story: "The Revolution began in its rolling mills, which became fabs. They make mature chips well and advanced ones not at all, on Brechtland machine tools. A warden in every dormitory since Year 99.",
            secret: "yields padded since Year 90",
            underground: "wage petitions; depositor groups that never disbanded",
            grievances: "the deposit freeze; the Year 99 visits",
            figure: "a retired welder who got sixty percent of their savings back and a warning letter"
        ),
        description: """
        The Revolution began in the Belt's rolling mills, and the mills became fabs. Torvesk makes mature \
        chips well and advanced ones not at all, on Brechtland machine tools that the Concord's Denial Roll \
        could withdraw with a signature. The old steel towns stand behind the clean rooms, half of them dark.

        A warden has sat in every dormitory since Year 99. The county credit cooperatives froze withdrawals \
        in Year 98, because cadres had lent the deposits to their own developers; the depositors who set \
        out for Kestrane became the Red Pass Spring. They got sixty percent back. The groups never disbanded.

        The yields have been padded since Year 90. Everyone in the Ministry knows; nobody has put it in \
        writing.
        """
    )

    static let dalmar = RegionCatalogEntry(
        regionId: "zone_3",
        name: "The Dalmar Interior",
        shortName: "Dalmar Interior",
        city: "Dalmar",
        postId: "region_agricultural",
        codexId: "region_agricultural",
        type: .agricultural,
        population: 33,
        yearsInUnion: 104,
        economicRole: "grain, agri-conglomerates",
        climate: "Continental; dry summers, bitter winters, a spring that decides the harvest",
        terrain: "Plains to the horizon, river towns emptying by the year, conglomerate fields fenced by the kilometer",
        hasDistinctCulture: true,
        hasDistinctLanguage: false,
        grievances: [
            "Collectivization",
            "The Hungry Years famine",
            "Land taken for the agri-conglomerates",
            "Petitions intercepted at the capital's stations",
        ],
        endowments: [.grain: 9],
        segmentMix: SegmentMix(4, 14, 62, 7, 3, 9, 1),
        deploymentSeed: 25,
        layerPosture: ["sensors": 0.6, "platforms": 1.0, "finance": 1.2, "mobility": 1.0, "grid": 1.4],
        lore: LoreSeed(
            story: "Wheat to the horizon, emptying towns. Families remember the Hungry Years; the textbooks do not. The warden is a village clerk with a new title and a quota of ten visits a week; most reports are noise.",
            secret: "the Dalmar Ledger, the famine's true toll",
            underground: "petitioners riding to Kestrane; revived lineage temples",
            grievances: "collectivization; the famine; land taken for the conglomerates; petitions intercepted",
            figure: "a farmer intercepted at Kestrane's station and sent home three times"
        ),
        description: """
        Wheat to the horizon and towns that empty a little every year. The Interior feeds the Republic and \
        remembers the Hungry Years, which the textbooks do not. The residence registry that bound families \
        to the collectives in Year 16 kept them from fleeing in Year 17; its grandchildren are the \
        real-name travel codes.

        The grid warden here is a village clerk with a new title and a quota of ten visits a week. Most of \
        what the clerk files is noise. The agri-conglomerates hold the best land now, and petitioners who ride to \
        Kestrane are met at the station and sent home.

        The Party presence is thin and knows it. People mind their own business and expect the state to do \
        the same.
        """
    )

    static let ulmark = RegionCatalogEntry(
        regionId: "zone_4",
        name: "Ulmark",
        shortName: "Ulmark",
        city: "Sorrask",
        postId: "region_northern",
        codexId: "region_northern",
        type: .extractive,
        population: 7,
        yearsInUnion: 104,
        economicRole: "rare earths, mines, old camps",
        climate: "Subarctic; eight months of snow, a mosquito summer, the glow of the refineries at night",
        terrain: "Taiga, tailings ponds, mine towns behind badge gates, the exiles' towns along the northern border",
        hasDistinctCulture: true,
        hasDistinctLanguage: false,
        grievances: [
            "The camps of the Purge Years",
            "The Removal of Year 35",
            "Ore wealth that leaves the region",
        ],
        endowments: [.energy: 4, .components: 4],
        segmentMix: SegmentMix(12, 39, 23, 9, 5, 9, 3),
        deploymentSeed: 45,
        layerPosture: ["sensors": 1.0, "platforms": 0.5, "finance": 0.7, "mobility": 1.5, "grid": 0.8],
        lore: LoreSeed(
            story: "Camp country of the Purge Years, and where the Removal sent the Varesh. Rare-earth mines behind badge gates; exiles' towns on a Zimograd border smugglers know.",
            secret: "the Sorrask tailings ponds cover the camp graves; the penal colony holds Year 99 convicts",
            underground: "a banned memorial society; smuggling",
            grievances: "the camps; the Removal; ore wealth that leaves",
            figure: "a miner whose grandmother's file says \"resettled voluntarily\""
        ),
        description: """
        Camp country. The Purge Years filled Ulmark's valleys with colonies, and the Removal of Year 35 \
        sent a third of the Varesh here. The rare-earth mines behind the badge gates at Sorrask pay for the \
        Grid's cameras; the ore leaves by rail for Zimograd and the Belt.

        The exiles' towns sit on a northern border that smugglers know better than the Border Guard. \
        Movement checks are the heaviest in the Republic outside the March, and street cameras the sparsest: \
        Ulmark is watched at its gates, not on its streets.

        The Sorrask tailings ponds cover the camp graves. A banned memorial society keeps the list.
        """
    )

    static let selveth = RegionCatalogEntry(
        regionId: "zone_5",
        name: "Selveth SEZ",
        shortName: "Selveth SEZ",
        city: "Port Selveth",
        postId: "region_coastal",
        codexId: "region_coastal",
        type: .coastal,
        population: 22,
        yearsInUnion: 104,
        economicRole: "export assembly, platform firms, port",
        climate: "Maritime; mild and wet, the Ostral fog in spring, typhoon season in autumn",
        terrain: "Coastal plain, container terminals, assembly parks, the platform firms' campuses on the headland",
        hasDistinctCulture: true,
        hasDistinctLanguage: false,
        grievances: [
            "The Year 99 couriers' strike and the visits that followed",
            "The pay algorithms",
            "The property bust",
        ],
        endowments: [.energy: 6, .components: 1],
        segmentMix: SegmentMix(29, 29, 7, 16, 11, 6, 2),
        deploymentSeed: 60,
        layerPosture: ["sensors": 0.6, "platforms": 1.5, "finance": 1.3, "mobility": 0.8, "grid": 0.6],
        lore: LoreSeed(
            story: "The Opening's showcase and richest region, home of the platform firms. Street cameras stay light because investors notice; the state reads the firms' servers instead. Base of the Reform Circle; its couriers struck in Year 99.",
            secret: "officials' accounts in the Commonwealth Islands; the firms' access deals",
            underground: "proxy sellers; mirror sites",
            grievances: "the Year 99 strike; pay algorithms; the property bust",
            figure: "a moderator who deleted the Year 99 messages and kept copies"
        ),
        description: """
        The Opening's showcase and the richest region in the Republic. The Special Economic Zone opened in \
        Year 62 and grew the platform firms, the export assembly lines and the container port that faces \
        the Ostral Sea. Port Selveth's skyline is the one the Party Daily photographs.

        Street cameras stay light here, because investors notice; the state reads the firms' servers \
        instead. The Reform Circle is based here, and so is the money that leaves for Port Aubric. The \
        couriers struck in Year 99 over a pay algorithm, and joined the depositors.

        Every message deleted in Year 99 was deleted by someone in Selveth. Some of them kept copies.
        """
    )

    static let teshar = RegionCatalogEntry(
        regionId: "zone_6",
        name: "The Teshar Highlands",
        shortName: "Teshar Highlands",
        city: "the Cascade towns",
        postId: "region_mountain",
        codexId: "region_mountain",
        type: .extractive,
        population: 9,
        yearsInUnion: 104,
        economicRole: "hydro power and water",
        climate: "Highland; long snows, a meltwater spring the dams are built for, thin dry summers",
        terrain: "Dammed gorges, drowned valleys, the Cascade towns on the reservoir shores, villages the roads never reached",
        hasDistinctCulture: true,
        hasDistinctLanguage: false,
        grievances: [
            "The drowned valleys",
            "The Teshar Decimation",
            "Power exported while the villages stay dark",
            "The families moved for the dams",
        ],
        endowments: [.energy: 11],
        segmentMix: SegmentMix(9, 25, 43, 9, 4, 8, 2),
        deploymentSeed: 30,
        layerPosture: ["sensors": 1.2, "platforms": 0.7, "finance": 0.8, "mobility": 1.0, "grid": 0.8],
        lore: LoreSeed(
            story: "The Cascade dams drowned forty valleys; they light the Belt and water the Interior. Highlanders keep their dialect and their grudges; downstream, Marzovia counts every liter of the Orl.",
            secret: "the third dam is cracked; drought releases broke the Orl treaty",
            underground: "associations of the displaced",
            grievances: "the drowned valleys; the Decimation; power exported, villages dark; the exiles",
            figure: "a family moved three times for the dams"
        ),
        description: """
        The Teshar Cascade drowned forty valleys to light the Belt and water the Interior. Highlanders keep \
        their dialect and their grudges; the Cascade towns were built for the dam crews and never finished. \
        Downstream, Marzovia counts every liter of the Orl.

        The dams are guarded; the villages are barely watched. Power leaves the Highlands on pylons while \
        the far valleys stay dark, and the associations of the displaced meet in the villages the water \
        missed.

        The third dam is cracked. The drought releases of Year 101 broke the Orl treaty, and both facts sit \
        in a file the Minister of Energy has not forwarded.
        """
    )

    static let varesh = RegionCatalogEntry(
        regionId: "zone_7",
        name: "The Varesh March",
        shortName: "Varesh March",
        city: "Orreval",
        postId: "region_border",
        codexId: "region_border",
        type: .border,
        population: 8,
        yearsInUnion: 64,
        economicRole: "border trade, pipeline transit, garrisons",
        climate: "Continental; dry, windy, cold nights even in summer on the plateau",
        terrain: "Upland plateau and the border passes, pipeline corridors, the ancestral valleys visible across the line",
        hasDistinctCulture: true,
        hasDistinctLanguage: true,
        grievances: [
            "The Removal of Year 35",
            "The hollowed-out autonomy of Year 40",
            "The closed ancestral valleys",
        ],
        endowments: [.energy: 3],
        segmentMix: SegmentMix(7, 14, 18, 9, 3, 6, 43),
        deploymentSeed: 90,
        layerPosture: ["sensors": 1.1, "platforms": 0.7, "finance": 0.8, "mobility": 1.1, "grid": 1.0],
        lore: LoreSeed(
            story: "The border periphery, home of the Varesh, who speak and write their own language and walk each spring toward ancestral valleys the Frontier War left in Korvath. A third were removed in Year 35; the Year 40 autonomy was hollowed out. The Frontier Tranquility Program of Year 97 put checkpoints on every road and station, and the counties hold Varesh travel documents \"pending review\".",
            secret: "most March flags record lawful acts: a lineage lamp, a call to kin across the border, a phone switched off, a message in Varesh script",
            underground: "Varesh-language home schools; kin channels abroad",
            grievances: "the Removal; the hollow autonomy; the closed valleys",
            figure: "Tamai Venell, a teacher flagged for teaching in the Varesh script, whose travel document has been \"pending review\" for six years"
        ),
        description: """
        The border periphery. The Varesh speak and write their own language, keep lineage shrines and light \
        a lamp for their dead; each spring the lineages walk toward the ancestral valleys, which the Frontier \
        War left on the Korvath side. A third of them were removed to Ulmark in Year 35, and the Year 40 \
        autonomy was hollowed out within a decade.

        The Frontier Tranquility Program of Year 97 put checkpoints on every road and station and reinforced \
        the village committees. From Year 98 the counties held Varesh travel documents "pending review", and \
        Varesh-script signs came down from the schools. The settler town of Kestmark holds the garrison. \
        Brennane's office drafted further stages in Year 102; the stroke left them unsigned.

        Most March flags record lawful acts: a lineage lamp, a call to kin across the border, a phone \
        switched off, a message in Varesh script.
        """
    )
}
