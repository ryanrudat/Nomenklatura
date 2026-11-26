//
//  PartyCalendarService.swift
//  Nomenklatura
//
//  The night holds what PartyCalendar lists for it, in order, from
//  GameEngine's processCommitteeRoster step, in both loops:
//  - a plenum goes into the archive;
//  - the Congress re-elects every delegation behind its holder, then the
//    new Central Committee's 1st plenum elects the Standing Committee;
//  - the People's Congress sits its whole ceremonial session in its night:
//    it convenes, broadcasts and closes.
//  None of it reads randomness. The Morning reports the night's sessions,
//  and names a plenum or Congress the day it meets.
//

import Foundation
import SwiftData

@MainActor
enum PartyCalendarService {

    // MARK: - The night

    /// Hold the sessions PartyCalendar lists for this turn's night. Holding a
    /// night twice adds nothing.
    static func holdTonightsSessions(game: Game) {
        let turn = game.turnNumber
        guard !heldNights(game: game).contains(turn) else { return }
        for session in PartyCalendar.sessions(at: turn) {
            switch session.kind {
            case .plenum:
                // The new Committee is elected only for a reign that goes on.
                if session.number == 1, game.currentStatus == .active, !game.hasStagedRemoval {
                    electStandingCommittee(at: session, game: game)
                }
                record(session, game: game)
            case .partyCongress:
                // The Congress re-elects every delegation behind its holder;
                // that Central Committee's 1st plenum, next, elects the Committee.
                NomenklaturaService.shared.applyCongressRealignment(game: game)
                record(session, game: game)
                // At the Congress that ends a second term, the General
                // Secretary's choice: step down, hand over, or a third term.
                TermLimitService.resolveAtCongress(game: game)
            case .peoplesCongress:
                holdPeoplesCongress(session, game: game)
            }
        }
        markHeld(turn, game: game)
    }

    private static func electStandingCommittee(at plenum: PartyCalendar.Session, game: Game) {
        guard game.standingCommittee != nil else { return }
        let result = StandingCommitteeService.shared.runPartyCongressElection(game: game)
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .standingCommitteeMeeting,
            summary: result.narrative
        )
        event.importance = 8
        event.game = game
        game.events.append(event)

        JournalService.shared.addEntry(
            to: game,
            category: .committeeActivity,
            title: "\(plenum.title): Standing Committee Elected",
            content: result.narrative,
            importance: 8,
            showToast: true
        )
    }

    /// The People's Congress sits its whole session tonight: it is ceremonial
    /// and takes no vote (`CongressSession.generateCeremonialBroadcast`).
    private static func holdPeoplesCongress(_ session: PartyCalendar.Session, game: Game) {
        guard !game.congressSessions.contains(where: { $0.turnConvened == session.turn }) else { return }
        let congress = game.conveneCongressSession(type: .annual)
        congress.game = game
        game.congressSessions.append(congress)
        congress.status = CongressStatus.deliberating.rawValue
        congress.generateCeremonialBroadcast(game: game)
        congress.conclude(turn: session.turn)
    }

    /// Plenums and Congresses held in play go into the archive beside the
    /// ones before the opening.
    private static func record(_ session: PartyCalendar.Session, game: Game) {
        let type: HistoricalSessionType = session.kind == .partyCongress ? .partyCongress : .centralCommittee
        let year = RevolutionaryCalendar.yearFromTurn(session.turn)
        guard !game.historicalSessions.contains(where: { $0.title == session.title && $0.revolutionaryYear == year }) else { return }
        let entry = HistoricalSession(
            sessionType: type,
            sessionNumber: session.number,
            revolutionaryYear: year,
            title: session.title,
            summary: "Met in the \(session.dateText). \(session.purpose)"
        )
        entry.atmosphere = "formal"
        entry.accessLevel = 0
        game.modelContext?.insert(entry)
        entry.game = game
        game.historicalSessions.append(entry)
    }

    // MARK: - Held nights

    private static let heldKey = "party_calendar_held_nights"

    /// Nights whose sessions were held (the last few), so a night held twice adds nothing.
    static func heldNights(game: Game) -> [Int] {
        (game.variables[heldKey] ?? "").split(separator: ",").compactMap { Int($0) }
    }

    private static func markHeld(_ turn: Int, game: Game) {
        let nights = (heldNights(game: game) + [turn]).suffix(8)
        game.variables[heldKey] = nights.map(String.init).joined(separator: ",")
    }

    // MARK: - The Morning

    /// Cards for the Morning after `night`: what met that night, and what
    /// meets tonight. A Congress is named the quarter before, too.
    static func morningCards(game: Game, night: Int) -> [MorningCard] {
        var cards: [MorningCard] = []
        let held = PartyCalendar.sessions(at: night)
        if let congress = held.first(where: { $0.kind == .partyCongress }) {
            let elected = held.first { $0.kind == .plenum && $0.number == 1 }
            cards.append(MorningCard(
                id: "calendar:held:\(congress.id)",
                faceId: nil,
                faceLabel: "The Party Congress",
                headline: "The \(congress.title) met and elected the \(RevolutionaryCalendar.ordinal(congress.number)) Central Committee.",
                because: elected == nil ? nil : "Its 1st Plenum elected the Standing Committee.",
                changes: [:],
                importance: 8,
                turn: night
            ))
        }
        for plenum in held where plenum.kind == .plenum && !(held.contains { $0.kind == .partyCongress } && plenum.number == 1) {
            cards.append(MorningCard(
                id: "calendar:held:\(plenum.id)",
                faceId: nil,
                faceLabel: "The Central Committee",
                headline: "The \(plenum.title) met.",
                because: plenum.purpose,
                changes: [:],
                importance: 5,
                turn: night
            ))
        }
        if let peoples = held.first(where: { $0.kind == .peoplesCongress }) {
            cards.append(MorningCard(
                id: "calendar:held:\(peoples.id)",
                faceId: nil,
                faceLabel: "The People's Congress",
                headline: "The People's Congress sat its \(RevolutionaryCalendar.ordinal(peoples.number)) session and rose.",
                because: peoples.purpose,
                changes: [:],
                importance: 4,
                turn: night
            ))
        }

        let tonight = PartyCalendar.sessions(at: game.turnNumber)
        if let congress = tonight.first(where: { $0.kind == .partyCongress }) {
            cards.append(comingCard(congress, when: "Tonight", importance: 8, game: game))
        } else if let plenum = tonight.first(where: { $0.kind == .plenum }) {
            cards.append(comingCard(plenum, when: "Tonight", importance: 5, game: game))
        }
        let next = game.turnNumber + 1
        if PartyCalendar.isCongressTurn(next),
           let congress = PartyCalendar.sessions(at: next).first(where: { $0.kind == .partyCongress }) {
            var card = comingCard(congress, when: "Next quarter", importance: 6, game: game)
            if TermLimitService.limitFalls(game: game, atCongress: next) {
                card.because = "It ends your second term. The convention says you step down; the Congress can set it aside."
                card.importance = 8
            }
            cards.append(card)
        }
        return cards
    }

    private static func comingCard(_ session: PartyCalendar.Session, when: String, importance: Int, game: Game) -> MorningCard {
        MorningCard(
            id: "calendar:coming:\(session.id):t\(game.turnNumber)",
            faceId: nil,
            faceLabel: session.kind == .partyCongress ? "The Party Congress" : "The Central Committee",
            headline: "\(when): the \(session.title) meets.",
            because: session.purpose,
            changes: [:],
            importance: importance,
            turn: game.turnNumber
        )
    }
}
