//
//  HistoricalSessionGenerator.swift
//  Nomenklatura
//
//  Generates the Republic's archive of pre-game sessions: the 21 Party
//  Congresses of Years 3–103, the People's Congresses and Standing Committee
//  meetings of the Great Stability, the three plenums that made the present
//  (Years 61, 99 and 103), and one digest per earlier era. About 52 rows.
//

import Foundation
import SwiftData

final class HistoricalSessionGenerator {
    static let shared = HistoricalSessionGenerator()

    private init() {}

    typealias Era = RevolutionaryCalendar.HistoricalEra

    /// Generate all historical sessions for a new game
    func generateAllHistoricalSessions(for game: Game, context: ModelContext) {
        var rng = game.rng
        defer { game.rng = rng }

        // Party Congresses every five years from Year 3: the 21st met in Year 103.
        generatePartyCongressHistory(for: game, context: context)

        // People's Congresses of the Great Stability (Years 95–103).
        generatePeoplesCongressHistory(for: game, context: context, using: &rng)

        // Standing Committee meetings since the Red Pass Spring (Years 99–103).
        generateCommitteeMeetingsHistory(for: game, context: context, using: &rng)

        // The plenums that made the present.
        generateCentralCommitteePlenums(for: game, context: context)

        // One digest per earlier era.
        generateEraDigests(for: game, context: context)
    }

    // MARK: - Party Congress Generation

    private func generatePartyCongressHistory(for game: Game, context: ModelContext) {
        for number in 1...RevolutionaryCalendar.congressesBeforeOpening {
            let year = 3 + 5 * (number - 1)
            let congress = generatePartyCongress(number: number, year: year)
            context.insert(congress)
            congress.game = game
            game.historicalSessions.append(congress)
        }
    }

    private func generatePartyCongress(number: Int, year: Int) -> HistoricalSession {
        let era = RevolutionaryCalendar.era(for: year)
        let session = HistoricalSession(
            sessionType: .partyCongress,
            sessionNumber: number,
            revolutionaryYear: year,
            title: "\(RevolutionaryCalendar.ordinal(number)) Party Congress",
            summary: generatePartyCongressSummary(number: number, year: year, era: era)
        )

        session.keyDecisions = generatePartyCongressDecisions(number: number, year: year, era: era)
        session.memberChanges = generateMemberChanges(era: era, sessionType: .partyCongress)
        session.atmosphere = determineAtmosphere(era: era, sessionType: .partyCongress)
        session.accessLevel = determineAccessLevel(era: era, sessionType: .partyCongress)

        if session.accessLevel > 0 {
            session.secretSummary = generateSecretSummary(era: era, sessionType: .partyCongress)
            session.secretDecisions = generateSecretDecisions(era: era)
        }

        return session
    }

    private func generatePartyCongressSummary(number: Int, year: Int, era: Era) -> String {
        switch (number, era) {
        case (1, _):
            return "The 1st Congress met in the Assembly Hall of Aurovel a year after the Regency fell. Delegates still carried the Siege of Torvesk in their faces. Chairman Lorin Kest's report, \"The Republic We Must Build\", nationalized the banks and the mills and founded the Party Daily."
        case (2, _):
            return "Kest did not live to open the 2nd Congress; the Chairman had died at the desk the year before, and Aurovel already bore Kest's name. The delegates ratified the second Five-Year Plan and stood for a minute for the Chairman. Nobody said aloud what the minute was for."
        case (_, .founding):
            return "The Congress reported the first Plan fulfilled and the second begun. Taddek Morrith's organ delivered its first report on \"hostile remnants\". The habit of the file was formed in these sessions."
        case (_, .greatBreak):
            return "The Congress endorsed the collectivization of the Dalmar Interior and the residence registry that bound families to the new collectives. Grain figures were read into the record. The Hungry Years were not mentioned by that name, or by any."
        case (_, .purgeYears):
            return "The Congress met with seats empty. Those who remained competed to denounce wreckers and double-dealers in ever more extravagant terms. Morrith, who had filled the Ulmark camps, was now absent too; the record calls Morrith a hostile element."
        case (_, .frontierWar):
            return "The Congress honored the dead of the Frontier War and the memory of Commissar Hollen Brekund. The Removal of the Varesh was recorded as a resettlement. The Year 40 settlement promised the March autonomy, and the delegates applauded."
        case (_, .highPlan):
            return "A mature Congress of a mature command economy. The Teshar Cascade was declared the Plan's monument; the League of Labour States sent fraternal delegations. The regional reports were fuller than the harvests."
        case (_, .opening):
            return "In the wake of the Kestrane Plenum, the Congress adopted market reform under Party control. The Selveth zone was praised as an experiment; the Reform Circle was born in the corridors. The Old Guard voted with the majority and said nothing."
        case (_, .survival):
            return "The League had collapsed and the Northern Union broken up. The Congress heard the lesson drawn from it: regimes fall when the top splits. It marketized faster, founded the Fraternal Compact, and closed ranks."
        case (19, _):
            return "The 19th Congress elected Teodar Brennane General Secretary. The new leader's report promised a Republic that could see itself: real-name accounts, digital payments, a firewall worthy of the name. The delegates did not yet call it the Grid."
        case (_, .digitalTurn):
            return "The Congress of the Digital Turn. Platforms were growing in Selveth, the Real-Name Law was in force, and the fabs in the Torvesk Belt were the Plan's new pride. The Concord's components were taken for granted."
        case (21, _):
            return "The 21st Congress met in the shadow of the Red Pass Spring and in the glow of the Grid. Brennane's report declared the Three Lines fulfilled and the Attention List complete. Five months later Brennane had the stroke."
        case (_, .greatStability):
            return "The Congress endorsed Brennane's Three Lines and the paid grid wardens. Every incident, it ruled, was a veto item for the cadre who let it happen. The delegates voted to know the key persons."
        default:
            return "The \(RevolutionaryCalendar.ordinal(number)) Party Congress convened in Kestrane and approved the Central Committee's report in full."
        }
    }

    private func generatePartyCongressDecisions(number: Int, year: Int, era: Era) -> [String] {
        switch era {
        case .revolution, .founding:
            return [
                "Nationalization of the banks and the mills approved",
                "Land redistribution to the countryside endorsed",
                "The security organ under Taddek Morrith authorized",
                "The Party Daily founded as the Central Committee's organ"
            ]
        case .greatBreak:
            return [
                "Collectivization of the Dalmar Interior accelerated",
                "Residence registration binds households to their collective",
                "Grain procurement quotas raised by a quarter",
                "Labor discipline measures strengthened"
            ]
        case .purgeYears:
            return [
                "Intensification of struggle against double-dealers approved",
                "Extraordinary powers granted to the security organ",
                "Mass expulsion of \"unreliable elements\" from the Party",
                "Show trials of the anti-Party bloc endorsed"
            ]
        case .frontierWar:
            return [
                "Military budget increased by two fifths",
                "Border fortifications in the March authorized",
                "The Removal recorded as voluntary resettlement",
                "The Year 40 autonomy settlement ratified"
            ]
        case .highPlan:
            return [
                "The Teshar Cascade adopted as the Plan's flagship",
                "Membership of the League of Labour States confirmed",
                "Socialist competition campaigns expanded",
                "Regional reporting standards \"simplified\""
            ]
        case .opening:
            return [
                "Market reform under Party control adopted",
                "The Selveth Special Economic Zone chartered",
                "Private contracting on collective land permitted",
                "Foreign investment in the zone welcomed under supervision"
            ]
        case .survival:
            return [
                "The Fraternal Compact founded with the Republic's allies",
                "Marketization accelerated across all sectors",
                "Unity of the leadership declared the first principle",
                "Study of the League's collapse made compulsory for cadres"
            ]
        case .digitalTurn:
            return [
                "The Real-Name Law adopted for all accounts and devices",
                "Digital payments made the standard of state commerce",
                "The national firewall authorized",
                "Chip fabrication in the Torvesk Belt made a Plan priority"
            ]
        case .greatStability:
            return number == 21 ? [
                "The Three Lines declared fulfilled",
                "The Attention List adopted as a permanent instrument",
                "The Frontier Tranquility Program extended",
                "Grid wardens funded in every priority zone"
            ] : [
                "The Three Lines adopted: no organized force outside the Party",
                "Every incident a veto item for the responsible cadre",
                "Paid grid wardens authorized in priority zones",
                "The key persons to be known"
            ]
        case .succession:
            return ["The Central Committee's report approved"]
        }
    }

    // MARK: - People's Congress Generation

    private func generatePeoplesCongressHistory(for game: Game, context: ModelContext, using rng: inout SeededRNG) {
        // The People's Congress has met every year since Year 3; the archive
        // keeps the nine sessions of the Great Stability (Years 95–103).
        for year in 95...103 {
            let session = generatePeoplesCongress(number: year - 2, year: year, using: &rng)
            context.insert(session)
            session.game = game
            game.historicalSessions.append(session)
        }
    }

    private func generatePeoplesCongress(number: Int, year: Int, using rng: inout SeededRNG) -> HistoricalSession {
        let era = RevolutionaryCalendar.era(for: year)
        let session = HistoricalSession(
            sessionType: .peoplesCongress,
            sessionNumber: number,
            revolutionaryYear: year,
            title: "\(RevolutionaryCalendar.ordinal(number)) People's Congress",
            summary: generatePeoplesCongressSummary(year: year, era: era, using: &rng)
        )

        session.keyDecisions = generatePeoplesCongressDecisions(year: year)
        session.atmosphere = "performative"  // Always a rubber stamp
        session.accessLevel = 0  // Public record

        return session
    }

    private func generatePeoplesCongressSummary(year: Int, era: Era, using rng: inout SeededRNG) -> String {
        if year == 99 {
            return "The delegates met two months after the square was cleared. The Government Work Report did not mention it. A motion of thanks to the Capital Garrison passed by acclamation; the vote was broadcast with the sound of the applause raised."
        }
        let summaries: [String] = [
            "The delegates unanimously approved all measures placed before them. The session's approval ratings, measured by the Sentiment Engine, exceeded the previous year's.",
            "Representatives from all regions gathered to endorse the Party's wise leadership. Not a single dissenting vote was recorded; the voting pads record every hand.",
            "The People's Congress convened in the Assembly Hall. After brief but enthusiastic deliberations, all government reports were approved and the livestream closed.",
            "Delegates reported on achievements in their constituencies. The proposed legislation passed with perfect unanimity, and the figures were released to the feeds that evening."
        ]
        return summaries.randomElement(using: &rng)!
    }

    private func generatePeoplesCongressDecisions(year: Int) -> [String] {
        return [
            "Government Work Report unanimously approved",
            "National budget endorsed without amendment",
            "Supreme Court and Procuracy reports accepted",
            "All proposed legislation passed unanimously"
        ]
    }

    // MARK: - Standing Committee Meetings

    private func generateCommitteeMeetingsHistory(for game: Game, context: ModelContext, using rng: inout SeededRNG) {
        // Two meetings a year since the Red Pass Spring (Years 99–103).
        var meetingNumber = 1
        for year in 99...103 {
            for _ in 1...2 {
                let session = generateCommitteeMeeting(number: meetingNumber, year: year, using: &rng)
                context.insert(session)
                session.game = game
                game.historicalSessions.append(session)
                meetingNumber += 1
            }
        }
    }

    private func generateCommitteeMeeting(number: Int, year: Int, using rng: inout SeededRNG) -> HistoricalSession {
        let era = RevolutionaryCalendar.era(for: year)
        let session = HistoricalSession(
            sessionType: .standingCommittee,
            sessionNumber: number,
            revolutionaryYear: year,
            title: "Standing Committee Meeting \(number)",
            summary: generateCommitteeMeetingSummary(year: year, using: &rng)
        )

        session.keyDecisions = generateCommitteeMeetingDecisions(year: year)
        session.atmosphere = determineAtmosphere(era: era, sessionType: .standingCommittee)
        session.accessLevel = 7  // Secret: the Year 99 files
        session.secretSummary = generateSecretSummary(era: era, sessionType: .standingCommittee)
        session.secretDecisions = generateSecretDecisions(era: era)

        return session
    }

    private func generateCommitteeMeetingSummary(year: Int, using rng: inout SeededRNG) -> String {
        let summaries: [String]
        switch year {
        case 99:
            summaries = [
                "The Committee heard the Capital Garrison's report on the square and the Data Administration's first count of the participants. Names were discussed.",
                "The Committee reviewed the leaked warden list and the depositor settlement. Sixty percent was agreed; five Belt officials were named."
            ]
        case 100, 101:
            summaries = [
                "The Committee reviewed the visits. The Data Administration reported the travel and payment records joined; Public Security reported the count still rising.",
                "Stability Maintenance estimates dominated the agenda. The Chair of the State Security Commission asked for the Attention List to be made permanent."
            ]
        default:
            summaries = [
                "The Committee debated the Kestrane Joint Center and who would hold its keys. Caution prevailed; the data stayed where it was.",
                "Personnel matters and the March's further stages were reviewed. The General Secretary deferred the memos. The physician was present."
            ]
        }
        return summaries.randomElement(using: &rng)!
    }

    private func generateCommitteeMeetingDecisions(year: Int) -> [String] {
        switch year {
        case 99:
            return [
                "The square's participants to be identified by travel and payment records",
                "Depositors to receive sixty percent",
                "Five Belt officials referred to the Discipline Commission"
            ]
        case 100, 101:
            return [
                "The visits to continue until the list is exhausted",
                "The Attention List made a standing instrument",
                "Stability Maintenance budgeted as a treasury line"
            ]
        default:
            return [
                "The Kestrane Joint Center's data-sharing order deferred",
                "The March escalation memos held for signature",
                "The General Secretary's schedule reduced on medical advice"
            ]
        }
    }

    // MARK: - Central Committee Plenums

    private func generateCentralCommitteePlenums(for game: Game, context: ModelContext) {
        let significantPlenums: [(year: Int, title: String, summary: String)] = [
            (61, "The Kestrane Plenum",
             "The Central Committee adopted market reform under Party control. The Selveth Special Economic Zone was chartered the following year. The Old Guard called it a retreat and voted for it."),
            (99, "Plenum on the Events in Kestrane",
             "Meeting after the square was cleared, the Committee endorsed the Garrison's conduct and the identification of every participant by their records. The depositors' claim was settled at sixty percent. The word \"massacre\" appears nowhere; there was none."),
            (103, "The Succession Plenum",
             "After the General Secretary's stroke, the Committee accepted the retirement for reasons of health and elected a compromise candidate in Brennane's place. Brennane was made Chair of the Central Advisory Council. The vote was unanimous, and nobody in the hall believed it.")
        ]

        for (year, title, summary) in significantPlenums {
            let session = HistoricalSession(
                sessionType: .centralCommittee,
                sessionNumber: year,
                revolutionaryYear: year,
                title: title,
                summary: summary
            )
            session.accessLevel = 5
            session.atmosphere = "tense"

            context.insert(session)
            session.game = game
            game.historicalSessions.append(session)
        }
    }

    // MARK: - Era Digests

    /// One archive digest per era before the Great Stability, so the earliest
    /// decades keep a presence in the archives beyond their Congresses.
    private func generateEraDigests(for game: Game, context: ModelContext) {
        let eras: [Era] = [.revolution, .founding, .greatBreak, .purgeYears, .frontierWar,
                           .highPlan, .opening, .survival, .digitalTurn]
        for era in eras {
            let year = era.yearRange.lowerBound
            let session = HistoricalSession(
                sessionType: .emergencySession,
                sessionNumber: year,
                revolutionaryYear: year,
                title: "Archive Digest: \(era.displayName)",
                summary: era.description
            )
            session.keyDecisions = era.themes
            session.atmosphere = determineAtmosphere(era: era, sessionType: .emergencySession)
            session.accessLevel = determineAccessLevel(era: era, sessionType: .emergencySession)
            if session.accessLevel > 0 {
                session.secretSummary = generateSecretSummary(era: era, sessionType: .emergencySession)
                session.secretDecisions = generateSecretDecisions(era: era)
            }

            context.insert(session)
            session.game = game
            game.historicalSessions.append(session)
        }
    }

    // MARK: - Helper Methods

    private func determineAtmosphere(era: Era, sessionType: HistoricalSessionType) -> String {
        switch era {
        case .revolution, .survival:
            return "tense"
        case .purgeYears:
            return "confrontational"
        case .frontierWar:
            return sessionType == .partyCongress ? "harmonious" : "tense"
        case .greatStability, .succession:
            return "tense"
        default:
            return sessionType == .peoplesCongress ? "performative" : "harmonious"
        }
    }

    private func determineAccessLevel(era: Era, sessionType: HistoricalSessionType) -> Int {
        if sessionType == .peoplesCongress { return 0 }

        switch era {
        case .purgeYears, .greatStability:
            return 7  // Secret
        case .revolution, .greatBreak, .frontierWar, .succession:
            return 5  // Restricted
        default:
            return sessionType == .standingCommittee ? 5 : 0
        }
    }

    private func generateSecretSummary(era: Era, sessionType: HistoricalSessionType) -> String {
        switch era {
        case .greatBreak:
            return "The true toll of the Hungry Years was tabled and sealed. The Dalmar Ledger is the only copy."
        case .purgeYears:
            return "Behind closed doors, the committee reviewed the lists. Several members present would themselves be arrested within months."
        case .frontierWar:
            return "The Removal's numbers were read once and not minuted. The Year 40 autonomy was agreed with the proviso that it would not be funded."
        case .greatStability:
            return "The Year 99 files: who was visited, who is still held, and which warden leaked the list. The archive holds the full record."
        case .succession:
            return "The plenum's count was not unanimous. The record was corrected before it was published."
        default:
            return "Classified matters were discussed. Records remain sealed."
        }
    }

    private func generateSecretDecisions(era: Era) -> [String] {
        switch era {
        case .greatBreak:
            return [
                "Famine figures sealed under the Chairman's seal",
                "Registration to be enforced at the collective boundary",
                "Reports of flight to be classed as sabotage"
            ]
        case .purgeYears:
            return [
                "Arrest quotas for regions approved",
                "Additional investigation targets identified",
                "Family liability for the condemned confirmed"
            ]
        case .frontierWar:
            return [
                "The Removal authorized by oral order, no written decree",
                "The ancestral valleys left on the Korvath side by the armistice line",
                "The Border Guard's losses understated in the published account"
            ]
        case .greatStability:
            return [
                "Participants of Year 99 to be visited, not charged, wherever possible",
                "Three hundred cases referred for custody",
                "The leaked list's origin established and the warden retired"
            ]
        default:
            return ["Routine proceedings; no notable resolutions"]
        }
    }

    private func generateMemberChanges(era: Era, sessionType: HistoricalSessionType) -> [String] {
        switch era {
        case .purgeYears:
            return [
                "Multiple seats vacated after \"exposure of double-dealers\"",
                "New members elected from the security organ",
                "Several delegates arrested during the session"
            ]
        case .survival:
            return [
                "The leadership re-elected without change, as a demonstration",
                "League liaison posts abolished",
                "A new generation promoted from Selveth and the ministries"
            ]
        case .greatStability:
            return [
                "The Youth League's technocrats promoted to the Secretariat",
                "The Capital Garrison's commander elevated after Year 99",
                "Old Guard members retired \"for reasons of health\""
            ]
        default:
            return [
                "Routine changes to committee composition",
                "Retirements and new elections as normal"
            ]
        }
    }
}
