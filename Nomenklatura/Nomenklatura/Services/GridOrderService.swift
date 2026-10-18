//
//  GridOrderService.swift
//  Nomenklatura
//
//  Agency orders drafted on the Grid (design §7.1.7 "Why drafts" and "The
//  budget"). Directive points regenerate when the directive phase begins,
//  so a lever touched during the briefing is drafted, not spent: drafts
//  live in game.variables["grid_orders"] as sorted-key JSON, appear in the
//  GRID ORDERS block of DirectivePhaseView, are signed there, and lapse at
//  turn end if unsigned.
//
//  `sign` is the one place a Grid order's directive points are spent. It
//  takes the Grid's earmarked points (game.intVariable("grid_directive_points"),
//  +1 at the start of each directive phase to a cap of 2) first, then the
//  general pool, calls the owner's executor and refunds the points when the
//  executor refuses. The owner charges its own treasury and checks its own
//  cooldowns inside the executor; `GridOrder.treasury` is the displayed price.
//
//  P1 owners: "society" → SocietyService.apply(_:game:). Later phases add
//  their owners to `execute(_:game:)` (srv → SurveillanceService.execute,
//  tw → ThoughtWorkService.apply, credit, firm).
//

import Foundation

// MARK: - The order

/// One drafted agency order. `payload` is the owner's move as JSON (a
/// `SocietyMove` for owner "society"), so the queue stays schema-free.
struct GridOrder: Codable, Equatable, Identifiable {
    var id: String
    /// The lever's owner: "society" (P1), later "srv", "tw", "credit", "firm".
    var owner: String
    /// The lever within the owner, e.g. "welfare", "survey".
    var leverId: String
    var payload: String
    /// Directive points the order spends when signed.
    var dp: Int
    /// Treasury the owner charges at signing; displayed, not charged here.
    var treasury: Int
    var turn: Int

    /// The move for a society order; nil for another owner or a bad payload.
    var societyMove: SocietyMove? {
        guard owner == GridOrderService.societyOwner,
              let data = payload.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(SocietyMove.self, from: data)
    }
}

// MARK: - The service

@MainActor
final class GridOrderService {
    static let shared = GridOrderService()
    private init() {}

    static let key = "grid_orders"
    static let pointsKey = "grid_directive_points"
    static let societyOwner = "society"

    // MARK: Grid points (§7.1.7 "The budget")

    /// The Grid's earmarked directive points.
    func gridPoints(in game: Game) -> Int {
        game.intVariable(Self.pointsKey)
    }

    /// +`gridDirectivePointRegen` to `gridDirectivePointCap`; called by
    /// `TurnCoordinator.beginDirectivePhase`.
    func regenerateGridPoints(game: Game) {
        let current = gridPoints(in: game)
        let next = min(current + BalanceConfig.gridDirectivePointRegen, BalanceConfig.gridDirectivePointCap)
        game.setIntVariable(Self.pointsKey, max(current, next))
    }

    /// Points available to an order: Grid points plus the general pool.
    func availablePoints(in game: Game) -> Int {
        gridPoints(in: game) + game.directivePoints
    }

    func canAfford(_ order: GridOrder, game: Game) -> Bool {
        order.dp <= availablePoints(in: game)
    }

    // MARK: Drafts

    func drafts(in game: Game) -> [GridOrder] {
        guard let raw = game.variables[Self.key], let data = raw.data(using: .utf8),
              let list = try? JSONDecoder().decode([GridOrder].self, from: data) else { return [] }
        return list
    }

    /// Draft an order; one with the same id (the same owner and lever slot
    /// this turn: one welfare level, one Portal level, one equal-hearing
    /// order, one survey, one assessment, one benefit per segment) replaces
    /// the earlier draft instead of stacking beside it.
    @discardableResult
    func draft(_ order: GridOrder, game: Game) -> GridOrder {
        var list = drafts(in: game).filter { $0.id != order.id }
        list.append(order)
        save(list, game: game)
        return order
    }

    /// Draft a society move at the Grid's displayed price (§2.9).
    @discardableResult
    func draft(_ move: SocietyMove, game: Game) -> GridOrder? {
        guard let order = makeOrder(move, game: game) else { return nil }
        return draft(order, game: game)
    }

    func discard(_ order: GridOrder, game: Game) {
        save(drafts(in: game).filter { $0.id != order.id }, game: game)
    }

    /// Drop every unsigned order (turn end); called by
    /// `TurnCoordinator.advanceToNextTurn`.
    func clear(game: Game) {
        guard game.variables[Self.key] != nil else { return }
        game.variables.removeValue(forKey: Self.key)
    }

    /// Build a society order without drafting it (the confirmation sheet
    /// shows it first).
    func makeOrder(_ move: SocietyMove, game: Game) -> GridOrder? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(move), let payload = String(data: data, encoding: .utf8) else { return nil }
        let price = GridSocietyLevers.price(for: move)
        let leverId = GridSocietyLevers.leverId(for: move)
        return GridOrder(
            id: "\(Self.societyOwner).\(GridSocietyLevers.slotKey(for: move))@\(game.turnNumber)",
            owner: Self.societyOwner,
            leverId: leverId,
            payload: payload,
            dp: price.dp,
            treasury: price.treasury,
            turn: game.turnNumber
        )
    }

    // MARK: Signing

    /// Sign an order: spend its directive points (Grid points first, then
    /// the general pool), run the owner's executor, and refund the points
    /// when it refuses. Returns whether the order took effect. A signed
    /// order leaves the queue; a refused one stays drafted.
    @discardableResult
    func sign(_ order: GridOrder, game: Game) -> Bool {
        let gridBefore = gridPoints(in: game)
        let generalBefore = game.directivePoints

        var needed = order.dp
        let fromGrid = min(needed, gridBefore)
        needed -= fromGrid
        guard needed <= generalBefore else { return false }

        game.setIntVariable(Self.pointsKey, gridBefore - fromGrid)
        game.directivePoints = generalBefore - needed

        let tookEffect = execute(order, game: game)
        if !tookEffect {
            game.setIntVariable(Self.pointsKey, gridBefore)
            game.directivePoints = generalBefore
            return false
        }

        discard(order, game: game)
        return true
    }

    /// Sign a society move without drafting it first: the harness's path
    /// (§2.10 `nextSocietyMove` → `sign` → `SocietyService.apply`), at the
    /// same price and through the same executor as a signed draft. A draft
    /// of the same lever this turn is consumed when the move takes effect.
    @discardableResult
    func sign(_ move: SocietyMove, game: Game) -> Bool {
        guard let order = makeOrder(move, game: game) else { return false }
        return sign(order, game: game)
    }

    /// Dispatch to the owner. P1 knows the society owner only.
    private func execute(_ order: GridOrder, game: Game) -> Bool {
        switch order.owner {
        case Self.societyOwner:
            guard let move = order.societyMove else { return false }
            return SocietyService.shared.apply(move, game: game)
        default:
            return false
        }
    }

    // MARK: Region interventions (§7.1.6, Attention class)

    /// Why a region intervention cannot be made now, in words; nil when it
    /// can. Offered only while the region's reported status is unrest or
    /// worse (not seceded), once per region every
    /// `gridRegionInterventionCooldownTurns`, for `gridRegionInterventionAP`.
    func interventionLockReason(regionId: String, game: Game) -> String? {
        guard let region = game.regions.first(where: { $0.regionId == regionId }) else {
            return "This region is not in the game."
        }
        guard region.status.severity >= RegionStatus.unrest.severity, region.status != .seceded else {
            return "Offered only while the reported status is unrest or worse."
        }
        let cooldown = interventionCooldownRemaining(regionId: regionId, game: game)
        if cooldown > 0 {
            return "Cooldown: \(cooldown) turn\(cooldown == 1 ? "" : "s")."
        }
        if game.actionPoints < BalanceConfig.gridRegionInterventionAP {
            return "No action points left this turn."
        }
        return nil
    }

    /// Turns until the next intervention in a region; 0 when none is waiting.
    func interventionCooldownRemaining(regionId: String, game: Game) -> Int {
        let raw = game.variables[Self.interventionKey(regionId)]
        guard let raw, let last = Int(raw) else { return 0 }
        return max(0, last + BalanceConfig.gridRegionInterventionCooldownTurns - game.turnNumber)
    }

    /// Deploy troops through `RegionSecessionService.deployTroops` for
    /// `gridRegionInterventionAP` plus the service's own costs. Returns false
    /// (and spends nothing) when the intervention is locked.
    @discardableResult
    func deployTroops(regionId: String, level: DeploymentLevel, game: Game) -> Bool {
        guard interventionLockReason(regionId: regionId, game: game) == nil,
              let region = game.regions.first(where: { $0.regionId == regionId }),
              region.status != .martial else { return false }
        game.actionPoints -= BalanceConfig.gridRegionInterventionAP
        RegionSecessionService.shared.deployTroops(to: region, game: game, level: level)
        game.setIntVariable(Self.interventionKey(regionId), game.turnNumber)
        return true
    }

    /// Impose martial law through `RegionSecessionService.imposeMartialLaw`
    /// for `gridRegionInterventionAP` plus the service's own costs.
    @discardableResult
    func imposeMartialLaw(regionId: String, game: Game) -> Bool {
        guard interventionLockReason(regionId: regionId, game: game) == nil,
              let region = game.regions.first(where: { $0.regionId == regionId }),
              region.status != .martial else { return false }
        game.actionPoints -= BalanceConfig.gridRegionInterventionAP
        RegionSecessionService.shared.imposeMartialLaw(on: region, game: game)
        game.setIntVariable(Self.interventionKey(regionId), game.turnNumber)
        return true
    }

    static func interventionKey(_ regionId: String) -> String { "grid_intervention_\(regionId)" }

    // MARK: Storage

    private func save(_ list: [GridOrder], game: Game) {
        guard !list.isEmpty else {
            game.variables.removeValue(forKey: Self.key)
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(list), let raw = String(data: data, encoding: .utf8) {
            game.variables[Self.key] = raw
        }
    }
}

// MARK: - The society levers as the Grid prices and describes them (§2.9)

/// The Grid's table for the six society levers: id, title, price and the
/// four costs, from §2.9's rows. The owner's `apply` enforces the price;
/// this table only shows it. Laws and the Year 99 reassessment are not
/// orders (§7.1.7's law class) and are not here.
enum GridSocietyLevers {

    static let welfareLevels = 0...4
    static let portalLevels = 0...3

    static func leverId(for move: SocietyMove) -> String {
        switch move {
        case .welfare: return "welfare"
        case .benefit: return "benefit"
        case .survey: return "survey"
        case .assessment: return "assessment"
        case .portal: return "portal"
        case .equalHearing: return "equalHearing"
        }
    }

    /// The draft slot a move occupies: one per setting lever (a second
    /// welfare or Portal level replaces the first), one per segment for a
    /// benefit, one each for the survey and the assessment.
    static func slotKey(for move: SocietyMove) -> String {
        switch move {
        case .benefit(let segment): return "benefit.\(segment.rawValue)"
        default: return leverId(for: move)
        }
    }

    /// The part of a sheet id that tells two moves of one lever apart.
    static func payloadKey(for move: SocietyMove) -> String {
        switch move {
        case .welfare(let level): return "\(level)"
        case .benefit(let segment): return segment.rawValue
        case .survey, .assessment: return "none"
        case .portal(let level): return "\(level)"
        case .equalHearing(let on): return on ? "issue" : "revoke"
        }
    }

    static func title(for move: SocietyMove) -> String {
        switch move {
        case .welfare(let level): return "Welfare level \(level): \(welfareName(level))"
        case .benefit(let segment): return "Targeted benefit: \(segment.displayName.lowercased())"
        case .survey: return "Anonymous survey"
        case .assessment: return "Data Administration assessment"
        case .portal(let level): return "Portal responsiveness \(level): \(portalName(level))"
        case .equalHearing(let on): return on ? "Equal-hearing order" : "Revoke the equal-hearing order"
        }
    }

    static func summary(for move: SocietyMove) -> String {
        switch move {
        case .welfare(let level):
            let note = (level == 0 || level == 4) ? " Levels 0 and 4 also go to a Standing Committee vote." : ""
            return "Sets the social programs floor for every segment.\(note)"
        case .benefit(let segment):
            return "Six turns of relief for the \(segment.displayName.lowercased()), at most two benefits at once. Recipients go on a watch list."
        case .survey:
            return "A list-experiment survey of private support, one turn, narrow band. Four-turn cooldown; repeat surveys widen the band."
        case .assessment:
            return "Asks the Central Data Administration for its reading of private support, fear, organization and grievance now instead of at its four-turn cadence."
        case .portal(let level):
            return "The share of petitions answered: \(portalAnswerRate(level)). Answering teaches that pressure works."
        case .equalHearing(let on):
            return on
                ? "Petitions in the minority language and from the March are handled like any other. Buys the periphery's complaints."
                : "Ends the equal-hearing order. Revoking it after it stood is read as a verdict."
        }
    }

    /// Directive points and treasury at the owner's price (§2.8, §2.9).
    static func price(for move: SocietyMove) -> (dp: Int, treasury: Int) {
        switch move {
        case .survey: return (1, BalanceConfig.societySurveyCost)
        case .welfare, .benefit, .assessment, .portal, .equalHearing: return (1, 0)
        }
    }

    /// §2.9's four costs, as sentences.
    static func fourCosts(for move: SocietyMove) -> FourCosts {
        switch move {
        case .welfare:
            return FourCosts(
                fiscal: "Social programs ×0.6 / 0.8 / 1 / 1.4 / 1.9 by level: about −2.4 to +5.4 a turn at the opening.",
                informational: "Above level 2 retirees and rural complain less, so the Portal reads them more faintly.",
                agent: "The Finance minister skims a share of every program.",
                backlash: "Each cut is a grievance shock of +4 for retirees and rural.",
                overused: "After 8 turns at level 3 or 4 expectations re-center; a treasury crisis adds arrears."
            )
        case .benefit:
            return FourCosts(
                fiscal: "0.12 treasury per point of share a turn (youth 1.4, workers 3.2, periphery 0.5).",
                informational: "Recipients falsify more; information quality −1 while it runs.",
                agent: "Delivery depends on the segment's first secretaries' competence.",
                backlash: "A watch list grows 0.3 a turn; other aggrieved segments resent the seepage; +3 grievance when it ends.",
                overused: "Every renewal is a cliff, and the watch list only grows."
            )
        case .survey:
            return FourCosts(
                fiscal: "8 treasury.",
                informational: "Reads private support only; each survey in the last 8 turns widens the next band.",
                agent: "Leak chance 10% plus (100 − network)/10, +10 if the Party School's rector stands against you.",
                backlash: "A leak while private support is low: elite loyalty −3, rival threat +4, credibility −2.",
                overused: "The band widens with every repeat, and the rival quotes your numbers at the plenum."
            )
        case .assessment:
            return FourCosts(
                fiscal: "None beyond the Administration's own upkeep.",
                informational: "Shaded by the Director's agenda: an ambitious one inflates the threat.",
                agent: "The Director's reliance +8: he learns you cannot see without him.",
                backlash: "Inflated threat reports push the apparatus toward repression.",
                overused: "Every request deepens the guardian's leverage over you."
            )
        case .portal:
            return FourCosts(
                fiscal: "Upkeep 0 / 0.3 / 0.8 / 1.5 a turn by level.",
                informational: "Information quality +2 per level above 1 (−2 at 0, when the Portal goes deaf); answered petitioners are the vocal and the safe.",
                agent: "Governors lose their filter; each step up costs every seated first secretary a point of disposition.",
                backlash: "Protest learning +0.5 a turn above level 1: answering teaches that pressure works.",
                overused: "Held at 3, protest learning settles near 20 and strikes and protests come easier."
            )
        case .equalHearing:
            return FourCosts(
                fiscal: "Upkeep 0.2 a turn.",
                informational: "None: this is the information it buys. The periphery's complaints are finally read.",
                agent: "The Border Zone's first secretary, when seated, takes it as a slight (−5).",
                backlash: "The old guard marks you down (−2 standing with the faction).",
                overused: "Revoking it after it stood is read as a verdict: periphery injustice +2."
            )
        }
    }

    /// The strip's meters for each move (0–3): how heavy each cost is.
    static func costLevels(for move: SocietyMove) -> FourCostLevels {
        switch move {
        case .welfare(let level):
            let fiscal = [0, 0, 1, 2, 3][min(4, max(0, level))]
            return FourCostLevels(fiscal: fiscal, informational: 1, agent: 1, backlash: level < 2 ? 2 : 1)
        case .benefit(let segment):
            return FourCostLevels(fiscal: segment == .workers ? 2 : 1, informational: 1, agent: 1, backlash: 2)
        case .survey:
            return FourCostLevels(fiscal: 2, informational: 1, agent: 2, backlash: 2)
        case .assessment:
            return FourCostLevels(fiscal: 0, informational: 2, agent: 3, backlash: 1)
        case .portal(let level):
            let fiscal = [0, 1, 2, 3][min(3, max(0, level))]
            return FourCostLevels(fiscal: fiscal, informational: level == 0 ? 2 : 1,
                                  agent: level >= 2 ? 2 : 1, backlash: level >= 2 ? 2 : 0)
        case .equalHearing(let on):
            return FourCostLevels(fiscal: 1, informational: 0, agent: 1, backlash: on ? 1 : 2)
        }
    }

    static func welfareName(_ level: Int) -> String {
        switch level {
        case 0: return "austerity"
        case 1: return "thin"
        case 2: return "the present floor"
        case 3: return "broad"
        default: return "broad floor"
        }
    }

    static func portalName(_ level: Int) -> String {
        switch level {
        case 0: return "deaf"
        case 1: return "token"
        case 2: return "responsive"
        default: return "open"
        }
    }

    static func portalAnswerRate(_ level: Int) -> String {
        switch level {
        case 0: return "10%"
        case 1: return "30%"
        case 2: return "45%"
        default: return "60%"
        }
    }
}

// MARK: - The five instruments' four costs (§2.8)

enum GridInstrumentCosts {
    static func fourCosts(for instrument: SocietyInstrument) -> FourCosts {
        switch instrument {
        case .regionalReport:
            return FourCosts(
                fiscal: "None new: the offices exist.",
                informational: "Padded by the first secretary; suppressed incidents are hidden, visible ones never.",
                agent: "Governors pad to protect their stability record.",
                backlash: "Audits insult the governor's patrons.",
                overused: "A region that is always audited learns to hide better."
            )
        case .sentimentEngine:
            return FourCosts(
                fiscal: "0.5 a turn on the Stability Maintenance line.",
                informational: "Blind to falsification; reads its own flooding back as calm.",
                agent: "The Chairman of State Broadcasting can tune it.",
                backlash: "Its trending lists feed the censors, so leaning on it tightens censorship.",
                overused: "The Engine says the factories are content while the survey says otherwise."
            )
        case .portal:
            return FourCosts(
                fiscal: "The responsiveness upkeep, 0–1.5 a turn, and 0.2 for equal hearing.",
                informational: "Selection: the angriest complain, the fearful stay silent, intercepted petitions never arrive.",
                agent: "Governors intercept petitioners.",
                backlash: "Answering teaches that pressure works: protest learning rises.",
                overused: "An open Portal makes strikes and protests easier to call."
            )
        case .dataAdministration:
            return FourCosts(
                fiscal: "The fusion upkeep of the surveillance stack.",
                informational: "The Director's bias: ambition inflates the threat; a Director against you understates the gap.",
                agent: "Reliance and leverage for the guardian with every request.",
                backlash: "Inflated threat reports push toward repression.",
                overused: "The Director becomes the only one who can tell you what the country thinks."
            )
        case .survey:
            return FourCosts(
                fiscal: "8 treasury a survey.",
                informational: "Support only; repeat surveys degrade the band.",
                agent: "A leak chance that rises as your network thins and the Party School turns against you.",
                backlash: "A leak while private support is low costs elite loyalty, credibility and feeds the rival.",
                overused: "Surveyed too often, the numbers leak and the band widens."
            )
        }
    }

    /// The strip's meters for each instrument (0–3).
    static func costLevels(for instrument: SocietyInstrument) -> FourCostLevels {
        switch instrument {
        case .regionalReport: return FourCostLevels(fiscal: 0, informational: 2, agent: 2, backlash: 1)
        case .sentimentEngine: return FourCostLevels(fiscal: 1, informational: 2, agent: 1, backlash: 1)
        case .portal: return FourCostLevels(fiscal: 1, informational: 2, agent: 2, backlash: 2)
        case .dataAdministration: return FourCostLevels(fiscal: 1, informational: 2, agent: 3, backlash: 2)
        case .survey: return FourCostLevels(fiscal: 2, informational: 1, agent: 2, backlash: 2)
        }
    }

    /// The post behind each instrument (§2.8's "Run by" column).
    static func operatorPostId(for instrument: SocietyInstrument) -> String? {
        switch instrument {
        case .regionalReport: return nil          // the seven first secretaries
        case .sentimentEngine: return "broadcasting"
        case .portal: return "general_department"
        case .dataAdministration: return "first_deputy_protection"
        case .survey: return "party_school"
        }
    }

    /// The field each instrument's row reads first (§2.8's "Reads" column).
    static func primaryField(for instrument: SocietyInstrument) -> SocietyField {
        switch instrument {
        case .regionalReport: return .regionalMood
        case .sentimentEngine: return .expressedSupport
        case .portal: return .grievance
        case .dataAdministration: return .realSupport
        case .survey: return .realSupport
        }
    }

    /// The refresh price shown on S2 (§2.8's cadence and cost column).
    static func refreshNote(for instrument: SocietyInstrument) -> String {
        switch instrument {
        case .regionalReport: return "Every turn"
        case .sentimentEngine: return "Every turn · 0.5 a turn"
        case .portal: return "Every turn · responsiveness upkeep"
        case .dataAdministration: return "Every 4 turns · on request 1 DP, reliance +8 (about +2 leverage)"
        case .survey: return "On request · 1 DP + 8 treasury · 4-turn cooldown"
        }
    }
}
