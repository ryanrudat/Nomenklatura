import Foundation

/// Game-owned presentation state for the Hall of the People. The Hall consumes
/// this snapshot independently of the simulation's vote and turn processing.
struct HallSessionPresentation: Codable, Equatable {
    enum Phase: String, Codable {
        case idle
        case called
        case inSession = "in_session"
        case concluded
    }

    let id: String
    let title: String
    let phase: Phase
    let turn: Int

    private static let rehearsalKey = "hall_rehearsal_session_v1"
    private static let resolvedGambitKey = "hall_resolved_gambit_v1"

    nonisolated static var rehearsalEnabled: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-hall-rehearsal")
        #else
        false
        #endif
    }

    static func snapshot(for game: Game, rehearsing: Bool = rehearsalEnabled) -> HallSessionPresentation {
        let turn = game.turnNumber
        let idle = HallSessionPresentation(id: "hall.idle", title: "Hall of the People", phase: .idle, turn: turn)
        if rehearsing {
            return stored(rehearsalKey, in: game) ?? idle
        }

        let board = NomenklaturaService.shared.board(in: game)
        if game.currentStatus == .active, let gambit = board?.scheduledPlenum, gambit.leaked {
            return extraordinary(gambit, phase: .called, turn: gambit.convenesTurn)
        }

        let heldNights = PartyCalendarService.heldNights(game: game)
        if game.currentStatus == .active,
           !heldNights.contains(turn),
           let calendar = PartyCalendar.sessions(at: turn).first {
            return scheduled(calendar, phase: .called)
        }

        if let result = board?.lastPlenum, (turn - 1...turn).contains(result.turn) {
            if let finished = stored(resolvedGambitKey, in: game), finished.turn == result.turn {
                return finished
            }
            return HallSessionPresentation(id: "plenum.result:\(result.turn):\(result.title)",
                                           title: result.title, phase: .concluded, turn: result.turn)
        }

        for night in [turn, turn - 1] where heldNights.contains(night) {
            if let calendar = PartyCalendar.sessions(at: night).last {
                return scheduled(calendar, phase: .concluded)
            }
        }
        return idle
    }

    /// The pending gambit is cleared before the game resolves the vote. Preserve
    /// its original identity after resolution so a preview can recognize it.
    static func recordResolvedGambit(_ gambit: PlenumGambit, in game: Game) {
        persist(extraordinary(gambit, phase: .concluded, turn: game.turnNumber), key: resolvedGambitKey, in: game)
    }

    /// The rehearsal uses the campaign's real personnel, with no political effects.
    /// Its phase survives relaunching a Debug build with the rehearsal flag.
    @discardableResult
    static func setRehearsalPhase(_ next: Phase, in game: Game) -> Bool {
        #if DEBUG
        guard game.currentStatus == .active, game.playerCharacterTemplateId != nil else { return false }
        let current = snapshot(for: game, rehearsing: true)
        switch (current.phase, next) {
        case (.idle, .called), (.concluded, .called):
            return persist(HallSessionPresentation(id: "hall.rehearsal:\(UUID().uuidString)",
                title: "Extraordinary Plenum", phase: .called, turn: game.turnNumber), key: rehearsalKey, in: game)
        case (.called, .inSession), (.inSession, .concluded):
            return persist(HallSessionPresentation(id: current.id, title: current.title, phase: next,
                turn: current.turn), key: rehearsalKey, in: game)
        default:
            return false
        }
        #else
        return false
        #endif
    }

    private static func extraordinary(_ gambit: PlenumGambit, phase: Phase, turn: Int) -> HallSessionPresentation {
        HallSessionPresentation(id: "plenum.extraordinary:\(gambit.calledTurn):\(gambit.organizerIds.first ?? "unknown")",
                                title: "Extraordinary Plenum", phase: phase, turn: turn)
    }

    private static func scheduled(_ session: PartyCalendar.Session, phase: Phase) -> HallSessionPresentation {
        HallSessionPresentation(id: session.id, title: session.title, phase: phase, turn: session.turn)
    }

    private static func stored(_ key: String, in game: Game) -> HallSessionPresentation? {
        guard let json = game.variables[key] else { return nil }
        return try? JSONDecoder().decode(HallSessionPresentation.self, from: Data(json.utf8))
    }

    @discardableResult
    private static func persist(_ session: HallSessionPresentation, key: String, in game: Game) -> Bool {
        guard let data = try? JSONEncoder().encode(session) else { return false }
        game.variables[key] = String(decoding: data, as: UTF8.self)
        return true
    }
}
