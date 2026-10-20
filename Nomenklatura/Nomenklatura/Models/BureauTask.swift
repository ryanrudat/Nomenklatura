//
//  BureauTask.swift
//  Nomenklatura
//
//  Directive cards: the actionable tasks the General Secretary signs in the
//  directive phase (and the Ledger operations center). One builder,
//  `BureauTask.directiveTasks(for:game:)`, produces every bureau's cards from
//  its action list (design §10.1, ruling R17). Also the directive drafts the
//  portals write and the directive phase signs (`DirectiveDraftStore`).
//

import Foundation

// MARK: - Bureau Task

/// An actionable task available from the directive phase or the Ledger
struct BureauTask: Identifiable, Sendable {
    let id: String
    let bureauTrack: String                    // ExpandedCareerTrack.rawValue
    let name: String
    let briefDescription: String
    let fullDescription: String
    let iconName: String

    // Link to existing action systems
    let actionId: String                       // ID in SecurityAction, PartyAction, etc.
    let actionCategory: String                 // e.g., "security", "party", "military", "diplomatic", "stateMinistry"

    // Requirements
    let minimumPosition: Int                   // Required position level (0-8)
    let requiredAffinity: Int                  // Required affinity with bureau (0-100)
    let networkCost: Int                       // Network points required
    let cooldownTurns: Int                     // Turns before can use again

    // Availability state
    var isAvailable: Bool
    var unavailableReason: String?
    var cooldownRemaining: Int                 // 0 if available

    // Effects preview
    var estimatedDuration: Int?                // Turns to complete
    var riskLevel: BureauRiskLevel
    var potentialEffects: [String]             // Brief list like ["±Stability", "-Network"]

    // MARK: - Computed Properties

    var bureau: ExpandedCareerTrack? {
        ExpandedCareerTrack(rawValue: bureauTrack)
    }

    var isOnCooldown: Bool {
        cooldownRemaining > 0
    }

    var canInitiate: Bool {
        isAvailable && !isOnCooldown
    }

    // MARK: - Initialization

    init(
        id: String,
        bureauTrack: String,
        name: String,
        briefDescription: String,
        fullDescription: String = "",
        iconName: String,
        actionId: String,
        actionCategory: String,
        minimumPosition: Int = 0,
        requiredAffinity: Int = 0,
        networkCost: Int = 0,
        cooldownTurns: Int = 0,
        isAvailable: Bool = true,
        unavailableReason: String? = nil,
        cooldownRemaining: Int = 0,
        estimatedDuration: Int? = nil,
        riskLevel: BureauRiskLevel = .moderate,
        potentialEffects: [String] = []
    ) {
        self.id = id
        self.bureauTrack = bureauTrack
        self.name = name
        self.briefDescription = briefDescription
        self.fullDescription = fullDescription.isEmpty ? briefDescription : fullDescription
        self.iconName = iconName
        self.actionId = actionId
        self.actionCategory = actionCategory
        self.minimumPosition = minimumPosition
        self.requiredAffinity = requiredAffinity
        self.networkCost = networkCost
        self.cooldownTurns = cooldownTurns
        self.isAvailable = isAvailable
        self.unavailableReason = unavailableReason
        self.cooldownRemaining = cooldownRemaining
        self.estimatedDuration = estimatedDuration
        self.riskLevel = riskLevel
        self.potentialEffects = potentialEffects
    }
}

// MARK: - Bureau ↔ action category

extension ExpandedCareerTrack {
    /// The `BureauTask.actionCategory` string each bureau's cards carry; nil
    /// for the two tracks that are not bureaus.
    var directiveActionCategory: String? {
        switch self {
        case .securityServices: return "security"
        case .partyApparatus: return "party"
        case .economicPlanning: return "economic"
        case .militaryPolitical: return "military"
        case .foreignAffairs: return "diplomatic"
        case .stateMinistry: return "stateMinistry"
        case .shared, .regional: return nil
        }
    }
}

// MARK: - Directive Drafts (ruling R17)

/// A bureau action drafted on a portal (or a card) at any time, waiting to be
/// signed in the directive phase. Unsigned drafts are cleared at turn end.
struct DirectiveDraft: Codable, Equatable, Identifiable {
    var bureau: ExpandedCareerTrack
    var actionId: String
    var variantId: String? = nil
    var target: DirectiveTarget? = nil
    var viaCommittee: Bool = false
    var turn: Int

    /// Stable identity for lists: a second draft of the same action on the
    /// same target in the same turn replaces the first.
    var id: String {
        "\(bureau.rawValue).\(actionId):\(variantId ?? "-"):\(target?.leverKey ?? "none"):\(turn)"
    }
}

/// The draft queue, `game.variables["directive_drafts"]` as sorted-key JSON.
enum DirectiveDraftStore {
    static let key = "directive_drafts"

    static func drafts(in game: Game) -> [DirectiveDraft] {
        guard let raw = game.variables[key], let data = raw.data(using: .utf8),
              let list = try? JSONDecoder().decode([DirectiveDraft].self, from: data) else { return [] }
        return list
    }

    /// Append a draft; an identical draft (same id) is replaced, not duplicated.
    static func add(_ draft: DirectiveDraft, game: Game) {
        var list = drafts(in: game).filter { $0.id != draft.id }
        list.append(draft)
        save(list, game: game)
    }

    static func remove(_ draft: DirectiveDraft, game: Game) {
        save(drafts(in: game).filter { $0.id != draft.id }, game: game)
    }

    /// Drop every unsigned draft (turn end).
    static func clear(game: Game) {
        guard game.variables[key] != nil else { return }
        game.variables.removeValue(forKey: key)
    }

    private static func save(_ list: [DirectiveDraft], game: Game) {
        guard !list.isEmpty else {
            game.variables.removeValue(forKey: key)
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let data = try? encoder.encode(list), let raw = String(data: data, encoding: .utf8) {
            game.variables[key] = raw
        }
    }
}

// MARK: - Registry warm-up

extension BureauActionRegistry {
    /// Touch the six bureau services so every owner is registered before
    /// anything dispatches by bureau. Each service registers in its
    /// singleton's `init`, so a cold process has an empty registry until
    /// something touches `.shared`: a save reopened straight into a Standing
    /// Committee meeting with a pending `lever:` item, or the first build of
    /// the directive cards, would otherwise find no owner. Called from the
    /// bootstrap, `TurnCoordinator.startTurn`, `completeMeeting` and
    /// `directiveTasks`; idempotent and cheap after the first call.
    static func ensureRegistered() {
        _ = SecurityActionService.shared
        _ = PartyActionService.shared
        _ = EconomicActionService.shared
        _ = MilitaryActionService.shared
        _ = DiplomaticActionService.shared
        _ = StateMinistryActionService.shared
    }
}

// MARK: - Target options (owners may adopt)

/// A bureau owner that can list the targets one of its actions accepts, for
/// target kinds the directive phase cannot enumerate itself (`.issue`,
/// `.post`, `.treaty`). `DirectivePhaseView` asks
/// `BureauActionRegistry.owner(for:) as? DirectiveTargetOptions`.
protocol DirectiveTargetOptions: AnyObject {
    func targetOptions(for actionId: String, game: Game) -> [DirectiveTarget]
}

extension DirectiveTarget {
    /// What the pickers and the drafts block print for a target.
    func displayLabel(in game: Game) -> String {
        switch self {
        case .character(let id), .cadre(let id):
            return game.characters.first { $0.id == id }?.name ?? "Unknown official"
        case .detention(let id):
            if let detention = SecurityActionService.shared.getActiveDetentions(for: game).first(where: { $0.id == id }) {
                return "Detainee: \(detention.targetName)"
            }
            return "Detainee"
        case .faction(let factionId):
            return game.factions.first { $0.factionId == factionId }?.name ?? factionId
        case .segment(let segment):
            return segment.displayName
        case .region(let regionId):
            if let region = game.regions.first(where: { $0.regionId == regionId }) { return region.name }
            if let theater = TheaterCommand(rawValue: regionId) { return theater.displayName }
            return regionId
        case .post(let postId, let publish):
            let title = NomenklaturaCatalog.posts.first { $0.id == postId }?.title ?? postId
            return publish ? "\(title) (published)" : "\(title) (quietly)"
        case .issue(let issue):
            return issue.replacingOccurrences(of: "_", with: " ").capitalized
        case .country(let countryId):
            return game.foreignCountries.first { $0.countryId == countryId }?.name ?? countryId
        case .treaty(let treatyId):
            for country in game.foreignCountries {
                if let treaty = country.treaties.first(where: { $0.id == treatyId }) {
                    return "\(treaty.type.displayName) with \(country.name)"
                }
            }
            return "Treaty"
        case .sector(let sector):
            return EconomicSector(rawValue: sector)?.displayName ?? sector
        }
    }
}

extension LockReason {
    /// The card's unavailable-reason text for an owner's lock.
    var directiveReason: String {
        switch self {
        case .positionTooLow(let required, _): return "Requires Position \(required)"
        case .lawNotPassed(let gate): return "Requires: \(gate.displayName)"
        case .statTooLow(let stat, let required): return "Requires \(stat) \(required)"
        case .cooldownActive(let turns): return "On cooldown (\(turns) turns remaining)"
        case .other(let text): return text
        }
    }

    var cooldownTurns: Int {
        if case .cooldownActive(let turns) = self { return turns }
        return 0
    }
}

// MARK: - Static Security tasks

extension BureauTask {

    /// The Inspection Team's one-off treasury, as the action charges it at
    /// signing (`SecurityAction.treasuryCost`, refused when short: R5, R17).
    private static var inspectionTreasury: Int {
        Int(BalanceConfig.secInspectionTreasury.rounded(.up))
    }

    /// Security Services keeps named cards for its signature actions: the four
    /// legacy ones plus the Inspection Team (§5.10), Rectify the Organs and
    /// Hold the Passport (10.2). The last two reference actions the Security
    /// lane adds; until the action exists the card is shown but not in force.
    static func securityTasks() -> [BureauTask] {
        [
            BureauTask(
                id: "sec_open_investigation",
                bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                name: "Open Investigation",
                briefDescription: "Begin investigating a suspicious individual or activity",
                fullDescription: "Launch a formal investigation into potential subversive activities. Requires network resources to gather initial intelligence.",
                iconName: "magnifyingglass",
                actionId: "launch_formal_investigation",
                actionCategory: "security",
                minimumPosition: 3,
                networkCost: 10,
                cooldownTurns: 2,
                estimatedDuration: 3,
                riskLevel: .low,
                potentialEffects: ["-Network", "±Standing", "Intelligence"]
            ),
            BureauTask(
                id: "sec_request_surveillance",
                bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                name: "Request Surveillance",
                briefDescription: "Place a target under surveillance",
                fullDescription: "Submit a surveillance request through proper channels. Higher positions can approve their own requests.",
                iconName: "eye.fill",
                actionId: "conduct_surveillance",
                actionCategory: "security",
                minimumPosition: 2,
                networkCost: 5,
                cooldownTurns: 1,
                estimatedDuration: 1,
                riskLevel: .low,
                potentialEffects: ["-Network", "Evidence"]
            ),
            BureauTask(
                id: "sec_issue_detention",
                bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                name: "Issue Detention Order",
                briefDescription: "Authorize the detention of a suspect",
                fullDescription: "Issue an order to detain an individual for questioning. High-risk action with significant consequences.",
                iconName: "lock.fill",
                actionId: "order_shuanggui",
                actionCategory: "security",
                minimumPosition: 4,
                networkCost: 15,
                cooldownTurns: 3,
                riskLevel: .high,
                potentialEffects: ["-Network", "-Stability", "±Standing", "Evidence"]
            ),
            BureauTask(
                id: "sec_launch_purge",
                bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                name: "Launch Anti-Corruption Campaign",
                briefDescription: "Initiate a systematic campaign against corruption",
                fullDescription: "Begin a coordinated campaign to root out corruption and enemies of the state. Extremely high-risk with far-reaching consequences.",
                iconName: "flame.fill",
                actionId: "launch_anti_corruption_campaign",
                actionCategory: "security",
                minimumPosition: 6,
                networkCost: 30,
                cooldownTurns: 10,
                estimatedDuration: 5,
                riskLevel: .critical,
                potentialEffects: ["-Network", "-Stability", "±Elite Loyalty", "-Popular Support"]
            ),
            BureauTask(
                id: "sec_vertical_inspection",
                bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                name: "Send an Inspection Team",
                briefDescription: "A central team with full authority over one region's apparatus",
                fullDescription: "Dispatch a central inspection team to a region whose own organs can no longer be trusted to report on themselves. The team answers to the capital alone and reads the files the governor would rather it did not. Costs \(inspectionTreasury) from the treasury at signing.",
                iconName: "arrow.up.arrow.down.circle.fill",
                actionId: "order_vertical_inspection",
                actionCategory: "security",
                minimumPosition: 6,
                cooldownTurns: 6,
                estimatedDuration: 2,
                riskLevel: .moderate,
                potentialEffects: ["-\(inspectionTreasury) Treasury", "Evidence", "+Network", "±Stability"]
            ),
            BureauTask(
                id: "sec_rectify_organs",
                bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                name: "Rectify the Organs",
                briefDescription: "Audit the security apparatus's own padded files and idle desks",
                fullDescription: "Order a rectification inside the security organs themselves: quotas audited, informant rolls pruned, idle desks closed. The apparatus resents being inspected by its master, and runs leaner for it.",
                iconName: "checklist",
                actionId: "rectify_the_organs",
                actionCategory: "security",
                minimumPosition: 6,
                cooldownTurns: 8,
                riskLevel: .moderate,
                potentialEffects: ["+Information", "-Backlog", "Chair's Leverage"]
            ),
            BureauTask(
                id: "sec_hold_passport",
                bureauTrack: ExpandedCareerTrack.securityServices.rawValue,
                name: "Hold the Passport",
                briefDescription: "Freeze an official's exit papers at the border gates",
                fullDescription: "Place an official on the exit-ban list. The border troops hold the passport and the Passage Code goes red at every gate. Nothing is said aloud; the official learns of it when the gate refuses them.",
                iconName: "airplane.circle.fill",
                actionId: "hold_passport",
                actionCategory: "security",
                minimumPosition: 5,
                cooldownTurns: 2,
                riskLevel: .low,
                potentialEffects: ["Exit Ban", "-Disposition", "Family Pressure"]
            )
        ]
    }

    // MARK: - Legacy accessor

    /// The static (non-generated) cards of a bureau. Only Security has any;
    /// the Economic and Party wrappers were duplicates of their portals'
    /// actions and are gone. Prefer `directiveTasks(for:game:)`.
    static func tasks(for bureau: ExpandedCareerTrack) -> [BureauTask] {
        switch bureau {
        case .securityServices:
            return securityTasks()
        default:
            return []
        }
    }
}

// MARK: - The one builder (§10.1, R17)

extension BureauTask {

    /// Every directive card of a bureau, with `isAvailable`,
    /// `unavailableReason` and `cooldownRemaining` set. Security: its static
    /// `sec_*` cards plus a generated `dir_<id>` card for each other action;
    /// Party, Military, Foreign Affairs and State Ministry: `dir_<id>` cards
    /// from `allActions`; Economic Planning: none (its rows are AP levers on
    /// the portal). Availability comes from the registered `BureauActionOwner`
    /// when one exists, else from the service's `validateAction` for actions
    /// that need no target, else the cooldown alone.
    static func directiveTasks(for bureau: ExpandedCareerTrack, game: Game) -> [BureauTask] {
        let positionIndex = game.currentPositionIndex
        BureauActionRegistry.ensureRegistered()
        let owner = BureauActionRegistry.owner(for: bureau)
        var cards: [BureauTask]

        switch bureau {
        case .securityServices:
            let statics = securityTasks()
            let coveredIds = Set(statics.map(\.actionId))
            let generated = SecurityAction.allActions
                .filter { !coveredIds.contains($0.id) && $0.effectiveMinimumPosition <= positionIndex }
                .map { action in
                    BureauTask(
                        id: "dir_\(action.id)",
                        bureauTrack: bureau.rawValue,
                        name: action.name,
                        briefDescription: action.description,
                        fullDescription: action.detailedDescription,
                        iconName: action.iconName,
                        actionId: action.id,
                        actionCategory: "security",
                        minimumPosition: action.effectiveMinimumPosition,
                        cooldownTurns: action.cooldownTurns,
                        estimatedDuration: action.executionTurns > 1 ? action.executionTurns : nil,
                        riskLevel: mapRisk(action.riskLevel)
                    )
                }
            cards = statics + generated

        case .partyApparatus:
            cards = PartyAction.allActions
                .filter { $0.minimumPositionIndex <= positionIndex }
                .map { action in
                    BureauTask(
                        id: "dir_\(action.id)",
                        bureauTrack: bureau.rawValue,
                        name: action.name,
                        briefDescription: action.description,
                        fullDescription: action.detailedDescription,
                        iconName: action.iconName,
                        actionId: action.id,
                        actionCategory: "party",
                        minimumPosition: action.minimumPositionIndex,
                        cooldownTurns: action.cooldownTurns,
                        estimatedDuration: action.executionTurns > 1 ? action.executionTurns : nil,
                        riskLevel: mapRisk(action.riskLevel)
                    )
                }

        case .militaryPolitical:
            cards = MilitaryAction.allActions
                .filter { $0.minimumPositionIndex <= positionIndex }
                .map { action in
                    BureauTask(
                        id: "dir_\(action.id)",
                        bureauTrack: bureau.rawValue,
                        name: action.name,
                        briefDescription: action.description,
                        fullDescription: action.detailedDescription,
                        iconName: action.iconName,
                        actionId: action.id,
                        actionCategory: "military",
                        minimumPosition: action.minimumPositionIndex,
                        cooldownTurns: action.cooldownTurns,
                        estimatedDuration: action.executionTurns > 1 ? action.executionTurns : nil,
                        riskLevel: mapRisk(action.riskLevel)
                    )
                }

        case .foreignAffairs:
            cards = DiplomaticAction.allActions
                .filter { $0.minimumPositionIndex <= positionIndex }
                .map { action in
                    BureauTask(
                        id: "dir_\(action.id)",
                        bureauTrack: bureau.rawValue,
                        name: action.name,
                        briefDescription: action.description,
                        fullDescription: action.detailedDescription,
                        iconName: action.iconName,
                        actionId: action.id,
                        actionCategory: "diplomatic",
                        minimumPosition: action.minimumPositionIndex,
                        cooldownTurns: action.cooldownTurns,
                        estimatedDuration: action.executionTurns > 1 ? action.executionTurns : nil,
                        riskLevel: mapRisk(action.riskLevel)
                    )
                }

        case .stateMinistry:
            cards = StateMinistryAction.allActions
                .filter { $0.minimumPositionIndex <= positionIndex }
                .map { action in
                    BureauTask(
                        id: "dir_\(action.id)",
                        bureauTrack: bureau.rawValue,
                        name: action.name,
                        briefDescription: action.description,
                        fullDescription: action.detailedDescription,
                        iconName: action.iconName,
                        actionId: action.id,
                        actionCategory: "stateMinistry",
                        minimumPosition: action.minimumPositionIndex,
                        cooldownTurns: action.cooldownTurns,
                        estimatedDuration: action.executionTurns > 1 ? action.executionTurns : nil,
                        riskLevel: mapRisk(action.riskLevel)
                    )
                }

        case .economicPlanning, .shared, .regional:
            return []
        }

        return cards.map { card in
            var card = card
            applyAvailability(to: &card, bureau: bureau, owner: owner, game: game)
            return card
        }
    }

    // MARK: Availability

    private static func applyAvailability(
        to card: inout BureauTask,
        bureau: ExpandedCareerTrack,
        owner: BureauActionOwner?,
        game: Game
    ) {
        // Position and affinity gates come from the card itself (the static
        // Security tasks carry them; generated cards pass position by filter).
        if game.currentPositionIndex < card.minimumPosition {
            card.isAvailable = false
            card.unavailableReason = "Requires position level \(card.minimumPosition)"
            return
        }
        if card.requiredAffinity > 0, bureauAffinity(bureau, game: game) < card.requiredAffinity {
            card.isAvailable = false
            card.unavailableReason = "Requires \(card.requiredAffinity)% bureau affinity"
            return
        }

        // The owner's lock, when a bureau lane has registered one.
        if let owner = owner {
            card.cooldownRemaining = cooldownRemaining(actionId: card.actionId, bureau: bureau, game: game)
            if let lock = owner.availability(of: card.actionId, target: nil, game: game) {
                card.isAvailable = false
                card.unavailableReason = lock.directiveReason
                if lock.cooldownTurns > 0 { card.cooldownRemaining = lock.cooldownTurns }
            } else if card.cooldownRemaining > 0 {
                card.isAvailable = false
                card.unavailableReason = "Available in \(card.cooldownRemaining) turn(s)"
            }
            return
        }

        // No owner yet: the service's validateAction where a nil target is
        // meaningful, else the cooldown alone.
        switch bureau {
        case .securityServices:
            guard let action = SecurityAction.allActions.first(where: { $0.id == card.actionId }) else {
                card.isAvailable = false
                card.unavailableReason = "Not yet in force"
                return
            }
            card.cooldownRemaining = cooldownRemaining(actionId: card.actionId, bureau: bureau, game: game)
            if action.targetType == .none || action.targetType == .sector || action.targetType == .department {
                let validation = SecurityActionService.shared.validateAction(action, targetCharacter: nil, targetFaction: nil, for: game)
                if !validation.canExecute {
                    card.isAvailable = false
                    card.unavailableReason = validation.reason ?? "Unavailable"
                    return
                }
            }

        case .partyApparatus:
            guard let action = PartyAction.allActions.first(where: { $0.id == card.actionId }) else {
                card.isAvailable = false
                card.unavailableReason = "Not yet in force"
                return
            }
            card.cooldownRemaining = cooldownRemaining(actionId: card.actionId, bureau: bureau, game: game)
            let validation = PartyActionService.shared.validateAction(action, target: nil, for: game)
            if !validation.canExecute {
                card.isAvailable = false
                card.unavailableReason = validation.reason ?? "Unavailable"
                return
            }

        case .militaryPolitical:
            guard let action = MilitaryAction.allActions.first(where: { $0.id == card.actionId }) else {
                card.isAvailable = false
                card.unavailableReason = "Not yet in force"
                return
            }
            card.cooldownRemaining = cooldownRemaining(actionId: card.actionId, bureau: bureau, game: game)
            // The card is built before its target is picked: the cooldown, the
            // campaign cap, the commissar slot, the hold cap and the treasury
            // are checked, the missing target is let through (R17).
            let validation = MilitaryActionService.shared.validateAction(action, targetOfficer: nil, for: game, requireTarget: false)
            if !validation.canExecute {
                card.isAvailable = false
                card.unavailableReason = validation.reason ?? "Unavailable"
                return
            }

        case .foreignAffairs:
            guard let action = DiplomaticAction.allActions.first(where: { $0.id == card.actionId }) else {
                card.isAvailable = false
                card.unavailableReason = "Not yet in force"
                return
            }
            card.cooldownRemaining = cooldownRemaining(actionId: card.actionId, bureau: bureau, game: game)
            if action.targetType != .country && action.targetType != .treaty {
                let validation = DiplomaticActionService.shared.validateAction(action, targetCountry: nil, for: game)
                if !validation.canExecute {
                    card.isAvailable = false
                    card.unavailableReason = validation.reason ?? "Unavailable"
                    return
                }
            }

        case .stateMinistry:
            guard let action = StateMinistryAction.allActions.first(where: { $0.id == card.actionId }) else {
                card.isAvailable = false
                card.unavailableReason = "Not yet in force"
                return
            }
            card.cooldownRemaining = cooldownRemaining(actionId: card.actionId, bureau: bureau, game: game)
            let validation = StateMinistryActionService.shared.validateAction(action, target: nil, for: game)
            if !validation.canExecute {
                card.isAvailable = false
                card.unavailableReason = validation.reason ?? "Unavailable"
                return
            }

        case .economicPlanning, .shared, .regional:
            return
        }

        if card.cooldownRemaining > 0 {
            card.isAvailable = false
            card.unavailableReason = "Available in \(card.cooldownRemaining) turn(s)"
        }
    }

    /// Turns left on an action's cooldown, from each service's tracker.
    static func cooldownRemaining(actionId: String, bureau: ExpandedCareerTrack, game: Game) -> Int {
        let turn = game.turnNumber
        switch bureau {
        case .securityServices:
            return SecurityActionService.shared.getSecurityCooldowns(for: game).turnsRemaining(actionId: actionId, currentTurn: turn)
        case .economicPlanning:
            return EconomicActionService.shared.getEconomicCooldowns(for: game).turnsRemaining(actionId: actionId, currentTurn: turn)
        case .partyApparatus:
            return PartyActionService.shared.getPartyCooldowns(for: game).turnsRemaining(actionId: actionId, currentTurn: turn)
        case .militaryPolitical:
            return MilitaryActionService.shared.getMilitaryCooldowns(for: game).turnsRemaining(actionId: actionId, currentTurn: turn)
        case .stateMinistry:
            return StateMinistryActionService.shared.getMinistryCooldowns(for: game).turnsRemaining(actionId: actionId, currentTurn: turn)
        case .foreignAffairs:
            return DiplomaticActionService.shared.actionsOnCooldown(for: game)[actionId] ?? 0
        case .shared, .regional:
            return 0
        }
    }

    private static func bureauAffinity(_ bureau: ExpandedCareerTrack, game: Game) -> Int {
        let scores = game.trackAffinityScores
        switch bureau {
        case .securityServices: return scores.securityServices
        case .economicPlanning: return scores.economicPlanning
        case .partyApparatus: return scores.partyApparatus
        case .militaryPolitical: return scores.militaryPolitical
        case .foreignAffairs: return scores.foreignAffairs
        case .stateMinistry: return scores.stateMinistry
        case .shared, .regional: return 0
        }
    }

    // MARK: Committee flag

    /// Whether signing this card needs Standing Committee approval (ruling
    /// R21). The action model's flag is the floor; each service's
    /// `validateAction(...).requiresApproval` adds its target-dependent rules
    /// (Security's `requiresApprovalAbove` for the chosen character or
    /// detainee, the Military's senior-promotion rank and the March exercise),
    /// so the route chooser appears wherever "Act now" would charge the
    /// bypass cost. With no target the flag alone answers.
    static func requiresCommitteeApproval(actionId: String, category: String, target: DirectiveTarget?, game: Game) -> Bool {
        switch category {
        case "security":
            guard let action = SecurityAction.action(withId: actionId) else { return false }
            if action.requiresCommitteeApproval { return true }
            let resolved = BureauOperationsService.shared.securityTargets(target, game: game)
            guard resolved.character != nil || resolved.faction != nil else { return false }
            return SecurityActionService.shared.validateAction(
                action, targetCharacter: resolved.character, targetFaction: resolved.faction, for: game
            ).requiresApproval
        case "party":
            guard let action = PartyAction.action(withId: actionId) else { return false }
            if action.requiresCommitteeApproval { return true }
            return PartyActionService.shared.validateAction(action, target: target, for: game).requiresApproval
        case "military":
            // The static flag plus the two dynamic cases (a March exercise, a
            // senior Recommend target), as the service rules them.
            return MilitaryActionService.shared.requiresCommitteeApproval(actionId: actionId, target: target, game: game)
        case "diplomatic":
            // The diplomatic validator reports no approval; the flag is the rule.
            return DiplomaticAction.action(withId: actionId)?.requiresCommitteeApproval ?? false
        case "stateMinistry":
            guard let action = StateMinistryAction.action(actionId) else { return false }
            if action.requiresCommitteeApproval { return true }
            return StateMinistryActionService.shared.validateAction(action, target: target, for: game).requiresApproval
        default:
            return false
        }
    }

    /// Whether a Committee-flagged action can be *put to the Committee* at
    /// all (R21). The Party plenum keeps only the bypass cost: a plenum is the
    /// Standing Committee overruled, so it offers no vote route (§10.3.2).
    static func offersCommitteeRoute(actionId: String, category: String) -> Bool {
        if category == "party", actionId == PartyAction.plenumId { return false }
        return true
    }

    // MARK: Target requirement

    /// Whether signing this action without a chosen target would be blind:
    /// the service either refuses a nil target or runs the action against a
    /// default the player never saw. The Ledger drafts such a card so the
    /// directive phase's picker chooses; the directive phase opens the picker
    /// for a target-less draft. Mirrors `DirectivePhaseView.targetPicker`.
    static func needsTarget(actionId: String, category: String, game: Game) -> Bool {
        switch category {
        case "security":
            guard let action = SecurityAction.action(withId: actionId) else { return false }
            switch action.targetType {
            case .character, .faction, .sector: return true
            case .department, .country, .none: return false
            }
        case "party":
            guard let action = PartyAction.action(withId: actionId) else { return false }
            switch action.targetType {
            case .faction, .segment: return true
            case .none: return false
            }
        case "military":
            // The nationwide purge's theater is an optional scope (nil = the whole army).
            if actionId == "nationwide_military_purge" { return false }
            guard let action = MilitaryAction.action(withId: actionId) else { return false }
            switch action.targetType {
            case .officer, .cadre, .theater: return true
            case .none: return false
            }
        case "diplomatic":
            guard let action = DiplomaticAction.action(withId: actionId) else { return false }
            switch action.targetType {
            case .country, .treaty: return true
            case .bloc, .organization, .none: return false
            }
        case "stateMinistry":
            guard let action = StateMinistryAction.action(actionId) else { return false }
            return action.targetKind != .none
        default:
            return false
        }
    }

    // MARK: Risk mapping

    static func mapRisk(_ risk: SecurityRiskLevel) -> BureauRiskLevel {
        switch risk {
        case .minimal: return .minimal
        case .low: return .low
        case .moderate: return .moderate
        case .high: return .high
        case .extreme: return .critical
        }
    }

    static func mapRisk(_ risk: PartyRiskLevel) -> BureauRiskLevel {
        switch risk {
        case .routine: return .minimal
        case .moderate: return .moderate
        case .significant, .major: return .high
        case .extreme: return .critical
        }
    }

    static func mapRisk(_ risk: MilitaryRiskLevel) -> BureauRiskLevel {
        switch risk {
        case .routine: return .minimal
        case .moderate: return .moderate
        case .significant, .major: return .high
        case .extreme: return .critical
        }
    }

    static func mapRisk(_ risk: DiplomaticRiskLevel) -> BureauRiskLevel {
        switch risk {
        case .minimal: return .minimal
        case .low: return .low
        case .moderate: return .moderate
        case .high: return .high
        case .extreme: return .critical
        }
    }

    static func mapRisk(_ risk: MinistryRiskLevel) -> BureauRiskLevel {
        switch risk {
        case .routine: return .minimal
        case .moderate: return .moderate
        case .significant, .major: return .high
        case .extreme: return .critical
        }
    }
}
