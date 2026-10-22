//
//  ContentScrubTests.swift
//  NomenklaturaTests
//
//  Fails on real-world names (§8.5). The first case walks every non-test
//  .swift file under the app target, extracts its string literals and runs
//  SettingGuard over them: a real country, city, person, party, company,
//  agency, program or Gregorian year in game text fails the build's tests,
//  not just the lint. The second case bootstraps a game with AI off, runs
//  twenty turns, and scans everything the generators produced.
//

import XCTest
import SwiftData
@testable import Nomenklatura

@MainActor
final class ContentScrubTests: XCTestCase {

    private static let aiKey = "settings.ai.enabled"
    private static let allowMarker = "setting-lint:allow"
    private var previousAISetting: Any?

    override func setUp() async throws {
        previousAISetting = UserDefaults.standard.object(forKey: Self.aiKey)
        UserDefaults.standard.set(false, forKey: Self.aiKey)
    }

    override func tearDown() async throws {
        if let previousAISetting {
            UserDefaults.standard.set(previousAISetting, forKey: Self.aiKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.aiKey)
        }
    }

    // MARK: - Source walk

    /// The app target's source root, located from this file.
    private static var appSourceRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()      // NomenklaturaTests
            .deletingLastPathComponent()      // Nomenklatura (project folder)
            .appendingPathComponent("Nomenklatura")
    }

    private static func swiftFiles(under root: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        var files: [URL] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            files.append(url)
        }
        return files.sorted { $0.path < $1.path }
    }

    /// Blank out // and /* */ comments, keeping line numbers and strings.
    static func stripComments(_ src: String) -> String {
        var out = ""
        out.reserveCapacity(src.count)
        let chars = Array(src)
        var i = 0
        var block = 0
        while i < chars.count {
            let c = chars[i]
            func starts(_ s: String) -> Bool {
                let a = Array(s)
                return i + a.count <= chars.count && Array(chars[i..<i + a.count]) == a
            }
            if block > 0 {
                if starts("/*") { block += 1; i += 2; continue }
                if starts("*/") { block -= 1; i += 2; continue }
                out.append(c == "\n" ? "\n" : " ")
                i += 1
                continue
            }
            if starts("/*") { block = 1; i += 2; continue }
            if starts("//") {
                while i < chars.count && chars[i] != "\n" { i += 1 }
                continue
            }
            if starts("\"\"\"") {
                var j = i + 3
                while j + 2 < chars.count && !(chars[j] == "\"" && chars[j + 1] == "\"" && chars[j + 2] == "\"") { j += 1 }
                let end = min(chars.count, j + 3)
                out.append(contentsOf: chars[i..<end])
                i = end
                continue
            }
            if c == "\"" {
                var j = i + 1
                while j < chars.count && chars[j] != "\"" && chars[j] != "\n" {
                    if chars[j] == "\\" { j += 1 }
                    j += 1
                }
                let end = min(chars.count, j + 1)
                out.append(contentsOf: chars[i..<end])
                i = end
                continue
            }
            out.append(c)
            i += 1
        }
        return out
    }

    private static let literalPattern = try! NSRegularExpression(
        pattern: ##""""[\s\S]*?"""|#"[\s\S]*?"#|"(?:[^"\\\n]|\\.)*""##, options: [])
    private static let unicodeEscape = try! NSRegularExpression(pattern: #"\\u\{[0-9A-Fa-f]+\}"#, options: [])

    /// String literals in a comment-stripped source, with their line numbers.
    static func stringLiterals(in code: String) -> [(line: Int, text: String)] {
        let ns = code as NSString
        var result: [(Int, String)] = []
        for match in literalPattern.matches(in: code, options: [], range: NSRange(location: 0, length: ns.length)) {
            let line = ns.substring(to: match.range.location).components(separatedBy: "\n").count
            var literal = ns.substring(with: match.range)
            // A \u{2014} escape is not a year, and a \n escape is a word boundary.
            literal = unicodeEscape.stringByReplacingMatches(in: literal, options: [], range: NSRange(location: 0, length: (literal as NSString).length), withTemplate: " ")
            literal = literal.replacingOccurrences(of: "\\n", with: " ").replacingOccurrences(of: "\\t", with: " ")
            result.append((line, literal))
        }
        return result
    }

    /// A literal that is a bare lowercase identifier ("order_shuanggui") is a
    /// code key, not game text.
    private static let codeKey = try! NSRegularExpression(pattern: #"^"[a-z0-9_]+"$"#, options: [])

    /// Hits in files another lane owns, listed in scripts/setting_pending.txt
    /// as "<path>:<line>: <term>" relative to the repository root.
    private static var pendingHits: Set<String> {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("scripts/setting_pending.txt")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(SettingGuard.parse(text))
    }

    func testNoSourceStringLiteralNamesTheRealWorld() throws {
        XCTAssertTrue(SettingGuard.denylistLoaded, "the denylist must be in the bundle")
        let files = Self.swiftFiles(under: Self.appSourceRoot)
        XCTAssertGreaterThan(files.count, 200, "the walk found the app sources at \(Self.appSourceRoot.path)")
        let pending = Self.pendingHits
        var pendingSeen: [String] = []

        var failures: [String] = []
        var counts: [String: Int] = [:]
        for file in files {
            // The guard's own list of blocked words is not game text.
            if file.lastPathComponent == "SettingGuard.swift" { continue }
            let src = try String(contentsOf: file, encoding: .utf8)
            let rawLines = src.components(separatedBy: "\n")
            let code = Self.stripComments(src)
            let relative = file.path.replacingOccurrences(of: Self.appSourceRoot.path + "/", with: "")
            for (line, literal) in Self.stringLiterals(in: code) {
                if line - 1 < rawLines.count, rawLines[line - 1].contains(Self.allowMarker) { continue }
                if Self.codeKey.firstMatch(in: literal, options: [], range: NSRange(location: 0, length: (literal as NSString).length)) != nil { continue }
                let hits = SettingGuard.violations(in: literal).map(\.term)
                for hit in hits {
                    let key = "Nomenklatura/Nomenklatura/\(relative):\(line): \(hit)"
                    if pending.contains(key) { pendingSeen.append(key); continue }
                    failures.append("\(relative):\(line): \(hit)")
                    counts[hit, default: 0] += 1
                }
            }
        }
        if !pendingSeen.isEmpty { print("ContentScrubTests: \(pendingSeen.count) pending hit(s) in engine-owned files: \(pendingSeen.joined(separator: "; "))") }
        let summary = counts.sorted { $0.value > $1.value }.prefix(25).map { "\($0.value) × \($0.key)" }.joined(separator: ", ")
        XCTAssertTrue(failures.isEmpty, "\(failures.count) real-world hit(s) in game text. Top terms: \(summary)\n" + failures.prefix(60).joined(separator: "\n"))
    }

    // MARK: - People are named, not gendered

    private static let pronounAllowMarker = "pronoun-lint:allow"
    private static let genderedPronoun = try! NSRegularExpression(
        pattern: #"\b(he|him|his|she|her|hers|himself|herself)\b"#, options: [.caseInsensitive])

    /// Characters carry no pronoun data, so game text names people by name
    /// and title (or they/their) and never genders them. A deliberate
    /// non-person use takes `pronoun-lint:allow` on the literal's first line.
    func testNoSourceStringLiteralGendersAPerson() throws {
        let files = Self.swiftFiles(under: Self.appSourceRoot)
        XCTAssertGreaterThan(files.count, 200, "the walk found the app sources at \(Self.appSourceRoot.path)")
        var failures: [String] = []
        for file in files {
            let src = try String(contentsOf: file, encoding: .utf8)
            let rawLines = src.components(separatedBy: "\n")
            let code = Self.stripComments(src)
            let relative = file.path.replacingOccurrences(of: Self.appSourceRoot.path + "/", with: "")
            for (line, literal) in Self.stringLiterals(in: code) {
                if line - 1 < rawLines.count, rawLines[line - 1].contains(Self.pronounAllowMarker) { continue }
                let ns = literal as NSString
                for match in Self.genderedPronoun.matches(in: literal, options: [], range: NSRange(location: 0, length: ns.length)) {
                    let offset = ns.substring(to: match.range.location).components(separatedBy: "\n").count - 1
                    failures.append("\(relative):\(line + offset): \(ns.substring(with: match.range))")
                }
            }
        }
        XCTAssertTrue(failures.isEmpty, "\(failures.count) gendered pronoun(s) in game text:\n" + failures.prefix(60).joined(separator: "\n"))
    }

    // MARK: - Generated content

    // Async so the turns run inside a task: on the iOS 26.2 simulator a
    // main-actor deinit (DeskDocumentBuilder's, in generateDocumentsForTurn)
    // run from a synchronous test, outside any task, crashes in the Swift
    // runtime ("pointer being freed was not allocated").
    func testTwentyGeneratedTurnsNameNothingReal() async throws {
        let schema = Schema([
            Game.self, GameCharacter.self, GameFaction.self, GameEvent.self, Policy.self,
            PositionHolder.self, SuccessionRelationship.self, PurgeCampaign.self,
            UnlockedAchievement.self, Region.self, ForeignCountry.self, Law.self,
            PositionOffer.self, TradeAgreement.self, NPCRelationship.self, CongressSession.self,
            WorldEventRecord.self, HistoricalSession.self, DeskDocument.self,
        ])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let context = ModelContext(container)
        let game = GameBootstrapService.shared.createNewGame(
            campaignId: "content_scrub",
            factionId: "youth_league",
            modelContext: context,
            generateCodexWelcome: true,
            rngSeed: 11
        )

        var failures: [String] = []
        func check(_ label: String, _ text: String) {
            let hits = SettingGuard.violations(in: text).map(\.term)
            if !hits.isEmpty { failures.append("\(label): \(hits.joined(separator: ", "))") }
        }

        for character in game.characters {
            check("character \(character.templateId)", [character.name, character.title ?? "", character.backstory ?? ""].joined(separator: " "))
        }
        for faction in game.factions {
            check("faction \(faction.factionId)", faction.name + " " + (faction.factionDescription ?? ""))
        }
        for entry in CodexDatabase.shared.allEntries() {
            check("codex \(entry.id)", entry.term + " " + entry.shortDescription + " " + entry.fullDescription)
        }
        for achievement in AchievementRegistry.shared.achievements {
            check("achievement \(achievement.id)", achievement.name + " " + achievement.description + " " + achievement.requirement)
        }
        for decree in EmergencyDecree.allCases {
            check("decree \(decree.rawValue)", decree.displayName + " " + decree.description + " " + decree.lockReason)
        }
        for sector in EconomicSector.allCases {
            check("sector \(sector.rawValue)", sector.displayName)
            for focus in SectorFocus.focuses(for: sector) {
                check("focus \(focus.focusId)", focus.name + " " + focus.description)
            }
        }
        for era in TechEra.allCases {
            check("era \(era.rawValue)", era.displayName + " " + era.description + " " + era.unlockHeadline)
        }

        let ladder: [LadderPosition] = []
        for _ in 0..<20 {
            GameEngine.shared.endTurnUpdates(game: game, ladder: ladder, recordHistory: true)
            game.turnNumber += 1
            DocumentQueueService.shared.generateDocumentsForTurn(game: game)
            for document in game.deskDocuments {
                check("document \(document.templateId) turn \(game.turnNumber)",
                      [document.title, document.sender, document.senderTitle ?? "", document.bodyText].joined(separator: " ")
                      + document.options.map { $0.text + " " + $0.shortDescription }.joined(separator: " "))
            }
            let edition = NewspaperGenerator.shared.generateNewspaper(for: game)
            check("newspaper turn \(game.turnNumber)",
                  [edition.publicationName, edition.publicationDate, edition.headline.headline, edition.headline.subheadline ?? "", edition.headline.body].joined(separator: " ")
                  + edition.secondaryStories.map { $0.headline + " " + $0.brief }.joined(separator: " "))
            for event in game.events where event.turnNumber == game.turnNumber - 1 {
                check("event turn \(event.turnNumber)", event.summary)
            }
        }
        for scenario in ScenarioManager.shared.fallbackScenarios {
            check("fallback \(scenario.templateId)", scenario.briefing + " " + scenario.presenterName + " " + (scenario.presenterTitle ?? "")
                  + scenario.options.map { $0.shortDescription + " " + $0.immediateOutcome }.joined(separator: " "))
        }

        let unique = Array(Set(failures)).sorted()
        XCTAssertTrue(unique.isEmpty, "\(unique.count) generated text(s) name the real world:\n" + unique.prefix(60).joined(separator: "\n"))
    }
}
