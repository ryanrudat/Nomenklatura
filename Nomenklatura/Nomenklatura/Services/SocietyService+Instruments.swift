//
//  SocietyService+Instruments.swift
//  Nomenklatura
//
//  P1 lane: Instruments (design §2.8). Owns `informationQuality` (its
//  target from §3's surveillance information, §4's term, the gap, fear,
//  distortion, the Director's bias, surveys, preemption, the Portal and the
//  timed IQ terms) and the five instruments' readings: regional reports,
//  the Sentiment Engine, the Petition & Complaint Portal, the Data
//  Administration assessment and the anonymous survey, each truth + bias +
//  noise with its own cadence, drawn in the step (game.rng, threaded
//  here) and never in the UI. Also `estimate`, the one function the Grid,
//  the chips and the strategies read, the KNOWN DRIVERS lines and the
//  survey-leak document. Nothing is redacted: value, band, source and bias
//  in words.
//
//  Every function is a stub until the lane lands: IQ stands, no readings
//  are drawn, `estimate` has nothing to report. `recordDriver` works.
//

import Foundation

extension SocietyService {

    /// IQ += (IQ* − IQ)/4 + this turn's one-off IQ effects; clamp 5–95.
    func updateInformationQuality(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
    }

    /// Draw this turn's readings for every instrument due (regional
    /// reports, the Engine and the Portal every turn; the assessment every
    /// four turns or on request; the survey when commissioned). Threads
    /// `var rng = game.rng … game.rng = rng`.
    func drawReadings(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
    }

    /// The best current reading of a field: a survey valid this turn, else
    /// the latest assessment, else the cheap instruments; coverage and
    /// restricted are the regime's own figures and show exactly. nil when no
    /// instrument has reported it.
    func estimate(_ field: SocietyField, segment: SegmentId?, regionId: String?, game: Game) -> SocietyEstimate? {
        nil
    }

    /// Record a KNOWN DRIVERS line for this turn, at most three per field
    /// and segment a turn (§7.1.6).
    func recordDriver(_ state: inout SocietyState, field: SocietyField, segment: SegmentId?, text: String, game: Game) {
        let turn = game.turnNumber
        let key = segment?.rawValue
        let already = state.drivers.filter { $0.turn == turn && $0.field == field && $0.segment == key }.count
        guard already < 3 else { return }
        state.drivers.append(SocietyDriver(turn: turn, field: field, segment: key, text: text))
    }
}
