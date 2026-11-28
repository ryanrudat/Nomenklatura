//
//  CodexEntry.swift
//  Nomenklatura
//
//  Lore encyclopedia entry model for the Codex system
//

import Foundation

// MARK: - Codex Entry

struct CodexEntry: Codable, Identifiable, Hashable {
    static let republicFounderID = "fitzgerald"
    static let republicFounderPortraitID = "lorin_kest"

    var id: String                    // e.g., "vwp", "presidium", "volkhrad"
    var term: String                  // Display term: "The People's Worker Party"
    var shortDescription: String      // One-line tooltip
    var fullDescription: String       // Multi-paragraph lore
    var category: CodexCategory
    var relatedEntries: [String]      // IDs of related entries
    var unlockedByDefault: Bool       // Some entries unlock through gameplay
    var portraitTemplateId: String?

    init(
        id: String,
        term: String,
        shortDescription: String,
        fullDescription: String,
        category: CodexCategory,
        relatedEntries: [String] = [],
        unlockedByDefault: Bool = true,
        portraitTemplateId: String? = nil
    ) {
        self.id = id
        self.term = term
        self.shortDescription = shortDescription
        self.fullDescription = fullDescription
        self.category = category
        self.relatedEntries = relatedEntries
        self.unlockedByDefault = unlockedByDefault
        self.portraitTemplateId = portraitTemplateId
    }
}

// MARK: - Codex Category

enum CodexCategory: String, Codable, CaseIterable, Hashable {
    case factions       // Player-selectable political factions
    case institutions   // "The Party", "Politburo", "State Security Commission"
    case concepts       // "Socialist Realism", "Five-Year Plan"
    case history        // "The Revolution", "The Great Purge"
    case characters     // NPC entries (unlocked when met)
    case regions        // Domestic zones of the PSR
    case worldAtlas     // Foreign nations and international blocs

    var displayName: String {
        switch self {
        case .factions: return "Factions"
        case .institutions: return "Institutions"
        case .concepts: return "Concepts"
        case .history: return "History"
        case .characters: return "Figures"
        case .regions: return "Regions"
        case .worldAtlas: return "World Atlas"
        }
    }

    var iconName: String {
        switch self {
        case .factions: return "flag.fill"
        case .institutions: return "building.columns.fill"
        case .concepts: return "lightbulb.fill"
        case .history: return "clock.fill"
        case .characters: return "person.fill"
        case .regions: return "globe.europe.africa.fill"
        case .worldAtlas: return "globe"
        }
    }
}

// MARK: - Codex Database

class CodexDatabase {
    static let shared = CodexDatabase()

    private var entries: [String: CodexEntry] = [:]
    private var unlockedEntries: Set<String> = []

    private init() {
        loadDefaultEntries()
    }

    // MARK: - Public API

    func entry(for id: String) -> CodexEntry? {
        entries[id]
    }

    func unlock(_ id: String) {
        unlockedEntries.insert(id)
    }

    func isUnlocked(_ id: String) -> Bool {
        if let entry = entries[id], entry.unlockedByDefault {
            return true
        }
        return unlockedEntries.contains(id)
    }

    func entriesInCategory(_ category: CodexCategory) -> [CodexEntry] {
        entries.values
            .filter { $0.category == category && isUnlocked($0.id) }
            .sorted { $0.term < $1.term }
    }

    func allEntries() -> [CodexEntry] {
        entries.values
            .filter { isUnlocked($0.id) }
            .sorted { $0.term < $1.term }
    }

    func searchEntries(_ query: String) -> [CodexEntry] {
        let lowercased = query.lowercased()
        return entries.values
            .filter { isUnlocked($0.id) }
            .filter {
                $0.term.lowercased().contains(lowercased) ||
                $0.shortDescription.lowercased().contains(lowercased)
            }
            .sorted { $0.term < $1.term }
    }

    // MARK: - Load Default Entries

    private func loadDefaultEntries() {
        // The hand-written entries live in CodexRepublicEntries.swift; the
        // region and atlas entries are written from RegionCatalog and WorldCast.
        let defaultEntries = Self.republicEntries
        for entry in defaultEntries + RegionCatalog.codexEntries + WorldCast.codexEntries {
            entries[entry.id] = entry
        }
    }
}
