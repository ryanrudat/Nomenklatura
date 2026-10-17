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
//  survey-leak roll. Nothing is redacted: value, band, source and bias
//  in words.
//
//  Contracts with the other lanes (LANE-NOTES.md):
//  - Dynamics adds `informationShock` impulses straight to
//    `state.informationQuality`; Cascade adds the Square's one-off IQ hits
//    the same way. Both clamp through `clampInformationQuality`.
//  - Levers appends the current turn to `state.surveyTurns` when a survey is
//    commissioned, and sets `game.variables[assessmentRequestKey]` to the
//    current turn when an assessment is requested; `drawReadings` draws on
//    those requests (the game-variable form is accepted for the survey too).
//  - Incidents reads `governorHideShare(regionId:game:)` for a suppressed
//    incident's `regimeKnows` roll.
//  - The IQ preemption term reads the latest recorded turn of
//    `state.incidents`, which is last turn's when this step runs (the core
//    appends this turn's incidents afterwards): a deterministic one-turn lag.
//

import Foundation

extension SocietyService {

    /// Set by the Levers lane to the current turn (as a decimal string) when
    /// the player commissions the instrument; consumed by `drawReadings`.
    static let surveyRequestKey = "society_survey_request_turn"
    static let assessmentRequestKey = "society_assessment_request_turn"
    /// The turn a commissioned survey leaked, for §7's survey-leak document.
    static let surveyLeakKey = "society_survey_leak_turn"

    // MARK: - Information quality (§2.8)

    /// IQ += (IQ* − IQ)/4 + this turn's one-off IQ effects; clamp 5–95.
    func updateInformationQuality(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        let turn = game.turnNumber
        let gapNat = nationalGap(state)
        let fearNat = weighted(state) { $0.fear }

        // Mean statistical distortion over the regions the game has, in sorted order.
        let zones = SocietyGeography.zones(in: game)
        let distortion = zones.reduce(0.0) { $0 + Double(game.statDistortion(for: $1)) } / Double(max(1, zones.count))

        // A survey in the last 4 turns; the inherited Year 103 survey is not listed.
        let surveyRecent = state.surveyTurns.contains { $0 <= turn && turn - $0 < BalanceConfig.societyIQSurveyBonusTurns }

        let preemptions = Double(latestRecordedPreemptions(state, turn: turn))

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
        target -= BalanceConfig.societyIQAssessmentBiasWeight * abs(inputs.assessmentBias)
        if surveyRecent { target += BalanceConfig.societyIQSurveyBonus }
        target -= BalanceConfig.societyIQPreemptionCost * preemptions
        target += BalanceConfig.societyIQPortalWeight * Double(state.portalResponsiveness - 1)
        target += timedIQ

        let iq = state.informationQuality
        state.informationQuality = clampInformationQuality(iq + (target - iq) / BalanceConfig.societyIQDriftDivisor)
    }

    /// IQ lives in 5–95. The lanes that add one-off IQ effects to the stock
    /// (`informationShock`, the Square's answers) clamp through this.
    func clampInformationQuality(_ value: Double) -> Double {
        min(BalanceConfig.societyIQMax, max(BalanceConfig.societyIQMin, value))
    }

    /// The band factor every instrument's σ is multiplied by:
    /// 0.4 + 1.2·(1 − IQ/100), 1.0 at IQ 50.
    func readingBandFactor(_ state: SocietyState) -> Double {
        BalanceConfig.societyBandFactorBase + BalanceConfig.societyBandFactorSlope * (1 - state.informationQuality / 100)
    }

    /// The share of a region's suppressed incidents its first secretary
    /// hides from the center (§2.8): 0.15 + 0.02·distortion, +0.1 for a
    /// baron; never a visible one. The Incidents lane's `regimeKnows` roll
    /// reads it.
    func governorHideShare(regionId: String, game: Game) -> Double {
        let distortion = Double(game.statDistortion(for: regionId))
        var share = BalanceConfig.societyRegionalHideBase + BalanceConfig.societyRegionalHidePerDistortion * distortion
        if isRegionalBaron(regionId: regionId, board: NomenklaturaService.shared.board(in: game), game: game) {
            share += BalanceConfig.societyRegionalHideBaron
        }
        return min(0.9, max(0, share))
    }

    /// A survey reports for the turn it ran and is current until the next
    /// step: valid while `turn − reading.turn ≤ 1`. The inherited Year 103
    /// survey (turn 0) is never valid.
    func isSurveyValid(_ reading: SocietyReading, turn: Int) -> Bool {
        reading.instrument == .survey && reading.turn >= 1 && reading.turn >= turn - 1
    }

    // MARK: - Readings (§2.8)

    /// Draw this turn's readings for every instrument due (regional
    /// reports, the Engine and the Portal every turn; the assessment every
    /// four turns or on request; the survey when commissioned). Threads
    /// `var rng = game.rng … game.rng = rng`. Instruments in a fixed order,
    /// then regions in sorted order or segments in `SegmentId.allCases`.
    func drawReadings(_ state: inout SocietyState, inputs: SocietyInputs, game: Game) {
        let turn = game.turnNumber
        let band = readingBandFactor(state)
        var rng = game.rng

        drawRegionalReports(&state, band: band, turn: turn, game: game, rng: &rng)
        drawSentimentEngine(&state, inputs: inputs, band: band, turn: turn, game: game, rng: &rng)
        drawPortal(&state, inputs: inputs, band: band, turn: turn, game: game, rng: &rng)

        if assessmentDue(turn: turn, game: game) {
            drawAssessment(&state, inputs: inputs, band: band, turn: turn, game: game, rng: &rng)
            game.variables.removeValue(forKey: Self.assessmentRequestKey)
        }

        if surveyRequested(state, turn: turn, game: game) {
            if !state.surveyTurns.contains(turn) { state.surveyTurns.append(turn) }
            drawSurvey(&state, band: band, turn: turn, game: game, rng: &rng)
            rollSurveyLeak(state, turn: turn, game: game, rng: &rng)
            game.variables.removeValue(forKey: Self.surveyRequestKey)
        }

        game.rng = rng
    }

    /// Regional reports: regional expressed support, padded by half the
    /// region's statistical distortion and by 2 for an entrenched baron;
    /// σ = 4 + (100 − governor competence)/15. One reading per region.
    private func drawRegionalReports(_ state: inout SocietyState, band: Double, turn: Int, game: Game, rng: inout SeededRNG) {
        let board = NomenklaturaService.shared.board(in: game)
        for regionId in SocietyGeography.zones(in: game) {
            let truth = instrumentRegionalExpressed(state, regionId: regionId, game: game)
            let distortion = Double(game.statDistortion(for: regionId))
            let baron = isRegionalBaron(regionId: regionId, board: board, game: game)
            var bias = BalanceConfig.societyRegionalReportDistortionShare * distortion
            if baron { bias += BalanceConfig.societyRegionalReportBaronPad }
            let competence = governorCompetence(regionId: regionId, game: game)
            let sigma = (BalanceConfig.societyRegionalReportNoise
                         + (100 - competence) / BalanceConfig.societyRegionalReportCompetenceDivisor) * band
            let value = truth + bias + sigma * gaussian(using: &rng)

            let hidden = Int((governorHideShare(regionId: regionId, game: game) * 100).rounded())
            var note = "Padded by the first secretary (\(signed(bias)))"
            if baron { note += ", an entrenched baron" }
            note += "; about \(hidden)% of suppressed incidents never reach the center."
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
            let exposure = max(0.1, BalanceConfig.societyEngineExposure[segment.rawValue] ?? 1)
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
    /// about allies. σ = (3 + 0.15·fear) × (1 + mean interception/100), ×1.5
    /// for the periphery unless the equal-hearing order stands (and again
    /// under a strengthened religious law); retirees and rural complain
    /// less above welfare level 2.
    private func drawPortal(_ state: inout SocietyState, inputs: SocietyInputs, band: Double, turn: Int, game: Game, rng: inout SeededRNG) {
        var bias = BalanceConfig.societyPortalBias
        var filtered = false
        if let office = NomenklaturaService.shared.holder(of: "general_department", in: game),
           office.personalityCorrupt > BalanceConfig.societyPortalFilterCorruption {
            bias += BalanceConfig.societyPortalFilterBias
            filtered = true
        }
        let religiousStrengthened = lawStrengthened("religious_tolerance", game: game)

        for segment in SegmentId.allCases {
            let fields = state[segment]
            var sigma = BalanceConfig.societyPortalNoise + BalanceConfig.societyPortalFearNoise * fields.fear
            sigma *= 1 + meanInterception(for: segment, inputs: inputs) / 100
            var note = "Complainants are the angriest (\(signed(bias))); the fearful stay silent"
            if segment == .periphery {
                if !state.equalHearing {
                    sigma *= BalanceConfig.societyPeripheryPortalNoise
                    note += "; the March is under-read without equal hearing"
                }
                if religiousStrengthened {
                    sigma *= BalanceConfig.societyReligiousLawPortalNoise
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
    /// and grievance per segment, shaded by the Director's ambition
    /// (threat up, support down, ambition/20), +5 on real support when the
    /// Director stands against you (the gap understated), organization seen
    /// only as org·(1 − u/100·(1 − grid/8)); half-width §3's × the band factor.
    /// Fields in the order real, fear, organization, grievance.
    private func drawAssessment(_ state: inout SocietyState, inputs: SocietyInputs, band: Double, turn: Int, game: Game, rng: inout SeededRNG) {
        let service = NomenklaturaService.shared
        let board = service.board(in: game)
        let director = service.holder(of: "first_deputy_protection", in: game)
        let ambitionShade: Double
        var against = false
        if let director {
            ambitionShade = Double(director.personalityAmbitious) / BalanceConfig.societyAssessmentAmbitionDivisor
            if let board {
                against = service.stance(forScore: service.stanceScore(of: director, board: board, game: game)) == .against
            }
        } else {
            // No Director seated: §3's own figure for the shading.
            ambitionShade = inputs.assessmentBias
        }
        let religiousStrengthened = lawStrengthened("religious_tolerance", game: game)
        let gridFactor = 1 - Double(gridLevel(game: game)) / 8
        let halfWidth = inputs.assessmentHalfWidth * band
        let sigma = halfWidth / BalanceConfig.societyReadingBandZ

        for segment in SegmentId.allCases {
            let fields = state[segment]
            let underground = inputs.undergroundShare[segment] ?? 0
            let extremism = (segment == .periphery && religiousStrengthened) ? BalanceConfig.societyReligiousLawAssessmentBias : 0
            let realBias = -ambitionShade + (against ? BalanceConfig.societyAssessmentAgainstGapBias : 0)
            let threatBias = ambitionShade + extremism

            var rows: [(field: SocietyField, truth: Double, bias: Double, note: String)] = []
            var realNote = "The Director shades support down (\(signed(-ambitionShade)))"
            if against { realNote += " and, standing against you, understates the gap (+\(Int(BalanceConfig.societyAssessmentAgainstGapBias)))" }
            realNote += "; wide until the archives are fused."
            rows.append((.realSupport, fields.realSupport, realBias, realNote))
            rows.append((.fear, fields.fear, 0, "The Director's estimate; wide until the archives are fused."))
            var orgNote = "Inflating the threat wins budget (\(signed(threatBias)))"
            orgNote += underground > 0 ? "; the underground is unseen." : "."
            rows.append((.organization, fields.organization * (1 - underground / 100 * gridFactor), threatBias, orgNote))
            rows.append((.grievance, fields.grievance, threatBias,
                         "Inflating the threat wins budget (\(signed(threatBias)))\(extremism > 0 ? "; local chiefs inflate extremism counts" : "")."))

            for row in rows {
                let value = row.truth + row.bias + sigma * gaussian(using: &rng)
                state.readings.append(SocietyReading(
                    turn: turn, instrument: .dataAdministration, field: row.field, segment: segment.rawValue, regionId: nil,
                    value: clampReading(value), halfWidth: halfWidth, biasNote: row.note))
            }
        }
    }

    /// The anonymous survey: real support − 2, σ = (2 + fear/25) × 1.3
    /// (design effect) + 1.5 per other survey in the last 8 turns, − 0.5
    /// under a competent Higher Party School rector. Drawn only when
    /// commissioned this turn.
    private func drawSurvey(_ state: inout SocietyState, band: Double, turn: Int, game: Game, rng: inout SeededRNG) {
        let others = state.surveyTurns.filter { $0 < turn && turn - $0 <= BalanceConfig.societySurveyRepeatWindow }.count
        let rector = NomenklaturaService.shared.holder(of: "party_school", in: game)
        let schoolCut = (rector?.personalityCompetent ?? 0) >= BalanceConfig.societySurveySchoolCompetence
            ? BalanceConfig.societySurveySchoolNoiseCut : 0

        var note = "Anonymous; overstates hidden dissent a little (\(signed(BalanceConfig.societySurveyBias)))"
        if others > 0 { note += "; \(others) other survey\(others == 1 ? "" : "s") in two years dulls the design" }
        note += "."
        for segment in SegmentId.allCases {
            let fields = state[segment]
            var sigma = (BalanceConfig.societySurveyNoise + fields.fear / BalanceConfig.societySurveyFearDivisor)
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

    /// The survey's agent cost (§2.8): a leak at 10% + (100 − network)/10,
    /// +10 when the Higher Party School's rector stands against you. A leak
    /// while national real support is below 45 costs eliteLoyalty −3,
    /// rivalThreat +4 and credibility −2: the rival quotes your numbers.
    private func rollSurveyLeak(_ state: SocietyState, turn: Int, game: Game, rng: inout SeededRNG) {
        let service = NomenklaturaService.shared
        var chance = BalanceConfig.societySurveyLeakBase
            + (100 - clampInt(game.network, 0, 100)) / BalanceConfig.societySurveyLeakNetworkDivisor
        if let rector = service.holder(of: "party_school", in: game), let board = service.board(in: game),
           service.stanceScore(of: rector, board: board, game: game) < BalanceConfig.societySurveyLeakStanceThreshold {
            chance += BalanceConfig.societySurveyLeakStanceBonus
        }
        let roll = Int.random(in: 1...100, using: &rng)
        guard roll <= chance else { return }

        game.variables[Self.surveyLeakKey] = String(turn)
        guard nationalReal(state) < BalanceConfig.societySurveyLeakRealThreshold else { return }
        game.applyStat("eliteLoyalty", change: BalanceConfig.societySurveyLeakEliteLoyalty)
        game.applyStat("rivalThreat", change: BalanceConfig.societySurveyLeakRivalThreat)
        ControlHooks.shockCredibility(BalanceConfig.societySurveyLeakCredibility, reason: "survey leak", game: game)
    }

    // MARK: - Estimates (§2.8, §2.10)

    /// The best current reading of a field: a survey valid this turn, else
    /// the latest assessment, else the cheap instruments; coverage and
    /// restricted are the regime's own figures and show exactly. nil when no
    /// instrument has reported it. `regionId` selects a regional report for
    /// `regionalMood`; for every other field it is ignored, since no
    /// instrument reads a single cell. With no segment the national figure
    /// is the share-weighted mean of the segments that have one.
    func estimate(_ field: SocietyField, segment: SegmentId?, regionId: String?, game: Game) -> SocietyEstimate? {
        let state = self.state(in: game)
        let turn = game.turnNumber

        switch field {
        case .cascadeRisk:
            return SocietyEstimate(
                value: state.cascadeRiskEstimate, halfWidth: state.cascadeRiskBand,
                source: .dataAdministration, turn: turn,
                biasNote: "From the Data Administration's fear and organization estimates and the best reading of private support; never the truth.")
        case .tippingPoint:
            // risk = 100·(1 − X*/20), so X* = 20·(1 − risk/100).
            let value = max(0, 20 * (1 - state.cascadeRiskEstimate / 100))
            return SocietyEstimate(
                value: value, halfWidth: 20 * state.cascadeRiskBand / 100,
                source: .dataAdministration, turn: turn,
                biasNote: "The share of the street at which the crowd feeds itself, from the regime's estimates; never the truth.")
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
    /// and segment a turn (§7.1.6).
    func recordDriver(_ state: inout SocietyState, field: SocietyField, segment: SegmentId?, text: String, game: Game) {
        let turn = game.turnNumber
        let key = segment?.rawValue
        let already = state.drivers.filter { $0.turn == turn && $0.field == field && $0.segment == key }.count
        guard already < 3 else { return }
        state.drivers.append(SocietyDriver(turn: turn, field: field, segment: key, text: text))
    }

    // MARK: - Estimate helpers

    private func segmentEstimate(_ field: SocietyField, segment: SegmentId, state: SocietyState, turn: Int) -> SocietyEstimate? {
        let key = segment.rawValue
        switch field {
        case .coverage:
            return SocietyEstimate(value: state[segment].coverage, halfWidth: 0, source: .dataAdministration, turn: turn,
                                   biasNote: "The regime's own figure; exact.")
        case .restricted:
            return SocietyEstimate(value: state[segment].restricted, halfWidth: 0, source: .dataAdministration, turn: turn,
                                   biasNote: "The regime's own lists; exact.")
        case .realSupport:
            if let survey = latestReading(.survey, field: .realSupport, segment: key, regionId: nil, in: state),
               isSurveyValid(survey, turn: turn) {
                return estimate(from: survey)
            }
            if let assessment = latestReading(.dataAdministration, field: .realSupport, segment: key, regionId: nil, in: state) {
                return estimate(from: assessment)
            }
            // Nothing newer: the stale survey, the inherited Year 103 one included.
            if let survey = latestReading(.survey, field: .realSupport, segment: key, regionId: nil, in: state) {
                return estimate(from: survey)
            }
            return nil
        case .expressedSupport:
            return latestReading(.sentimentEngine, field: .expressedSupport, segment: key, regionId: nil, in: state).map(estimate(from:))
        case .grievance:
            // The fresher of the assessment and the Portal; on a tie the
            // assessment, which has no selection bias.
            let assessment = latestReading(.dataAdministration, field: .grievance, segment: key, regionId: nil, in: state)
            let portal = latestReading(.portal, field: .grievance, segment: key, regionId: nil, in: state)
            switch (assessment, portal) {
            case (let a?, let p?): return estimate(from: p.turn > a.turn ? p : a)
            case (let a?, nil): return estimate(from: a)
            case (nil, let p?): return estimate(from: p)
            case (nil, nil): return nil
            }
        case .fear, .organization:
            return latestReading(.dataAdministration, field: field, segment: key, regionId: nil, in: state).map(estimate(from:))
        case .regionalMood, .cascadeRisk, .tippingPoint:
            return nil
        }
    }

    /// Share-weighted over the segments that have an estimate; the band
    /// combines the segment bands as independent errors.
    private func nationalEstimate(_ field: SocietyField, state: SocietyState, turn: Int) -> SocietyEstimate? {
        var total = 0.0
        var weight = 0.0
        var variance = 0.0
        var source: SocietyInstrument?
        var note = ""
        var oldest = Int.max
        for segment in SegmentId.allCases {
            guard let part = segmentEstimate(field, segment: segment, state: state, turn: turn) else { continue }
            let share = Double(segment.openingShare)
            total += share * part.value
            variance += (share * part.halfWidth) * (share * part.halfWidth)
            weight += share
            if source == nil {
                source = part.source
                note = part.biasNote
            }
            oldest = min(oldest, part.turn)
        }
        guard weight > 0, let source else { return nil }
        return SocietyEstimate(value: total / weight, halfWidth: variance.squareRoot() / weight,
                               source: source, turn: oldest, biasNote: note)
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

    // MARK: - Cadence and requests

    private func assessmentDue(turn: Int, game: Game) -> Bool {
        if turn > 0 && turn % BalanceConfig.societyAssessmentCadence == 0 { return true }
        return game.variables[Self.assessmentRequestKey] == String(turn)
    }

    private func surveyRequested(_ state: SocietyState, turn: Int, game: Game) -> Bool {
        state.surveyTurns.contains(turn) || game.variables[Self.surveyRequestKey] == String(turn)
    }

    /// Preempted incidents in the latest recorded turn, if that turn is this
    /// one or the last (the core appends this turn's incidents after the
    /// IQ step, so in play this is last turn's count).
    private func latestRecordedPreemptions(_ state: SocietyState, turn: Int) -> Int {
        guard let latest = state.incidents.map(\.turn).max(), latest >= turn - 1 else { return 0 }
        return state.incidents.filter { $0.turn == latest && $0.outcome == .preempted }.count
    }

    // MARK: - Truth, board and layer helpers

    /// A region's expressed support as the instruments read it: the zone's
    /// mix over the segments' expressed support; the national figure for a
    /// region outside the geography table and for the bare game's
    /// pseudo-zone, which carries the national shares.
    private func instrumentRegionalExpressed(_ state: SocietyState, regionId: String, game: Game) -> Double {
        guard !game.regions.isEmpty, let mix = SocietyGeography.mix[regionId] else { return nationalExpressed(state) }
        var total = 0.0
        var weight = 0.0
        for segment in SegmentId.allCases {
            let share = mix[segment] ?? 0
            total += share * state[segment].expressedSupport
            weight += share
        }
        return weight > 0 ? total / weight : nationalExpressed(state)
    }

    /// The interception a segment's petitions meet: §5's I_r weighted by
    /// where the segment lives (d[s][r]).
    private func meanInterception(for segment: SegmentId, inputs: SocietyInputs) -> Double {
        let distribution = SocietyGeography.distribution(segment)
        var total = 0.0
        for regionId in distribution.keys.sorted() {
            total += (distribution[regionId] ?? 0) / 100 * (inputs.interception[regionId] ?? 0)
        }
        return total
    }

    private func governorCompetence(regionId: String, game: Game) -> Double {
        if let governor = game.regions.first(where: { $0.regionId == regionId })?.governor {
            return Double(governor.competence)
        }
        return BalanceConfig.societyVacantGovernorCompetence
    }

    private func isRegionalBaron(regionId: String, board: NomenklaturaBoard?, game: Game) -> Bool {
        guard let board, let post = NomenklaturaCatalog.posts.first(where: { $0.regionId == regionId }) else { return false }
        return NomenklaturaService.shared.isBaron(postId: post.id, board: board, game: game)
    }

    private func lawStrengthened(_ lawId: String, game: Game) -> Bool {
        game.laws.first(where: { $0.lawId == lawId })?.lawCurrentState == .strengthened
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

    private func clampInt(_ value: Int, _ low: Int, _ high: Int) -> Int {
        min(high, max(low, value))
    }

    /// "+3", "−2", "0" for a bias shown in words.
    private func signed(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        if rounded > 0 { return "+\(rounded)" }
        if rounded < 0 { return "−\(-rounded)" }
        return "0"
    }
}
