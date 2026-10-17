//
//  SocietyService+Cascade.swift
//  Nomenklatura
//
//  P1 lane: Cascade (design §2.7). Owns the one cascade round a turn over
//  the 49 cells (thresholds, the surprise factor, local and spilled
//  participation, sparks), the stages and their stability drains, the
//  tipping point X* and `cascadeRisk` (true and estimated), `cascadeOutlook`,
//  the Year 99 anniversary (threshold shifts, pent releases, the protest
//  roll), the uprising clock and Founders' Square: staging the card,
//  `applySquareResponse` for Force / Concede / Hold, dismissal defaults and
//  the `end_kind` losses. The Square's Force roll draws game.rng outside the
//  step and threads it itself.
//
//  The Square's responses arrive through `EventResponseRoute.society` and
//  `ControlRouteHandlers.register(.society, …)`; register from the game
//  creation and load paths, not from a lazy `shared` init (see
//  DynamicEventResponseService).
//
//  Every function is a stub until the lane lands: participation stays 0,
//  the stage stays quiet, the stored risk and tipping point stand.
//

import Foundation

extension SocietyService {

    /// One round: for each cell, X from local and spilled participation plus
    /// this turn's sparks, P = D·(F(X;θ) − F(0;θ)) with the persistence
    /// floor; then `gapBelief` moves a quarter toward the true gap.
    func runCascadeRound(_ state: inout SocietyState, incidents: [SocietyIncident], inputs: SocietyInputs, game: Game) {
    }

    /// Set `stage` from national participation (or the capital's), count
    /// `uprisingTurns`, recompute the tipping point, the true and estimated
    /// risk and the outlook, stage or re-queue Founders' Square, and write
    /// `end_kind` = "square_streets" on the third uprising turn.
    func updateStageAndSquare(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
    }

    /// X*: the smallest X (0.25 steps, up to 60) with G(X) ≥ X, computed with
    /// the national shares and with the capital's mix; the lower of the two.
    func tippingPoint(_ state: SocietyState, inputs: SocietyInputs, game: Game) -> Double {
        state.tippingPoint
    }

    /// clamp(100·(1 − X*/20), 0, 100).
    func cascadeRisk(_ state: SocietyState, inputs: SocietyInputs, game: Game) -> Double {
        state.cascadeRisk
    }

    /// The stage for a national participation share, in % (§2.7's bands;
    /// the capital's 15% route is `updateStageAndSquare`'s).
    func stage(for participation: Double) -> CascadeStage {
        switch participation {
        case ..<0.5: return .quiet
        case ..<2: return .stirring
        case ..<5: return .spreading
        case ..<10: return .mass
        default: return .uprising
        }
    }

    /// Answer Founders' Square (§2.7's table). Force rolls the garrison;
    /// Concede is decided by the Standing Committee's projected vote; Hold
    /// is allowed at most twice in a row. Returns false when the answer was
    /// not available (no hold left, no Square staged).
    @discardableResult
    func applySquareResponse(_ answer: SquareAnswer, game: Game) -> Bool {
        false
    }
}
