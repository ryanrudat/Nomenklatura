//
//  SocietyService+Instruments.swift
//  Nomenklatura
//
//  P1 lane: Instruments (design §2.8). Owns `informationQuality` (its
//  target from §3's surveillance information, §4's term, the gap, fear,
//  distortion, the Data Administration's bias, surveys, preemption, the
//  Portal, the assembly law and the timed IQ terms) and the five
//  instruments' readings: regional reports, the Sentiment Engine, the
//  Petition & Complaint Portal, the Data Administration assessment and the
//  anonymous survey, each truth + bias + noise with its own cadence, drawn
//  in the step (game.rng, threaded here) and never in the UI. Also
//  `estimate`, the one function the Grid, the chips and the strategies
//  read, and the KNOWN DRIVERS lines. Nothing is redacted: value, band,
//  source and bias in words.
//
//  Contracts with the other lanes (docs/plans/lanes/p1-integration.md):
//  - One-off IQ effects (`informationShock`, consultation's 0.1·I, the
//    Square's and Year 99's hits) are landed on the stock by the Dynamics
//    lane in step 1, and only there. `updateInformationQuality` takes the
//    quarter drift from the stock the step started with (the saved state,
//    which the step does not overwrite before its one save), so a shock
//    lands at its full size: IQ' = IQ₀ + (IQ* − IQ₀)/4 + Σ one-offs.
//  - The core passes both step functions the turn's incidents (`incidents:`,
//    integration request 1): IQ*'s preemption term counts this turn's
//    preemptions and the regional reports carry incident counts. Without
//    them the term reads last turn's (one fixed turn late) and the reports
//    leave the counts out.
//  - Levers commissions the survey (appends the turn to `state.surveyTurns`,
//    charges it, rolls its leak), records an assessment request
//    (`assessmentRequested(turn:game:)`) and the Year 99 reassessment
//    (`surveyFearTermHalved(game:)`); `drawReadings` draws in that turn's step.
//  - Cascade's Concede window (`assessmentOrgBandUntilKey`) widens the
//    organization bands; its risk estimate is refreshed here after the
//    readings (`refreshCascadeEstimate`), so it reads this step's survey and
//    assessment.
//  - Incidents' `suppressedIncidentHideShare(regionId:game:)` is the one hide
//    share; the regional report's note only words it.
//  - Ledgers' `regionalAggregateValues(_:regionId:game:).expressed` is the
//    regional report's truth, the figure `popularLoyalty` follows.
//  - Levers' `assemblyLawEffect` / `religiousLawEffect` resolve the two
//    laws' instrument and IQ figures from their tables.
//
//  Turn convention: readings drawn in the step of turn N carry turn N and are
//  shown in turn N + 1's briefing. A survey is valid while turn − its turn ≤ 1
//  (`isSurveyValid`).
//

import Foundation

/// The Data Administration's chief, the assessment's author (§2.8, §3.4).
private let instrumentDirectorPostId = "first_deputy_protection"

extension SocietyService {

    // MARK: - Information quality (§2.8)

    /// IQ += (IQ* − IQ)/4 + Σ one-off IQ effects this turn; clamp 5–95.
    ///
    /// The one-off effects are already on `state.informationQuality`
    /// (Dynamics lands them in step 1). The drift is taken from the stock
    /// the step started with, so they are not a quarter drifted away in
    /// their own step: IQ' = clamp(IQ₀ + (IQ* − IQ₀)/4 + (IQ − IQ₀)).
    ///
    /// `incidents` are the turn's, as `drawIncidents` returned them; their
    /// `.preempted` ones are IQ*'s "−0.3 per preemption this turn". A caller
    /// that passes none gets last turn's recorded preemptions from
    /// `state.incidents`: one fixed turn late, so each turn's are still
    /// charged exactly once. Only `processTurn` calls this.
    func updateInformationQuality(_ state: inout SocietyState, incidents: [SocietyIncident]? = nil,
                                  inputs: SocietyInputs, game: Game) {
        let target = informationQualityTarget(state, incidents: incidents, inputs: inputs, game: game)
        let start = stepStartInformationQuality(game: game)
        let divisor = max(1, BalanceConfig.societyIQDriftDivisor)
        state.informationQuality = clampInformationQuality(state.informationQuality + (target - start) / divisor)
    }

    /// IQ* (§2.8), term by term:
    /// 55 + 0.8·surveillanceInformation + §4's term (+ §5's informal-share
    /// term, 0 until P4) − 0.4·gapNat − 0.1·fearNat − 0.5·mean statDistortion
    /// − 0.5·|Data Administration bias| + 8 if a survey ran in the last 4
    /// turns − 0.3 per preemption this turn + 2·(r − 1) + the assembly law's
    /// standing term (§2.9) + Σ timedTerms.iq.
    func informationQualityTarget(_ state: SocietyState, incidents: [SocietyIncident]?,
                                  inputs: SocietyInputs, game: Game) -> Double {
        let turn = game.turnNumber
        let gapNat = nationalGap(state)
        let fearNat = weighted(state) { $0.fear }
        let assessmentBias = nationalAssessmentBias(inputs: inputs, game: game)

        // Mean statistical distortion (the growth tournament's
        // stat_distortion_<regionId>) over the regions the game has.
        let zones = SocietyGeography.zones(in: game)
        var distortionTotal = 0.0
        for regionId in zones {
            distortionTotal += Double(game.statDistortion(for: regionId))
        }
        let distortion = distortionTotal / Double(max(1, zones.count))

        // A survey this turn or in the three before it; the inherited
        // Year 103 survey is not in `surveyTurns`.
        let bonusTurns = BalanceConfig.societyIQSurveyBonusTurns
        let surveyRecent = state.surveyTurns.contains { $0 <= turn && turn - $0 < bonusTurns }

        let preemptions = Double(preemptionCount(state, incidents: incidents, turn: turn, game: game))

        var timedIQ = 0.0
        for source in state.timedTerms.keys.sorted() {
            guard let term = state.timedTerms[source], term.untilTurn >= turn else { continue }
            timedIQ += term.iq
        }

        var target = BalanceConfig.societyIQBase
        target += BalanceConfig.societyIQSurveillanceWeight * inputs.surveillanceInformation
        target += inputs.infoQualityTerm
        // §5's informal-share term is 0 until the credit phase lands.
        target -= BalanceConfig.societyIQGapWeight * gapNat
        target -= BalanceConfig.societyIQFearWeight * fearNat
        target -= BalanceConfig.societyIQDistortionWeight * distortion
        target -= BalanceConfig.societyIQAssessmentBiasWeight * abs(assessmentBias)
        if surveyRecent { target += BalanceConfig.societyIQSurveyBonus }
        target -= BalanceConfig.societyIQPreemptionCost * preemptions
        target += BalanceConfig.societyIQPortalWeight * Double(state.portalResponsiveness - 1)
        target += assemblyLawIQTerm(game: game)
        target += timedIQ
        return target
    }

    /// IQ lives in 5–95.
    func clampInformationQuality(_ value: Double) -> Double {
        min(BalanceConfig.societyIQMax, max(BalanceConfig.societyIQMin, value))
    }

    /// The band factor every instrument's σ is multiplied by:
    /// 0.4 + 1.2·(1 − IQ/100), 1.0 at IQ 50.
    func readingBandFactor(_ state: SocietyState) -> Double {
        BalanceConfig.societyBandFactorBase + BalanceConfig.societyBandFactorSlope * (1 - state.informationQuality / 100)
    }

    /// A survey reports for the turn after the step that drew it, so it is
    /// current while `turn − reading.turn ≤ 1` (the briefing that shows it,
    /// and the next step's estimates). The inherited Year 103 survey (turn 0)
    /// is never valid.
    func isSurveyValid(_ reading: SocietyReading, turn: Int) -> Bool {
        reading.instrument == .survey && reading.turn >= 1 && reading.turn >= turn - 1
    }

    /// The Director's shading of the Data Administration assessment (§2.8,
    /// §3.4): ambition/20 while the post is seated (inflating the threat
    /// wins budget) plus §3's reliance term, reliance_D/10
    /// (`inputs.assessmentBias`, +2 at the opening), so the more you lean on
    /// him the more bent his estimates. Organization and grievance read up
    /// by it, real support down. With the post vacant only §3's term stays.
    /// The one figure the readings, IQ* and the cascade's pre-reading
    /// fallback should all use.
    func dataAdministrationShading(inputs: SocietyInputs, game: Game) -> Double {
        var shading = inputs.assessmentBias
        if let director = NomenklaturaService.shared.holder(of: instrumentDirectorPostId, in: game) {
            shading += Double(director.personalityAmbitious) / max(1, BalanceConfig.societyAssessmentAmbitionDivisor)
        }
        return shading
    }

    // MARK: - Readings (§2.8)

    /// Draw this turn's readings for every instrument due (regional
    /// reports, the Engine and the Portal every turn; the assessment every
    /// four turns or on request; the survey when commissioned). Threads
    /// `var rng = game.rng … game.rng = rng`. Instruments in a fixed order,
    /// then regions in sorted order or segments in `SegmentId.allCases`; the
    /// number of draws depends on the state, never on a draw.
    ///
    /// `incidents` are the turn's, for the regional reports' incident counts;
    /// without them the reports leave the counts out. Afterwards the
    /// cascade's risk estimate, computed before these readings existed
    /// (§2.10's order), is refreshed from them: pure in the state, no RNG.
    func drawReadings(_ state: inout SocietyState, incidents: [SocietyIncident]? = nil,
                      inputs: SocietyInputs, game: Game) {
        let turn = game.turnNumber
        let band = readingBandFactor(state)
        var rng = game.rng

        drawRegionalReports(&state, incidents: incidents, band: band, turn: turn, game: game, rng: &rng)
        drawSentimentEngine(&state, inputs: inputs, band: band, turn: turn, game: game, rng: &rng)
        drawPortal(&state, inputs: inputs, band: band, turn: turn, game: game, rng: &rng)
        if assessmentDue(turn: turn, game: game) {
            drawAssessment(&state, inputs: inputs, band: band, turn: turn, game: game, rng: &rng)
        }
        if state.surveyTurns.contains(turn) {
            drawSurvey(&state, band: band, turn: turn, game: game, rng: &rng)
        }

        game.rng = rng

        refreshCascadeEstimate(&state, inputs: inputs, game: game)
    }

    /// Regional reports: regional expressed support (§2.3's
    /// Σ mix·(expressed − 0.5·dev), the ledgers' figure), padded by half the
    /// region's statistical distortion and by 2 for an entrenched baron;
    /// σ = 4 + (100 − governor competence)/15. One reading per region; the
    /// note carries the turn's incident count (visible incidents and the
    /// suppressed ones the center learned of).
    private func drawRegionalReports(_ state: inout SocietyState, incidents: [SocietyIncident]?, band: Double, turn: Int,
                                     game: Game, rng: inout SeededRNG) {
        let board = NomenklaturaService.shared.board(in: game)
        for regionId in SocietyGeography.zones(in: game) {
            let truth = regionalAggregateValues(state, regionId: regionId, game: game).expressed
            let distortion = Double(game.statDistortion(for: regionId))
            let baron = isRegionalBaron(regionId: regionId, board: board, game: game)
            var bias = BalanceConfig.societyRegionalReportDistortionShare * distortion
            if baron { bias += BalanceConfig.societyRegionalReportBaronPad }
            let governor = game.regions.first(where: { $0.regionId == regionId })?.governor
            let competence = governor.map { Double($0.competence) } ?? BalanceConfig.societyVacantGovernorCompetence
            let sigma = (BalanceConfig.societyRegionalReportNoise
                         + (100 - competence) / BalanceConfig.societyRegionalReportCompetenceDivisor) * band
            let value = truth + bias + sigma * gaussian(using: &rng)

            let padding = signed(bias) == "0" ? "not padded yet" : "padded \(signed(bias))"
            var note: String
            if governor == nil {
                note = "No first secretary is seated; acting officials file the report (\(padding))"
            } else {
                note = "Filed by the first secretary (\(padding))"
                if baron { note += ", an entrenched baron" }
                let hidden = Int((suppressedIncidentHideShare(regionId: regionId, game: game) * 100).rounded())
                note += "; about \(hidden)% of suppressed incidents never reach the center"
            }
            if let incidents {
                note += "; " + reportedIncidentsPhrase(incidents, regionId: regionId, turn: turn)
            }
            note += "."
            state.readings.append(SocietyReading(
                turn: turn, instrument: .regionalReport, field: .regionalMood, segment: nil, regionId: regionId,
                value: clampReading(value), halfWidth: BalanceConfig.societyReadingBandZ * sigma, biasNote: note))
        }
    }

    /// The Sentiment Engine: expressed support plus §4's bias; blind to
    /// pretending. σ = 2.5/exposure × (1 + 0.25·(2 − platforms level)).
    /// Needs the platforms layer at level ≥ 1.
    private func drawSentimentEngine(_ state: inout SocietyState, inputs: SocietyInputs, band: Double, turn: Int, game: Game, rng: inout SeededRNG) {
        let platforms = platformsLevel(game: game)
        guard platforms >= 1 else { return }
        let platformsTerm = 1 + BalanceConfig.societyEnginePlatformsNoiseStep
            * (BalanceConfig.societyEnginePlatformsReference - Double(platforms))
        for segment in SegmentId.allCases {
            let exposure = max(0.1, BalanceConfig.societyPlatformExposure[segment.rawValue] ?? 1)
            let bias = inputs.sentimentBias[segment] ?? 0
            let sigma = BalanceConfig.societyEngineNoise / exposure * platformsTerm * band
            let value = state[segment].expressedSupport + bias + sigma * gaussian(using: &rng)
            let note = "Reads public speech, not private belief (\(signed(bias)) from censorship and propaganda); blind to pretending."
            state.readings.append(SocietyReading(
                turn: turn, instrument: .sentimentEngine, field: .expressedSupport, segment: segment.rawValue, regionId: nil,
                value: clampReading(value), halfWidth: BalanceConfig.societyReadingBandZ * sigma, biasNote: note))
        }
    }

    /// The Petition & Complaint Portal: grievance + 6 (complainants are the
    /// angriest), −4 when a corrupt General Department filters complaints
    /// about allies. σ = (3 + 0.15·fear) × (1 + interception/100), ×1.5 for
    /// the periphery unless the equal-hearing order stands (and again under
    /// a strengthened religious law); retirees and rural complain less above
    /// welfare level 2. The interception is segment-weighted, as §5.4's
    /// Portal count weights it.
    private func drawPortal(_ state: inout SocietyState, inputs: SocietyInputs, band: Double, turn: Int, game: Game, rng: inout SeededRNG) {
        var bias = BalanceConfig.societyPortalBias
        var filtered = false
        if let office = NomenklaturaService.shared.holder(of: "general_department", in: game),
           office.personalityCorrupt > BalanceConfig.societyPortalFilterCorruption {
            bias += BalanceConfig.societyPortalFilterBias
            filtered = true
        }
        let religiousSigma = religiousLawEffect("peripheryPortalSigma", game: game)

        for segment in SegmentId.allCases {
            let fields = state[segment]
            var sigma = BalanceConfig.societyPortalNoise + BalanceConfig.societyPortalFearNoise * fields.fear
            sigma *= 1 + segmentInterception(segment, inputs: inputs) / 100
            var note = "Complainants are the angriest (\(signed(bias))); the fearful stay silent"
            if segment == .periphery {
                if !state.equalHearing {
                    sigma *= BalanceConfig.societyPeripheryPortalNoise
                    note += "; the March is under-read without equal hearing"
                }
                if let religiousSigma, religiousSigma != 1 {
                    sigma *= religiousSigma
                    note += "; faith-house complaints go unfiled under the religious law"
                }
            }
            if (segment == .retirees || segment == .rural) && state.welfareLevel > 2 {
                sigma += BalanceConfig.societyWelfarePortalNoisePerLevel * Double(state.welfareLevel - 2)
                note += "; welfare quiets the complaint queue"
            }
            if filtered { note += "; the General Department filters complaints about allies" }
            note += "."
            sigma *= band
            let value = fields.grievance + bias + sigma * gaussian(using: &rng)
            state.readings.append(SocietyReading(
                turn: turn, instrument: .portal, field: .grievance, segment: segment.rawValue, regionId: nil,
                value: clampReading(value), halfWidth: BalanceConfig.societyReadingBandZ * sigma, biasNote: note))
        }
    }

    /// The Data Administration assessment: real support, fear, organization
    /// and grievance per segment (fields in that order), shaded by
    /// `dataAdministrationShading` (threat up, support down; the periphery's
    /// "extremism" counts on top under a strengthened religious law), +5 on
    /// real support when the Director stands against you (the gap
    /// understated), organization seen only as org·(1 − u/100·(1 − grid/8));
    /// half-width §3's × the band factor, organization ×1.5 after a Concede.
    private func drawAssessment(_ state: inout SocietyState, inputs: SocietyInputs, band: Double, turn: Int, game: Game, rng: inout SeededRNG) {
        let service = NomenklaturaService.shared
        let director = service.holder(of: instrumentDirectorPostId, in: game)
        let shading = dataAdministrationShading(inputs: inputs, game: game)
        var against = false
        if let director, let board = service.board(in: game) {
            against = service.stance(forScore: service.stanceScore(of: director, board: board, game: game)) == .against
        }
        let gridFactor = 1 - Double(gridLevel(game: game)) / 8
        let halfWidth = inputs.assessmentHalfWidth * band
        let unknownLeaders = turn < game.intVariable(Self.assessmentOrgBandUntilKey)
        let orgHalfWidth = halfWidth * (unknownLeaders ? BalanceConfig.societyAssessmentConcedeOrgBandFactor : 1)
        let realBias = -shading + (against ? BalanceConfig.societyAssessmentAgainstGapBias : 0)

        let author = director == nil ? "With no Director seated, the department" : "The Director"
        var realNote = "\(author) shades support down (\(signed(-shading)))"
        if against { realNote += " and, standing against you, understates the gap (\(signed(BalanceConfig.societyAssessmentAgainstGapBias)))" }
        realNote += "; wide until the archives are fused."
        let fearNote = (director == nil ? "The department's estimate" : "The Director's estimate")
            + "; wide until the archives are fused."

        for segment in SegmentId.allCases {
            let fields = state[segment]
            let underground = inputs.undergroundShare[segment] ?? 0
            let extremism = assessmentExtremism(segment, game: game)
            let threatBias = shading + extremism
            let threatNote = "Inflating the threat wins budget (\(signed(threatBias)))"
                + (extremism > 0 ? "; local chiefs inflate extremism counts" : "")
            var orgNote = threatNote + (underground > 0 ? "; the underground is unseen" : "")
            if unknownLeaders { orgNote += "; the crowd's new leaders are unknown" }

            let rows: [(field: SocietyField, truth: Double, bias: Double, halfWidth: Double, note: String)] = [
                (.realSupport, fields.realSupport, realBias, halfWidth, realNote),
                (.fear, fields.fear, 0, halfWidth, fearNote),
                (.organization, fields.organization * (1 - underground / 100 * gridFactor), threatBias, orgHalfWidth, orgNote + "."),
                (.grievance, fields.grievance, threatBias, halfWidth, threatNote + "."),
            ]
            for row in rows {
                let sigma = row.halfWidth / BalanceConfig.societyReadingBandZ
                let value = row.truth + row.bias + sigma * gaussian(using: &rng)
                state.readings.append(SocietyReading(
                    turn: turn, instrument: .dataAdministration, field: row.field, segment: segment.rawValue, regionId: nil,
                    value: clampReading(value), halfWidth: row.halfWidth, biasNote: row.note))
            }
        }
    }

    /// The anonymous survey: real support − 2, σ = (2 + fear/25) × 1.3
    /// (design effect) + 1.5 per other survey in the last 8 turns (this one
    /// and the seven before it), − 0.5 under a competent Higher Party School
    /// rector; the fear term halves for 8 turns after Year 99 is reassessed
    /// (people talk). Drawn only in the step of the turn it was commissioned.
    private func drawSurvey(_ state: inout SocietyState, band: Double, turn: Int, game: Game, rng: inout SeededRNG) {
        let window = BalanceConfig.societySurveyRepeatWindow
        let others = state.surveyTurns.filter { $0 < turn && turn - $0 < window }.count
        let rector = NomenklaturaService.shared.holder(of: "party_school", in: game)
        let schoolCut = (rector?.personalityCompetent ?? 0) >= BalanceConfig.societySurveySchoolCompetence
            ? BalanceConfig.societySurveySchoolNoiseCut : 0
        let fearFactor = surveyFearTermHalved(game: game) ? BalanceConfig.societySurveyReassessedFearFactor : 1

        var note = "Anonymous; overstates hidden dissent a little (\(signed(BalanceConfig.societySurveyBias)))"
        if others == 1 {
            note += "; another survey in the last \(window) quarters dulls the design"
        } else if others > 1 {
            note += "; \(others) other surveys in the last \(window) quarters dull the design"
        }
        if fearFactor < 1 { note += "; since the reassessment people answer more freely" }
        note += "."
        for segment in SegmentId.allCases {
            let fields = state[segment]
            var sigma = (BalanceConfig.societySurveyNoise + fearFactor * fields.fear / BalanceConfig.societySurveyFearDivisor)
                * BalanceConfig.societySurveyDesignEffect
            sigma += BalanceConfig.societySurveyRepeatNoise * Double(others)
            sigma -= schoolCut
            sigma = max(BalanceConfig.societySurveyMinNoise, sigma) * band
            let value = fields.realSupport + BalanceConfig.societySurveyBias + sigma * gaussian(using: &rng)
            state.readings.append(SocietyReading(
                turn: turn, instrument: .survey, field: .realSupport, segment: segment.rawValue, regionId: nil,
                value: clampReading(value), halfWidth: BalanceConfig.societyReadingBandZ * sigma, biasNote: note))
        }
    }

    // MARK: - Estimates (§2.8, §2.10)

    /// The best current reading of a field: a survey valid this turn for
    /// real support, else the latest Data Administration assessment (real
    /// support, fear, organization, grievance), else the cheap instruments
    /// (the Engine for expressed support, the Portal for grievance, regional
    /// reports for regional mood); coverage and restricted are the regime's
    /// own figures and show exactly. nil when no instrument has reported it.
    /// `regionId` selects a regional report for `regionalMood` and is ignored
    /// for every other field, since no instrument reads a single cell. With
    /// no segment the national figure is the share-weighted mean of the
    /// segments that have one. Reads the saved state: for the UI, the
    /// harness and anything between steps.
    func estimate(_ field: SocietyField, segment: SegmentId?, regionId: String?, game: Game) -> SocietyEstimate? {
        estimate(field, segment: segment, regionId: regionId, state: self.state(in: game), turn: game.turnNumber)
    }

    /// The same estimate from a given state. A caller inside the step passes
    /// its working copy (§8.2.3), which holds the step's readings before the
    /// one save.
    func estimate(_ field: SocietyField, segment: SegmentId?, regionId: String?,
                  state: SocietyState, turn: Int) -> SocietyEstimate? {
        switch field {
        case .cascadeRisk:
            guard let asOf = cascadeEstimateTurn(state, turn: turn) else { return nil }
            return SocietyEstimate(
                value: state.cascadeRiskEstimate, halfWidth: state.cascadeRiskBand,
                source: .dataAdministration, turn: asOf,
                biasNote: "From the Data Administration's fear and organization estimates and the best reading of private support; never the truth.")
        case .tippingPoint:
            // risk = 100·(1 − X*/reference), so X* = reference·(1 − risk/100);
            // a risk estimate of 0 reads as "the reference or more".
            guard let asOf = cascadeEstimateTurn(state, turn: turn) else { return nil }
            let reference = max(1, BalanceConfig.societyTippingReference)
            let value = max(0, reference * (1 - state.cascadeRiskEstimate / 100))
            let saturated = state.cascadeRiskEstimate <= 0
            return SocietyEstimate(
                value: value, halfWidth: reference * state.cascadeRiskBand / 100,
                source: .dataAdministration, turn: asOf,
                biasNote: "The share of the street at which the crowd feeds itself"
                    + (saturated ? ", or more" : "") + ", from the regime's estimates; never the truth.")
        case .regionalMood:
            guard let regionId,
                  let reading = latestReading(.regionalReport, field: .regionalMood, segment: nil, regionId: regionId, in: state)
            else { return nil }
            return estimate(from: reading)
        default:
            if let segment {
                return segmentEstimate(field, segment: segment, state: state, turn: turn)
            }
            return nationalEstimate(field, state: state, turn: turn)
        }
    }

    /// Record a KNOWN DRIVERS line for this turn, at most three per field
    /// and segment a turn (§7.1.6); the same line twice in a turn is kept once.
    func recordDriver(_ state: inout SocietyState, field: SocietyField, segment: SegmentId?, text: String, game: Game) {
        let turn = game.turnNumber
        let key = segment?.rawValue
        let same = state.drivers.filter { $0.turn == turn && $0.field == field && $0.segment == key }
        guard same.count < 3, !same.contains(where: { $0.text == text }) else { return }
        state.drivers.append(SocietyDriver(turn: turn, field: field, segment: key, text: text))
    }

    // MARK: - Estimate helpers

    private func segmentEstimate(_ field: SocietyField, segment: SegmentId, state: SocietyState, turn: Int) -> SocietyEstimate? {
        let key = segment.rawValue
        func latest(_ instrument: SocietyInstrument) -> SocietyReading? {
            latestReading(instrument, field: field, segment: key, regionId: nil, in: state)
        }
        switch field {
        // The regime's own figures. `SocietyInstrument` has no case for its
        // own records yet; the zero half-width marks them as exact
        // (integration request: an own-records source for the chip).
        case .coverage:
            return SocietyEstimate(value: state[segment].coverage, halfWidth: 0, source: .dataAdministration, turn: turn,
                                   biasNote: "The regime's own figure; exact.")
        case .restricted:
            return SocietyEstimate(value: state[segment].restricted, halfWidth: 0, source: .dataAdministration, turn: turn,
                                   biasNote: "The regime's own lists; exact.")
        case .realSupport:
            if let survey = latest(.survey), isSurveyValid(survey, turn: turn) { return estimate(from: survey) }
            if let assessment = latest(.dataAdministration) { return estimate(from: assessment) }
            // Nothing newer: the stale survey, the inherited Year 103 one included.
            return latest(.survey).map(estimate(from:))
        case .grievance:
            return (latest(.dataAdministration) ?? latest(.portal)).map(estimate(from:))
        case .fear, .organization:
            return latest(.dataAdministration).map(estimate(from:))
        case .expressedSupport:
            return latest(.sentimentEngine).map(estimate(from:))
        case .regionalMood, .cascadeRisk, .tippingPoint:
            return nil
        }
    }

    /// Share-weighted over the segments that have an estimate; the band
    /// combines the segment bands as independent errors. The source and note
    /// are the first estimated segment's, the turn the oldest one's.
    private func nationalEstimate(_ field: SocietyField, state: SocietyState, turn: Int) -> SocietyEstimate? {
        var total = 0.0
        var weight = 0.0
        var variance = 0.0
        var first: SocietyEstimate?
        var oldest = Int.max
        for segment in SegmentId.allCases {
            guard let part = segmentEstimate(field, segment: segment, state: state, turn: turn) else { continue }
            let share = Double(segment.openingShare)
            total += share * part.value
            variance += (share * part.halfWidth) * (share * part.halfWidth)
            weight += share
            if first == nil { first = part }
            oldest = min(oldest, part.turn)
        }
        guard weight > 0, let first else { return nil }
        return SocietyEstimate(value: total / weight, halfWidth: variance.squareRoot() / weight,
                               source: first.source, turn: oldest, biasNote: first.biasNote)
    }

    private func estimate(from reading: SocietyReading) -> SocietyEstimate {
        SocietyEstimate(value: reading.value, halfWidth: reading.halfWidth, source: reading.instrument,
                        turn: reading.turn, biasNote: reading.biasNote)
    }

    /// The most recent reading of an instrument for a field, segment and
    /// region; among readings of the same turn, the one drawn last.
    private func latestReading(_ instrument: SocietyInstrument, field: SocietyField, segment: String?, regionId: String?,
                               in state: SocietyState) -> SocietyReading? {
        var best: SocietyReading?
        for reading in state.readings
        where reading.instrument == instrument && reading.field == field
            && reading.segment == segment && reading.regionId == regionId {
            if let current = best, current.turn > reading.turn { continue }
            best = reading
        }
        return best
    }

    /// The turn the risk estimate is as of: the step that last refreshed it,
    /// which is the step that drew the latest readings (regional reports are
    /// drawn every step; the bootstrap's estimate sits with the inherited
    /// survey at turn 0). nil while nothing has computed one (estimate and
    /// band both 0, the empty state).
    private func cascadeEstimateTurn(_ state: SocietyState, turn: Int) -> Int? {
        guard state.cascadeRiskEstimate != 0 || state.cascadeRiskBand != 0 else { return nil }
        return state.readings.lazy.map(\.turn).max() ?? turn
    }

    // MARK: - Cadence, requests and counts

    /// Free every `societyAssessmentCadence` turns (4, 8, 12, …), or when the
    /// Levers lane recorded a request this turn.
    private func assessmentDue(turn: Int, game: Game) -> Bool {
        let cadence = max(1, BalanceConfig.societyAssessmentCadence)
        if turn > 0 && turn % cadence == 0 { return true }
        return assessmentRequested(turn: turn, game: game)
    }

    /// Preempted incidents for IQ*: this turn's when the caller passed the
    /// turn's incidents; otherwise last turn's from `state.incidents` (the
    /// core records a turn's incidents after this step). Always one fixed
    /// turn, so no turn's preemptions are charged twice.
    private func preemptionCount(_ state: SocietyState, incidents: [SocietyIncident]?, turn: Int, game: Game) -> Int {
        let incidentPreemptions: Int
        if let incidents {
            incidentPreemptions = incidents.filter { $0.turn == turn && $0.outcome == .preempted }.count
        } else {
            incidentPreemptions = state.incidents.filter { $0.turn == turn - 1 && $0.outcome == .preempted }.count
        }
        return incidentPreemptions + discretePreemptionsLanded(game: game)
    }

    /// Discrete preemptions that landed in this step's queue: §2.4's
    /// `quietPreemption` sent by an act rather than an incident (the crisis
    /// card's successful infiltration, later §3.7's orders and §6's founder
    /// detention), whose row carries "IQ −0.3". They enter IQ*'s preemption
    /// term like a preempted incident (§2.8), counted once, in the step that
    /// lands them. The saved state is the pre-step state until the step's
    /// one save, so its queue is the one step 1 landed. An incident's own
    /// `quietPreemption` (source `incident…`) is already counted through its
    /// `.preempted` incident; flow carriers are not impulses.
    private func discretePreemptionsLanded(game: Game) -> Int {
        self.state(in: game).pendingImpulses.filter {
            $0.kind == .quietPreemption && !$0.source.hasPrefix("incident")
        }.count
    }

    /// The regional report's incident line (§2.8 "incident counts"): the
    /// region's incidents this turn that reached the center, every visible
    /// one and the suppressed ones the regime learned of ("resolved").
    /// Preempted incidents never happened and are §3's to report.
    private func reportedIncidentsPhrase(_ incidents: [SocietyIncident], regionId: String, turn: Int) -> String {
        var visible = 0
        var resolved = 0
        for incident in incidents where incident.turn == turn && incident.regionId == regionId {
            switch incident.outcome {
            case .visible: visible += 1
            case .suppressed: if incident.regimeKnows { resolved += 1 }
            case .preempted: break
            }
        }
        let total = visible + resolved
        if total == 0 { return "no incidents reported this turn" }
        var phrase = total == 1 ? "one incident reported this turn" : "\(total) incidents reported this turn"
        if resolved == total {
            phrase += total == 1 ? ", resolved" : ", all resolved"
        } else if resolved > 0 {
            phrase += " (\(resolved) resolved)"
        }
        return phrase
    }

    // MARK: - Bias, board and layer helpers

    /// The periphery's "extremism" inflation under a strengthened religious
    /// law (§2.9: local security chiefs inflate the counts, +4 on the
    /// periphery's organization and grievance); 0 elsewhere.
    private func assessmentExtremism(_ segment: SegmentId, game: Game) -> Double {
        guard segment == .periphery else { return 0 }
        return religiousLawEffect("peripheryAssessmentBias", game: game) ?? 0
    }

    /// IQ*'s |Data Administration bias|: the threat-side bias the
    /// assessment carries for each segment (the shading plus the periphery's
    /// extremism), share-weighted like every national figure.
    private func nationalAssessmentBias(inputs: SocietyInputs, game: Game) -> Double {
        let shading = dataAdministrationShading(inputs: inputs, game: game)
        var total = 0.0
        var weight = 0.0
        for segment in SegmentId.allCases {
            let share = Double(segment.openingShare)
            total += share * (shading + assessmentExtremism(segment, game: game))
            weight += share
        }
        return weight > 0 ? total / weight : shading
    }

    /// The assembly law's standing IQ term (§2.9): strengthened −2 (fewer
    /// visible signals), modifiedWeak +2, modifiedStrong or abolished +5;
    /// the default law adds nothing. Resolved by the Levers lane from its
    /// table, so the law-state mapping lives in one place.
    private func assemblyLawIQTerm(game: Game) -> Double {
        assemblyLawEffect("iq", game: game) ?? 0
    }

    /// The IQ stock the step started from. The step works on its own copy
    /// and saves once at the end (§8.2.3), so while it runs the saved state
    /// still holds last step's stock, before this step's one-off effects.
    private func stepStartInformationQuality(game: Game) -> Double {
        self.state(in: game).informationQuality
    }

    /// The interception a segment's petitions meet: §5's I_r weighted by
    /// where the segment lives (d[s][r]), in sorted region order.
    private func segmentInterception(_ segment: SegmentId, inputs: SocietyInputs) -> Double {
        let distribution = SocietyGeography.distribution(segment)
        var total = 0.0
        for regionId in distribution.keys.sorted() {
            total += (distribution[regionId] ?? 0) / 100 * (inputs.interception[regionId] ?? 0)
        }
        return total
    }

    private func isRegionalBaron(regionId: String, board: NomenklaturaBoard?, game: Game) -> Bool {
        guard let board, let post = NomenklaturaCatalog.posts.first(where: { $0.regionId == regionId }) else { return false }
        return NomenklaturaService.shared.isBaron(postId: post.id, board: board, game: game)
    }

    /// The platforms and grid layer levels. P1 has no surveillance state, so
    /// these are the predecessor's opening levels; P2 wires the live levels
    /// through `SocietyInputs`.
    private func platformsLevel(game: Game) -> Int { LayerId.platforms.openingLevel }
    private func gridLevel(game: Game) -> Int { LayerId.grid.openingLevel }

    // MARK: - Arithmetic

    /// A standard normal draw by Box–Muller, two uniforms per draw.
    private func gaussian(using rng: inout SeededRNG) -> Double {
        let u1 = 1 - Double.random(in: 0..<1, using: &rng)   // (0, 1]: log never sees 0
        let u2 = Double.random(in: 0..<1, using: &rng)
        return (-2 * log(u1)).squareRoot() * cos(2 * Double.pi * u2)
    }

    private func clampReading(_ value: Double) -> Double {
        min(100, max(0, value))
    }

    /// "+3", "−2", "0" for a bias shown in words.
    private func signed(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        if rounded > 0 { return "+\(rounded)" }
        if rounded < 0 { return "−\(-rounded)" }
        return "0"
    }
}
