//
//  SocietyService+Incidents.swift
//  Nomenklatura
//
//  P1 lane: Incidents (design §2.6). Owns the per-cell incident draws (one
//  game.rng draw per cell, regions in sorted regionId order and segments in
//  SegmentId.allCases order), the type and magnitude draws, preemption and
//  visibility, the outcome table (visible / suppressed / preempted), the
//  pent stock, the per-type effects (output, withdrawal, capital flight,
//  emigration, autonomy) and the crisis-card candidates that
//  processRegionalDynamics merges before its one-card cap.
//
//  `drawIncidents` returns the turn's incidents; the core records them in
//  `state.incidents` and prunes the window (processTurn → recordHistory), so
//  this file never appends there. Fractional stat writes go through
//  `state.statCarry` and `Game.applyCarried`; the step writes no treasury
//  (the capital-flight line is charged in processEconomy from last turn's
//  incidents, §2.10).
//
//  Every function is a stub until the lane lands: no incidents, no draws.
//

import Foundation

extension SocietyService {

    /// Roll each cell (chance p from grievance, organization, fear and the
    /// assembly factors), then type, magnitude, preemption and visibility,
    /// in §2.6's order. Threads `var rng = game.rng … game.rng = rng`.
    func drawIncidents(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) -> [SocietyIncident] {
        []
    }

    /// Apply the outcome table: visible incidents raise the segment's
    /// organization and spark the cascade; suppressed ones raise the cell's
    /// grievance, cost credibility (through §4) and feed the pent stock;
    /// preempted ones send `quietPreemption` and feed the pent stock. Then
    /// the per-type effects (strike output, withdrawal, flight, emigration,
    /// minority unrest) and the stability change's incident terms.
    func resolveIncidentEffects(_ state: inout SocietyState, incidents: [SocietyIncident], inputs: SocietyInputs, game: Game) {
    }

    /// For each region, the largest visible strike, protest, riot or
    /// minority incident of magnitude ≥ 5 (ties: the earlier draw) becomes a
    /// `SocietyCardCandidate`. None during the onboarding turns except the
    /// scripted opening incident (§7.5).
    func collectCardCandidates(_ state: inout SocietyState, incidents: [SocietyIncident], game: Game) {
    }
}

extension SocietyService {
    /// This turn's crisis-card candidates (§2.6), for RegionSecessionService
    /// to merge into its own list before the one-card cap.
    func pendingCardCandidates(game: Game) -> [SocietyCardCandidate] {
        state(in: game).cardCandidates
    }

    /// Called once the regional step has taken the candidates.
    func clearCardCandidates(game: Game) {
        var state = self.state(in: game)
        guard !state.cardCandidates.isEmpty else { return }
        state.cardCandidates = []
        save(state, in: game)
    }
}
