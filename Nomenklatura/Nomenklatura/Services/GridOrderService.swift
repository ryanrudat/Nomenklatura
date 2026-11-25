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
//  general pool, calls the owner's executor and refunds exactly what it took
//  when the executor refuses. Only an order still drafted this turn can be
//  signed. The owner charges its own treasury and checks its own cooldowns
//  inside the executor; `GridOrder.treasury` is the displayed price, and the
//  owner's lock reason (`SocietyService.leverRefusal`) is what the sheets and
//  the GRID ORDERS block show before anyone signs.
//
//  Views call the lock checks from `body`, so none of them seeds
//  `society_state`: with no saved state they report nothing to refuse, and
//  `sign` asks the owner again.
//
//  `availableLevers(game:)` is §7.1.7's lever contract as `GridLever`
//  values (society orders, region interventions, the Year 99 reassessment)
//  for the harness's `nextGridLever`; `perform(_:game:)` plays one.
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

    /// Points available to an order: Grid points plus the general pool. In
    /// the new loop, the day's Hours (`Game.signingPoints`): the directive
    /// phase that refills both pools is never entered there.
    func availablePoints(in game: Game) -> Int {
        game.isTodayLoop ? game.signingPoints : gridPoints(in: game) + game.directivePoints
    }

    /// Why a society move cannot be signed on the spot in the new loop: the
    /// owner's refusal, else the day's Hours. Nil when it can.
    func signNowLockReason(for move: SocietyMove, game: Game) -> String? {
        if let refusal = lockReason(for: move, game: game) { return refusal }
        let price = GridSocietyLevers.price(for: move).dp
        return price > game.signingPoints ? "No Hours left today. The order costs \(TodayLoop.hoursText(price))." : nil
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

    /// Why nothing can be drafted now; nil when drafting is open. Orders are
    /// signed in the directive phase and lapse at turn end, so a draft made
    /// once the personal-action phase has begun could never be signed.
    func draftLockReason(game: Game) -> String? {
        guard game.phase == GamePhase.personalAction.rawValue else { return nil }
        return "The directive phase has passed this turn. An order drafted now would lapse unsigned."
    }

    /// Draft an order; one with the same id (the same owner and lever slot
    /// this turn: one welfare level, one Portal level, one equal-hearing
    /// order, one survey, one assessment, one benefit per segment) replaces
    /// the earlier draft instead of stacking beside it. Nil, drafting
    /// nothing, when `draftLockReason` gives a reason.
    @discardableResult
    func draft(_ order: GridOrder, game: Game) -> GridOrder? {
        guard draftLockReason(game: game) == nil else { return nil }
        var list = drafts(in: game).filter { $0.id != order.id }
        list.append(order)
        save(list, game: game)
        return order
    }

    /// The draft an order would replace: the same slot this turn holding a
    /// different move (welfare 3 drafted over welfare 1).
    func replacedDraft(by order: GridOrder, game: Game) -> GridOrder? {
        drafts(in: game).first { $0.id == order.id && $0.payload != order.payload }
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

    // MARK: Lock reasons (§7.1.7 "The lever contract")

    /// Whether the society model has a saved state. Every lock check a view
    /// makes goes through this first, so a render never seeds the state.
    static func hasSocietyState(_ game: Game) -> Bool {
        SocietyService.shared.peekState(in: game) != nil
    }

    /// The owner's reason a society move cannot be signed now
    /// (`SocietyService.leverRefusal`: a survey in the field or short of
    /// treasury, a third benefit, a setting already in force, a vote already
    /// pending), or nil. A game with no society state yet reports nothing;
    /// `sign` asks the owner again.
    func lockReason(for move: SocietyMove, game: Game) -> String? {
        guard Self.hasSocietyState(game) else { return nil }
        return SocietyService.shared.leverRefusal(move, game: game)
    }

    /// The owner's lock reason for a drafted order.
    func lockReason(for order: GridOrder, game: Game) -> String? {
        switch order.owner {
        case Self.societyOwner:
            guard let move = order.societyMove else { return "This order can no longer be read." }
            return lockReason(for: move, game: game)
        default:
            return "No office executes this order yet."
        }
    }

    // MARK: Signing

    /// Sign a drafted order: spend its directive points (Grid points first,
    /// then the general pool), run the owner's executor, and refund what was
    /// spent when it refuses. Returns whether the order took effect. A signed
    /// order leaves the queue; a refused one stays drafted. Only the order as
    /// it is drafted this turn can be signed: a second tap, or a caller
    /// holding a copy that was since replaced or signed, spends nothing.
    @discardableResult
    func sign(_ order: GridOrder, game: Game) -> Bool {
        guard order.turn == game.turnNumber,
              let drafted = drafts(in: game).first(where: { $0.id == order.id && $0.payload == order.payload }),
              spendAndExecute(drafted, game: game) else { return false }
        discard(drafted, game: game)
        return true
    }

    /// Sign a society move without drafting it first: the harness's path
    /// (§2.10 `nextSocietyMove` → `sign` → `SocietyService.apply`), at the
    /// same price and through the same executor as a signed draft. A draft
    /// in the same slot this turn is consumed when the move takes effect.
    @discardableResult
    func sign(_ move: SocietyMove, game: Game) -> Bool {
        guard let order = makeOrder(move, game: game), spendAndExecute(order, game: game) else { return false }
        discard(order, game: game)
        return true
    }

    /// Spend `order.dp`, Grid points first, then the general pool; refuse,
    /// spending nothing, when both together are short. Run the owner's
    /// executor and, when it refuses, give back exactly what was taken (an
    /// executor that changed the pools itself before refusing keeps its
    /// change).
    private func spendAndExecute(_ order: GridOrder, game: Game) -> Bool {
        // The new loop pays in Hours, with the same refund when the owner
        // refuses.
        if game.isTodayLoop {
            guard order.dp <= game.signingPoints else { return false }
            game.spendSigningPoints(order.dp)
            guard execute(order, game: game) else {
                game.spendSigningPoints(-order.dp)
                return false
            }
            return true
        }

        let fromGrid = max(0, min(order.dp, gridPoints(in: game)))
        let fromGeneral = max(0, order.dp - fromGrid)
        guard fromGeneral <= game.directivePoints else { return false }

        game.setIntVariable(Self.pointsKey, gridPoints(in: game) - fromGrid)
        game.directivePoints -= fromGeneral

        guard execute(order, game: game) else {
            game.setIntVariable(Self.pointsKey, gridPoints(in: game) + fromGrid)
            game.directivePoints += fromGeneral
            return false
        }
        return true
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
        guard Self.interventionOffered(region) else {
            return "Offered only while the reported status is unrest or worse."
        }
        let cooldown = interventionCooldownRemaining(regionId: regionId, game: game)
        if cooldown > 0 {
            return "Cooldown: \(cooldown) turn\(cooldown == 1 ? "" : "s")."
        }
        if game.actionPoints < BalanceConfig.gridRegionInterventionAP {
            return game.isTodayLoop ? "No Hours left today." : "No action points left this turn."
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

    /// A region intervention is offered while the reported status is unrest
    /// or worse and the region has not seceded (§7.1.6).
    static func interventionOffered(_ region: Region) -> Bool {
        region.status.severity >= RegionStatus.unrest.severity && region.status != .seceded
    }

    // MARK: The Year 99 reassessment (§2.9, §7.1.7's law class)

    /// Why the reassessment cannot be sponsored now, or nil: the owner's
    /// `year99Refusal` (already reassessed, already on the agenda, no
    /// committee sitting) and the sponsor's AP. Never seeds the state.
    func reassessmentLockReason(game: Game) -> String? {
        guard Self.hasSocietyState(game) else { return "The society file has not been opened yet." }
        if let reason = SocietyService.shared.year99Refusal(game: game) { return reason }
        if game.actionPoints < BalanceConfig.gridLawSponsorAP { return game.isTodayLoop ? "No Hours left today." : "No action points left this turn." }
        return nil
    }

    /// Sponsor the reassessment: the owner puts it to the next Standing
    /// Committee meeting (`proposeYear99Reassessment`) and the Grid, the law
    /// path the Levers lane names, charges `gridLawSponsorAP` only when the
    /// item is filed. Returns whether it was.
    @discardableResult
    func sponsorYear99Reassessment(game: Game) -> Bool {
        guard game.actionPoints >= BalanceConfig.gridLawSponsorAP,
              SocietyService.shared.proposeYear99Reassessment(game: game) else { return false }
        game.actionPoints -= BalanceConfig.gridLawSponsorAP
        return true
    }

    // MARK: The lever list (§7.1.7 "The lever contract")

    /// One lever and the action that plays it.
    private struct LeverEntry {
        let lever: GridLever
        let run: @MainActor () -> Bool
    }

    /// Every lever the Grid offers this turn as a `GridLever`, in a fixed
    /// order: the society orders (agency orders, in `candidateMoves` order),
    /// the region interventions (attention, regions by sorted id, deployment
    /// levels in declaration order), then the Year 99 reassessment (law).
    /// Locked levers are listed with their reason. The harness's
    /// `nextGridLever` reads this list and plays a choice through `perform`;
    /// the society orders are its `nextSocietyMove` hook's, so a strategy
    /// that plays both should skip `.agencyOrder` here. The assembly and
    /// religious-practice laws open `LawProposalSheet`, whose sponsor path is
    /// the law owner's, and are not listed. No RNG; seeds nothing.
    func availableLevers(game: Game) -> [GridLever] {
        leverEntries(game: game).map(\.lever)
    }

    /// Play one lever from `availableLevers`, by id; false, spending nothing,
    /// when it is not offered or is locked now.
    @discardableResult
    func perform(_ lever: GridLever, game: Game) -> Bool {
        guard let entry = leverEntries(game: game).first(where: { $0.lever.id == lever.id }),
              entry.lever.isAvailable else { return false }
        return entry.run()
    }

    private func leverEntries(game: Game) -> [LeverEntry] {
        var entries: [LeverEntry] = []
        let points = availablePoints(in: game)

        let state = Self.hasSocietyState(game) ? SocietyService.shared.state(in: game) : SocietyState()
        for move in GridSocietyLevers.candidateMoves(state: state) {
            let price = GridSocietyLevers.price(for: move)
            var reason = lockReason(for: move, game: game)
            if reason == nil, price.dp > points { reason = "Not enough directive points." }
            let lever = GridLever(
                id: "\(Self.societyOwner).\(GridSocietyLevers.leverKey(for: move))",
                owner: Self.societyOwner,
                costClass: .agencyOrder,
                dp: price.dp,
                treasury: price.treasury,
                lockReason: reason.map { LockReason.other($0) },
                fourCosts: GridSocietyLevers.fourCosts(for: move)
            )
            entries.append(LeverEntry(lever: lever, run: { [unowned self] in self.sign(move, game: game) }))
        }

        let regions = game.regions.filter { Self.interventionOffered($0) }.sorted { $0.regionId < $1.regionId }
        for region in regions where region.status != .martial {
            let regionId = region.regionId
            let reason = interventionLockReason(regionId: regionId, game: game)
            let cooldown = interventionCooldownRemaining(regionId: regionId, game: game)
            for level in DeploymentLevel.allCases {
                let lever = GridLever(
                    id: "region.deploy_\(level.rawValue).\(regionId)",
                    owner: "region",
                    costClass: .attention,
                    ap: BalanceConfig.gridRegionInterventionAP,
                    treasury: GridRegionInterventions.deployTreasury(level),
                    cooldownRemaining: cooldown,
                    lockReason: reason.map { LockReason.other($0) },
                    fourCosts: GridRegionInterventions.deployCosts(level)
                )
                entries.append(LeverEntry(lever: lever, run: { [unowned self] in
                    self.deployTroops(regionId: regionId, level: level, game: game)
                }))
            }
            let martial = GridLever(
                id: "region.martial_law.\(regionId)",
                owner: "region",
                costClass: .attention,
                ap: BalanceConfig.gridRegionInterventionAP,
                treasury: GridRegionInterventions.martialLawTreasury(region),
                cooldownRemaining: cooldown,
                lockReason: reason.map { LockReason.other($0) },
                fourCosts: GridRegionInterventions.martialLawCosts(region)
            )
            entries.append(LeverEntry(lever: martial, run: { [unowned self] in
                self.imposeMartialLaw(regionId: regionId, game: game)
            }))
        }

        let reassessment = GridLever(
            id: "\(Self.societyOwner).\(SocietyService.reassessLeverId)",
            owner: Self.societyOwner,
            costClass: .law,
            ap: BalanceConfig.gridLawSponsorAP,
            lockReason: reassessmentLockReason(game: game).map { LockReason.other($0) },
            fourCosts: GridSocietyLevers.reassessmentFourCosts
        )
        entries.append(LeverEntry(lever: reassessment, run: { [unowned self] in
            self.sponsorYear99Reassessment(game: game)
        }))
        return entries
    }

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
/// this table only shows it. Laws are not orders (§7.1.7's law class); the
/// Year 99 reassessment's four costs are here for its sponsor sheet.
enum GridSocietyLevers {

    static let welfareLevels = 0...4
    static let portalLevels = 0...3

    /// The society orders a turn can offer, in a fixed order: welfare levels,
    /// a benefit per segment (`SegmentId` order), the survey, the
    /// assessment, Portal levels, then the equal-hearing order. Settings
    /// already in force are left out.
    static func candidateMoves(state: SocietyState) -> [SocietyMove] {
        var moves: [SocietyMove] = welfareLevels.filter { $0 != state.welfareLevel }.map { .welfare($0) }
        moves += SegmentId.allCases.map { .benefit($0) }
        moves += [.survey, .assessment]
        moves += portalLevels.filter { $0 != state.portalResponsiveness }.map { .portal($0) }
        moves.append(.equalHearing(!state.equalHearing))
        return moves
    }

    /// A move's key within the society owner, unique per move:
    /// "welfare.3", "benefit.youth", "survey", "portal.2", "equalHearing.issue".
    static func leverKey(for move: SocietyMove) -> String {
        switch move {
        case .survey, .assessment: return leverId(for: move)
        default: return "\(leverId(for: move)).\(payloadKey(for: move))"
        }
    }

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
            return "A list-experiment survey of private support, one turn, narrow band. \(BalanceConfig.societySurveyCooldown)-turn cooldown; repeat surveys widen the band."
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
                fiscal: "\(BalanceConfig.societySurveyCost) treasury.",
                informational: "Reads private support only; each survey in the last 8 turns widens the next band.",
                agent: "Leak chance 10% plus (100 − network)/10, +10 if the Party School's rector stands against you.",
                backlash: "A leak while private support is low: elite loyalty −3, rival threat +4, credibility −2.",
                overused: "The band widens with every repeat, and the rival quotes your numbers at the plenum."
            )
        case .assessment:
            return FourCosts(
                fiscal: "None beyond the Administration's own upkeep.",
                informational: "Shaded by the Director's agenda: an ambitious one inflates the threat.",
                agent: "The Director's reliance +8: the Director learns you cannot see without them.",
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

    /// §2.9's row for the Year 99 reassessment, sponsored for 1 AP and voted
    /// at the next Standing Committee meeting.
    static let reassessmentFourCosts = FourCosts(
        fiscal: "Compensation to the families: 2 treasury a turn for 4 turns.",
        informational: "Information quality +5 as people talk; the survey's fear noise halves for 8 turns.",
        agent: "The Predecessor −30 and their faction −10 disposition; the Deputy General Secretary who cleared the square −20; elite loyalty −10.",
        backlash: "Injustice −10 for youth, the urban middle class and workers, and their Year 99 memory floors lift; private support +3; thresholds −5 for 6 turns.",
        overused: "Once only. Opened during unrest, the reassessment can become the cascade."
    )

    static let reassessmentCostLevels = FourCostLevels(fiscal: 1, informational: 1, agent: 3, backlash: 2)

    /// "1 DP", "1 DP + 8": the price as a lever button prints it.
    static func priceText(for move: SocietyMove) -> String {
        let price = price(for: move)
        return price.treasury > 0 ? "\(price.dp) DP + \(price.treasury)" : "\(price.dp) DP"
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

// MARK: - Cost meters

/// How heavy each of the four costs is, 0 (none) to 3 (heavy), for the
/// FourCostStrip's meters. Presentation only: the owner's sentences are the
/// price. Lives beside the tables that fill it, so the service does not
/// depend on a view file.
struct FourCostLevels: Equatable {
    var fiscal: Int
    var informational: Int
    var agent: Int
    var backlash: Int

    static let maxLevel = 3
}

// MARK: - The region interventions' four costs (§7.1.6)

/// The two interventions as RegionSecessionService prices them, in words,
/// for RegionDetailSheet and the lever list. Effects §3 adds later are
/// marked as arriving with the surveillance phase.
@MainActor
enum GridRegionInterventions {

    /// The treasury `deployTroops` charges by level.
    static func deployTreasury(_ level: DeploymentLevel) -> Int {
        switch level {
        case .minimal: return 5
        case .moderate: return 15
        case .overwhelming: return 30
        }
    }

    static func deployCosts(_ level: DeploymentLevel) -> FourCosts {
        let intensity = Int((BalanceConfig.societyTroopIntensities[level.rawValue] ?? 8).rounded())
        let backlash: String
        switch level {
        case .minimal:
            backlash = "Popular loyalty −3 here; injustice from a visible-repression impulse of intensity \(intensity)."
        case .moderate:
            backlash = "Popular loyalty −8 here; world tension +5; a visible-repression impulse of intensity \(intensity)."
        case .overwhelming:
            backlash = "Popular loyalty −20 here; world tension +15; a visible-repression impulse of intensity \(intensity)."
        }
        return FourCosts(
            fiscal: level == .overwhelming
                ? "Treasury −\(deployTreasury(level)); reputation −10."
                : "Treasury −\(deployTreasury(level)).",
            informational: "The region's segments falsify more, so the Engine reads calm.",
            agent: "Occupation lifts party control here, so the first secretary's reported status improves.",
            backlash: backlash,
            overused: "Injustice outlasts the fear."
        )
    }

    static func deployLevels(_ level: DeploymentLevel) -> FourCostLevels {
        switch level {
        case .minimal: return FourCostLevels(fiscal: 1, informational: 1, agent: 1, backlash: 1)
        case .moderate: return FourCostLevels(fiscal: 2, informational: 1, agent: 1, backlash: 2)
        case .overwhelming: return FourCostLevels(fiscal: 3, informational: 2, agent: 1, backlash: 3)
        }
    }

    /// The treasury `imposeMartialLaw` charges (`martialLawNationalCosts`).
    static func martialLawTreasury(_ region: Region) -> Int {
        -(RegionSecessionService.shared.martialLawNationalCosts(for: region)["treasury"] ?? -20)
    }

    static func martialLawCosts(_ region: Region) -> FourCosts {
        let costs = RegionSecessionService.shared.martialLawNationalCosts(for: region)
        let intensity = Int(BalanceConfig.societyMartialLawIntensity.rounded())
        return FourCosts(
            fiscal: "Treasury \(costs["treasury"] ?? -20).",
            informational: "Grid zone coverage halves while the movement order lasts (with the surveillance phase).",
            agent: "The warden pads their returns +2 a turn (with the surveillance phase).",
            backlash: "Stability \(costs["stability"] ?? -5), world tension +\(costs["worldTension"] ?? 10), international standing \(costs["internationalStanding"] ?? -15); a visible-repression impulse of intensity \(intensity) every turn it lasts.",
            overused: "It lifts by itself once secession reaches zero for long enough; the grievance stays."
        )
    }

    static let martialLawLevels = FourCostLevels(fiscal: 3, informational: 2, agent: 1, backlash: 3)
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
                fiscal: "\(BalanceConfig.societySurveyCost) treasury a survey.",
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
        case .survey:
            let price = GridSocietyLevers.price(for: .survey)
            return "On request · \(price.dp) DP + \(price.treasury) treasury · \(BalanceConfig.societySurveyCooldown)-turn cooldown"
        }
    }
}
