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
//  line that processEconomy charges (the Engine, the Portal, equal hearing,
//  benefits, enforcement, dispersal, compensation, the Common Cause
//  stipends). One-off costs (the survey, the Square's answers) are charged
//  when signed or answered.
//
//  Money and points. `apply` spends treasury itself and refuses when the
//  treasury is short, spending nothing. It spends NO directive points: the
//  Grid's `GridOrderService.sign` (another lane) charges the point before it
//  calls `apply` and refunds it on a refusal; until that service lands,
//  nobody charges it. The sponsor's AP for the reassessment is the Grid's
//  law path's in the same way. `leverRefusal(_:game:)` is the one gate:
//  `apply` refuses exactly when it returns a reason.
//
//  Doors. Lever effects on segments go through §2's doors: `enqueue` for
//  the welfare cut and the reassessment's IQ (`informationShock`, which the
//  dynamics lane alone lands on the stock); `setTimedTerm` for the
//  benefit's relief, seepage, bought answers and IQ cost (ruling R15);
//  `thresholdShifts` for θ. The dynamics lane applies them. Two
//  owner-internal exceptions, both inside §2:
//  - Three one-off changes have no impulse kind that carries them alone
//    (the reassessment's injustice −10 and real +3, the revoked order's
//    periphery injustice +2). They are written to the segment stocks
//    between steps, clamped, falsification held; no step runs before the
//    next one reads them, so they land exactly as a one-off impulse would.
//  - `tickLevers` runs inside the step, before the queue is landed, so it
//    appends its impulses (the watch list, the cliff, the religious
//    register) to the working copy's queue and writes the benefits' terms
//    to the working copy's `timedTerms`: through `enqueue` they would wait
//    a step (the active-copy rule, §8.2.3).
//
//  The assembly and religious laws (§2.9's rows) are read by their owners
//  through `assemblyLawEffect` / `religiousLawEffect`, one resolver over
//  `societyAssemblyLawEffects` / `societyReligiousLawEffects` for every
//  state. This file bills their upkeep, and `tickLevers` applies the rows'
//  own one-offs and per-turn costs that no other step owns (the register,
//  standing abroad, reliance, the padded police overtime, the elite's
//  loosening cost, the judgment entry).
//
//  RNG: one `game.rng` draw per commissioned survey (the leak), threaded in
//  the house pattern, at commission. Nothing else here draws.
//

import Foundation

// MARK: - Lever ledger

/// Lever bookkeeping `SocietyState` has no field for: the turn Year 99 was
/// reassessed (compensation, the survey's halved fear term), the turns an
/// assessment was requested, the Portal and equal-hearing settings in force
/// before this turn's change, and the two laws' states in force during the
/// last step, so their upkeep is billed a turn late like every other order
/// (§8.2.3) and their one-offs fire once. Kept under its own
/// `game.variables` key behind `leverLedger(in:)` / `saveLeverLedger`, so
/// moving it onto `SocietyState` is a local change. Every field is optional
/// so a ledger saved before a field existed still decodes.
///
/// The Instruments lane reads `year99ReassessedTurn` and
/// `assessmentRequestTurns` by these names (its decoding view); the
/// contract is `assessmentRequested(turn:game:)` / `surveyFearTermHalved`.
struct SocietyLeverLedger: Codable, Equatable {
    var year99ReassessedTurn: Int? = nil
    /// Turns an assessment on request was signed (the last 12 turns).
    var assessmentRequestTurns: [Int]? = nil
    var portalChangedTurn: Int? = nil
    var portalBefore: Int? = nil
    var equalHearingChangedTurn: Int? = nil
    var equalHearingBefore: Bool? = nil
    /// The turn the standing order was issued; a revocation on a later turn
    /// is read as a verdict on the March.
    var equalHearingIssuedTurn: Int? = nil
    /// The two §2 laws' states (law id → `LawState` raw value) as
    /// `tickLevers` found them in the step of `lawsInForceTurn`.
    var lawsInForce: [String: String]? = nil
    var lawsInForceTurn: Int? = nil
}

extension SocietyService {

    static let leverLedgerKey = "society_levers"

    /// Agenda items carry `lever:society.<leverId>:none:<turn>` in `relatedLeverId`.
    static let leverPrefix = "society"
    static let reassessLeverId = "reassess_year99"
    static let welfareLeverIdPrefix = "welfare_"
    static func welfareLeverId(_ level: Int) -> String { "\(welfareLeverIdPrefix)\(level)" }

    /// The turn a commissioned survey leaked; §7's leak document reads it
    /// (`surveyLeaked(turn:game:)`).
    static let leverSurveyLeakKey = "society_survey_leak_turn"

    /// Impulse and term sources this lane sends. The watch list's source
    /// names a benefit, so the dynamics lane books it on `benefitWatch`; the
    /// register's does not, so it lands on `lawList`.
    static let welfareCutSource = "welfare_cut"
    static let benefitWatchSource = "benefit_watch"
    static let benefitCliffSource = "benefit_cliff"
    static let religiousRegisterSource = "religious_register"
    static func benefitTermSource(_ segment: SegmentId) -> String { "benefit_\(segment.rawValue)" }

    /// The two laws §2.9 owns.
    static let assemblyLawId = "assembly_rights"
    static let religiousLawId = "religious_tolerance"
    /// The man who sealed the square in Year 99 (§1.4's cast, today's Deputy
    /// General Secretary). The reassessment's −20 stance follows him, not
    /// whoever holds the post when the vote carries.
    static let year99SquareTemplateId = "ozols"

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

    /// Execute a lever: the UI's and the harness's path, after
    /// `GridOrderService.sign` has taken the directive point (see the header;
    /// this function charges none). Returns false, spending nothing, when
    /// `leverRefusal` gives a reason. Called between steps: each move loads
    /// the saved state, changes its own fields and saves once, then sends its
    /// impulses and terms through `enqueue` / `setTimedTerm`.
    @discardableResult
    func apply(_ move: SocietyMove, game: Game) -> Bool {
        guard leverRefusal(move, game: game) == nil else { return false }
        switch move {
        case .welfare(let level):
            applyWelfare(level, game: game)
        case .benefit(let segment):
            applyBenefit(segment, game: game)
        case .survey:
            applySurvey(game: game)
        case .assessment:
            applyAssessment(game: game)
        case .portal(let responsiveness):
            applyPortal(responsiveness, game: game)
        case .equalHearing(let on):
            applyEqualHearing(on, game: game)
        }
        return true
    }

    /// Why a move cannot be signed now, in words, or nil when it can (the
    /// directive point aside, which is the Grid's). No RNG, no writes beyond
    /// the lazy seeding `state(in:)` does for a bare game.
    func leverRefusal(_ move: SocietyMove, game: Game) -> String? {
        let turn = game.turnNumber
        let state = self.state(in: game)
        switch move {
        case .welfare(let level):
            guard (0...4).contains(level) else { return "There is no welfare level \(level)" }
            guard level != state.welfareLevel else { return "The social budget already stands at level \(level)" }
            if BalanceConfig.societyWelfareVoteLevels.contains(level) {
                guard let committee = game.standingCommittee else { return "The Standing Committee is not sitting" }
                if committee.pendingAgenda.contains(where: { isWelfareItem($0) }) {
                    return "A social-budget vote is already on the agenda"
                }
            }
            return nil

        case .benefit(let segment):
            let running = state.benefits.filter { $0.untilTurn >= turn }
            if running.contains(where: { $0.segment == segment.rawValue }) {
                return "A benefit for \(segment.displayName.lowercased()) is already running"
            }
            if running.count >= BalanceConfig.societyBenefitMax {
                return "\(BalanceConfig.societyBenefitMax) targeted benefits are already running"
            }
            return nil

        case .survey:
            if let last = state.surveyTurns.max(), turn - last < BalanceConfig.societySurveyCooldown {
                let wait = BalanceConfig.societySurveyCooldown - (turn - last)
                return "The survey office is still in the field (\(wait) more turn\(wait == 1 ? "" : "s"))"
            }
            if game.treasury < BalanceConfig.societySurveyCost {
                return "Treasury short (\(BalanceConfig.societySurveyCost) needed)"
            }
            return nil

        case .assessment:
            if assessmentRequested(turn: turn, game: game) {
                return "An assessment is already requested this turn"
            }
            return nil

        case .portal(let responsiveness):
            guard (0...3).contains(responsiveness) else { return "There is no Portal setting \(responsiveness)" }
            guard responsiveness != state.portalResponsiveness else {
                return "The Portal already answers at setting \(responsiveness)"
            }
            return nil

        case .equalHearing(let on):
            if on == state.equalHearing {
                return on ? "The equal-hearing order already stands" : "There is no equal-hearing order to revoke"
            }
            return nil
        }
    }

    // MARK: Welfare level 0–4 (start 2)

    /// Levels 1–3 take effect at once; 0 and 4 go to the Standing Committee
    /// and take effect when the vote carries (`resolveAgendaItem`).
    private func applyWelfare(_ level: Int, game: Game) {
        if BalanceConfig.societyWelfareVoteLevels.contains(level) {
            proposeWelfareLevel(level, game: game)
            return
        }
        setWelfareLevel(level, game: game)
    }

    /// Set the level and restart its clock. Each level cut is a
    /// `grievanceShock` for retirees and rural (§2.9), through the door.
    private func setWelfareLevel(_ level: Int, game: Game) {
        var state = self.state(in: game)
        let previous = state.welfareLevel
        guard level != previous else { return }
        state.welfareLevel = level
        state.welfareTurnsAtLevel = 0
        let cut = previous - level
        if cut > 0 {
            let text = "The social budget was cut to level \(level)"
            recordDriver(&state, field: .grievance, segment: .rural, text: text, game: game)
            recordDriver(&state, field: .grievance, segment: .retirees, text: text, game: game)
        }
        save(state, in: game)

        if cut > 0 {
            let weights: [String: Double] = [SegmentId.rural.rawValue: 1, SegmentId.retirees.rawValue: 1]
            enqueue(SocietyImpulse(kind: .grievanceShock, segmentWeights: weights, regionId: nil,
                                   intensity: BalanceConfig.societyWelfareCutShock * Double(cut),
                                   visible: false, source: Self.welfareCutSource),
                    game: game)
        }
    }

    /// Put an extreme welfare level to the vote (one pending welfare item at a time).
    private func proposeWelfareLevel(_ level: Int, game: Game) {
        guard let committee = game.standingCommittee else { return }
        let austerity = level < 2
        var item = CommitteeAgendaItem(
            title: austerity ? "Social Budget: austerity" : "Social Budget: a broad floor",
            description: austerity
                ? "Cut the social programs to the austerity floor (welfare level \(level)). Pensions and rural clinics are paid last."
                : "Raise the social programs to a broad floor for every household (welfare level \(level)), at nearly twice today's cost.",
            category: .policy,
            priority: .important,
            sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = LeverAgendaId.make(prefix: Self.leverPrefix, leverId: Self.welfareLeverId(level),
                                                 targetKey: nil, turn: game.turnNumber)
        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda
        logLeverEvent("\(item.title) has been put to the Standing Committee.", importance: 5, game: game)
    }

    /// The multiplier `calculateSocialPrograms` applies at the current
    /// welfare level (the removals lane reads it inside processEconomy).
    func welfareCostMultiplier(game: Game) -> Double {
        let table = BalanceConfig.societyWelfareCostMultipliers
        guard !table.isEmpty else { return 1 }
        return table[leverClamp(state(in: game).welfareLevel, 0, table.count - 1)]
    }

    // MARK: Targeted benefit (one segment, six turns, at most two)

    private func applyBenefit(_ segment: SegmentId, game: Game) {
        let turn = game.turnNumber
        var state = self.state(in: game)
        // Entries billed and cliffed already (a safety net for a save the
        // per-step tick never reached; the tick removes them in play).
        state.benefits.removeAll { $0.untilTurn + 1 < turn }
        let until = turn + max(1, BalanceConfig.societyBenefitTurns) - 1
        state.benefits.append(SocietyBenefit(segment: segment.rawValue, startedTurn: turn, untilTurn: until))
        let term = benefitTerm(for: segment, state: state, untilTurn: until, game: game)
        recordDriver(&state, field: .grievance, segment: segment,
                     text: "A targeted benefit for \(segment.displayName.lowercased()) began", game: game)
        save(state, in: game)
        setTimedTerm(term, game: game)
    }

    /// The benefit's effects as one timed target term (ruling R15), live from
    /// the signing step through `untilTurn`: the relief, scaled by delivery;
    /// the recipients' bought answers; the seepage into every other segment
    /// at or above the grievance floor; the IQ cost. Each per-turn flow of
    /// §2.9 becomes a level through its drift divisor. Built at signing and
    /// rebuilt from the working copy at the start of every step it runs
    /// (`tickLevers`), so seepage and delivery follow §2.9's per-turn rule:
    /// a segment that crosses 55 starts paying, one that falls below stops.
    func benefitTerm(for segment: SegmentId, state: SocietyState, untilTurn: Int, game: Game) -> SocietyTimedTerm {
        let grievanceDivisor = BalanceConfig.societyGrievanceDriftDivisor
        var segments: [String: SocietyTermDelta] = [:]
        var recipients = SocietyTermDelta()
        recipients.grievance = -BalanceConfig.societyBenefitRelief * benefitDelivery(for: segment, game: game) * grievanceDivisor
        recipients.expressed = BalanceConfig.societyBenefitFalsification * BalanceConfig.societyFalsificationDriftDivisor
        segments[segment.rawValue] = recipients
        for other in SegmentId.allCases where other != segment {
            guard state[other].grievance >= BalanceConfig.societyBenefitSeepageGrievanceFloor else { continue }
            var seepage = SocietyTermDelta()
            seepage.grievance = BalanceConfig.societyBenefitSeepage * grievanceDivisor
            segments[other.rawValue] = seepage
        }
        return SocietyTimedTerm(source: Self.benefitTermSource(segment), segments: segments,
                                iq: -BalanceConfig.societyBenefitIQ, untilTurn: untilTurn)
    }

    /// Delivery = 0.5 + the mean competence of the segment's first
    /// secretaries / 100, the mean weighted by where the segment lives (d[s][r],
    /// sorted zones); an empty first secretaryship counts as an average
    /// office. 1.0 when every office is average.
    func benefitDelivery(for segment: SegmentId, game: Game) -> Double {
        let distribution = SocietyGeography.distribution(segment)
        let regions = Dictionary(game.regions.map { ($0.regionId, $0) }, uniquingKeysWith: { first, _ in first })
        var weighted = 0.0
        var weight = 0.0
        for zone in distribution.keys.sorted() {
            guard let share = distribution[zone], share > 0 else { continue }
            let competence = regions[zone]?.governor.map { Double($0.competence) }
                ?? BalanceConfig.societyBenefitVacantCompetence
            weighted += share * competence
            weight += share
        }
        let competence = weight > 0 ? weighted / weight : BalanceConfig.societyBenefitVacantCompetence
        return BalanceConfig.societyBenefitDeliveryBase + competence / 100
    }

    /// The benefits running this turn, in signing order.
    func activeBenefits(game: Game) -> [SocietyBenefit] {
        let turn = game.turnNumber
        return state(in: game).benefits.filter { $0.untilTurn >= turn }
    }

    // MARK: The anonymous survey

    /// Treasury now and a four-turn cooldown; the Instruments lane draws the
    /// reading in this turn's step because the turn is in `surveyTurns`.
    /// The leak is rolled here, at commission.
    private func applySurvey(game: Game) {
        let turn = game.turnNumber
        var state = self.state(in: game)
        let cost = BalanceConfig.societySurveyCost
        if cost > 0 { game.applyStat("treasury", change: -cost) }
        state.surveyTurns.append(turn)
        state.surveyTurns.removeAll { $0 < turn - SocietyState.keptTurns }
        save(state, in: game)
        rollSurveyLeak(state, turn: turn, game: game)
    }

    /// The survey's agent cost (§2.8): a leak at 10% + (100 − network)/10,
    /// +10 when the Higher Party School's rector stands against you (stance
    /// below 45), one draw. A leak is recorded for §7's leak document; while
    /// national real support is below 45 it also costs eliteLoyalty −3,
    /// rivalThreat +4 and credibility −2: the rival quotes your numbers.
    ///
    /// This is the only leak roll (the Instruments lane draws the reading,
    /// not the leak). The chance is in percent as a Double, so network 55
    /// gives 14.5%, not 14%; one draw, whatever the outcome.
    private func rollSurveyLeak(_ state: SocietyState, turn: Int, game: Game) {
        var chance = Double(BalanceConfig.societySurveyLeakBase)
            + Double(100 - leverClamp(game.network, 0, 100)) / Double(max(1, BalanceConfig.societySurveyLeakNetworkDivisor))
        let service = NomenklaturaService.shared
        if let rector = service.holder(of: "party_school", in: game), let board = service.board(in: game),
           service.stanceScore(of: rector, board: board, game: game) < BalanceConfig.societySurveyLeakStanceThreshold {
            chance += Double(BalanceConfig.societySurveyLeakStanceBonus)
        }
        var rng = game.rng
        let roll = Double.random(in: 0..<100, using: &rng)
        game.rng = rng
        guard roll < chance else { return }

        game.variables[Self.leverSurveyLeakKey] = String(turn)
        guard nationalReal(state) < BalanceConfig.societySurveyLeakRealThreshold else {
            logLeverEvent("The survey office's tables reached the corridors. Nobody found anything in them worth repeating.",
                          importance: 4, game: game)
            return
        }
        game.applyStat("eliteLoyalty", change: BalanceConfig.societySurveyLeakEliteLoyalty)
        game.applyStat("rivalThreat", change: BalanceConfig.societySurveyLeakRivalThreat)
        ControlHooks.shockCredibility(BalanceConfig.societySurveyLeakCredibility, reason: "survey leak", game: game)
        logLeverEvent("The survey office's tables leaked. Your rival quotes the private-support figures in the corridors of the plenum.",
                      importance: 6, game: game)
    }

    /// Whether a survey commissioned on `turn` leaked (§7's leak document).
    func surveyLeaked(turn: Int, game: Game) -> Bool {
        game.variables[Self.leverSurveyLeakKey] == String(turn)
    }

    // MARK: A Data Administration assessment on request

    /// The Director's reliance (§3.5) and the request the Instruments lane
    /// reads: this turn's step draws an assessment besides the free one
    /// every four turns. The turn goes into the ledger's
    /// `assessmentRequestTurns` (the last 12 turns kept).
    private func applyAssessment(game: Game) {
        let turn = game.turnNumber
        var ledger = leverLedger(in: game)
        var turns = ledger.assessmentRequestTurns ?? []
        if !turns.contains(turn) { turns.append(turn) }
        turns.removeAll { $0 < turn - SocietyState.keptTurns }
        ledger.assessmentRequestTurns = turns
        saveLeverLedger(ledger, in: game)
        ControlHooks.addReliance(postId: "first_deputy_protection",
                                 amount: BalanceConfig.societyAssessmentReliance, game: game)
    }

    /// Whether an assessment was requested for `turn`: the one contract the
    /// Instruments lane's draw and this lane's lock read.
    func assessmentRequested(turn: Int, game: Game) -> Bool {
        leverLedger(in: game).assessmentRequestTurns?.contains(turn) ?? false
    }

    // MARK: Portal responsiveness r 0–3 (ruling R2)

    private func applyPortal(_ responsiveness: Int, game: Game) {
        let turn = game.turnNumber
        var state = self.state(in: game)
        let previous = state.portalResponsiveness
        var ledger = leverLedger(in: game)
        if ledger.portalChangedTurn != turn {
            ledger.portalBefore = previous
            ledger.portalChangedTurn = turn
        }
        state.portalResponsiveness = responsiveness
        save(state, in: game)
        saveLeverLedger(ledger, in: game)

        // Governors lose their filter: complaints about them now reach the
        // centre, and every seated first secretary minds each step up.
        let steps = responsiveness - previous
        guard steps > 0 else { return }
        let loss = steps * BalanceConfig.societyPortalGovernorDisposition
        let service = NomenklaturaService.shared
        for post in NomenklaturaCatalog.posts(in: .regions) {
            guard let secretary = service.holder(of: post.id, in: game) else { continue }
            secretary.disposition = leverClamp(secretary.disposition - loss, -100, 100)
        }
    }

    /// The answer rate a at responsiveness r (`societyPortalAnswerRates`):
    /// the petition weight is ×(4a + 1)/2 (§2.6).
    static func portalAnswerRate(_ responsiveness: Int) -> Double {
        let table = BalanceConfig.societyPortalAnswerRates
        guard !table.isEmpty else { return 0 }
        return table[leverClamp(responsiveness, 0, table.count - 1)]
    }

    /// The Portal's current answer rate. §4's credibility pressure and §5's
    /// interception read `state.portalResponsiveness` itself.
    func portalAnswerRate(game: Game) -> Double {
        Self.portalAnswerRate(state(in: game).portalResponsiveness)
    }

    /// The Portal's upkeep a turn at responsiveness r (`societyPortalUpkeep`).
    static func portalUpkeep(_ responsiveness: Int) -> Double {
        let table = BalanceConfig.societyPortalUpkeep
        guard !table.isEmpty else { return 0 }
        return table[leverClamp(responsiveness, 0, table.count - 1)]
    }

    /// The share of a segment's wronged who complain through the Portal
    /// (§5.4's Portal count reads it); the periphery's rises ×1.5 under the
    /// equal-hearing order.
    func complaintPropensity(_ segment: SegmentId, game: Game) -> Double {
        var propensity = BalanceConfig.societyComplaintPropensity[segment.rawValue] ?? 0
        if segment == .periphery, state(in: game).equalHearing {
            propensity *= BalanceConfig.societyEqualHearingComplaintMultiplier
        }
        return leverClamp(propensity, 0, 1)
    }

    // MARK: The equal-hearing order

    /// Petitions in the minority language and from the March are handled
    /// like any other. Issuing costs the `region_border` holder's goodwill
    /// (when seated) and the old guard's; revoking it after it stood is read
    /// as a verdict on the March.
    private func applyEqualHearing(_ on: Bool, game: Game) {
        let turn = game.turnNumber
        var state = self.state(in: game)
        var ledger = leverLedger(in: game)
        if ledger.equalHearingChangedTurn != turn {
            ledger.equalHearingBefore = state.equalHearing
            ledger.equalHearingChangedTurn = turn
        }
        state.equalHearing = on

        if on {
            ledger.equalHearingIssuedTurn = turn
            if let border = NomenklaturaService.shared.holder(of: "region_border", in: game) {
                border.disposition = leverClamp(border.disposition - BalanceConfig.societyEqualHearingDisposition, -100, 100)
            }
            if let oldGuard = game.factions.first(where: { $0.factionId == "old_guard" }) {
                oldGuard.playerStanding = leverClamp(oldGuard.playerStanding - BalanceConfig.societyEqualHearingStanding, 0, 100)
            }
        } else {
            let stood = (ledger.equalHearingIssuedTurn ?? Int.min) < turn
            ledger.equalHearingIssuedTurn = nil
            if stood {
                var periphery = state[.periphery]
                periphery.injustice = leverClamp(periphery.injustice + BalanceConfig.societyEqualHearingRevokeInjustice, 0, 100)
                state[.periphery] = periphery
                recordDriver(&state, field: .grievance, segment: .periphery,
                             text: "The equal-hearing order was revoked", game: game)
            }
        }
        save(state, in: game)
        saveLeverLedger(ledger, in: game)
    }

    // MARK: - Reassess Year 99 (once)

    /// Why the reassessment cannot be sponsored now, or nil.
    func year99Refusal(game: Game) -> String? {
        guard let committee = game.standingCommittee else { return "The Standing Committee is not sitting" }
        if !state(in: game).memoryFloorActive || leverLedger(in: game).year99ReassessedTurn != nil {
            return "The verdict on Year 99 has already been reassessed"
        }
        if committee.pendingAgenda.contains(where: { societyLeverId(of: $0) == Self.reassessLeverId }) {
            return "The reassessment is already on the agenda"
        }
        return nil
    }

    /// Sponsor the reassessment: an agenda item the next Standing Committee
    /// meeting votes on, resolved by `resolveAgendaItem`. The sponsor's AP is
    /// the Grid's law path's. False when `year99Refusal` gives a reason.
    @discardableResult
    func proposeYear99Reassessment(game: Game) -> Bool {
        guard year99Refusal(game: game) == nil, let committee = game.standingCommittee else { return false }
        var item = CommitteeAgendaItem(
            title: "Reassess the verdict on Year 99",
            description: "Rehabilitate the protesters of the Red Pass Spring, compensate their families and lift the verdict the Predecessor's camp passed. The men who cleared the square will not forgive it.",
            category: .policy,
            priority: .critical,
            sponsorId: NomenklaturaService.playerPatron,
            turnSubmitted: game.turnNumber
        )
        item.relatedLeverId = LeverAgendaId.make(prefix: Self.leverPrefix, leverId: Self.reassessLeverId,
                                                 targetKey: nil, turn: game.turnNumber)
        var agenda = committee.pendingAgenda
        agenda.append(item)
        committee.pendingAgenda = agenda
        logLeverEvent("\(item.title) has been put to the Standing Committee.", importance: 6, game: game)
        return true
    }

    /// The turn Year 99 was reassessed, or nil while the verdict stands.
    func year99ReassessedTurn(game: Game) -> Int? {
        leverLedger(in: game).year99ReassessedTurn
    }

    /// Whether the survey's fear term is halved this turn: for 8 turns from
    /// the reassessment (people talk). The Instruments lane reads it.
    func surveyFearTermHalved(game: Game) -> Bool {
        guard let reassessed = year99ReassessedTurn(game: game) else { return false }
        let turns = Int(reassessmentEffect("surveyFearHalvedTurns", 8))
        return game.turnNumber >= reassessed && game.turnNumber - reassessed < turns
    }

    /// §2.9's row, once the vote carried. The Year-99 memory floors lift
    /// (`memoryFloorActive`, which the cascade lane also reads to stop the
    /// anniversary lowering thresholds); injustice −10 and real +3 for the
    /// three segments the Spring marked, written to the stocks with
    /// falsification held (see the header); θ −5 for 6 turns; IQ +5 through
    /// `informationShock`; the Predecessor's camp pays. Stance is derived,
    /// so §2.9's "stance −30" and "stance −20" are disposition deltas at
    /// §4.11's rate (disposition −2 ≈ stance −1, `stanceScore`'s
    /// (disposition − 50)/2): −60 for the Predecessor, −40 for the man who
    /// sealed the square, wherever he now sits. The faction's −10 is stated
    /// as disposition already.
    private func applyYear99Reassessment(game: Game) {
        let turn = game.turnNumber
        var state = self.state(in: game)
        var ledger = leverLedger(in: game)
        guard state.memoryFloorActive, ledger.year99ReassessedTurn == nil else { return }

        state.memoryFloorActive = false
        let injustice = reassessmentEffect("injustice", -10)
        let real = reassessmentEffect("real", 3)
        let marked: [SegmentId] = [.urbanMiddle, .workers, .youth]
        for segment in SegmentId.allCases where marked.contains(segment) {
            var fields = state[segment]
            let falsification = fields.falsification
            fields.injustice = leverClamp(fields.injustice + injustice, 0, 100)
            fields.realSupport = leverClamp(fields.realSupport + real, 0, 100)
            fields.expressedSupport = leverClamp(fields.realSupport + falsification, 0, 100)
            state[segment] = fields
            recordDriver(&state, field: .realSupport, segment: segment,
                         text: "The verdict on Year 99 was reassessed", game: game)
        }
        let thetaTurns = max(1, Int(reassessmentEffect("thetaTurns", 6)))
        state.thresholdShifts.append(ThresholdShift(segment: nil, amount: reassessmentEffect("theta", -5),
                                                    untilTurn: turn + thetaTurns - 1))
        save(state, in: game)
        ledger.year99ReassessedTurn = turn
        saveLeverLedger(ledger, in: game)

        enqueue(SocietyImpulse(kind: .informationShock, segmentWeights: [:], regionId: nil,
                               intensity: reassessmentEffect("iq", 5), visible: false, source: Self.reassessLeverId),
                game: game)

        // The Predecessor, his faction, and the Deputy General Secretary who
        // cleared the square (found by who he is, not by the post: a
        // reshuffled deputy_gs is not the man the verdict names). Lookups
        // by template id, never a tie-break; each change is independent of
        // order.
        let predecessor = game.characters.first { $0.templateId == NomenklaturaCatalog.predecessorTemplateId }
        if let predecessor {
            predecessor.disposition = leverClamp(predecessor.disposition + Int(reassessmentEffect("predecessorDisposition", -60)), -100, 100)
            if let factionId = predecessor.factionId {
                let loss = Int(reassessmentEffect("predecessorFactionDisposition", -10))
                for member in game.characters
                where member.isActive && member.factionId == factionId && member.id != predecessor.id {
                    member.disposition = leverClamp(member.disposition + loss, -100, 100)
                }
            }
        }
        if let squareGeneral = game.characters.first(where: { $0.templateId == Self.year99SquareTemplateId }),
           squareGeneral.id != predecessor?.id {
            squareGeneral.disposition = leverClamp(squareGeneral.disposition + Int(reassessmentEffect("deputyDisposition", -40)), -100, 100)
        }
        game.applyStat("eliteLoyalty", change: Int(reassessmentEffect("eliteLoyalty", -10)))
        logLeverEvent("The Standing Committee reassessed the verdict on Year 99. The Red Pass Spring's dead are named; the Predecessor's camp is not.",
                      importance: 8, game: game)
    }

    private func reassessmentEffect(_ key: String, _ fallback: Double) -> Double {
        BalanceConfig.societyReassessmentEffects[key] ?? fallback
    }

    // MARK: - Agenda items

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

    private func isWelfareItem(_ item: CommitteeAgendaItem) -> Bool {
        societyLeverId(of: item)?.hasPrefix(Self.welfareLeverIdPrefix) == true
    }

    /// A society agenda item put to the vote (welfare levels 0 and 4, the
    /// reassessment) has been decided at `completeMeeting`. A carried item
    /// takes effect now; a defeated one closes its books, since the price
    /// was paid when it was sponsored.
    func resolveAgendaItem(_ item: CommitteeAgendaItem, passed: Bool, game: Game) {
        guard passed, let leverId = societyLeverId(of: item) else { return }
        if leverId == Self.reassessLeverId {
            applyYear99Reassessment(game: game)
        } else if leverId.hasPrefix(Self.welfareLeverIdPrefix),
                  let level = Int(leverId.dropFirst(Self.welfareLeverIdPrefix.count)), (0...4).contains(level) {
            setWelfareLevel(level, game: game)
        }
    }

    // MARK: - Per-step bookkeeping

    /// The levers' own turn, in this fixed order: the welfare clock and its
    /// re-centering; the two laws' rows (`tickLawEffects`); then, in signing
    /// order, for each running benefit its term rebuilt from this step's
    /// fields and the watch list (+0.3, a `restriction` impulse with source
    /// `benefit_watch`), and for each benefit that ended the cliff (a
    /// `grievanceShock` +3 on the recipients) and its retirement.
    ///
    /// Call once a step, in step 1 BEFORE `applyPendingImpulsesAndTerms`
    /// (the core's processTurn; integration request): the impulses go onto
    /// the working copy's queue and the terms into its `timedTerms`, so both
    /// land in this step, and an ended benefit's term is already past its
    /// `untilTurn` when the dynamics lane drops expired terms. No RNG.
    func tickLevers(_ state: inout SocietyState, game: Game) {
        let turn = game.turnNumber

        state.welfareTurnsAtLevel += 1
        if state.welfareLevel >= 3, state.welfareTurnsAtLevel == BalanceConfig.societyWelfareExpectationTurns {
            state.welfareExpectation += BalanceConfig.societyWelfareExpectation
            let text = "Two years of the higher social budget became what households expect"
            recordDriver(&state, field: .grievance, segment: .rural, text: text, game: game)
            recordDriver(&state, field: .grievance, segment: .retirees, text: text, game: game)
        }

        tickLawEffects(&state, game: game)

        var running: [SocietyBenefit] = []
        for benefit in state.benefits {
            guard let segment = SegmentId(rawValue: benefit.segment) else { continue }
            if benefit.untilTurn >= turn {
                // §2.9's seepage and delivery are per-turn rules: replace the
                // term by its source (R15 refreshes, never stacks).
                state.timedTerms[Self.benefitTermSource(segment)] =
                    benefitTerm(for: segment, state: state, untilTurn: benefit.untilTurn, game: game)
                state.pendingImpulses.append(.on(segment, kind: .restriction,
                                                 intensity: BalanceConfig.societyBenefitWatch,
                                                 visible: false, source: Self.benefitWatchSource))
                running.append(benefit)
            } else {
                state.pendingImpulses.append(.on(segment, kind: .grievanceShock,
                                                 intensity: BalanceConfig.societyBenefitCliff,
                                                 visible: false, source: Self.benefitCliffSource))
                recordDriver(&state, field: .grievance, segment: segment,
                             text: "The targeted benefit for \(segment.displayName.lowercased()) ended", game: game)
            }
        }
        state.benefits = running
    }

    // MARK: - The two laws (§2.9's rows)

    /// One of §2.9's law effects for a law in `state`, from a table keyed
    /// "<state>.<effect>": `strengthened`, `default`, `modifiedWeak`, and
    /// `loosened` for modifiedStrong or abolished (an abolished law reads its
    /// own `abolished.*` key first, then `loosened.*`). modifiedWeak reads
    /// only its own keys. Nil when the row states nothing for that state, so
    /// each reader supplies its neutral value (0 for a term, 1 for a factor).
    static func lawEffect(_ table: [String: Double], _ effect: String, state: LawState) -> Double? {
        let prefixes: [String]
        switch state {
        case .strengthened: prefixes = ["strengthened"]
        case .defaultState: prefixes = ["default"]
        case .modifiedWeak: prefixes = ["modifiedWeak"]
        case .modifiedStrong: prefixes = ["modifiedStrong", "loosened"]
        case .abolished: prefixes = ["abolished", "loosened"]
        }
        for prefix in prefixes {
            if let value = table["\(prefix).\(effect)"] { return value }
        }
        return nil
    }

    /// The assembly law's effect at its current state (`societyAssemblyLawEffects`):
    /// "theta", "orgGrowth", "preemptability", "incidentFactor", "iq", … for
    /// the owners of θ, organization, preemption, the incident draw and IQ*.
    func assemblyLawEffect(_ effect: String, game: Game) -> Double? {
        Self.lawEffect(BalanceConfig.societyAssemblyLawEffects, effect,
                       state: lawState(Self.assemblyLawId, game: game) ?? .defaultState)
    }

    /// The religious-practice law's effect at its current state (`societyReligiousLawEffects`).
    func religiousLawEffect(_ effect: String, game: Game) -> Double? {
        Self.lawEffect(BalanceConfig.societyReligiousLawEffects, effect,
                       state: lawState(Self.religiousLawId, game: game) ?? .defaultState)
    }

    /// The parts of the two law rows no other step owns, applied in the step:
    /// - religious law strengthened, once: the register (`lawList` +2 on the
    ///   periphery, a `restriction` impulse), standing abroad −4 and the
    ///   `periphery_faith_law` judgment entry; while strengthened, standing
    ///   −0.1 a turn and reliance +1 a turn for the March's first secretary
    ///   (`region_border`) and the State Protection chair (`state_protection`);
    /// - assembly law strengthened: the Internal Affairs minister's
    ///   corruption +1 every 8 turns (padded police overtime); moved to
    ///   modifiedStrong or abolished: `eliteLoyalty` −5, once.
    /// The laws' states are recorded in the ledger for the next bill and the
    /// next step's change test. ConsequenceEngine keeps every stability and
    /// standing term it already schedules (§2.5); nothing here repeats one.
    /// P5: the strengthened religious law's diaspora mobilization +2 (§6)
    /// waits for TechFirmService.
    private func tickLawEffects(_ state: inout SocietyState, game: Game) {
        let turn = game.turnNumber
        var ledger = leverLedger(in: game)
        let recorded = ledger.lawsInForce ?? [:]
        var inForce: [String: String] = [:]

        func states(_ lawId: String) -> (now: LawState, before: LawState)? {
            guard let law = game.law(withId: lawId) else { return nil }
            let now = law.lawCurrentState
            inForce[lawId] = now.rawValue
            if let raw = recorded[lawId], let before = LawState(rawValue: raw) { return (now, before) }
            // No step recorded it: a change made this turn left the default.
            return (now, law.turnEnacted == turn ? law.lawDefaultState : now)
        }

        let religious = BalanceConfig.societyReligiousLawEffects
        if let law = states(Self.religiousLawId), law.now == .strengthened {
            if law.before != .strengthened {
                let register = Self.lawEffect(religious, "lawListOnce", state: .strengthened) ?? 0
                if register > 0 {
                    state.pendingImpulses.append(.on(.periphery, kind: .restriction, intensity: register,
                                                     visible: false, source: Self.religiousRegisterSource))
                }
                let once = Self.lawEffect(religious, "standingOnce", state: .strengthened) ?? 0
                if once != 0 {
                    game.applyCarried(once, to: "internationalStanding", carry: &state.statCarry)
                }
                if !JudgmentLedger.has(kind: "periphery_faith_law", in: game) {
                    JudgmentLedger.record(kind: "periphery_faith_law", game: game)
                }
                recordDriver(&state, field: .restricted, segment: .periphery,
                             text: "the faith placed under the law; believers entered on a register", game: game)
            }
            let perTurn = Self.lawEffect(religious, "standingPerTurn", state: .strengthened) ?? 0
            if perTurn != 0 {
                game.applyCarried(perTurn, to: "internationalStanding", carry: &state.statCarry)
            }
            let reliance = Self.lawEffect(religious, "reliancePerTurn", state: .strengthened) ?? 0
            if reliance != 0 {
                ControlHooks.addReliance(postId: "region_border", amount: reliance, game: game)
                ControlHooks.addReliance(postId: "state_protection", amount: reliance, game: game)
            }
        }

        let assembly = BalanceConfig.societyAssemblyLawEffects
        if let law = states(Self.assemblyLawId) {
            if law.now == .strengthened,
               let every = Self.lawEffect(assembly, "internalAffairsCorruptionEvery", state: .strengthened), every >= 1,
               let enacted = game.law(withId: Self.assemblyLawId)?.turnEnacted {
                let since = turn - enacted
                if since > 0, since % Int(every) == 0,
                   let minister = NomenklaturaService.shared.holder(of: "internal_affairs", in: game) {
                    minister.personalityCorrupt = leverClamp(minister.personalityCorrupt + 1, 0, 100)
                }
            }
            // Entering the loosened class costs the elite once; modifiedStrong
            // → abolished is the same loosening carried further.
            let loosened: Set<LawState> = [.modifiedStrong, .abolished]
            if loosened.contains(law.now), !loosened.contains(law.before),
               let elite = Self.lawEffect(assembly, "eliteLoyalty", state: law.now), elite != 0 {
                game.applyCarried(elite, to: "eliteLoyalty", carry: &state.statCarry)
            }
        }

        ledger.lawsInForce = inForce
        ledger.lawsInForceTurn = turn
        saveLeverLedger(ledger, in: game)
    }

    /// The state a law was in during `lastTurn`'s step, for the bill: the
    /// state `tickLevers` recorded then, else the current one (a law changed
    /// this turn with no record is taken to have left its default).
    private func billedLawState(_ lawId: String, ledger: SocietyLeverLedger, lastTurn: Int, game: Game) -> LawState? {
        if ledger.lawsInForceTurn == lastTurn, let raw = ledger.lawsInForce?[lawId] {
            return LawState(rawValue: raw)
        }
        guard let law = game.law(withId: lawId) else { return nil }
        return law.turnEnacted == game.turnNumber ? law.lawDefaultState : law.lawCurrentState
    }

    // MARK: - The Society share of Stability Maintenance (§2.10, 8.2.6)

    /// The "Society" lines of the Stability Maintenance bill, a pure function
    /// of the saved state that processEconomy charges in step 2c″ (the
    /// removals lane); nothing here writes treasury. 0.8 at the opening
    /// (Engine 0.5, Portal 0.3).
    ///
    /// Each line bills what was in force during last turn's step, so an
    /// order signed this turn is billed from next turn (§8.2.3) and a
    /// six-turn benefit is billed six times: the Engine; the Portal and equal
    /// hearing at last turn's setting; each benefit running last turn;
    /// assembly dispersal, 0.5 plus 0.2 per visible protest or riot last
    /// turn; the Year 99 compensation, 2 a turn for the 4 turns after the
    /// vote; the Common Cause stipends (§10.3.2), 0.3 a council, ×1.5 under a
    /// corrupt channel holder. The two laws bill at the state `tickLevers`
    /// recorded in last turn's step (`billedLawState`). Welfare is not here:
    /// it stays in `calculateSocialPrograms`, at the current level
    /// (`welfareCostMultiplier`).
    func upkeepBreakdown(game: Game) -> [(label: String, amount: Double)] {
        let turn = game.turnNumber
        let last = turn - 1
        let state = self.state(in: game)
        let ledger = leverLedger(in: game)
        var lines: [(label: String, amount: Double)] = []
        func add(_ label: String, _ amount: Double) {
            if amount > 0 { lines.append((label, amount)) }
        }

        add("Sentiment Engine", BalanceConfig.societyEngineUpkeep)

        let responsiveness = leverClamp(
            ledger.portalChangedTurn == turn ? (ledger.portalBefore ?? state.portalResponsiveness) : state.portalResponsiveness,
            0, 3)
        add("Petition Portal (responsiveness \(responsiveness))", Self.portalUpkeep(responsiveness))

        let equalHearing = ledger.equalHearingChangedTurn == turn
            ? (ledger.equalHearingBefore ?? state.equalHearing) : state.equalHearing
        if equalHearing {
            add("Equal-hearing order", BalanceConfig.societyEqualHearingUpkeep)
        }

        for benefit in state.benefits where benefit.startedTurn <= last && last <= benefit.untilTurn {
            guard let segment = SegmentId(rawValue: benefit.segment) else { continue }
            add("Targeted benefit: \(segment.displayName.lowercased())",
                BalanceConfig.societyBenefitCostPerShare * Double(segment.openingShare))
        }

        if let religious = billedLawState(Self.religiousLawId, ledger: ledger, lastTurn: last, game: game),
           let enforcement = Self.lawEffect(BalanceConfig.societyReligiousLawEffects, "enforcementUpkeep", state: religious) {
            add("Religious enforcement", enforcement)
        }

        if let assembly = billedLawState(Self.assemblyLawId, ledger: ledger, lastTurn: last, game: game),
           let base = Self.lawEffect(BalanceConfig.societyAssemblyLawEffects, "dispersalUpkeep", state: assembly) {
            let perIncident = Self.lawEffect(BalanceConfig.societyAssemblyLawEffects, "dispersalPerIncident", state: assembly) ?? 0
            let dispersed = state.incidents.filter {
                $0.turn == last && $0.outcome == .visible && ($0.type == .protest || $0.type == .riot)
            }.count
            add("Assembly dispersal", base + perIncident * Double(dispersed))
        }

        if let reassessed = ledger.year99ReassessedTurn {
            let turns = Int(reassessmentEffect("compensationTurns", 4))
            if reassessed <= last, last - reassessed < turns {
                add("Year 99 compensation", reassessmentEffect("compensationPerTurn", 2))
            }
        }

        add("Common Cause stipends", commonCauseStipends(lastTurn: last, game: game))

        return lines
    }

    /// The Society share as one number.
    func upkeepTotal(game: Game) -> Double {
        upkeepBreakdown(game: game).reduce(0) { $0 + $1.amount }
    }

    /// The councils that sat during `lastTurn`'s step, in segment order.
    private func commonCauseStipends(lastTurn: Int, game: Game) -> Double {
        let party = PartyActionService.shared
        let councils = party.commonCauseLedger(for: game)
        var total = 0.0
        for key in councils.keys.sorted() {
            guard let council = councils[key], council.startedTurn <= lastTurn, lastTurn < council.untilTurn,
                  let segment = SegmentId(rawValue: key) else { continue }
            var stipend = BalanceConfig.partyCommonCauseStipend
            if let holder = party.commonCauseChannelHolder(for: segment, game: game),
               holder.personalityCorrupt > BalanceConfig.societyCommonCauseSkimCorruption {
                stipend *= BalanceConfig.partyCommonCauseSkimMult
            }
            total += stipend
        }
        return total
    }

    private func lawState(_ lawId: String, game: Game) -> LawState? {
        game.law(withId: lawId)?.lawCurrentState
    }

    // MARK: - Journal

    private func logLeverEvent(_ summary: String, importance: Int, game: Game) {
        let event = GameEvent(turnNumber: game.turnNumber, eventType: .decision, summary: summary)
        event.importance = importance
        event.game = game
        game.events.append(event)
    }
}

// MARK: - Helpers

private func leverClamp<T: Comparable>(_ value: T, _ low: T, _ high: T) -> T {
    min(max(value, low), high)
}
