//
//  BureauTask.swift
//  Nomenklatura
//
//  Actionable tasks that players can initiate from the Ledger operations center.
//  Links to existing action systems (SecurityAction, EconomicAction, etc.)
//

import Foundation

// MARK: - Bureau Task

/// An actionable task available from the Ledger operations center
struct BureauTask: Identifiable, Sendable {
    let id: String
    let bureauTrack: String                    // ExpandedCareerTrack.rawValue
    let name: String
    let briefDescription: String
    let fullDescription: String
    let iconName: String

    // Link to existing action systems
    let actionId: String                       // ID in SecurityAction, EconomicAction, etc.
    let actionCategory: String                 // e.g., "security", "economic", "party"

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

// MARK: - Predefined Tasks by Bureau

extension BureauTask {

    // MARK: - Security Services Tasks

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
            )
        ]
    }

    // MARK: - Economic Planning Tasks

    static func economicTasks() -> [BureauTask] {
        // Economic bureau wrappers were duplicates of the portal's own actions;
        // economic directives now route through the portal actions directly.
        []
    }

    // MARK: - Party Apparatus Tasks

    static func partyTasks() -> [BureauTask] {
        // Party bureau wrappers were duplicates of the portal's own actions;
        // party directives now route through the portal actions directly.
        []
    }

    // MARK: - Get All Tasks for Bureau

    static func tasks(for bureau: ExpandedCareerTrack) -> [BureauTask] {
        switch bureau {
        case .securityServices:
            return securityTasks()
        case .economicPlanning:
            return economicTasks()
        case .partyApparatus:
            return partyTasks()
        default:
            return []
        }
    }
}
