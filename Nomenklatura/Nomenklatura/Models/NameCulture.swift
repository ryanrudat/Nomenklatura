//
//  NameCulture.swift
//  Nomenklatura
//
//  The naming cultures of the Year 104 world (§1.4). Every generated person
//  draws a name here: the Republic's majority, the Varesh of the March, and
//  the six foreign cultures. The pools are invented; the suffix rules let a
//  reader place a name by its ending, and the setting guard's tests check the
//  cast against them. `draw` takes the caller's local generator, in the house
//  pattern `var rng = game.rng; defer { game.rng = rng }`.
//

import Foundation

enum NameGender: String, Codable, CaseIterable {
    case masculine
    case feminine
}

enum NameCulture: String, Codable, CaseIterable {
    case republic   // The PSR majority: given name + stem + home suffix
    case varesh     // The periphery: given name + mother's house
    case concord    // The Maritime Union, the Commonwealth Islands
    case lakeland   // Brechtland, Vestmark
    case northern   // Zimograd
    case southern   // Karsk, Velmora, Meridia, Aurenne, the Tamaran Federation
    case marzovan   // Marzovia
    case korvathi   // Korvath

    /// The culture a country's people carry, by country id.
    static func forCountry(_ countryId: String) -> NameCulture {
        switch countryId {
        case "atlantic_union", "commonwealth_islands": return .concord
        case "brechtland", "vestmark": return .lakeland
        case "zimograd": return .northern
        case "karsk", "velmora", "meridia", "aurenne", "federated_states": return .southern
        case "marzovia": return .marzovan
        case "korvath": return .korvathi
        default: return .republic
        }
    }

    // MARK: - Drawing

    /// A full name in this culture. `region` picks the Republic's home
    /// suffix (zone id); `avoiding` keeps generated names unique; after 24
    /// collisions the name takes a serial.
    static func draw(_ culture: NameCulture, gender: NameGender, region: String? = nil,
                     avoiding used: Set<String> = [], using rng: inout SeededRNG) -> String {
        for _ in 0..<24 {
            let name = compose(culture, gender: gender, region: region, using: &rng)
            if !used.contains(name) { return name }
        }
        let base = compose(culture, gender: gender, region: region, using: &rng)
        var serial = 2
        while used.contains("\(base) \(serial)") { serial += 1 }
        return "\(base) \(serial)"
    }

    /// A given name only.
    static func givenName(_ culture: NameCulture, gender: NameGender, using rng: inout SeededRNG) -> String {
        let pool = gender == .masculine ? culture.masculineGiven : culture.feminineGiven
        return pool.randomElement(using: &rng) ?? pool[0]
    }

    /// A surname only. For the Republic, `region` picks the home suffix.
    static func surname(_ culture: NameCulture, region: String? = nil, using rng: inout SeededRNG) -> String {
        switch culture {
        case .republic:
            let stem = republicStems.randomElement(using: &rng) ?? republicStems[0]
            let suffixes = republicSuffixes(for: region)
            return stem + (suffixes.randomElement(using: &rng) ?? suffixes[0])
        case .varesh:
            return vareshHouses.randomElement(using: &rng) ?? vareshHouses[0]
        default:
            return culture.surnames.randomElement(using: &rng) ?? culture.surnames[0]
        }
    }

    private static func compose(_ culture: NameCulture, gender: NameGender, region: String?, using rng: inout SeededRNG) -> String {
        if culture == .korvathi {
            // Long patrician surnames; titles go in front where the caller adds them.
            return givenName(culture, gender: gender, using: &rng) + " " + surname(culture, using: &rng)
        }
        return givenName(culture, gender: gender, using: &rng) + " " + surname(culture, region: region, using: &rng)
    }

    // MARK: - Republic rules

    /// Surname = stem + home suffix: -ane central (zone_1), -esk Belt (zone_2),
    /// -ar/-arn Interior (zone_3), -eth/-ith coast (zone_5), -ul/-und north
    /// and highlands (zones 4, 6). March settlers keep their home suffix.
    static func republicSuffixes(for region: String?) -> [String] {
        switch region {
        case "zone_1": return ["ane"]
        case "zone_2": return ["esk"]
        case "zone_3": return ["ar", "arn"]
        case "zone_5": return ["eth", "ith"]
        case "zone_4", "zone_6": return ["ul", "und"]
        default: return ["ane", "esk", "ar", "arn", "eth", "ith", "ul", "und"]
        }
    }

    /// Every Republic home suffix, for the tests.
    static let allRepublicSuffixes = ["ane", "esk", "ar", "arn", "eth", "ith", "ul", "und"]

    /// Whether a surname follows the Republic rule (a stem of at least two
    /// letters and a home suffix).
    static func isRepublicSurname(_ surname: String) -> Bool {
        allRepublicSuffixes.contains { surname.hasSuffix($0) && surname.count >= $0.count + 2 }
    }

    /// Whether a surname is a Varesh house (-orra, -ell, -ine).
    static func isVareshHouse(_ surname: String) -> Bool {
        ["orra", "ell", "ine"].contains { surname.hasSuffix($0) }
    }

    /// Every stem + suffix must stay clear of the setting denylist (an earlier
    /// stem composed a real surname), so the generated pools stay fictional.
    static let republicStems: [String] = [
        "Brenn", "Morv", "Kadd", "Stenn", "Polv", "Kir", "Corv", "Marv", "Sulv", "Kolv", "Val", "Edr",
        "Strell", "Ren", "Marr", "Grav", "Rob", "Larr", "Sant", "Kamm", "Kov", "Karp", "Tol", "Er",
        "Fess", "Bell", "Orv", "Span", "Sher", "Arm", "Linv", "Bod", "Petr", "Walv", "Sutt", "Zorv",
        "Ned", "Halv", "Ostr", "Telv", "Venn", "Dorr", "Kest", "Tavr", "Selm", "Brek", "Stavr", "Morr",
        "Harr", "Oss", "Velm", "Tarr", "Lind", "Ravv", "Goll", "Mird", "Pell", "Vort", "Essk", "Orl",
    ]

    // MARK: - Pools

    var masculineGiven: [String] {
        switch self {
        case .republic:
            return ["Teodar", "Arvel", "Doran", "Halvek", "Joric", "Kerran", "Mattis", "Pell", "Edrik", "Oskel",
                    "Brannek", "Sarel", "Tamsen", "Lusan", "Velan", "Aurin", "Vantor", "Teslan", "Oren", "Haldor",
                    "Dovan", "Ostrel", "Sevrin", "Jaskel", "Natan", "Andrik", "Samel", "Pavo", "Teo", "Ivel",
                    "Edvan", "Kenric", "Corin", "Bram", "Maren", "Lorin", "Taddek", "Gavrel", "Hollen", "Joren"]
        case .varesh:
            return ["Siv", "Rusek", "Aram", "Tavik", "Orsam", "Belek", "Dariv", "Kolam", "Yenek", "Marriv",
                    "Osek", "Tulam", "Haviv", "Senek", "Lorram", "Pariv", "Idrek", "Namiv", "Toram", "Vesek"]
        case .concord:
            return ["Calder", "Rowan", "Hale", "Ashby", "Corwin", "Dunstan", "Ellery", "Garrick", "Holt", "Jory",
                    "Kendrick", "Lowell", "Merrick", "Norvin", "Osric", "Pryce", "Quentin", "Radley", "Sefton", "Thorne",
                    "Urban", "Varden", "Wendell", "Alder", "Brisco", "Cassian", "Denholm", "Everard", "Fenwick", "Granger"]
        case .lakeland:
            return ["Joost", "Anselm", "Bastiaan", "Corvin", "Dries", "Ewout", "Florian", "Gerolt", "Hendrik", "Ijsbrand",
                    "Jurgen", "Koen", "Lodewijk", "Maarten", "Niels", "Otmar", "Pim", "Reinout", "Sander", "Tjeerd",
                    "Ulrich", "Valk", "Wessel", "Arend"]
        case .northern:
            return ["Juro", "Anzhel", "Bato", "Dimo", "Grus", "Ivo", "Kolo", "Lev", "Miro", "Nazar",
                    "Ondro", "Pyot", "Radko", "Stas", "Tiho", "Vuko", "Zdeno", "Bogat", "Darko", "Emil",
                    "Fedo", "Gorka", "Hristo", "Yanko"]
        case .southern:
            return ["Ilo", "Amadi", "Teodo", "Rafen", "Sefa", "Ola", "Dayo", "Emeka", "Idris", "Kofi",
                    "Lamine", "Moussa", "Nnamdi", "Obi", "Pelu", "Rami", "Samba", "Tariq", "Umaru", "Yusuf",
                    "Adisa", "Bayo", "Chidi", "Femi", "Gbenga", "Hamidou", "Jelani", "Kwame", "Mensah", "Nuru"]
        case .marzovan:
            return ["Dorin", "Anton", "Bogdan", "Cezar", "Dragos", "Emil", "Florin", "Grigor", "Horia", "Ilie",
                    "Luca", "Mihai", "Nicu", "Octav", "Petru", "Radu", "Sorin", "Tudor", "Vlad", "Zaharia"]
        case .korvathi:
            return ["Vashtar", "Arkhan", "Berodin", "Dravok", "Estovan", "Gorvash", "Hadrok", "Ilkhan", "Kesovan", "Lorvash",
                    "Morvakh", "Nedrok", "Orrenkh", "Pavrokh", "Ravash", "Sodrin", "Tarkhan", "Ulvash", "Vorodin", "Zarkhal"]
        }
    }

    var feminineGiven: [String] {
        switch self {
        case .republic:
            return ["Ilka", "Vessa", "Senna", "Rova", "Orsa", "Liesa", "Mira", "Ruta", "Mirela", "Tamai",
                    "Anni", "Bela", "Cesia", "Dara", "Elsi", "Freda", "Gala", "Hanne", "Irsa", "Jola",
                    "Kama", "Lira", "Marla", "Nessa", "Olia", "Pera", "Ressa", "Sila", "Tova", "Ulla",
                    "Vida", "Wena", "Yola", "Zella", "Adri", "Bryna", "Cilla", "Dessi", "Ethe", "Fenna"]
        case .varesh:
            return ["Tamai", "Nurai", "Sabela", "Edris", "Hamai", "Lorela", "Odris", "Perai", "Rosela", "Semris",
                    "Tovai", "Ulela", "Varis", "Yesai", "Zorela", "Amris", "Belai", "Corela", "Delris", "Ferai"]
        case .concord:
            return ["Wren", "Averil", "Bryony", "Clemency", "Delphine", "Elowen", "Fenella", "Gwenda", "Harriet", "Imogen",
                    "Juniper", "Kerensa", "Lettice", "Marian", "Nerys", "Ottilie", "Perdita", "Rosalind", "Sabrina", "Tamsin",
                    "Verity", "Wilhelmina", "Ysolde", "Annis", "Beatrix", "Celandine", "Demelza", "Edith", "Flora", "Gwyneth"]
        case .lakeland:
            return ["Anouk", "Brecht", "Cato", "Dieuwke", "Elke", "Femke", "Greetje", "Hilde", "Ineke", "Jorien",
                    "Katrijn", "Lieke", "Maud", "Nienke", "Odile", "Pleun", "Renske", "Saskia", "Tineke", "Ursel",
                    "Veerle", "Wietske", "Ymke", "Zwaan"]
        case .northern:
            return ["Anzha", "Bela", "Dana", "Ema", "Grusha", "Iva", "Jarka", "Kaja", "Lida", "Mira",
                    "Nada", "Olha", "Pavla", "Rada", "Sveta", "Tana", "Vesna", "Zora", "Boja", "Draga",
                    "Elka", "Fani", "Ganka", "Hana"]
        case .southern:
            return ["Amara", "Adaeze", "Binta", "Chioma", "Dalia", "Efua", "Fatou", "Ginikanwa", "Halima", "Ifeoma",
                    "Jamila", "Kadiatou", "Lerato", "Mariama", "Nadia", "Oluchi", "Precious", "Ramla", "Safiya", "Tendai",
                    "Uzoma", "Wanjiru", "Yewande", "Zainab", "Abena", "Bisi", "Chiamaka", "Dede", "Esi", "Folake"]
        case .marzovan:
            return ["Lisse", "Ana", "Bianca", "Corina", "Daniela", "Elsi", "Florica", "Gabriela", "Ioana", "Lavinia",
                    "Maria", "Nicoleta", "Oana", "Raluca", "Simona", "Teodora", "Valeria", "Zina", "Alina", "Doina"]
        case .korvathi:
            return ["Varesha", "Ardakha", "Belokha", "Doravin", "Eskhal", "Gorvina", "Hadrina", "Ilkhana", "Kesovina", "Lorvina",
                    "Morakha", "Nedrina", "Orrena", "Pavrina", "Ravina", "Sodrina", "Tarkhana", "Ulvina", "Vorona", "Zarkhina"]
        }
    }

    /// Surnames for the non-Republic, non-Varesh cultures.
    var surnames: [String] {
        switch self {
        case .republic, .varesh:
            return []
        case .concord:
            return ["Thornmere", "Hallowby", "Ashford", "Blackwick", "Coldmere", "Dunford", "Eastby", "Fallowwick", "Greymere", "Hartford",
                    "Ironby", "Kingsmere", "Longford", "Marshwick", "Northby", "Oakmere", "Pennyford", "Quarryby", "Ridgewick", "Saltmere",
                    "Thornford", "Underby", "Valewick", "Westmere", "Whitford", "Ashby", "Brookmere", "Chalkwick", "Dalesford", "Elmby",
                    "Fernmere", "Gorsewick", "Hillford", "Larkby", "Mossmere", "Nettlewick", "Orford", "Pikeby", "Rushmere", "Stonewick"]
        case .lakeland:
            return ["Delmaar", "Venhollt", "Aldern", "Beekmaar", "Corhollt", "Dijkdern", "Eshmaar", "Fenhollt", "Grondern", "Hoekmaar",
                    "Isselhollt", "Jondern", "Kalmaar", "Loenhollt", "Meerdern", "Nolmaar", "Oosthollt", "Poldern", "Reenmaar", "Sloothollt",
                    "Terdern", "Uitmaar", "Veldhollt", "Wierdern", "Zandmaar", "Brinkhollt", "Dammaar", "Essdern", "Haghollt", "Kolkmaar"]
        case .northern:
            return ["Zemkat", "Druvok", "Baljat", "Cherok", "Dobrat", "Ferjok", "Golat", "Hrabok", "Ivkat", "Jurok",
                    "Krasat", "Lubok", "Mirkat", "Novok", "Ostrat", "Petrok", "Radat", "Slavok", "Tomkat", "Uzrok",
                    "Velkat", "Vrabok", "Zorat", "Belok", "Dragat", "Grabok", "Kosat", "Milok", "Pavkat", "Rudok"]
        case .southern:
            return ["Kessendi", "Ardelo", "Marassa", "Oyelo", "Nurendi", "Abassa", "Badelo", "Chiendi", "Dassa", "Ekelo",
                    "Fendi", "Gbassa", "Hadelo", "Ikendi", "Jassa", "Kadelo", "Lomendi", "Massa", "Ndelo", "Obendi",
                    "Passa", "Radelo", "Sendi", "Tassa", "Udelo", "Wendi", "Yassa", "Zadelo", "Amendi", "Bassa",
                    "Codelo", "Dendi", "Essa", "Fodelo", "Gendi", "Hassa", "Idelo", "Jendi", "Kassa", "Lodelo"]
        case .marzovan:
            return ["Castovar", "Arvenne", "Balovar", "Cerenne", "Dalovar", "Erenne", "Florovar", "Grenne", "Horovar", "Ilenne",
                    "Jalovar", "Krenne", "Lupovar", "Marenne", "Nicovar", "Olenne", "Petrovar", "Rodenne", "Sorovar", "Tavenne",
                    "Ursovar", "Valenne", "Zahovar", "Brenne"]
        case .korvathi:
            return ["Orrenkhal", "Vashtovan", "Ardokhal", "Berovan", "Dravokhal", "Estovan", "Gorvokhal", "Hadrovan", "Ilkhal", "Kesovan",
                    "Lorvokhal", "Morvovan", "Nedrokhal", "Pavrovan", "Ravokhal", "Sodrovan", "Tarkhal", "Ulvovan", "Vorokhal", "Zarkovan",
                    "Askhal", "Belovan", "Darokhal", "Ferovan"]
        }
    }

    /// Varesh houses: given name + mother's house (-orra, -ell, -ine).
    static let vareshHouses: [String] = [
        "Aldorra", "Venell", "Harrine", "Besorra", "Corell", "Darine", "Esorra", "Ferell", "Gorine", "Hadorra",
        "Isell", "Jarine", "Kelorra", "Lomell", "Marine", "Nadorra", "Orell", "Parine", "Rasorra", "Selell",
        "Tarine", "Udorra", "Varell", "Yesine", "Zadorra", "Amell", "Borine", "Cedorra", "Dorell", "Elrine",
    ]
}

// MARK: - Cast directory

/// Names for prose that quotes a cast member. Prose that means the post uses
/// the role; prose that means the person asks here, so a purged holder is
/// never quoted as if in office.
enum CastDirectory {
    /// The current name of a template id in a game: the living character, or
    /// nil when the person is dead, purged or never seated.
    static func name(templateId: String, in game: Game) -> String? {
        guard let character = game.characters.first(where: { $0.templateId == templateId }),
              character.isAlive, character.isActive else { return nil }
        return character.name
    }

    /// The name, or the post's short role when the person is gone.
    static func nameOrRole(templateId: String, role: String, in game: Game) -> String {
        name(templateId: templateId, in: game) ?? role
    }
}
