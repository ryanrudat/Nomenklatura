//
//  StateMinistryPortalView.swift
//  Nomenklatura
//
//  State Ministry Bureau Portal: the Council of Ministers' projects, audits,
//  budgets and campaigns (design §10.7).
//
//  Three sections:
//  - Overview: Ministry situation and departments
//  - Projects: Active state projects
//  - Actions: Execute ministry actions based on position
//

import SwiftUI
import SwiftData

struct StateMinistryPortalView: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedSection: MinistrySection = .overview

    private var accessLevel: AccessLevel {
        AccessLevel(game: game)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            MinistryPortalHeader()
                .padding(.horizontal, 15)
                .padding(.top, 10)

            // Section tabs
            MinistrySectionBar(selectedSection: $selectedSection, accessLevel: accessLevel)
                .padding(.horizontal, 15)
                .padding(.vertical, 10)

            // Content
            ScrollView {
                switch selectedSection {
                case .overview:
                    MinistryOverviewSection(game: game)
                case .projects:
                    MinistryProjectsSection(game: game)
                case .actions:
                    MinistryActionsSection(game: game)
                }
            }
        }
    }
}

// MARK: - Ministry Portal Header

struct MinistryPortalHeader: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 4) {
            Text("STATE MINISTRY BUREAU")
                .font(.system(size: 14, weight: .bold))
                .tracking(2)
                .foregroundColor(theme.accentGold)

            Text("Council of Ministers General Office")
                .font(.system(size: 10, weight: .medium))
                .tracking(0.5)
                .foregroundColor(theme.inkGray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color(hex: "#2563EB").opacity(0.5), lineWidth: 1)
        )
    }
}

// MARK: - Ministry Sections

enum MinistrySection: String, CaseIterable {
    case overview
    case projects
    case actions

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .projects: return "Projects"
        case .actions: return "Actions"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "building.columns.fill"
        case .projects: return "building.2.fill"
        case .actions: return "doc.badge.gearshape.fill"
        }
    }

    var requiredLevel: Int {
        switch self {
        case .overview: return 0
        case .projects: return 2
        case .actions: return 1
        }
    }
}

// MARK: - Ministry Section Bar

struct MinistrySectionBar: View {
    @Binding var selectedSection: MinistrySection
    let accessLevel: AccessLevel
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(MinistrySection.allCases, id: \.self) { section in
                let hasAccess = accessLevel.effectiveLevel(for: .administrative) >= section.requiredLevel

                MinistrySectionButton(
                    section: section,
                    isSelected: selectedSection == section,
                    isLocked: !hasAccess
                ) {
                    if hasAccess {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedSection = section
                        }
                    }
                }
            }
        }
    }
}

struct MinistrySectionButton: View {
    let section: MinistrySection
    let isSelected: Bool
    let isLocked: Bool
    let onTap: () -> Void
    @Environment(\.theme) var theme

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                ZStack {
                    Image(systemName: section.icon)
                        .font(.system(size: 16))

                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.white)
                            .offset(x: 8, y: 8)
                    }
                }

                Text(section.title.uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.3)
            }
            .foregroundColor(
                isLocked ? theme.inkLight :
                    (isSelected ? .white : theme.inkGray)
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                isLocked ? theme.parchmentDark.opacity(0.5) :
                    (isSelected ? Color(hex: "#2563EB") : theme.parchmentDark)
            )
            .cornerRadius(6)
            .opacity(isLocked ? 0.6 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
    }
}

// MARK: - Overview Section

struct MinistryOverviewSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private let actionService = StateMinistryActionService.shared

    private var activeProjects: [MinistryProject] {
        actionService.getActiveProjects(for: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            MinistryPositionBanner(game: game)

            // State Situation Card
            StateSituationCard(game: game)

            // Quick Stats
            MinistryQuickStats(game: game, projectCount: activeProjects.count)

            // Department Status
            MinistryDepartmentStatusCard(game: game)
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct MinistryPositionBanner: View {
    let game: Game
    @Environment(\.theme) var theme

    private var isInTrack: Bool {
        let playerTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        return playerTrack == .stateMinistry
    }

    private var isTopLeadership: Bool {
        game.currentPositionIndex >= 7
    }

    private var hasAuthority: Bool {
        isInTrack || isTopLeadership
    }

    private var categoryTitle: String {
        guard hasAuthority else { return "Observer Only" }
        let position = game.currentPositionIndex
        switch position {
        case 0...1: return "Ministry Staff"
        case 2: return "Section Officer"
        case 3: return "Division Director"
        case 4...5: return "Vice Minister"
        case 6: return "Minister Level"
        default: return "Premier Level"
        }
    }

    private var stateCouncilEquivalent: String {
        guard hasAuthority else { return "No Ministry Authority" }
        // Player is General Secretary — all categories are available
        return StateMinistryActionCategory.allCases.last?.stateCouncilEquivalent ?? "Administrative Staff"
    }

    private var headerText: String {
        hasAuthority ? "YOUR MINISTRY RANK" : "ACCESS STATUS"
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(headerText)
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Text(categoryTitle)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(hasAuthority ? theme.inkBlack : theme.inkLight)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if hasAuthority {
                    Text("POSITION \(game.currentPositionIndex)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(hex: "#2563EB"))
                } else {
                    Text("VIEW ONLY")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(theme.inkLight)
                }

                Text(stateCouncilEquivalent)
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkGray)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(hasAuthority ? Color(hex: "#2563EB").opacity(0.3) : theme.inkLight.opacity(0.3), lineWidth: 1)
        )
    }
}

struct StateSituationCard: View {
    let game: Game
    @Environment(\.theme) var theme

    private var stateRating: String {
        let avgScore = (game.stability + game.treasury + game.industrialOutput) / 3
        switch avgScore {
        case 70...: return "PROSPEROUS"
        case 50..<70: return "STABLE"
        case 30..<50: return "STRAINED"
        default: return "CRISIS"
        }
    }

    private var ratingColor: String {
        let avgScore = (game.stability + game.treasury + game.industrialOutput) / 3
        switch avgScore {
        case 70...: return "#22c55e"
        case 50..<70: return "#3b82f6"
        case 30..<50: return "#f59e0b"
        default: return "#ef4444"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("STATE SITUATION")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Spacer()

                Text(stateRating)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: ratingColor))
                    .cornerRadius(4)
            }

            HStack(spacing: 16) {
                MinistryMetric(label: "Stability", value: "\(game.stability)", color: game.stability >= 50 ? .green : .orange)
                MinistryMetric(label: "Treasury", value: "\(game.treasury)", color: game.treasury >= 50 ? .green : .orange)
                MinistryMetric(label: "Industry", value: "\(game.industrialOutput)", color: game.industrialOutput >= 50 ? .green : .orange)
            }

            Divider()

            HStack(spacing: 12) {
                MinistryIndicator(label: "Budget", isStrong: game.treasury >= 60)
                MinistryIndicator(label: "Admin", isStrong: game.stability >= 60)
                MinistryIndicator(label: "Output", isStrong: game.industrialOutput >= 60)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct MinistryMetric: View {
    let label: String
    let value: String
    let color: Color
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(color)

            Text(label)
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(theme.inkGray)
        }
        .frame(maxWidth: .infinity)
    }
}

struct MinistryIndicator: View {
    let label: String
    let isStrong: Bool
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isStrong ? Color.green : Color.orange)
                .frame(width: 6, height: 6)

            Text(label)
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(theme.inkGray)
        }
    }
}

struct MinistryQuickStats: View {
    let game: Game
    let projectCount: Int
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 12) {
            MinistryStatBox(title: "NETWORK", value: "\(game.network)", icon: "person.3.fill")
            MinistryStatBox(title: "STANDING", value: "\(game.standing)", icon: "arrow.up.circle.fill")
            MinistryStatBox(title: "PROJECTS", value: "\(projectCount)", icon: "building.2.fill")
        }
    }
}

struct MinistryStatBox: View {
    let title: String
    let value: String
    let icon: String
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(Color(hex: "#2563EB"))

            Text(value)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(theme.inkBlack)

            Text(title)
                .font(.system(size: 8, weight: .bold))
                .tracking(0.5)
                .foregroundColor(theme.inkGray)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct MinistryDepartmentStatusCard: View {
    let game: Game
    @Environment(\.theme) var theme

    // Show key departments
    private var keyDepartments: [MinistryDepartment] {
        [.generalOffice, .developmentReform, .finance, .industry, .audit, .commerce]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("KEY DEPARTMENTS")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            ForEach(keyDepartments, id: \.self) { department in
                MinistryDepartmentRow(department: department, game: game)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct MinistryDepartmentRow: View {
    let department: MinistryDepartment
    let game: Game
    @Environment(\.theme) var theme

    private var departmentStatus: String {
        switch department {
        case .generalOffice:
            return game.network >= 60 ? "Coordinating" : "Overwhelmed"
        case .developmentReform:
            return game.industrialOutput >= 50 ? "Planning" : "Delayed"
        case .finance:
            return game.treasury >= 50 ? "Funded" : "Constrained"
        case .industry:
            return game.industrialOutput >= 60 ? "Productive" : "Struggling"
        case .audit:
            return game.stability >= 50 ? "Monitoring" : "Compromised"
        case .commerce:
            return game.internationalStanding >= 50 ? "Trading" : "Isolated"
        default:
            return game.stability >= 50 ? "Functioning" : "Disrupted"
        }
    }

    var body: some View {
        HStack {
            Image(systemName: department.iconName)
                .font(.system(size: 14))
                .foregroundColor(Color(hex: "#2563EB"))
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 1) {
                Text(department.displayName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(theme.inkBlack)

                if department.isCommission {
                    Text("COMMISSION")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundColor(Color(hex: "#7C3AED"))
                }
            }

            Spacer()

            Text(departmentStatus.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(theme.inkGray)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Projects Section

struct MinistryProjectsSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private let actionService = StateMinistryActionService.shared

    private var activeProjects: [MinistryProject] {
        actionService.getActiveProjects(for: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if activeProjects.isEmpty {
                NoProjectsView()
            } else {
                ForEach(activeProjects) { project in
                    MinistryProjectCard(project: project, game: game)
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct NoProjectsView: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "building.2.crop.circle")
                .font(.system(size: 32))
                .foregroundColor(theme.inkLight)

            Text("No Active Projects")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(theme.inkGray)

            Text("Launch state projects from the Actions tab")
                .font(.system(size: 11))
                .foregroundColor(theme.inkLight)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(theme.parchmentDark)
        .cornerRadius(8)
    }
}

struct MinistryProjectCard: View {
    let project: MinistryProject
    let game: Game
    @Environment(\.theme) var theme

    private var turnsRemaining: Int {
        max(0, project.completionTurn - game.turnNumber)
    }

    private var progressPercent: Double {
        let total = project.completionTurn - project.initiatedTurn
        guard total > 0 else { return 0 }
        return Double(project.progress) / Double(total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: project.department.iconName)
                    .font(.system(size: 16))
                    .foregroundColor(Color(hex: "#2563EB"))

                Text(project.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(theme.inkBlack)

                Spacer()

                Text(project.phase.displayName.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(phaseColor(project.phase))
                    .cornerRadius(4)
            }

            Text(project.description)
                .font(.system(size: 10))
                .foregroundColor(theme.inkGray)
                .lineLimit(2)

            HStack(spacing: 8) {
                Text(project.department.displayName)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(Color(hex: "#2563EB"))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(hex: "#2563EB").opacity(0.1))
                    .cornerRadius(4)

                if project.department.isCommission {
                    Text("COMMISSION")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(Color(hex: "#7C3AED"))
                }
            }

            // Progress bar
            VStack(alignment: .leading, spacing: 4) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(theme.inkLight.opacity(0.3))
                            .frame(height: 6)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(hex: "#2563EB"))
                            .frame(width: geometry.size.width * progressPercent, height: 6)
                    }
                }
                .frame(height: 6)

                HStack {
                    Text("Success Chance: \(project.successChance)%")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)

                    Spacer()

                    Text("\(turnsRemaining) turns remaining")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(theme.inkBlack)
                }
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color(hex: "#2563EB").opacity(0.3), lineWidth: 1)
        )
    }

    private func phaseColor(_ phase: MinistryProjectPhase) -> Color {
        switch phase {
        case .planning: return .blue
        case .implementation: return .cyan
        case .execution: return .orange
        case .completion: return Color(hex: "#2563EB")
        case .completed: return .green
        case .failed: return .gray
        }
    }
}

// MARK: - Actions Section

struct MinistryActionsSection: View {
    @Bindable var game: Game
    @Environment(\.modelContext) var modelContext
    @Environment(\.theme) var theme

    private let actionService = StateMinistryActionService.shared

    // Track authority check
    private var hasTrackAuthority: Bool {
        let playerTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        let isInTrack = playerTrack == .stateMinistry
        let isTopLeadership = game.currentPositionIndex >= 7
        return isInTrack || isTopLeadership
    }

    private var availableActions: [StateMinistryAction] {
        // Player is General Secretary — all actions are available
        return StateMinistryAction.allActions
    }

    private var groupedActions: [(StateMinistryActionCategory, [StateMinistryAction])] {
        let grouped = Dictionary(grouping: availableActions) { $0.category }
        return StateMinistryActionCategory.allCases.compactMap { category in
            guard let actions = grouped[category], !actions.isEmpty else { return nil }
            return (category, actions)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            MinistryPositionBanner(game: game)

            // Check track authority before showing actions
            if !hasTrackAuthority {
                NoTrackAuthorityView(
                    bureauName: "State Ministry Bureau",
                    requiredTrack: "State Ministry",
                    accentColor: Color(hex: "#2563EB")
                )
            } else if groupedActions.isEmpty {
                NoMinistryActionsView()
            } else {
                ForEach(groupedActions, id: \.0) { category, actions in
                    MinistryActionCategorySection(
                        category: category,
                        actions: actions,
                        game: game,
                        modelContext: modelContext
                    )
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct NoMinistryActionsView: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "building.columns.fill")
                .font(.system(size: 32))
                .foregroundColor(theme.inkLight)

            Text("No Ministry Actions Available")
                .font(theme.bodyFont)
                .fontWeight(.semibold)
                .foregroundColor(theme.inkBlack)

            Text("Advance in position to unlock state ministry actions.")
                .font(theme.tagFont)
                .foregroundColor(theme.inkGray)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(theme.parchmentDark.opacity(0.5))
        .cornerRadius(12)
    }
}

struct MinistryActionCategorySection: View {
    let category: StateMinistryActionCategory
    let actions: [StateMinistryAction]
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(category.displayName.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Spacer()

                Text(category.stateCouncilEquivalent)
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkLight)
            }

            ForEach(actions, id: \.id) { action in
                MinistryActionRow(action: action, game: game, modelContext: modelContext)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(categoryBorderColor(category), lineWidth: 1)
        )
    }

    private func categoryBorderColor(_ category: StateMinistryActionCategory) -> Color {
        Color(hex: category.color).opacity(0.5)
    }
}

/// One action row. One price on every surface (§10.1, R17): in the directive
/// phase the row signs through `TurnCoordinator.executeDirective`, the only
/// place a directive point is spent; in any other phase it drafts the action
/// (`DirectiveDraftStore`) for that phase. A Committee-flagged action offers
/// *Put to the Committee* beside *Act now* (R21). The row never calls the
/// service's executor itself, so nothing here is free and a portal act
/// writes `bureau_last_directed` like a card does.
struct MinistryActionRow: View {
    let action: StateMinistryAction
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme
    @State private var showingTargetPicker = false
    @State private var showingConfirmation = false
    @State private var selectedTarget: DirectiveTarget?
    @State private var committeePath = false
    @State private var lastNotice: Notice?

    private struct Notice {
        let text: String
        let succeeded: Bool
    }

    private let actionService = StateMinistryActionService.shared
    private let accent = Color(hex: "#2563EB")

    private var isDirectivePhase: Bool {
        game.phase == GamePhase.directive.rawValue
    }

    /// Availability is read untargeted, as the directive card reads it; the
    /// confirmation shows the chance against the chosen target.
    private var validation: ActionValidationResult {
        actionService.validateAction(action, target: nil, for: game)
    }

    private var targetedChance: Int {
        actionService.calculateSuccessChance(action, target: selectedTarget, for: game)
    }

    private var targetOptions: [DirectiveTarget] {
        actionService.targetOptions(for: action.id, game: game)
    }

    private var fourCosts: FourCosts? {
        actionService.fourCosts(for: action.id)
    }

    private var offersCommitteeRoute: Bool {
        action.requiresCommitteeApproval && game.standingCommittee != nil
    }

    private var noDirectivePoint: Bool {
        isDirectivePhase && game.directivePoints < BalanceConfig.directivePointCost
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: action.iconName)
                    .font(.system(size: 14))
                    .foregroundColor(accent)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(action.name)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(theme.inkBlack)

                    Text(action.description)
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)
                        .lineLimit(1)
                }

                Spacer()

                if validation.canExecute {
                    VStack(alignment: .trailing, spacing: 4) {
                        rowButton(isDirectivePhase ? action.actionVerb : "Draft", filled: true) {
                            beginFlow(viaCommittee: false)
                        }
                        if offersCommitteeRoute {
                            rowButton("To Committee", filled: false) {
                                beginFlow(viaCommittee: true)
                            }
                        }
                    }
                    .disabled(noDirectivePoint)
                    .opacity(noDirectivePoint ? 0.5 : 1)
                } else {
                    Text(validation.reason ?? "Unavailable")
                        .font(.system(size: 8))
                        .foregroundColor(theme.inkLight)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 80)
                }
            }

            if validation.canExecute {
                HStack(spacing: 16) {
                    Text("Success: \(validation.successChance)%")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)

                    Text("Risk: \(action.riskLevel.displayName)")
                        .font(.system(size: 9))
                        .foregroundColor(riskColor(action.riskLevel))

                    if action.cooldownTurns > 1 {
                        Text("CD: \(action.cooldownTurns)t")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    }

                    Text("1 DP")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(theme.accentGold)

                    if action.requiresCommitteeApproval {
                        Text("Council of Ministers Approval")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.orange)
                    }
                }

                if noDirectivePoint {
                    Text("No directive point left this turn")
                        .font(.system(size: 8))
                        .foregroundColor(theme.inkLight)
                }

                if let department = action.department {
                    Text(department.displayName)
                        .font(.system(size: 8))
                        .foregroundColor(accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.1))
                        .cornerRadius(4)
                }

                if let costs = fourCosts {
                    MinistryFourCostsView(costs: costs)
                }
            }

            if let notice = lastNotice {
                Text(notice.text)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(notice.succeeded ? .green : .red)
                    .padding(.top, 4)
            }
        }
        .padding(10)
        .background(theme.parchment)
        .cornerRadius(6)
        .sheet(isPresented: $showingTargetPicker) {
            MinistryTargetPickerSheet(
                action: action,
                options: targetOptions,
                game: game,
                onSelect: { target in
                    selectedTarget = target
                    showingTargetPicker = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingConfirmation = true
                    }
                },
                onCancel: {
                    showingTargetPicker = false
                    clearSelection()
                }
            )
        }
        .sheet(isPresented: $showingConfirmation) {
            ActionConfirmationSheet(
                title: committeePath ? "\(action.name) — To the Committee" : action.name,
                description: confirmationDescription,
                successChance: targetedChance,
                riskLevel: action.riskLevel.displayName,
                riskColor: riskColor(action.riskLevel),
                accentColor: accent,
                actionVerb: confirmationVerb,
                onConfirm: {
                    signOrDraft()
                    showingConfirmation = false
                },
                onCancel: {
                    showingConfirmation = false
                    clearSelection()
                }
            )
            .presentationDetents([.height(selectedTarget == nil ? 400 : 440)])
            .presentationDragIndicator(.hidden)
            .presentationBackground(Color.clear)
        }
    }

    private func rowButton(_ label: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(filled ? .white : accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(filled ? accent : accent.opacity(0.1))
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }

    private var confirmationVerb: String {
        if !isDirectivePhase { return "DRAFT" }
        return committeePath ? "QUEUE" : action.actionVerb
    }

    private var confirmationDescription: String {
        var text = action.detailedDescription
        if let target = selectedTarget {
            text += "\n\nTarget: \(target.displayLabel(in: game))."
        }
        if committeePath {
            text += "\n\nPut to the Standing Committee: it executes with no toll if the vote carries, and the directive point is spent either way."
        } else if action.requiresCommitteeApproval {
            text += "\n\nActing without the Committee's vote carries the bypass cost."
        }
        text += isDirectivePhase
            ? "\n\nCosts 1 directive point, spent when signed now."
            : "\n\nDrafted for the directive phase, where it costs 1 directive point."
        return text
    }

    /// A targeted action picks its region, post or issue first; a national
    /// action goes straight to the confirmation.
    private func beginFlow(viaCommittee: Bool) {
        committeePath = viaCommittee
        if action.targetKind != .none, !targetOptions.isEmpty {
            showingTargetPicker = true
        } else {
            showingConfirmation = true
        }
    }

    /// The one price: sign through `TurnCoordinator.executeDirective` in the
    /// directive phase (it spends the DP, records the bureau's use and, for
    /// `viaCommittee`, queues the `lever:ministry.…` item); otherwise draft.
    private func signOrDraft() {
        let target = selectedTarget
        let viaCommittee = committeePath
        defer { clearSelection() }

        guard isDirectivePhase else {
            DirectiveDraftStore.add(
                DirectiveDraft(
                    bureau: .stateMinistry,
                    actionId: action.id,
                    target: target,
                    viaCommittee: viaCommittee,
                    turn: game.turnNumber
                ),
                game: game
            )
            lastNotice = Notice(
                text: viaCommittee
                    ? "Drafted for the directive phase, to be put to the Committee."
                    : "Drafted for the directive phase.",
                succeeded: true
            )
            return
        }

        guard let task = BureauTask.directiveTasks(for: .stateMinistry, game: game)
            .first(where: { $0.actionId == action.id }) else {
            lastNotice = Notice(text: "The directive card for \(action.name) is not available.", succeeded: false)
            return
        }
        let result = TurnCoordinator.shared.executeDirective(
            task,
            game: game,
            modelContext: modelContext,
            target: target,
            viaCommittee: viaCommittee
        )
        lastNotice = Notice(text: result.errorMessage ?? result.description, succeeded: result.succeeded)
    }

    private func clearSelection() {
        selectedTarget = nil
        committeePath = false
    }

    private func riskColor(_ risk: MinistryRiskLevel) -> Color {
        switch risk {
        case .routine: return .green
        case .moderate: return .blue
        case .significant: return .orange
        case .major: return .red
        case .extreme: return .purple
        }
    }
}

// MARK: - Target Picker

/// The portal's picker for a targeted action (§10.7.12): the rows are the
/// service's `targetOptions(for:game:)`, the same list the directive phase
/// shows, so a region, a post (Publish or Quiet) or an issue is chosen the
/// same way on both surfaces.
struct MinistryTargetPickerSheet: View {
    let action: StateMinistryAction
    let options: [DirectiveTarget]
    let game: Game
    let onSelect: (DirectiveTarget) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    private var prompt: String {
        switch action.targetKind {
        case .region: return "Choose the region."
        case .post: return "Choose the ministry post, and whether the result is published or kept quiet."
        case .issue: return "Choose the issue."
        case .none: return ""
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Image(systemName: action.iconName)
                        .font(.system(size: 24))
                        .foregroundColor(Color(hex: "#2563EB"))

                    Text(action.name)
                        .font(theme.headerFont)
                        .foregroundColor(theme.inkBlack)

                    Text(prompt)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(theme.parchmentDark)

                List(options, id: \.leverKey) { target in
                    Button {
                        onSelect(target)
                    } label: {
                        HStack {
                            Text(target.displayLabel(in: game))
                                .font(theme.bodyFont)
                                .foregroundColor(theme.inkBlack)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10))
                                .foregroundColor(theme.inkLight)
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Select Target")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCancel() }
                }
            }
        }
    }
}

// MARK: - Four Costs

/// The four costs of a bureau action (§7.1.7), shown before the player
/// commits. A compact disclosure; the Grid's shared FourCostStrip replaces
/// it when that lands.
struct MinistryFourCostsView: View {
    let costs: FourCosts
    @Environment(\.theme) var theme
    @State private var isExpanded = false

    private var rows: [(String, String)] {
        [
            ("FISCAL", costs.fiscal),
            ("INFORMATIONAL", costs.informational),
            ("AGENT", costs.agent),
            ("BACKLASH", costs.backlash),
            ("OVERUSED", costs.overused)
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text("FOUR COSTS")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(0.5)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 7, weight: .bold))
                }
                .foregroundColor(theme.inkGray)
            }
            .buttonStyle(.plain)

            if isExpanded {
                ForEach(rows, id: \.0) { label, text in
                    HStack(alignment: .top, spacing: 6) {
                        Text(label)
                            .font(.system(size: 7, weight: .bold))
                            .tracking(0.3)
                            .foregroundColor(Color(hex: "#2563EB"))
                            .frame(width: 78, alignment: .leading)
                        Text(text)
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.top, 2)
    }
}
