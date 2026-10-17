//
//  SocietyService+Levers.swift
//  Nomenklatura
//
//  P1 lane: Levers (design §2.9). Owns the society levers the Grid's
//  Society screen and the harness's `nextSocietyMove` play through
//  `apply(_:game:)`: the welfare level, targeted benefits, the survey and
//  the assessment request, Portal responsiveness and the equal-hearing
//  order (ruling R2); the Year 99 reassessment, proposed through
//  `proposeYear99Reassessment` and resolved at the Standing Committee through
//  `resolveAgendaItem` (as are welfare levels 0 and 4); and
//  `upkeepBreakdown`, the "Society" share of the Stability Maintenance
//  line that processEconomy charges a turn later (the Engine, benefits,
//  enforcement, dispersal, the Portal, compensation). One-off costs (the
//  survey, the Square's answers) are charged when signed or answered.
//
//  Money and points. `apply` spends treasury itself and refuses when the
//  treasury is short, spending nothing. It spends NO directive points: the
//  Grid's `GridOrderService.sign` (another lane) charges the DP before it
//  calls `apply` and refunds on a refusal; until that service lands, nobody
//  charges the point. The same holds for the sponsor's AP on the
//  reassessment, which the Grid's law path charges.
//
//  Doors. Lever effects on segment fields go through §2's own doors where
//  one exists: `grievanceShock` impulses for the welfare cut and the
//  benefit's cliff, `informationShock` for the reassessment's IQ, timed
//  target terms (ruling R15) for the benefit's relief, seepage, bought
//  answers and IQ cost, `thresholdShifts` for θ. The three one-off field
//  changes with no impulse kind of their own (the reassessment's injustice
//  relief and real +3, the revoked order's periphery injustice) are written
//  to the segment stocks here, inside §2, clamped; LANE-NOTES asks for a
//  kind that carries them.
//
//  The assembly and religious laws' effects are read by the other lanes
//  from `game.laws` (and `societyAssemblyLawEffects` /
//  `societyReligiousLawEffects`); this file bills their upkeep only.
//

import Foundation

// MARK: - Lever ledger

/// Lever bookkeeping `SocietyState` has no field for yet: the turn Year 99
/// was reassessed (compensation, the survey's halved fear term, the
/// anniversary), the turns an assessment was requested (the instruments lane
/// draws one that step) and the turns a survey leaked (the leak document).
/// Kept under its own `game.variables` key, behind the accessors below, so
/// moving it onto `SocietyState` is a one-line change here.
struct SocietyLeverLedger: Codable, Equatable {
    var year99ReassessedTurn: Int? = nil
    var assessmentRequestTurns: [Int] = []
    var surveyLeakTurns: [Int] = []
}

extension SocietyService {

    static let leverLedgerKey = "society_levers"

    /// The ids a society agenda item carries in `relatedLeverId`
    /// (`lever:society.<leverId>:none:<turn>`).
    static let leverPrefix = "society"
    static let reassessLeverId = "reassess_year99"
    static func welfareLeverId(_ level: Int) -> String { "welfare_\(level)" }

    func leverLedger(in game: Game) -> SocietyLeverLedger {
        guard let raw = game.variables[Self.leverLedgerKey],
              let data = raw.data(using: .utf8),
              let ledger = try? JSONDecoder().decode(SocietyLeverLedger.self, from: data) else {
            return SocietyLeverLedger()
        }
        return ledger
    }

    func saveLeverLedger(_ ledger: SocietyLeverLedger, in game: Game) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(ledger),
              let raw = String(data: data, encoding: .utf8) else { return }
        game.variables[Self.leverLedgerKey] = raw
    }

    // MARK: - Moves (§2.9, §2.10)

    /// Execute a lever (the UI's and the harness's path, after
    /// GridOrderService.sign has taken the directive point). Returns false
    /// when the move is not available or affordable; a refused move spends
    /// nothing. Never called while the step runs: each move loads the saved
    /// state, changes it and saves once, queuing its own impulses and terms
    /// on that copy so no write is lost.
    @discardableResult
    func apply(_ move: SocietyMove, game: Game) -> Bool {
        switch move {
        case .welfare(let level):
            return applyWelfare(level, game: game)
        case .benefit(let segment):
            return applyBenefit(segment, game: game)
        case .survey:
            return applySurvey(game: game)
        case .assessment:
            return applyAssessment(game: game)
        case .portal(let responsiveness):
            return applyPortal(responsiveness, game: game)
        case .equalHearing(let on):
            return applyEqualHearing(on, game: game)
        }
    }

    // Welfare level 0–4 (start 2). Levels 1–3 take effect at once; 0 and 4
    // go to the Standing Committee and take effect when the vote carries.

    private func applyWelfare(_ level: Int, game: Game) -> Bool {
        guard (0...4).contains(level) else { return false }
        var state = self.state(in: game)
        guard level != state.welfareLevel else { return false }
        if BalanceConfig.societyWelfareVoteLevels.contains(level) {
            return proposeWelfareLevel(level, game: game)
        }
        setWelfareLevel(level, state: &state, game: game)
        save(state, in: game)
        return true
    }

    /// Set the level and reset the clock; each cut is a `grievanceShock` for
    /// retirees and rural (§2.9), queued on the working copy.
    private func setWelfareLevel(_ level: Int, state: inout SocietyState, game: Game) {
        let previous = state.welfareLevel
        state.welfareLevel = level
        state.welfareTurnsAtLevel = 0
        if level < previous {
            let weights: [String: Double] = [SegmentId.retirees.rawValue: 1, SegmentId.rural.rawValue: 1]
            state.pendingImpulses.append(SocietyImpulse(
                kind: .grievanceShock, segmentWeights: weights, regionId: nil,
                intensity: BalanceConfig.societyWelfareCutShock, visible: false, source: "welfare_cut"))
            recordDriver(&state, field: .grievance, segment: .retirees,
                         text: "The social budget was cut to level \(level)", game: game)
            recordDriver(&state, field: .grievance, segment: .rural,
                         text: "The social budget was cut to level \(level)", game: game)
        }
    }

    /// Put an extreme welfare level to the vote: one pending welfare item at a time.
    private func proposeWelfareLevel(_ level: Int, game: Game) -> Bool {
        guard let committee = game.standingCommittee else { return false }
        var agenda = committee.pendingAgenda
        guard !agenda.contains(where: { societyLeverId(of: $0)?.hasPrefix("welfare_") == true }) else {
            return false
        }
        let title = level == 0 ? "Social Budget: austerity" : "Social Budget: a broad floor"
        let description = level == 0
            ? "Cut the social programs to the austerity floor (welfare level 0). Pensions and rural clinics are paid last."
            : "Raise the social programs to a broad floor for every household (welfare level 4), at nearly twice today's cost."
        var item = CommitteeAgendaItem(
            title: title,
            description: description,
            category: .policy,
            priority: .important,
            sponsorId: nil,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = LeverAgendaId.make(prefix: Self.leverPrefix, leverId: Self.welfareLeverId(level),
                                                 targetKey: nil, turn: game.turnNumber)
        agenda.append(item)
        committee.pendingAgenda = agenda
        return true
    }

    /// The multiplier `calculateSocialPrograms` applies for the current
    /// welfare level (the removals lane reads it inside processEconomy).
    func welfareCostMultiplier(game: Game) -> Double {
        let table = BalanceConfig.societyWelfareCostMultipliers
        guard !table.isEmpty else { return 1 }
        let level = leverClamp(state(in: game).welfareLevel, 0, table.count - 1)
        return table[level]
    }

    // Targeted benefit: one segment, six turns, at most two at once.

    private func applyBenefit(_ segment: SegmentId, game: Game) -> Bool {
        let turn = game.turnNumber
        var state = self.state(in: game)
        // Entries past their cliff window are dead weight (the tick removes
        // them in play; a safety net for a save the tick never reached).
        state.benefits.removeAll { $0.untilTurn + 1 < turn }
        let active = state.benefits.filter { $0.untilTurn >= turn }
        guard active.count < BalanceConfig.societyBenefitMax else { return false }
        guard !active.contains(where: { $0.segment == segment.rawValue }) else { return false }

        let until = turn + max(1, BalanceConfig.societyBenefitTurns) - 1
        state.benefits.append(SocietyBenefit(segment: segment.rawValue, startedTurn: turn, untilTurn: until))

        // The effects, as one timed target term (ruling R15): the relief,
        // scaled by delivery; the recipients' bought answers; the seepage
        // into every other segment that is already aggrieved, judged at
        // signing; the IQ cost while it runs. The dynamics lane applies it.
        let gDiv = BalanceConfig.societyLeverGrievanceDriftDivisor
        let fDiv = BalanceConfig.societyLeverFalsificationDriftDivisor
        var segments: [String: SocietyTermDelta] = [:]
        var recipients = SocietyTermDelta()
        recipients.grievance = -BalanceConfig.societyBenefitRelief * benefitDelivery(for: segment, game: game) * gDiv
        recipients.expressed = BalanceConfig.societyBenefitFalsification * fDiv
        segments[segment.rawValue] = recipients
        for other in SegmentId.allCases where other != segment {
            guard state[other].grievance >= BalanceConfig.societyBenefitSeepageGrievanceFloor else { continue }
            var seepage = SocietyTermDelta()
            seepage.grievance = BalanceConfig.societyBenefitSeepage * gDiv
            segments[other.rawValue] = seepage
        }
        let term = SocietyTimedTerm(source: Self.benefitTermSource(segment), segments: segments,
                                    iq: -BalanceConfig.societyBenefitIQ, untilTurn: until)
        state.timedTerms[term.source] = term
        recordDriver(&state, field: .grievance, segment: segment,
                     text: "A targeted benefit for \(segment.displayName.lowercased()) began", game: game)
        save(state, in: game)
        return true
    }

    static func benefitTermSource(_ segment: SegmentId) -> String { "benefit_\(segment.rawValue)" }

    /// Delivery × (0.5 + the mean competence of the segment's first
    /// secretaries / 100), the mean weighted by where the segment lives;
    /// 1.0 where no first secretary is seated (an average office).
    func benefitDelivery(for segment: SegmentId, game: Game) -> Double {
        let distribution = SocietyGeography.distribution(segment)
        var weighted = 0.0
        var weight = 0.0
        for region in game.regions.sorted(by: { $0.regionId < $1.regionId }) {
            guard let governor = region.governor, let share = distribution[region.regionId], share > 0 else { continue }
            weighted += share * Double(governor.competence)
            weight += share
        }
        let competence = weight > 0 ? weighted / weight : 50
        return BalanceConfig.societyBenefitDeliveryBase + competence / 100
    }

    /// The benefits still running this turn, in signing order.
    func activeBenefits(game: Game) -> [SocietyBenefit] {
        let turn = game.turnNumber
        return state(in: game).benefits.filter { $0.untilTurn >= turn }
    }

    // The anonymous survey: 1 DP (the Grid's) and treasury now, a four-turn
    // cooldown, the reading drawn by the instruments lane this step, and a
    // leak roll at commission.

    private func applySurvey(game: Game) -> Bool {
        let turn = game.turnNumber
        var state = self.state(in: game)
        if let last = state.surveyTurns.max(), turn - last < BalanceConfig.societySurveyCooldown {
            return false
        }
        let cost = BalanceConfig.societySurveyCost
        guard game.treasury >= cost else { return false }
        if cost > 0 { game.applyStat("treasury", change: -cost) }
        state.surveyTurns.append(turn)

        // The leak: 10% + (100 − network)/10 %, +10 when the Party School's
        // rector stands against you. One draw, in the house pattern.
        var chance = BalanceConfig.societySurveyLeakBase
            + Double(100 - game.network) / BalanceConfig.societySurveyLeakNetworkDivisor / 100
        let service = NomenklaturaService.shared
        if let rector = service.holder(of: "party_school", in: game), let board = service.board(in: game),
           service.stanceScore(of: rector, board: board, game: game) < BalanceConfig.societySurveyLeakStanceThreshold {
            chance += BalanceConfig.societySurveyLeakStanceBonus
        }
        var rng = game.rng
        let roll = Double.random(in: 0..<1, using: &rng)
        game.rng = rng

        if roll < leverClamp(chance, 0, 1) {
            var ledger = leverLedger(in: game)
            ledger.surveyLeakTurns.append(turn)
            ledger.surveyLeakTurns.removeAll { $0 < turn - SocietyState.keptTurns }
            saveLeverLedger(ledger, in: game)
            if nationalReal(state) < BalanceConfig.societySurveyLeakRealThreshold {
                game.applyStat("eliteLoyalty", change: BalanceConfig.societySurveyLeakEliteLoyalty)
                game.applyStat("rivalThreat", change: BalanceConfig.societySurveyLeakRivalThreat)
                ControlHooks.shockCredibility(BalanceConfig.societySurveyLeakCredibility, reason: "survey_leak", game: game)
                recordDriver(&state, field: .realSupport, segment: nil,
                             text: "The survey leaked; the rival quotes its numbers at the plenum", game: game)
            } else {
                recordDriver(&state, field: .realSupport, segment: nil,
                             text: "The survey leaked, but its numbers embarrassed nobody", game: game)
            }
        }
        save(state, in: game)
        return true
    }

    /// Whether a survey leaked on a turn (the instruments lane's leak document).
    func surveyLeaked(turn: Int, game: Game) -> Bool {
        leverLedger(in: game).surveyLeakTurns.contains(turn)
    }

    // A Data Administration assessment on request: 1 DP (the Grid's) and
    // the Director's reliance; the instruments lane draws it this step.

    private func applyAssessment(game: Game) -> Bool {
        let turn = game.turnNumber
        var ledger = leverLedger(in: game)
        guard !ledger.assessmentRequestTurns.contains(turn) else { return false }
        ledger.assessmentRequestTurns.append(turn)
        ledger.assessmentRequestTurns.removeAll { $0 < turn - SocietyState.keptTurns }
        saveLeverLedger(ledger, in: game)
        ControlHooks.addReliance(postId: "first_deputy_protection",
                                 amount: BalanceConfig.societyAssessmentReliance, game: game)
        return true
    }

    /// Whether an assessment was requested on a turn, so the instruments
    /// lane draws one that step besides the free one every four turns.
    func assessmentRequested(turn: Int, game: Game) -> Bool {
        leverLedger(in: game).assessmentRequestTurns.contains(turn)
    }

    // Portal responsiveness r 0–3 (ruling R2): the share of petitions answered.

    private func applyPortal(_ responsiveness: Int, game: Game) -> Bool {
        guard (0...3).contains(responsiveness) else { return false }
        var state = self.state(in: game)
        let previous = state.portalResponsiveness
        guard responsiveness != previous else { return false }
        state.portalResponsiveness = responsiveness
        if responsiveness > previous {
            // Governors lose their filter: complaints about them now reach
            // the center, and every seated first secretary minds it.
            let loss = (responsiveness - previous) * BalanceConfig.societyPortalGovernorDisposition
            let service = NomenklaturaService.shared
            for post in NomenklaturaCatalog.posts(in: .regions) {
                guard let secretary = service.holder(of: post.id, in: game) else { continue }
                secretary.disposition = leverClamp(secretary.disposition - loss, -100, 100)
            }
        }
        save(state, in: game)
        return true
    }

    /// The answer rate a at responsiveness r (`societyPortalAnswerRates`).
    static func portalAnswerRate(_ responsiveness: Int) -> Double {
        let table = BalanceConfig.societyPortalAnswerRates
        guard !table.isEmpty else { return 0 }
        return table[leverClamp(responsiveness, 0, table.count - 1)]
    }

    /// The Portal's current answer rate: the petition weight is ×(4a + 1)/2
    /// (§2.6), the credibility pressure and §5's interception read r itself.
    func portalAnswerRate(game: Game) -> Double {
        Self.portalAnswerRate(state(in: game).portalResponsiveness)
    }

    /// The Portal's upkeep a turn at responsiveness r (`societyPortalUpkeep`).
    static func portalUpkeep(_ responsiveness: Int) -> Double {
        let table = BalanceConfig.societyPortalUpkeep
        guard !table.isEmpty else { return 0 }
        return table[leverClamp(responsiveness, 0, table.count - 1)]
    }

    /// `protestLearning` after one step (§2.9): PL·(1 − decay) + 3 per
    /// concession applied this step + 0.5·max(0, r − 1), clamped 0–100. The
    /// dynamics lane applies it in step 1.
    func nextProtestLearning(_ current: Double, concessionsApplied: Int, responsiveness: Int) -> Double {
        let next = current * (1 - BalanceConfig.societyProtestLearningDecay)
            + BalanceConfig.societyProtestLearningPerConcession * Double(max(0, concessionsApplied))
            + BalanceConfig.societyPortalLearning * Double(max(0, responsiveness - 1))
        return leverClamp(next, 0, 100)
    }

    /// The share of a segment's wronged who complain through the Portal;
    /// the periphery's rises ×1.5 under the equal-hearing order (§5.4 reads it).
    func complaintPropensity(_ segment: SegmentId, game: Game) -> Double {
        var propensity = BalanceConfig.societyComplaintPropensity[segment.rawValue] ?? 0
        if segment == .periphery, state(in: game).equalHearing {
            propensity *= BalanceConfig.societyEqualHearingComplaintMultiplier
        }
        return leverClamp(propensity, 0, 1)
    }

    // The equal-hearing order: petitions in the minority language and from
    // the March are handled like any other.

    private func applyEqualHearing(_ on: Bool, game: Game) -> Bool {
        var state = self.state(in: game)
        guard on != state.equalHearing else { return false }
        state.equalHearing = on
        if on {
            if let border = NomenklaturaService.shared.holder(of: "region_border", in: game) {
                border.disposition = leverClamp(border.disposition - BalanceConfig.societyEqualHearingDisposition, -100, 100)
            }
            if let oldGuard = game.factions.first(where: { $0.factionId == "old_guard" }) {
                oldGuard.playerStanding = leverClamp(oldGuard.playerStanding - BalanceConfig.societyEqualHearingStanding, 0, 100)
            }
        } else {
            // Revoking it after it stood is read as a verdict on the March.
            var periphery = state[.periphery]
            periphery.injustice = leverClamp(periphery.injustice + BalanceConfig.societyEqualHearingRevokeInjustice, 0, 100)
            state[.periphery] = periphery
            recordDriver(&state, field: .grievance, segment: .periphery,
                         text: "The equal-hearing order was revoked", game: game)
        }
        save(state, in: game)
        return true
    }

    // MARK: - Reassess Year 99 (once)

    /// Sponsor the reassessment (1 AP, charged by the Grid's law path): an
    /// agenda item the next Standing Committee meeting votes on, resolved
    /// by `resolveAgendaItem`. False when it was reassessed already, is
    /// pending, or there is no committee.
    @discardableResult
    func proposeYear99Reassessment(game: Game) -> Bool {
        guard let committee = game.standingCommittee else { return false }
        guard state(in: game).memoryFloorActive, leverLedger(in: game).year99ReassessedTurn == nil else { return false }
        var agenda = committee.pendingAgenda
        guard !agenda.contains(where: { societyLeverId(of: $0) == Self.reassessLeverId }) else { return false }
        var item = CommitteeAgendaItem(
            title: "Reassess the verdict on Year 99",
            description: "Rehabilitate the Red Pass Spring's protesters, compensate their families and lift the verdict the Predecessor's camp passed. The camp that cleared the square will not forgive it.",
            category: .policy,
            priority: .critical,
            sponsorId: nil,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = LeverAgendaId.make(prefix: Self.leverPrefix, leverId: Self.reassessLeverId,
                                                 targetKey: nil, turn: game.turnNumber)
        agenda.append(item)
        committee.pendingAgenda = agenda
        return true
    }

    /// The turn Year 99 was reassessed, or nil while the verdict stands.
    func year99ReassessedTurn(game: Game) -> Int? {
        leverLedger(in: game).year99ReassessedTurn
    }

    /// Whether the survey's fear term is halved this turn (8 turns after the
    /// reassessment; the instruments lane reads it).
    func surveyFearTermHalved(game: Game) -> Bool {
        guard let reassessed = year99ReassessedTurn(game: game) else { return false }
        let turns = Int(BalanceConfig.societyReassessmentEffects["surveyFearHalvedTurns"] ?? 8)
        return game.turnNumber - reassessed < turns
    }

    /// §2.9's row, once the vote carried.
    private func applyYear99Reassessment(game: Game) {
        let turn = game.turnNumber
        var state = self.state(in: game)
        guard state.memoryFloorActive else { return }
        let effects = BalanceConfig.societyReassessmentEffects
        func effect(_ key: String, _ fallback: Double) -> Double { effects[key] ?? fallback }

        // The Year-99 memory floors lift; injustice relief and real +3 for
        // the segments the Spring marked, written to the stocks (see the
        // header); falsification is left where it was.
        state.memoryFloorActive = false
        let injustice = effect("injustice", -10)
        let real = effect("real", 3)
        for segment in SegmentId.allCases where [.urbanMiddle, .workers, .youth].contains(segment) {
            var fields = state[segment]
            fields.injustice = leverClamp(fields.injustice + injustice, 0, 100)
            fields.realSupport = leverClamp(fields.realSupport + real, 0, 100)
            fields.expressedSupport = leverClamp(fields.expressedSupport + real, 0, 100)
            state[segment] = fields
            recordDriver(&state, field: .realSupport, segment: segment,
                         text: "The verdict on Year 99 was reassessed", game: game)
        }

        // θ −5 for 6 turns, and IQ +5 (people talk) through the shock door.
        let thetaTurns = max(1, Int(effect("thetaTurns", 6)))
        state.thresholdShifts.append(ThresholdShift(segment: nil, amount: effect("theta", -5), untilTurn: turn + thetaTurns - 1))
        let everyone = Dictionary(uniqueKeysWithValues: SegmentId.allCases.map { ($0.rawValue, 1.0) })
        state.pendingImpulses.append(SocietyImpulse(kind: .informationShock, segmentWeights: everyone, regionId: nil,
                                                    intensity: effect("iq", 5), visible: false, source: Self.reassessLeverId))

        // The Predecessor's camp pays: his stance, his faction's, the Deputy
        // General Secretary who cleared the square, and the apparatus's mood.
        let predecessorLoss = Int(effect("predecessorDisposition", -30))
        let factionLoss = Int(effect("predecessorFactionDisposition", -10))
        let deputyLoss = Int(effect("deputyDisposition", -20))
        let predecessor = game.characters.first { $0.templateId == NomenklaturaCatalog.predecessorTemplateId }
        if let predecessor {
            predecessor.disposition = leverClamp(predecessor.disposition + predecessorLoss, -100, 100)
            if let factionId = predecessor.factionId {
                for member in game.characters.sorted(by: { $0.templateId < $1.templateId })
                where member.factionId == factionId && member.id != predecessor.id && member.isActive {
                    member.disposition = leverClamp(member.disposition + factionLoss, -100, 100)
                }
            }
        }
        if let deputy = NomenklaturaService.shared.holder(of: "deputy_gs", in: game), deputy.id != predecessor?.id {
            deputy.disposition = leverClamp(deputy.disposition + deputyLoss, -100, 100)
        }
        game.applyStat("eliteLoyalty", change: Int(effect("eliteLoyalty", -10)))

        var ledger = leverLedger(in: game)
        ledger.year99ReassessedTurn = turn
        saveLeverLedger(ledger, in: game)
        save(state, in: game)
    }

    // MARK: - Agenda items (§2.9, ruling R21)

    /// The society lever id (`welfare_0`, `welfare_4`, `reassess_year99`) an
    /// agenda item carries, or nil for any other item.
    func societyLeverId(of item: CommitteeAgendaItem) -> String? {
        for id in [item.relatedLeverId, item.id].compactMap({ $0 }) {
            if let parsed = LeverAgendaId.parseAny(id), parsed.prefix == Self.leverPrefix {
                return parsed.leverId
            }
        }
        return nil
    }

    /// A society agenda item put to the vote (welfare levels 0 and 4, the
    /// reassessment) has been decided at `completeMeeting`. A defeated item
    /// closes its books: the sponsor's point was its price.
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard passed, let leverId = societyLeverId(of: item) else { return }
        if leverId == Self.reassessLeverId {
            applyYear99Reassessment(game: game)
            return
        }
        if leverId.hasPrefix("welfare_"), let level = Int(leverId.dropFirst("welfare_".count)),
           (0...4).contains(level) {
            var state = self.state(in: game)
            guard level != state.welfareLevel else { return }
            setWelfareLevel(level, state: &state, game: game)
            save(state, in: game)
        }
    }

    // MARK: - Per-step bookkeeping

    /// The levers' own turn bookkeeping: the welfare clock and its
    /// re-centering, the benefit watch list (+0.3 a turn while a benefit
    /// runs) and the cliff (`grievanceShock` on the recipients the step
    /// after a benefit ends, queued on the working copy so it lands this
    /// step), and the retirement of ended benefits. Call once per step, in
    /// step 1 before `applyPendingImpulsesAndTerms`; processTurn (the
    /// integrator's) does not call it yet (LANE-NOTES).
    func tickLevers(_ state: inout SocietyState, game: Game) {
        let turn = game.turnNumber

        state.welfareTurnsAtLevel += 1
        if state.welfareLevel >= 3, state.welfareTurnsAtLevel == BalanceConfig.societyWelfareExpectationTurns {
            state.welfareExpectation += BalanceConfig.societyWelfareExpectation
        }

        var running: [SocietyBenefit] = []
        for benefit in state.benefits {
            if benefit.untilTurn >= turn {
                state.benefitWatch[benefit.segment, default: 0] += BalanceConfig.societyBenefitWatch
                running.append(benefit)
            } else if let segment = SegmentId(rawValue: benefit.segment) {
                state.pendingImpulses.append(.on(segment, kind: .grievanceShock,
                                                 intensity: BalanceConfig.societyBenefitCliff,
                                                 visible: false, source: "benefit_cliff"))
                recordDriver(&state, field: .grievance, segment: segment,
                             text: "The targeted benefit for \(segment.displayName.lowercased()) ended", game: game)
            }
        }
        state.benefits = running
    }

    // MARK: - The Society share of Stability Maintenance (§2.10, 8.2.6)

    /// The "Society" lines of the Stability Maintenance bill, a pure function
    /// of the saved state (§2.10): the Engine 0.5, the Portal's
    /// responsiveness and equal hearing, each targeted benefit,
    /// religious-law enforcement, assembly-law dispersal (0.5 plus 0.2 per
    /// visible protest or riot last turn) and the Year 99 compensation.
    /// processEconomy charges the sum in step 2c″ a turn later (the removals
    /// lane); nothing here writes treasury. 0.8 at the opening.
    func upkeepBreakdown(game: Game) -> [(label: String, amount: Double)] {
        let turn = game.turnNumber
        let state = self.state(in: game)
        var lines: [(label: String, amount: Double)] = []

        if BalanceConfig.societyEngineUpkeep > 0 {
            lines.append(("Sentiment Engine", BalanceConfig.societyEngineUpkeep))
        }

        let responsiveness = leverClamp(state.portalResponsiveness, 0, 3)
        let portal = Self.portalUpkeep(responsiveness)
        if portal > 0 {
            lines.append(("Petition Portal (responsiveness \(responsiveness))", portal))
        }
        if state.equalHearing, BalanceConfig.societyEqualHearingUpkeep > 0 {
            lines.append(("Equal-hearing order", BalanceConfig.societyEqualHearingUpkeep))
        }

        for benefit in state.benefits where benefit.untilTurn >= turn {
            guard let segment = SegmentId(rawValue: benefit.segment) else { continue }
            let amount = BalanceConfig.societyBenefitCostPerShare * Double(segment.openingShare)
            if amount > 0 {
                lines.append(("Targeted benefit: \(segment.displayName.lowercased())", amount))
            }
        }

        if lawState("religious_tolerance", game: game) == .strengthened {
            let enforcement = BalanceConfig.societyReligiousLawEffects["strengthened.enforcementUpkeep"] ?? 1.0
            if enforcement > 0 { lines.append(("Religious enforcement", enforcement)) }
        }

        if lawState("assembly_rights", game: game) == .strengthened {
            let base = BalanceConfig.societyAssemblyLawEffects["strengthened.dispersalUpkeep"] ?? 0.5
            let perIncident = BalanceConfig.societyAssemblyLawEffects["strengthened.dispersalPerIncident"] ?? 0.2
            let dispersed = state.incidents.filter {
                $0.turn == turn - 1 && $0.outcome == .visible && ($0.type == .protest || $0.type == .riot)
            }.count
            let amount = base + perIncident * Double(dispersed)
            if amount > 0 { lines.append(("Assembly dispersal", amount)) }
        }

        if let reassessed = leverLedger(in: game).year99ReassessedTurn {
            let turns = Int(BalanceConfig.societyReassessmentEffects["compensationTurns"] ?? 4)
            let perTurn = BalanceConfig.societyReassessmentEffects["compensationPerTurn"] ?? 2
            if turn - reassessed < turns, perTurn > 0 {
                lines.append(("Year 99 compensation", perTurn))
            }
        }

        return lines
    }

    /// The Society share as one number.
    func upkeepTotal(game: Game) -> Double {
        upkeepBreakdown(game: game).reduce(0) { $0 + $1.amount }
    }

    private func lawState(_ lawId: String, game: Game) -> LawState? {
        game.law(withId: lawId)?.lawCurrentState
    }
}

// MARK: - Helpers

private func leverClamp<T: Comparable>(_ value: T, _ low: T, _ high: T) -> T {
    min(max(value, low), high)
}
