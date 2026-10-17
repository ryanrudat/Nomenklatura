//
//  SettingGuard.swift
//  Nomenklatura
//
//  The single runtime filter for the setting (§1.6, ruling R12). Game text
//  must name no real country, city, person, party, company, agency or
//  program, and no Gregorian year. SettingGuard holds the blocked-term list
//  the scenario validator used to keep inline, the generated denylist
//  (Resources/setting_denylist.txt, built by scripts/build_denylist.py) and
//  the year pattern. AI output is the main source of game text, so
//  ScenarioValidator.validateContentSafety calls it; the desk texture
//  validator, the judgment loader and ContentScrubTests use the same entry
//  point. A hit fails the item it is in and the caller serves that item's
//  template fallback; `variables["setting_guard_hits"]` counts the failures.
//

import Foundation

enum SettingGuard {

    /// A term found in a piece of game text.
    struct Violation: Equatable, CustomStringConvertible {
        let term: String
        let range: Range<String.Index>
        var description: String { term }
    }

    /// Key under which `Game.variables` counts guard failures.
    static let hitsVariableKey = "setting_guard_hits"

    /// The Gregorian year pattern. Numeric constants are not game text; the
    /// lint applies it inside string literals only, and the guard to text.
    static let yearPattern = #"\b(1[89]|20)\d\d\b"#

    /// Terms the scenario validator kept inline: real-person and content
    /// markers that no denylist generator would produce. Matched
    /// case-insensitively, as before.
    static let contentTerms: [String] = [
        "real person", "actual politician", "trump", "biden", "putin", "xi jinping",
        "explicit", "sexual", "nude", "graphic violence", "torture details",
    ]

    /// The generated denylist, whole-word and case-sensitive. Loaded once
    /// from the app bundle; empty when the resource is missing (the tests
    /// assert it is not).
    static let denylist: [String] = loadDenylist()

    /// Whether the generated list was found in the bundle.
    static var denylistLoaded: Bool { !denylist.isEmpty }

    // MARK: - API

    /// Every blocked term and Gregorian year in `text`, in order of position.
    static func violations(in text: String) -> [Violation] {
        guard !text.isEmpty else { return [] }
        var found: [Violation] = []
        let nsText = text as NSString
        let full = NSRange(location: 0, length: nsText.length)

        if let regex = denylistRegex {
            for match in regex.matches(in: text, options: [], range: full) {
                if let range = Range(match.range, in: text) {
                    found.append(Violation(term: String(text[range]), range: range))
                }
            }
        }
        for match in yearRegex.matches(in: text, options: [], range: full) {
            if let range = Range(match.range, in: text) {
                found.append(Violation(term: String(text[range]), range: range))
            }
        }
        for match in contentRegex.matches(in: text, options: [], range: full) {
            if let range = Range(match.range, in: text) {
                found.append(Violation(term: String(text[range]), range: range))
            }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// The first violation's description, or nil when the text is clean.
    static func firstViolation(in text: String) -> String? {
        violations(in: text).first?.term
    }

    /// True when the text names nothing it should not.
    static func isClean(_ text: String) -> Bool {
        violations(in: text).isEmpty
    }

    /// Record a failed item on the game, for the diagnostics the design asks for.
    static func recordHit(on game: Game, count: Int = 1) {
        let current = Int(game.variables[hitsVariableKey] ?? "0") ?? 0
        game.variables[hitsVariableKey] = String(current + count)
    }

    // MARK: - Regexes

    private static let denylistRegex: NSRegularExpression? = {
        guard !denylist.isEmpty else { return nil }
        // Longest first so "Soviet Union" wins over "Soviet". Word boundaries
        // are hand-rolled so an apostrophe before a term ("Kest's") still
        // counts as a boundary while letters and digits do not.
        let alternation = denylist
            .sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
        let pattern = "(?<![\\p{L}\\p{N}_'])(?:" + alternation + ")(?![\\p{L}\\p{N}_])"
        return try? NSRegularExpression(pattern: pattern, options: [])
    }()

    private static let yearRegex: NSRegularExpression = {
        // swiftlint:disable:next force_try
        return try! NSRegularExpression(pattern: yearPattern, options: [])
    }()

    private static let contentRegex: NSRegularExpression = {
        let alternation = contentTerms.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        // swiftlint:disable:next force_try
        return try! NSRegularExpression(pattern: "\\b(?:" + alternation + ")\\b", options: [.caseInsensitive])
    }()

    // MARK: - Loading

    private final class BundleToken {}

    private static func loadDenylist() -> [String] {
        let bundles = [Bundle(for: BundleToken.self), Bundle.main]
        for bundle in bundles {
            if let url = bundle.url(forResource: "setting_denylist", withExtension: "txt"),
               let text = try? String(contentsOf: url, encoding: .utf8) {
                return parse(text)
            }
        }
        return []
    }

    /// Parse a denylist file: one term per line, '#' comments, blanks ignored.
    static func parse(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }
}
