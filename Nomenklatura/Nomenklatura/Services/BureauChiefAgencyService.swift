//
//  BureauChiefAgencyService.swift
//  Nomenklatura
//
//  Audit-tuning: Bureau chiefs notice when they're ignored — and act.
//
//  Pipeline integration:
//    - Called once per turn from GameEngine.endTurnUpdates(), AFTER directive
//      processing has completed (so we can see which bureaus the player issued
//      orders to this turn) but BEFORE economic processing (chiefs act before
//      the books close).
//
//  Mechanic:
//    - Each turn, for every bureau: if no directive was issued to it, increment
//      bureauNeglectTurns[bureau]. Otherwise reset to 0.
//    - When a bureau hits 3 consecutive neglected turns, the chief acts on their
//      own initiative — applying a bureau-flavored stat hit and (usually) firing
//      a GameEvent that surfaces in the briefing/journal.
//    - After firing, the counter is reset to 0 — this is one-shot per cycle, so
//      the chief doesn't act every turn after the threshold; they act, the
//      player gets a wake-up call, and the cycle restarts.
//
//  Detection of "issued this turn" (design §10.1):
//    - Every priced act of a bureau — a signed directive, an Economic AP
//      action, or a Grid order whose operator post sits on the bureau's track —
//      writes game.variables["bureau_last_directed"][track] through
//      Game.recordBureauUse. The check reads that, for every track alike, so
//      an instant directive counts as attention the same as a campaign.
//

import Foundation

@MainActor
final class BureauChiefAgencyService {
    static let shared = BureauChiefAgencyService()

    private init() {}

    // MARK: - Public API

    /// Tick the neglect counter for every bureau, then fire chief consequences
    /// for any bureau that has been ignored for 3+ consecutive turns. Called
    /// once per turn from `GameEngine.endTurnUpdates`.
    func processNeglect(for game: Game) {
        // The new loop has no orders phase yet: every bureau would read as
        // neglected every turn and its chief would act on an order the
        // player had no way to give (a hidden drain on the treasury and the
        // loyalties). Off until the bureaus fold into the Today screen's
        // moves (CORE_LOOP_REDESIGN.md, step 2), as the new loop files the
        // documents it never shows instead of punishing their neglect.
        guard !game.isTodayLoop else { return }
        // Snapshot the full counter map once, mutate locally, then assign back.
        // The underlying property is encoded JSON behind a computed accessor,
        // so doing this in one read/write avoids redundant encode round-trips.
        var counters = game.bureauNeglectTurns

        for bureau in trackedBureaus {
            let key = bureau.rawValue
            if didIssueDirective(to: bureau, game: game) {
                counters[key] = 0
                continue
            }

            let updated = (counters[key] ?? 0) + 1
            counters[key] = updated

            if updated >= neglectThreshold {
                applyChiefConsequence(for: bureau, game: game)
                // One-shot per cycle: chief acted; restart the clock so we
                // don't fire every subsequent turn until next directive lands.
                counters[key] = 0
            }
        }

        game.bureauNeglectTurns = counters
    }

    // MARK: - Configuration

    /// Number of consecutive neglected turns before the chief acts on their own.
    private let neglectThreshold = BalanceConfig.bureauNeglectThreshold

    /// The six bureaus that have chiefs reporting up to the General Secretary.
    /// `.shared` and `.regional` are skipped — they're not bureau slots.
    private let trackedBureaus: [ExpandedCareerTrack] = [
        .securityServices,
        .militaryPolitical,
        .partyApparatus,
        .economicPlanning,
        .stateMinistry,
        .foreignAffairs
    ]

    // MARK: - Detection: "Was this bureau directed this turn?"

    /// Whether any priced act of the bureau landed this turn: the
    /// `bureau_last_directed` record a signed directive (or an Economic AP
    /// action, or a track-operated Grid order) writes. Multi-turn operations
    /// are no longer counted on their own, so an instant directive counts and
    /// an operation started last turn does not.
    private func didIssueDirective(to bureau: ExpandedCareerTrack, game: Game) -> Bool {
        switch bureau {
        case .shared, .regional:
            return false
        default:
            return game.lastBureauUseTurn(bureau) == game.turnNumber
        }
    }

    // MARK: - Consequences

    private func applyChiefConsequence(for bureau: ExpandedCareerTrack, game: Game) {
        let turn = game.turnNumber

        switch bureau {
        case .securityServices:
            // The Chair of State Security acts alone: an apparatus nobody
            // directs becomes his. The neglect lands as leverage on his post
            // (§3.5 through the surveillance seam), not as a hidden suspicion
            // counter. The player isn't briefed — a flag marks the event for
            // later narrative payoff.
            let flag = "sec_chief_acted_alone_\(turn)"
            if !game.flags.contains(flag) {
                game.flags.append(flag)
            }
            ControlHooks.addLeverageMod(
                postId: "state_protection",
                amount: BalanceConfig.bureauNeglectSecurityLeverageMod,
                game: game
            )
            // No GameEvent — this consequence is deliberately invisible.

        case .militaryPolitical:
            game.applyStat("militaryLoyalty", change: BalanceConfig.militaryNeglectLoyaltyPenalty)
            recordChiefEvent(
                in: game,
                summary: "General Staff growing restless without direction"
            )

        case .partyApparatus:
            game.applyStat("eliteLoyalty", change: BalanceConfig.partyNeglectEliteLoyaltyPenalty)
            recordChiefEvent(
                in: game,
                summary: "Party Secretariat operating without your guidance"
            )

        case .economicPlanning:
            game.applyStat("treasury", change: BalanceConfig.economicNeglectTreasuryPenalty)
            recordChiefEvent(
                in: game,
                summary: "Planning Commission improvising allocations"
            )

        case .stateMinistry:
            game.applyStat("stability", change: BalanceConfig.stateMinistryNeglectStabilityPenalty)
            recordChiefEvent(
                in: game,
                summary: "Council of Ministers ruling by inertia"
            )

        case .foreignAffairs:
            game.applyStat("internationalStanding", change: BalanceConfig.foreignNeglectStandingPenalty)
            recordChiefEvent(
                in: game,
                summary: "Foreign Ministry making its own decisions"
            )

        case .shared, .regional:
            return
        }
    }

    /// Append a GameEvent describing a chief acting on neglect. Importance is
    /// elevated to 7 so it bubbles up in journal/AI context, but not so high
    /// that it dominates the briefing.
    private func recordChiefEvent(in game: Game, summary: String) {
        let event = GameEvent(
            turnNumber: game.turnNumber,
            eventType: .narrative,
            summary: summary
        )
        event.importance = 7
        event.narrativeWeight = 6
        game.events.append(event)
    }
}
