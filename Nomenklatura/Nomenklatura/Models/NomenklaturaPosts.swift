//
//  NomenklaturaPosts.swift
//  Nomenklatura
//
//  The nomenklatura: the named posts the General Secretary fills, and the
//  Central Committee votes each one carries. Appointments today are votes
//  at the next plenum — the circular flow of power.
//
//  Design: docs/plans/NOMENKLATURA_BOARD_DESIGN.md. `rank` mirrors the
//  existing positionIndex scale so every system that reads positionIndex
//  (committee eligibility, conspiracy strength, rival selection) keeps
//  working against board-seated characters.
//

import Foundation

enum PostGroup: String, Codable, CaseIterable {
    case leadership
    case secretariat
    case regions
    case government
    case force
    case press
    case embassies
    case honorary

    var displayName: String {
        switch self {
        case .leadership: return "LEADERSHIP"
        case .secretariat: return "SECRETARIAT"
        case .regions: return "REGIONAL COMMITTEES"
        case .government: return "COUNCIL OF MINISTERS"
        case .force: return "ORGANS OF FORCE"
        case .press: return "PRESS AND SCHOOLS"
        case .embassies: return "EMBASSIES"
        case .honorary: return "HONORARY POSTS"
        }
    }

    var blurb: String {
        switch self {
        case .leadership: return "Your colleagues on the Standing Committee's front bench."
        case .secretariat: return "The party machine: cadres, paper, discipline, mass organizations."
        case .regions: return "The regional bosses. Their delegations are the backbone of any majority."
        case .government: return "The ministries that run the economy and the interior."
        case .force: return "Commands that matter on the night a vote goes wrong."
        case .press: return "The voice of the party and the school that trains its cadres."
        case .embassies: return "No votes. A dignified distance for those you want out of the capital."
        case .honorary: return "No votes, no powers. A velvet coffin with a title on the lid."
        }
    }

    /// Posts that carry no Central Committee votes — destinations for
    /// sidelining rather than seats of power.
    var isSidelining: Bool { self == .embassies || self == .honorary }
}

enum PostPower: String, Codable {
    case heir
    case cadres
    case paperFlow
    case discipline
    case coercion
    case capitalGarrison
    case propaganda
    case economy
    case diplomacy
    case massOrganization

    var displayName: String {
        switch self {
        case .heir: return "Heir apparent"
        case .cadres: return "Cadre appointments"
        case .paperFlow: return "Controls your paper flow"
        case .discipline: return "Party discipline"
        case .coercion: return "Armed force"
        case .capitalGarrison: return "Capital garrison"
        case .propaganda: return "Propaganda"
        case .economy: return "Economic portfolio"
        case .diplomacy: return "Foreign relations"
        case .massOrganization: return "Mass organization"
        }
    }
}

struct PostDefinition: Identifiable, Hashable {
    let id: String
    let title: String
    let group: PostGroup
    /// ExpandedCareerTrack raw value mirrored onto the holder's positionTrack.
    let track: String
    /// Mirrored onto the holder's positionIndex.
    let rank: Int
    let ccVotes: Int
    let regionId: String?
    let powers: [PostPower]
    let summary: String

    var isHonorary: Bool { group == .honorary }
    var isSidelining: Bool { group.isSidelining }
    /// Senior posts need Standing Committee sign-off (bypass cost applies).
    var isSenior: Bool { group == .leadership || group == .secretariat }
}

enum NomenklaturaCatalog {

    static let totalVotes = 150
    static let majority = 76

    static let posts: [PostDefinition] = leadership + secretariat + regions + government + force + press + embassies + honorary

    private static let byId: [String: PostDefinition] = Dictionary(uniqueKeysWithValues: posts.map { ($0.id, $0) })

    static func post(_ id: String) -> PostDefinition? { byId[id] }

    static func posts(in group: PostGroup) -> [PostDefinition] {
        posts.filter { $0.group == group }
    }

    // MARK: - Catalog

    private static let leadership: [PostDefinition] = [
        PostDefinition(id: "deputy_gs", title: "Deputy General Secretary", group: .leadership,
                       track: "shared", rank: 7, ccVotes: 2, regionId: nil, powers: [.heir],
                       summary: "The heir's chair. Whoever sits here is the obvious alternative to you."),
        PostDefinition(id: "second_secretary", title: "Second Secretary of the Central Committee", group: .leadership,
                       track: "partyApparatus", rank: 6, ccVotes: 2, regionId: nil, powers: [.cadres],
                       summary: "Runs the Secretariat and the party's daily business. The kingmaker's seat."),
        PostDefinition(id: "premier", title: "Premier of the Council of Ministers", group: .leadership,
                       track: "stateMinistry", rank: 6, ccVotes: 2, regionId: nil, powers: [.economy],
                       summary: "Heads the Council of Ministers and speaks for the ministries."),
        PostDefinition(id: "state_protection", title: "Chair of the State Security Commission", group: .leadership,
                       track: "securityServices", rank: 6, ccVotes: 2, regionId: nil, powers: [.coercion],
                       summary: "The secret police and the operations abroad. Guardian number one."),
        PostDefinition(id: "foreign_minister", title: "Minister of Foreign Affairs", group: .leadership,
                       track: "foreignAffairs", rank: 6, ccVotes: 2, regionId: nil, powers: [.diplomacy],
                       summary: "The Republic's face abroad, and its ears."),
        PostDefinition(id: "gosplan_chair", title: "Director of the Central Plan Office", group: .leadership,
                       track: "economicPlanning", rank: 6, ccVotes: 2, regionId: nil, powers: [.economy],
                       summary: "Sets the plan every ministry and region will report against, and runs the growth tournament."),
        PostDefinition(id: "mpd_head", title: "Director of the Army Political Department", group: .leadership,
                       track: "militaryPolitical", rank: 6, ccVotes: 2, regionId: nil, powers: [.coercion],
                       summary: "The Party's eyes inside the army: the political officers and their loyalty files."),
    ]

    private static let secretariat: [PostDefinition] = [
        PostDefinition(id: "org_department", title: "Head of the Organization Department", group: .secretariat,
                       track: "partyApparatus", rank: 5, ccVotes: 4, regionId: nil, powers: [.cadres],
                       summary: "Keeps the nomenklatura lists. Proposes a name for every post."),
        PostDefinition(id: "ideology_secretary", title: "Head of the Propaganda Department", group: .secretariat,
                       track: "partyApparatus", rank: 5, ccVotes: 4, regionId: nil, powers: [.propaganda],
                       summary: "Thought work: the line, the campaigns, the study app."),
        PostDefinition(id: "general_department", title: "Director of the General Office", group: .secretariat,
                       track: "partyApparatus", rank: 5, ccVotes: 4, regionId: nil, powers: [.paperFlow],
                       summary: "Controls what reaches your desk and your dashboard, and when."),
        PostDefinition(id: "party_control", title: "Secretary of the Central Discipline Commission", group: .secretariat,
                       track: "partyApparatus", rank: 5, ccVotes: 4, regionId: nil, powers: [.discipline],
                       summary: "Cadre credit and the anti-corruption data. Every case passes through here."),
        PostDefinition(id: "youth_league", title: "First Secretary of the Youth League", group: .secretariat,
                       track: "partyApparatus", rank: 5, ccVotes: 4, regionId: nil, powers: [.massOrganization],
                       summary: "Commands the next generation of cadres, and their enthusiasm."),
        PostDefinition(id: "trade_unions", title: "Chair of the Federation of Labour", group: .secretariat,
                       track: "partyApparatus", rank: 5, ccVotes: 4, regionId: nil, powers: [.massOrganization],
                       summary: "Speaks for the workers, platform couriers included. Must never be allowed to speak for itself."),
    ]

    private static let regions: [PostDefinition] = [
        regional("region_capital", "First Secretary, Kestrane Municipal Committee", "zone_1", 14,
                 "The capital's party boss. Fourteen votes, the metro gates, and the streets outside your window."),
        regional("region_industrial", "First Secretary, Torvesk Belt Committee", "zone_2", 12,
                 "The fabs, the dormitories, and the directors who pad the yields."),
        regional("region_agricultural", "First Secretary, Dalmar Interior Committee", "zone_3", 11,
                 "The grain belt. When it lies about the harvest, everyone goes hungry."),
        regional("region_coastal", "First Secretary, Selveth SEZ Committee", "zone_5", 8,
                 "The port, the platform firms, and the money that leaves for Port Aubric."),
        regional("region_northern", "First Secretary, Ulmark Committee", "zone_4", 7,
                 "Mines, tailings, old camps. Far from the capital and used to it."),
        regional("region_mountain", "First Secretary, Teshar Highlands Committee", "zone_6", 6,
                 "The dams, the drowned valleys, and the river Marzovia counts."),
        regional("region_border", "First Secretary, Varesh March Committee", "zone_7", 6,
                 "The March. Loyalty here is a security question, and a checkpoint."),
    ]

    private static func regional(_ id: String, _ title: String, _ regionId: String, _ votes: Int, _ summary: String) -> PostDefinition {
        PostDefinition(id: id, title: title, group: .regions, track: "regional", rank: 5, ccVotes: votes,
                       regionId: regionId, powers: [], summary: summary)
    }

    private static let government: [PostDefinition] = [
        PostDefinition(id: "heavy_industry", title: "Minister of Industry & Networks", group: .government,
                       track: "stateMinistry", rank: 4, ccVotes: 5, regionId: nil, powers: [.economy],
                       summary: "Fabs, networks, and the plan's heaviest numbers."),
        PostDefinition(id: "agriculture", title: "Minister of Agriculture & Rural Affairs", group: .government,
                       track: "stateMinistry", rank: 4, ccVotes: 5, regionId: nil, powers: [.economy],
                       summary: "Grain and the farm-payment app. The one number no regime can fake for long."),
        PostDefinition(id: "finance", title: "Minister of Finance", group: .government,
                       track: "economicPlanning", rank: 4, ccVotes: 5, regionId: nil, powers: [.economy],
                       summary: "Guards the treasury, and knows where it leaks."),
        PostDefinition(id: "internal_affairs", title: "Minister of Public Security", group: .government,
                       track: "securityServices", rank: 4, ccVotes: 5, regionId: nil, powers: [.coercion],
                       summary: "The police, the grid wardens, and the travel codes that turn red by order."),
        PostDefinition(id: "energy", title: "Minister of Energy", group: .government,
                       track: "economicPlanning", rank: 4, ccVotes: 5, regionId: nil, powers: [.economy],
                       summary: "Coal, gas, the Cascade dams, and the lights in the capital."),
        PostDefinition(id: "defense_industry", title: "Chair of the Defense Industry Commission", group: .government,
                       track: "militaryPolitical", rank: 4, ccVotes: 5, regionId: nil, powers: [.economy],
                       summary: "The factories the generals depend on, and the surveillance integrators the Red Families own."),
    ]

    private static let force: [PostDefinition] = [
        PostDefinition(id: "first_deputy_protection", title: "Director of the Central Data Administration", group: .force,
                       track: "securityServices", rank: 4, ccVotes: 3, regionId: nil, powers: [.coercion],
                       summary: "Fusion and the files. The guardian: the more you rely on the Grid, the more you rely on the Director."),
        PostDefinition(id: "capital_district", title: "Commander of the Capital Garrison", group: .force,
                       track: "militaryPolitical", rank: 4, ccVotes: 3, regionId: nil, powers: [.capitalGarrison],
                       summary: "The garrison nearest Founders' Square. It sealed it once."),
        PostDefinition(id: "general_staff", title: "Chief of the Joint Staff", group: .force,
                       track: "militaryPolitical", rank: 4, ccVotes: 3, regionId: nil, powers: [.coercion],
                       summary: "Plans the wars, and knows which units would follow which orders."),
        PostDefinition(id: "border_troops", title: "Commander of the Border & Frontier Guard", group: .force,
                       track: "securityServices", rank: 4, ccVotes: 3, regionId: nil, powers: [.coercion],
                       summary: "Keeps the frontier closed in both directions, and listens across it."),
    ]

    private static let press: [PostDefinition] = [
        PostDefinition(id: "party_daily", title: "Editor of the Party Daily", group: .press,
                       track: "partyApparatus", rank: 3, ccVotes: 2, regionId: nil, powers: [.propaganda],
                       summary: "What the country reads by noon, on every feed."),
        PostDefinition(id: "broadcasting", title: "Director of the Network & Broadcasting Administration", group: .press,
                       track: "stateMinistry", rank: 3, ccVotes: 2, regionId: nil, powers: [.propaganda],
                       summary: "Censorship, the firewall, and the platforms' standing access."),
        PostDefinition(id: "party_school", title: "Rector of the Vanguard Institute", group: .press,
                       track: "partyApparatus", rank: 3, ccVotes: 2, regionId: nil, powers: [.cadres],
                       summary: "Trains the cadres who will fill these posts in ten years."),
    ]

    private static let embassies: [PostDefinition] = [
        PostDefinition(id: "embassy_fraternal", title: "Ambassador to Zimograd and the Compact", group: .embassies,
                       track: "foreignAffairs", rank: 3, ccVotes: 0, regionId: nil, powers: [.diplomacy],
                       summary: "The Compact's biggest customer and its rival for the chair."),
        PostDefinition(id: "embassy_nonaligned", title: "Ambassador to the Unaligned Forum", group: .embassies,
                       track: "foreignAffairs", rank: 3, ccVotes: 0, regionId: nil, powers: [.diplomacy],
                       summary: "Courting the uncommitted world, and selling it the Grid."),
        PostDefinition(id: "embassy_assembly", title: "Permanent Representative to the World Assembly", group: .embassies,
                       track: "foreignAffairs", rank: 3, ccVotes: 0, regionId: nil, powers: [.diplomacy],
                       summary: "Speeches abroad, cables home."),
        PostDefinition(id: "embassy_distant", title: "Ambassador to the Southern Republics", group: .embassies,
                       track: "foreignAffairs", rank: 3, ccVotes: 0, regionId: nil, powers: [.diplomacy],
                       summary: "Far enough away that the capital forgets you."),
    ]

    private static let honorary: [PostDefinition] = [
        PostDefinition(id: "presidium_chair", title: "President of the Republic", group: .honorary,
                       track: "shared", rank: 3, ccVotes: 0, regionId: nil, powers: [],
                       summary: "Head of state in name. Signs whatever is put on the desk."),
        PostDefinition(id: "presidium_vice_chair", title: "Vice-President of the Republic", group: .honorary,
                       track: "shared", rank: 3, ccVotes: 0, regionId: nil, powers: [],
                       summary: "Ribbons, receptions, and no secure line that matters."),
        PostDefinition(id: "advisory_council", title: "Chair of the Central Advisory Council", group: .honorary,
                       track: "shared", rank: 3, ccVotes: 0, regionId: nil, powers: [],
                       summary: "Where former leaders go to be consulted, and ignored."),
    ]

    // MARK: - Bootstrap seating

    /// Designed opening seating for the the long frost between the blocs cast (templateId → postId).
    /// Leaves the Northern, Mountain and Border regional committees vacant —
    /// the turn-1 decision that teaches the board. The former General
    /// Secretary (`brenner`) becomes the Predecessor on the Advisory Council.
    /// Unmapped characters (other campaigns, mid-game saves) fall back to
    /// track-based seating; anyone left over joins the cadre reserve.
    static let openingSeating: [String: String] = [
        "brenner": "advisory_council",
        "ozols": "deputy_gs",
        "morozova": "second_secretary",
        "crawford": "premier",
        "wallace": "state_protection",
        "marshall": "foreign_minister",
        "kowalski": "gosplan_chair",
        "fletcher": "mpd_head",
        "steinmetz": "org_department",
        "kadaris": "ideology_secretary",
        "polzin": "general_department",
        "kirillova": "party_control",
        "graham": "youth_league",
        "lincoln": "trade_unions",
        "mason": "region_capital",
        "sheridan": "region_industrial",
        "armstrong": "region_agricultural",
        "bodine": "region_coastal",
        "collins": "heavy_industry",
        "sullivan_i": "agriculture",
        "carpenter": "finance",
        "strickland": "internal_affairs",
        "thompson": "energy",
        "orlando": "defense_industry",
        "edwards": "first_deputy_protection",
        "bellows": "capital_district",
        "spencer": "general_staff",
        "reynolds": "border_troops",
        "kennedy": "party_daily",
        "walsh": "broadcasting",
        "erickson": "party_school",
        "chambers": "embassy_fraternal",
        "sanchez": "embassy_nonaligned",
        "roberts": "embassy_assembly",
        "lawrence": "embassy_distant",
    ]

    /// Who owes whom at game start (client templateId → patron templateId),
    /// read from the cast's mentor/protégé/debt history. Characters without an
    /// explicit patron who share the Predecessor's faction owe him by default.
    static let openingPatrons: [String: String] = [
        "morozova": "brenner",
        "kirillova": "morozova",
        "spencer": "ozols",
        "edwards": "wallace",
        "kowalski": "wallace",
        "bellows": "fletcher",
        "peterson": "strickland",
        "sutton": "carpenter",
    ]

    /// The Predecessor's template id (the former General Secretary).
    static let predecessorTemplateId = "brenner"
}
