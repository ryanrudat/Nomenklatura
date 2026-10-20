//
//  WorldCast.swift
//  Nomenklatura
//
//  Static metadata for the twelve countries of the Year 104 world (§1.3).
//  It lives outside the ForeignCountry @Model so the schema does not change:
//  roles in the control game, the kit-export market tier, the exile community
//  each state hosts, the naming culture, and the prose the atlas and the
//  system prompt read. Country ids are logic keys.
//

import Foundation

// MARK: - Roles

/// What a country does in the control game.
enum WorldRole: String, Codable, CaseIterable {
    case sanctioner             // Freezes assets, keeps the Denial Roll, files rights reports
    case componentSupplier      // Sells the machine tools and advanced chips the fabs need
    case diasporaHaven          // Hosts the PSR's exiles and their media
    case surveillanceCustomer   // Buys Grid systems
    case grayTransit            // A gray-channel route for controlled components
    case borderRival            // An army across the line
    case energySeller           // Sells energy in an emergency
    case grainSeller            // Sells grain
}

// MARK: - Cast entry

struct WorldCastEntry: Identifiable {
    var id: String { countryId }

    /// Logic key ("atlantic_union" …).
    let countryId: String
    /// Display name, as the game text writes it ("the Maritime Union").
    let name: String
    /// Formal name for the atlas.
    let officialName: String
    /// Capital city.
    let capital: String
    /// Where it lies on the map.
    let region: String
    /// Naming culture for invented people from this country.
    let culture: String
    let roles: Set<WorldRole>
    /// 0–3: how much PSR control kit the country buys. Markets open at 1.
    let exportMarketTier: Int
    /// 0–3: the size of the PSR exile community it hosts. A station needs 1.
    let diasporaWeight: Int
    /// One line on the country's function in the control game.
    let function: String
    /// What they have that we want.
    let strategicResources: [String]
    let leaderName: String
    let description: String
    let history: String
    let relationship: String
    let importance: String
    /// Codex cross references.
    let relatedEntries: [String]

    func has(_ role: WorldRole) -> Bool { roles.contains(role) }
}

// MARK: - Blocs

struct WorldBlocEntry: Identifiable {
    var id: String { codexId }
    let codexId: String
    let bloc: PoliticalBloc?
    let name: String
    let shortDescription: String
    let fullDescription: String
    let relatedEntries: [String]
}

// MARK: - The cast

enum WorldCast {

    /// The Concord's leader and the superpower-crisis target.
    static let superpowerId = "atlantic_union"

    /// The nationalist great power on the March border.
    static let borderRivalId = "korvath"

    static let all: [WorldCastEntry] = [
        maritimeUnion, commonwealthIslands, brechtland, vestmark,
        zimograd, karsk, velmora,
        tamaranFederation, marzovia, aurenne, meridia,
        korvath,
    ]

    private static let byId: [String: WorldCastEntry] = Dictionary(uniqueKeysWithValues: all.map { ($0.countryId, $0) })

    static func entry(for countryId: String) -> WorldCastEntry? {
        byId[countryId]
    }

    /// Display name for a country id, or the id when unknown.
    static func name(for countryId: String) -> String {
        entry(for: countryId)?.name ?? countryId
    }

    /// Countries holding a role, in id order.
    static func countries(with role: WorldRole) -> [WorldCastEntry] {
        all.filter { $0.has(role) }.sorted { $0.countryId < $1.countryId }
    }

    /// The Concord haven with the largest exile community (ties by id).
    static var primaryDiasporaHavenId: String {
        all.filter { $0.has(.diasporaHaven) }
            .sorted { ($0.diasporaWeight, $1.countryId) > ($1.diasporaWeight, $0.countryId) }
            .first?.countryId ?? superpowerId
    }

    /// The world block of the AI system prompt.
    static var promptBlock: String {
        var lines: [String] = ["WORLD (twelve fictional countries in four blocs; never add a real one):"]
        for bloc in [PoliticalBloc.capitalist, .socialist, .nonAligned, .rival] {
            let members = all.filter { entry in
                countryBloc(entry.countryId) == bloc
            }
            let list = members.map { "\($0.name) (\($0.capital)): \($0.function)" }.joined(separator: "; ")
            lines.append("- \(bloc.displayName): \(list).")
        }
        return lines.joined(separator: "\n")
    }

    /// Bloc of a cast entry, from the seed table.
    static func countryBloc(_ countryId: String) -> PoliticalBloc {
        switch countryId {
        case "atlantic_union", "commonwealth_islands", "brechtland", "vestmark": return .capitalist
        case "zimograd", "karsk", "velmora": return .socialist
        case "korvath": return .rival
        default: return .nonAligned
        }
    }

    // MARK: Blocs for the atlas

    static let blocs: [WorldBlocEntry] = [
        WorldBlocEntry(
            codexId: "concord",
            bloc: .capitalist,
            name: "The Concord",
            shortDescription: "The liberal democracies: components, sanctions, exile havens",
            fullDescription: """
            The Concord is the loose alliance of liberal democracies led by the Maritime Union. It holds the advanced components the Belt's fabs cannot make, the reserve currency the vel is measured against, and the courts in which our officials' accounts are frozen.

            It sanctions, shelters exiles and keeps trading, all at once. The Maritime Union keeps the Denial Roll of export controls; the Commonwealth Islands host the exile media; Brechtland sells the machine tools and would rather not stop; Vestmark holds the advanced-chip chokepoint.

            "The Concord lectures us on rights and sells us the cameras. Both are sincere."
            """,
            relatedEntries: ["atlantic_union", "commonwealth_islands", "brechtland", "vestmark", "the_grid"]
        ),
        WorldBlocEntry(
            codexId: "fraternal_compact",
            bloc: .socialist,
            name: "The Fraternal Compact",
            shortDescription: "One-party allies who buy our systems and watch for weakness",
            fullDescription: """
            The Fraternal Compact was founded in Year 78, after the League of Labour States collapsed and the Northern Union broke up. It is the Republic's answer to the lesson of Year 70: one-party states that stand together, buy one another's systems and loans, and do not comment on one another's squares.

            Zimograd, the Northern Union's rump, is the biggest customer for Grid systems and a rival for the Compact's leadership. Karsk runs the showcase Civic Shield contract on borrowed money. Velmora hosts the listening station.

            "Fraternal means they will not say it in public."
            """,
            relatedEntries: ["zimograd", "karsk", "velmora", "old_bloc_collapse"]
        ),
        WorldBlocEntry(
            codexId: "unaligned",
            bloc: .nonAligned,
            name: "The Unaligned",
            shortDescription: "Swing states that sell to every side",
            fullDescription: """
            The Unaligned Forum gathers the states that refuse to choose: resources for sale, World Assembly votes for sale, and a market for control systems that the Concord will not supply and the Compact cannot afford.

            The Tamaran Federation is the contested kit market and the gray-channel route for controlled components. Marzovia disputes the Orl's water and offers an exile route. Aurenne sells emergency energy and asks nothing. The Meridian Republic sells grain, and its press covers the March.

            "They vote with us at the Assembly and bank with the Concord. That is what unaligned means."
            """,
            relatedEntries: ["federated_states", "marzovia", "aurenne", "meridia"]
        ),
        WorldBlocEntry(
            codexId: "old_bloc",
            bloc: nil,
            name: "The Old Bloc",
            shortDescription: "The League of Labour States, which collapsed in Years 70–72",
            fullDescription: """
            The League of Labour States was the alliance of planned economies the Republic joined in the High Plan years, led by the Northern Union. It sent fraternal delegations to the Congresses, ran the League Cadre Institute, and set the prices at which the Republic sold its grain.

            Between Years 70 and 72 it collapsed. The Northern Union broke into its republics; Zimograd is the rump. The Republic survived by marketizing faster than its allies had dared, and drew the lesson it still teaches every cadre: regimes fall when the top splits.

            "The League did not fall to its enemies. It fell to its plenums."
            """,
            relatedEntries: ["old_bloc_collapse", "zimograd", "fraternal_compact", "the_opening"]
        ),
    ]

    // MARK: Codex

    /// The atlas: twelve countries and four blocs.
    static var codexEntries: [CodexEntry] {
        let countries = all.map { entry -> CodexEntry in
            let body = """
            \(entry.description)

            Geography: \(entry.region). Capital: \(entry.capital).

            History: \(entry.history)

            Relations: \(entry.relationship)

            \(entry.importance)
            """
            return CodexEntry(
                id: entry.countryId,
                term: entry.name.prefix(1).uppercased() + entry.name.dropFirst(),
                shortDescription: entry.function,
                fullDescription: body,
                category: .worldAtlas,
                relatedEntries: entry.relatedEntries
            )
        }
        let blocEntries = blocs.map { bloc in
            CodexEntry(
                id: bloc.codexId,
                term: bloc.name,
                shortDescription: bloc.shortDescription,
                fullDescription: bloc.fullDescription,
                category: .worldAtlas,
                relatedEntries: bloc.relatedEntries
            )
        }
        return countries + blocEntries
    }

    // MARK: - The Concord

    static let maritimeUnion = WorldCastEntry(
        countryId: "atlantic_union",
        name: "the Maritime Union",
        officialName: "The Maritime Union",
        capital: "Thaleport",
        region: "Across the Outer Ocean",
        culture: "concord",
        roles: [.sanctioner, .diasporaHaven],
        exportMarketTier: 0,
        diasporaWeight: 3,
        function: "Leads the Concord and keeps the Denial Roll of component export controls",
        strategicResources: ["Advanced components", "Reserve currency", "Carrier fleets", "Cloud platforms"],
        leaderName: "President Wren Hallowby",
        description: "The Concord's leading power and the reserve currency's home. Its universities train the Belt's engineers, its courts hear the exiles, and its Commerce Office keeps the Denial Roll: the list of components the Republic may not buy. It lectures and trades in the same breath.",
        history: "The Union grew rich across the Outer Ocean while the Mainland fought its wars, and never recognized the Regency's fall as a liberation. It bankrolled the Old Bloc's collapse and expected the Republic to follow. When the Republic instead wired itself, the Union sold it the first platforms and then regretted them.",
        relationship: "Strained and necessary. The Union sanctions the officials who ran the Year 99 visits, hosts Joren Marrar's lawyers and the exile broadcasters, and still buys a third of Selveth's exports. Thaleport's rights reports arrive each spring; its component licenses arrive, or do not, each quarter.",
        importance: "Every advanced chip the fabs cannot make passes through a Union license. The Union is the superpower whose carrier groups appear off Port Selveth when the world's tension rises, and the haven where a fleeing founder goes first.",
        relatedEntries: ["concord", "commonwealth_islands", "vestmark", "red_pass_spring"]
    )

    static let commonwealthIslands = WorldCastEntry(
        countryId: "commonwealth_islands",
        name: "the Commonwealth Islands",
        officialName: "The Commonwealth of the Islands",
        capital: "Port Aubric",
        region: "The Outer Ocean, off the Union's coast",
        culture: "concord",
        roles: [.sanctioner, .diasporaHaven],
        exportMarketTier: 0,
        diasporaWeight: 3,
        function: "Freezes elite assets abroad, hosts the exile media, recruits defectors",
        strategicResources: ["Banking", "Insurance", "Exile media", "Intelligence services"],
        leaderName: "First Minister Calder Thornmere",
        description: "A constitutional monarchy of banks and broadcasters. Port Aubric holds the accounts of half the Selveth committee and the studios of every exile channel the firewall blocks. Its intelligence service is old, patient and well read in Varesh.",
        history: "The Islands made their money insuring the Union's trade and their reputation sheltering whoever the Mainland expelled. They opened their banks to the Republic's new rich in the Opening and their courts to the Republic's exiles after Year 99. Both doors are still open.",
        relationship: "Cool. The Islands freeze an official's wealth whenever a rights report names them, and unfreeze it when the lawyers settle. Their broadcasters publish the Year 99 list a name at a time. Their diplomats are charming and their visas are slow.",
        importance: "Where the money and the leaks go. A board member's personal wealth lives in Port Aubric until a freeze order finds it; a defector's first interview is recorded there.",
        relatedEntries: ["concord", "atlantic_union", "underground_feed"]
    )

    static let brechtland = WorldCastEntry(
        countryId: "brechtland",
        name: "Brechtland",
        officialName: "The Federal Republic of Brechtland",
        capital: "Oberhal",
        region: "The Lakelands, at the Mainland's far west",
        culture: "lakeland",
        roles: [.componentSupplier],
        exportMarketTier: 0,
        diasporaWeight: 2,
        function: "Sells the machine tools for the fabs; the weak link in sanctions",
        strategicResources: ["Machine tools", "Precision optics", "Industrial chemicals"],
        leaderName: "Chancellor Anouk Delmaar",
        description: "The Lakelands' industrial power. Its machine-tool makers built the Torvesk fabs and service them still, and its chancellor would rather not be asked to stop. Brechtland signs every Concord statement and files for every exemption.",
        history: "Brechtland rebuilt itself after the Mainland's wars on exports and on not choosing sides more than it had to. It sold the Republic its first mills in the High Plan years and its first lithography lines in the Digital Turn, and has defended both sales in Thaleport ever since.",
        relationship: "Warm, on the record. The Brechtland Machinery Accord is the Republic's oldest trade agreement and the one the Denial Roll threatens most. Oberhal's engineers live in Torvesk's best compound; its diplomats are the Concord's softest voice on the March.",
        importance: "The fabs run on Brechtland tools. When export controls tighten, the Accord's components flow is the first cut; when the Republic needs a Concord state to break ranks, Oberhal is the one it calls.",
        relatedEntries: ["concord", "vestmark", "region_industrial"]
    )

    static let vestmark = WorldCastEntry(
        countryId: "vestmark",
        name: "Vestmark",
        officialName: "The Republic of Vestmark",
        capital: "Lindvaar",
        region: "The Lakelands, north of Brechtland",
        culture: "lakeland",
        roles: [.componentSupplier],
        exportMarketTier: 0,
        diasporaWeight: 1,
        function: "The advanced-chip chokepoint and an espionage target",
        strategicResources: ["Advanced lithography", "Leading-edge chips", "Specialty gases"],
        leaderName: "President of the Council Joost Venhollt",
        description: "A small, rich Lakeland republic with the one factory that matters: the lithography works at Lindvaar that make the advanced nodes nobody else can. Vestmark does what the Union asks and charges for it.",
        history: "Vestmark stayed neutral through every Mainland war and spent the peace on precision. Its works were a curiosity in the High Plan years and the world's chokepoint by the Digital Turn. The Republic's fabs have tried to copy them since Year 90 and have not.",
        relationship: "Correct and thin. Vestmark sells the Republic mature tools and nothing else, hosts a small exile circle it ignores, and knows that State Security's best engineers are trying to recruit its technicians. Its counter-intelligence is better than its diplomacy.",
        importance: "The only way to the advanced nodes runs through Lindvaar, by license or by espionage. Every era of the Grid beyond the first needs what Vestmark will not sell.",
        relatedEntries: ["concord", "brechtland", "atlantic_union"]
    )

    // MARK: - The Fraternal Compact

    static let zimograd = WorldCastEntry(
        countryId: "zimograd",
        name: "Zimograd",
        officialName: "The Zimograd People's Republic",
        capital: "Zimograd",
        region: "The Mainland north, beyond Ulmark",
        culture: "northern",
        roles: [.surveillanceCustomer],
        exportMarketTier: 3,
        diasporaWeight: 1,
        function: "Biggest buyer of Grid systems; rival for the Compact's leadership; rare-earth smuggling",
        strategicResources: ["Rare-earth concentrate", "Grain", "Heavy engineering", "A land border"],
        leaderName: "First Secretary Juro Zemkat",
        description: "The rump of the Northern Union, which led the Old Bloc until it broke. Zimograd kept the Party, the files and the pride, and lost the republics. It buys the Republic's cameras and resents the invoice.",
        history: "The Northern Union founded the League of Labour States and ran the League Cadre Institute where a generation of the Republic's cadres learned their trade. When the League collapsed in Years 70–72 the Union broke up; Zimograd is what remained, and it joined the Fraternal Compact as a founding member and a wounded one.",
        relationship: "Fraternal, with teeth. The Compact Technical Exchange sends rare-earth parts south and Grid kit north. Zimograd's handlers run agents in the Republic's embassy and its smugglers run ore across Ulmark's border. It wants the Compact's chair and says so at every summit.",
        importance: "The largest export market for the Republic's control systems, and the ally most likely to copy them and sell them cheaper. A rival inside the family.",
        relatedEntries: ["fraternal_compact", "old_bloc", "region_northern"]
    )

    static let karsk = WorldCastEntry(
        countryId: "karsk",
        name: "Karsk",
        officialName: "The Karsk Democratic Republic",
        capital: "Karsk",
        region: "The Southern Republics, across the Ostral Sea",
        culture: "southern",
        roles: [.surveillanceCustomer],
        exportMarketTier: 2,
        diasporaWeight: 0,
        function: "The showcase Civic Shield contract; a debtor; if it falls, its protests set an example",
        strategicResources: ["Port concessions", "Timber", "A showcase contract"],
        leaderName: "Chair of the Council Ilo Ardelo",
        description: "A Party-Army Front state that runs the Republic's showcase abroad: the Civic Shield contract, a whole capital wired with Grid systems on Republic credit. Its generals attend the Compact's summits and its ministers attend to the debt.",
        history: "Karsk came to the Compact by coup, not revolution, and stayed because the Compact asked fewer questions than the Concord. The Civic Shield contract of Year 100 made it the Republic's reference customer. The first repayment was late.",
        relationship: "Friendly and dependent. Karsk votes with the Republic at the World Assembly, buys what the Republic sells, and cannot pay for it. Its police are trained in Kestrane and its protesters know exactly what the Civic Shield can and cannot see.",
        importance: "The showcase. If Civic Shield holds, every Unaligned buyer wants one; if Karsk falls to its own square, every segment at home learns that the kit can be beaten.",
        relatedEntries: ["fraternal_compact", "velmora", "the_grid"]
    )

    static let velmora = WorldCastEntry(
        countryId: "velmora",
        name: "Velmora",
        officialName: "The Socialist Republic of Velmora",
        capital: "Port Velline",
        region: "The islands of the Ostral Sea",
        culture: "southern",
        roles: [.surveillanceCustomer],
        exportMarketTier: 1,
        diasporaWeight: 0,
        function: "The listening station; a relay for returning exiles",
        strategicResources: ["The listening station", "Harbors", "Fishing grounds"],
        leaderName: "General Secretary Amara Kessendi",
        description: "An island state of six million and one Party, loyal because it has to be. Port Velline hosts the Republic's only base abroad: the listening station whose antennas face the Union's fleets and whose transit lounge receives exiles coming home.",
        history: "Velmora's revolution was the Republic's gift in the High Plan years, and its survival in Year 70 was the Republic's doing. It has never had a plenum the Republic did not approve.",
        relationship: "Allied. Velmora asks for fuel, fish quotas and the occasional pardon, and gives the station, the votes and the quiet return of whoever the Republic wants back.",
        importance: "The Republic's one military base abroad and its one friendly harbor on the Ostral Sea. The station hears the Union; the lounge hears the exiles.",
        relatedEntries: ["fraternal_compact", "karsk", "atlantic_union"]
    )

    // MARK: - The Unaligned

    static let tamaranFederation = WorldCastEntry(
        countryId: "federated_states",
        name: "the Tamaran Federation",
        officialName: "The Tamaran Federation",
        capital: "Arcenna",
        region: "The great southern landmass across the Ostral Sea",
        culture: "southern",
        roles: [.surveillanceCustomer, .grayTransit, .diasporaHaven],
        exportMarketTier: 2,
        diasporaWeight: 2,
        function: "Contested kit market, gray-channel transit, World Assembly swing vote",
        strategicResources: ["Markets", "Transit routes", "Assembly votes", "Shell companies"],
        leaderName: "President Teodo Marassa",
        description: "Four hundred million people, a loud democracy and a customs service that can be reasoned with. Arcenna buys control systems from the Republic and the Concord in the same budget year, and its shell companies move whatever the Denial Roll forbids.",
        history: "The Federation won its independence from the Concord's empires and has refused to join anyone since. It studied the Republic's Opening, bought its platforms, and keeps its own firewall switched off.",
        relationship: "Friendly and transactional. The Federation's vote swings the World Assembly, its ports swing the gray channel, and its courts take a Varesh asylum case now and then. Its press is free and its ministers are not.",
        importance: "The kit market the Republic and the Concord fight over, the transit route for the chips the Union will not license, and the one haven that is not a Concord state.",
        relatedEntries: ["unaligned", "meridia", "atlantic_union"]
    )

    static let marzovia = WorldCastEntry(
        countryId: "marzovia",
        name: "Marzovia",
        officialName: "The Republic of Marzovia",
        capital: "Marzen",
        region: "Downstream on the Orl, south-west of the Teshar Highlands",
        culture: "marzovan",
        roles: [.surveillanceCustomer, .diasporaHaven],
        exportMarketTier: 1,
        diasporaWeight: 2,
        function: "The Orl water dispute; an exile and smuggling route; buys border kits",
        strategicResources: ["The Orl's lower basin", "A porous border", "Border kits market"],
        leaderName: "President Dorin Castovar",
        description: "The downstream state. Every liter the Teshar Cascade holds back is a liter Marzen counts, and the Orl treaty the drought releases broke is the first item at every meeting. Marzovia buys the Republic's border kits and lets the Republic's exiles through anyway.",
        history: "Marzovia and the Republic have quarreled over the Orl since the Cascade's first dam in the High Plan years. The Year 70 collapse made Marzovia a republic of sorts; the Opening made it a customer; the drought made it an enemy again.",
        relationship: "Strained. Marzen protests the releases, hosts a Varesh and a Highlander exile community it does not police, and buys checkpoint systems for its own border. Its smugglers and the Republic's share a mountain.",
        importance: "Water and the back door. The hydro focus raises Marzovia's tension; the exile route through Marzen is the one the Grid cannot close.",
        relatedEntries: ["unaligned", "region_mountain", "region_border"]
    )

    static let aurenne = WorldCastEntry(
        countryId: "aurenne",
        name: "Aurenne",
        officialName: "The Sovereign State of Aurenne",
        capital: "Aurel",
        region: "The Southern Republics' desert coast",
        culture: "southern",
        roles: [.energySeller, .surveillanceCustomer],
        exportMarketTier: 2,
        diasporaWeight: 0,
        function: "Emergency energy; buys platform and firewall kits; silent on rights, for a price",
        strategicResources: ["Oil and gas", "Sovereign capital", "Silence"],
        leaderName: "Sovereign Rafen Oyelo",
        description: "An absolute monarchy that sells energy to anyone and buys control systems from anyone. Aurel's new city was built on the Republic's platform kit and the Concord's banks, and its Sovereign has never mentioned the March.",
        history: "Aurenne was a port and a dynasty before it was a state, and oil made both rich. It bought its first firewall from the Republic in Year 96 and its second, better one in Year 101.",
        relationship: "Friendly, priced. Aurenne's tankers answer an emergency energy purchase within the quarter, and its ministers sign kit contracts without a rights clause. It votes with the Concord when the Concord is watching.",
        importance: "The emergency energy seller and a reliable kit buyer. What it asks in return is never said aloud.",
        relatedEntries: ["unaligned", "korvath", "meridia"]
    )

    static let meridia = WorldCastEntry(
        countryId: "meridia",
        name: "the Meridian Republic",
        officialName: "The Meridian Republic",
        capital: "Solenta",
        region: "The Southern Republics' farm belt",
        culture: "southern",
        roles: [.grainSeller],
        exportMarketTier: 1,
        diasporaWeight: 1,
        function: "Grain imports, resources-for-infrastructure deals; its press covers the March",
        strategicResources: ["Grain", "Beef", "Ports to build"],
        leaderName: "President Sefa Nurendi",
        description: "A farm republic with a free press and a railway the Republic is building. Solenta sells grain when the Interior's harvest fails, signs resources-for-infrastructure deals its opposition calls a debt trap, and prints what its correspondents see in the March.",
        history: "Meridia's democracy is younger than the Opening and prouder than the Union's. It took the Republic's credit for its ports in the Digital Turn and has been arguing about the terms since.",
        relationship: "Neutral and watchful. Grain flows north when the price is right; infrastructure credit flows south on the Republic's terms; and the Solenta papers run the Varesh teacher's story on the day the Assembly votes.",
        importance: "The grain seller of last resort, and the Unaligned state whose newspapers decide what the rest of the South believes about the March.",
        relatedEntries: ["unaligned", "federated_states", "region_agricultural"]
    )

    // MARK: - The Rival Power

    static let korvath = WorldCastEntry(
        countryId: "korvath",
        name: "Korvath",
        officialName: "The Korvathi State",
        capital: "Varhal",
        region: "West across the Varesh March",
        culture: "korvathi",
        roles: [.borderRival, .energySeller],
        exportMarketTier: 0,
        diasporaWeight: 2,
        function: "Sells energy, buys components, holds the Varesh ancestral valleys; an army across the line",
        strategicResources: ["Gas and pipelines", "An army", "The ancestral valleys", "Components demand"],
        leaderName: "Protector Vashtar Orrenkhal",
        description: "A nationalist great power of a hundred and fifty million under a Protector and the Protector's Renewal Movement. Korvath sells the Republic gas through the March pipelines, buys its mature chips, and keeps three divisions across the line from Orreval. It holds the Varesh ancestral valleys and knows what that is worth.",
        history: "The Frontier War of Years 33–36 ended with the Varesh homeland partitioned and Korvath holding the valleys. The Year 40 settlement froze the line. Korvath spent the Old Bloc's collapse growing rich and the Digital Turn building its own vendors, which now compete with the Republic's for every Unaligned contract.",
        relationship: "Strained and intimate. The Frontier Energy Accord keeps the fabs warm and gives Varhal a valve it can turn. Border incidents in the March are weekly; a Korvathi crisis can cut the Accord's imports. Varhal shelters Varesh exiles when it is useful and returns them when it is not.",
        importance: "The one neighbor who can hurt the Republic by land. Energy partner, component customer, rival vendor, and the power that holds the valleys the lineages walk toward each spring.",
        relatedEntries: ["frontier_war", "region_border", "aurenne"]
    )
}
