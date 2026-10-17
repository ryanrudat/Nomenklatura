//
//  SamizdatGenerator.swift
//  Nomenklatura
//
//  Generates underground samizdat publications that tell the "real" story
//

import Foundation

final class SamizdatGenerator {
    static let shared = SamizdatGenerator()

    private init() {}

    // MARK: - Check Availability

    /// Whether samizdat is available to the player
    func isSamizdatAvailable(for game: Game) -> Bool {
        // Must have some underground network
        guard game.network >= 30 else { return false }

        // Must have underground contact flag or high network
        if game.flags.contains("underground_contact") {
            return true
        }

        // High network alone can unlock it
        if game.network >= 50 {
            return true
        }

        return false
    }

    // MARK: - Generate Samizdat

    func generateSamizdat(for game: Game) -> NewspaperEdition {
        var rng = game.rng
        defer { game.rng = rng }
        let headline = generateTruthHeadline(for: game, using: &rng)
        let secondaryStories = generateTruthStories(for: game)
        let warning = generateWarning(using: &rng)

        return NewspaperEdition(
            turnNumber: game.turnNumber,
            publicationDate: formatSamizdatDate(for: game.turnNumber),
            publicationName: selectPublicationName(using: &rng),
            publicationType: .samizdat,
            headline: headline,
            secondaryStories: secondaryStories,
            characterFateReport: generateRealFate(for: game),
            internationalNews: nil,  // Samizdat focuses on domestic truth
            propagandaPiece: warning
        )
    }

    // MARK: - Publication Names

    /// The underground feeds (§1.6): channels that change app weekly and
    /// name themselves after Year 99.
    private let samizdatNames = [
        "Dark Screen",
        "Ninety-Nine",
        "Night Shift",
        "Second Script",
        "The Undeleted",
        "The Depositor",
        "Amber Code",
        "The Ledger"
    ]

    private func selectPublicationName(using rng: inout SeededRNG) -> String {
        samizdatNames.randomElement(using: &rng) ?? "Dark Screen"
    }

    // MARK: - Truth Headlines (Real Stats)

    private func generateTruthHeadline(for game: Game, using rng: inout SeededRNG) -> HeadlineStory {
        // Find the most pressing real crisis
        if game.foodSupply < 35 {
            return HeadlineStory(
                headline: "BREAD LINES GROW AS FOOD CRISIS WORSENS",
                subheadline: "The feeds claim record harvests while children go hungry",
                body: "Despite official reports of agricultural success, sources across the capital report severe shortages. Ration codes now cover less than half of basic needs. Current food supply assessment: \(game.foodSupply)% of minimum requirements met.",
                category: .economic
            )
        } else if game.stability < 35 {
            return HeadlineStory(
                headline: "UNREST SPREADS DESPITE REGIME DENIALS",
                subheadline: "Workers' discontent can no longer be hidden",
                body: "What the state calls 'isolated incidents' are in fact coordinated protests across multiple provinces. The regime's grip weakens. Current stability assessment: \(game.stability)% confidence in continued control.",
                category: .political
            )
        } else if game.militaryLoyalty < 40 {
            return HeadlineStory(
                headline: "ARMY OFFICERS QUESTION LEADERSHIP",
                subheadline: "Loyalty purges backfire as discontent grows in barracks",
                body: "Military sources reveal growing disaffection among officer corps. Recent purges have demoralized rather than disciplined the armed forces. Current military loyalty: \(game.militaryLoyalty)%.",
                category: .military
            )
        } else if game.industrialOutput < 40 {
            return HeadlineStory(
                headline: "FACTORIES FAIL TO MEET EVEN BASIC QUOTAS",
                subheadline: "Five-Year Plan exposed as fantasy",
                body: "Internal documents reveal industrial production is far below official figures. Managers falsify reports to avoid punishment while infrastructure crumbles. Real industrial output: \(game.industrialOutput)% of claimed.",
                category: .economic
            )
        } else if game.eliteLoyalty < 40 {
            return HeadlineStory(
                headline: "STANDING COMMITTEE FRACTURES BEHIND CLOSED DOORS",
                subheadline: "Faction infighting threatens Party unity",
                body: "Sources close to the leadership describe intense power struggles within the Standing Committee. Public unity masks private warfare. Elite cohesion currently estimated at: \(game.eliteLoyalty)%.",
                category: .political
            )
        } else {
            // General critique when nothing is critically bad
            return generateGeneralCritique(for: game, using: &rng)
        }
    }

    private func generateGeneralCritique(for game: Game, using rng: inout SeededRNG) -> HeadlineStory {
        let critiques = [
            HeadlineStory(
                headline: "THE GRID CONTINUES ITS SLOW DECAY",
                subheadline: "Neither reform nor repression can save what is broken",
                body: "Another month passes under the grey weight of the regime. Neither the true believers nor the cynics can remember what they once hoped for. The machine grinds on, serving no one.",
                category: .political
            ),
            HeadlineStory(
                headline: "TRUTH REMAINS THE FIRST CASUALTY",
                subheadline: "In a land of lies, even silence is suspect",
                body: "The feeds report another glorious triumph. Reality tells a different story. We continue to document what the regime wishes deleted. Pass this on. Wipe after reading.",
                category: .ideological
            ),
            HeadlineStory(
                headline: "CORRUPTION REACHES NEW DEPTHS",
                subheadline: "Those who enforce the law are themselves lawless",
                body: "Every official has their price. Every regulation its exception. The Party preaches sacrifice while its members enrich themselves. Current corruption assessment: endemic and worsening.",
                category: .domestic
            )
        ]
        return critiques.randomElement(using: &rng) ?? critiques[0]
    }

    // MARK: - Truth Stories

    private func generateTruthStories(for game: Game) -> [NewspaperStory] {
        var stories: [NewspaperStory] = []

        // Story about player's faction standing if relevant
        if let playerFactionId = game.playerFactionId,
           let faction = game.factions.first(where: { $0.factionId == playerFactionId }) {
            if faction.power < 30 {
                stories.append(NewspaperStory(
                    headline: "YOUR FACTION LOSES INFLUENCE",
                    brief: "The \(faction.name) finds itself increasingly marginalized. Power: \(faction.power)%",
                    importance: 4
                ))
            }
        }

        // Story about general mood
        let averageHealth = (game.stability + game.popularSupport + game.foodSupply) / 3
        if averageHealth < 50 {
            stories.append(NewspaperStory(
                headline: "PEOPLE'S MOOD DARKENS",
                brief: "Surveys we dare not publish show growing despair. Average well-being: \(averageHealth)%",
                importance: 3
            ))
        }

        // Story about treasury
        if game.treasury < 30 {
            stories.append(NewspaperStory(
                headline: "STATE COFFERS NEARLY EMPTY",
                brief: "Despite official optimism, reserves are depleted. Treasury status: \(game.treasury)%",
                importance: 4
            ))
        }

        // If no critical stories, add generic samizdat content
        if stories.isEmpty {
            stories.append(NewspaperStory(
                headline: "ANOTHER QUARTER OF SILENCE",
                brief: "The regime reveals nothing. We reveal what we can.",
                importance: 2
            ))
        }

        return stories
    }

    // MARK: - Real Character Fates

    private func generateRealFate(for game: Game) -> CharacterFateReport? {
        // Check for any "disappeared" or "reassigned" characters
        let suspiciousFates = game.characters.filter { character in
            !character.isAlive ||
            (character.disposition < 20 && character.isAlive)
        }

        guard let character = suspiciousFates.first else { return nil }

        if !character.isAlive {
            return CharacterFateReport(
                characterName: character.name,
                characterTitle: character.title,
                fateType: .disappeared,
                euphemism: "The truth behind the official story",
                fullReport: "\(character.name) did not simply 'retire for health reasons' as state media claims. Sources report they were taken from their home by State Security Commission agents. Their current whereabouts remain unknown. We remember them.",
                isRehabilitating: false
            )
        }

        return nil
    }

    // MARK: - Warning

    private func generateWarning(using rng: inout SeededRNG) -> String {
        let warnings = [
            "⚠️ DELETE AFTER READING. Possession of this file is a crime against the state.",
            "⚠️ FORWARD TO TRUSTED HANDS ONLY. State Security has a warden on every block.",
            "⚠️ READ. MEMORIZE. WIPE. Knowledge is dangerous. Share it off the apps.",
            "⚠️ THIS DOCUMENT DOES NOT EXIST. Neither do those who wrote it.",
            "⚠️ MIRROR AND DISTRIBUTE. Truth spreads one dark screen at a time."
        ]
        return warnings.randomElement(using: &rng) ?? warnings[0]
    }

    // MARK: - Date Formatting

    private func formatSamizdatDate(for turn: Int) -> String {
        // Underground feeds date themselves by quarter and Revolutionary year
        let quarters = ["I", "II", "III", "IV"]
        return "\(quarters[RevolutionaryCalendar.quarterFromTurn(turn) - 1]).\(RevolutionaryCalendar.yearFromTurn(turn))"
    }
}
