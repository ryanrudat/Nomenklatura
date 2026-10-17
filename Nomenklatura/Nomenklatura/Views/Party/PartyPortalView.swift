//
//  PartyPortalView.swift
//  Nomenklatura
//
//  Party Apparatus Bureau Portal - CCP organizational operations
//  Modeled on Organization Dept, Propaganda Dept, United Front, Central Party School
//
//  Three sections:
//  - Overview: Party situation and organs
//  - Campaigns: Active ideological campaigns
//  - Actions: Execute party actions based on position
//

import SwiftUI
import SwiftData

struct PartyPortalView: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedSection: PartySection = .overview

    private var accessLevel: AccessLevel {
        AccessLevel(game: game)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            PartyPortalHeader()
                .padding(.horizontal, 15)
                .padding(.top, 10)

            // Section tabs
            PartySectionBar(selectedSection: $selectedSection, accessLevel: accessLevel)
                .padding(.horizontal, 15)
                .padding(.vertical, 10)

            // Content
            ScrollView {
                switch selectedSection {
                case .overview:
                    PartyOverviewSection(game: game)
                case .campaigns:
                    PartyCampaignsSection(game: game)
                case .actions:
                    PartyActionsSection(game: game)
                }
            }
        }
    }
}

// MARK: - Party Portal Header

struct PartyPortalHeader: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 4) {
            Text("PARTY APPARATUS BUREAU")
                .font(.system(size: 14, weight: .bold))
                .tracking(2)
                .foregroundColor(theme.accentGold)

            Text("Central Committee Organization Department")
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
                .stroke(Color(hex: "#CC0000").opacity(0.5), lineWidth: 1)
        )
    }
}

// MARK: - Party Sections

enum PartySection: String, CaseIterable {
    case overview
    case campaigns
    case actions

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .campaigns: return "Campaigns"
        case .actions: return "Actions"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "star.fill"
        case .campaigns: return "flag.fill"
        case .actions: return "person.crop.rectangle.stack.fill"
        }
    }

    var requiredLevel: Int {
        switch self {
        case .overview: return 0
        case .campaigns: return 2
        case .actions: return 1
        }
    }
}

// MARK: - Party Section Bar

struct PartySectionBar: View {
    @Binding var selectedSection: PartySection
    let accessLevel: AccessLevel
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(PartySection.allCases, id: \.self) { section in
                let hasAccess = accessLevel.effectiveLevel(for: .administrative) >= section.requiredLevel

                PartySectionButton(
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

struct PartySectionButton: View {
    let section: PartySection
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
                    (isSelected ? Color(hex: "#CC0000") : theme.parchmentDark)
            )
            .cornerRadius(6)
            .opacity(isLocked ? 0.6 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
    }
}

// MARK: - Overview Section

struct PartyOverviewSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private let actionService = PartyActionService.shared

    private var activeCampaigns: [PartyCampaign] {
        actionService.getActiveCampaigns(for: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            PartyPositionBanner(game: game)

            // Party Situation Card
            PartySituationCard(game: game)

            // Quick Stats
            PartyQuickStats(game: game, campaignCount: activeCampaigns.count)

            // Organ Status
            PartyOrganStatusCard(game: game)
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct PartyPositionBanner: View {
    let game: Game
    @Environment(\.theme) var theme

    private var isInTrack: Bool {
        let playerTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        return playerTrack == .partyApparatus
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
        case 0...1: return "Party Worker"
        case 2: return "Party Secretary"
        case 3: return "Department Cadre"
        case 4...5: return "Bureau Director"
        case 6: return "Provincial Level"
        default: return "Central Level"
        }
    }

    private var ccpEquivalent: String {
        guard hasAuthority else { return "No Party Apparatus Authority" }
        // Player is General Secretary — all categories are available
        return PartyActionCategory.allCases.last?.ccpEquivalent ?? "Grassroots Party Member"
    }

    private var headerText: String {
        hasAuthority ? "YOUR PARTY RANK" : "ACCESS STATUS"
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
                        .foregroundColor(Color(hex: "#CC0000"))
                } else {
                    Text("VIEW ONLY")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(theme.inkLight)
                }

                Text(ccpEquivalent)
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkGray)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(hasAuthority ? Color(hex: "#CC0000").opacity(0.3) : theme.inkLight.opacity(0.3), lineWidth: 1)
        )
    }
}

struct PartySituationCard: View {
    let game: Game
    @Environment(\.theme) var theme

    private var partyRating: String {
        let avgScore = (game.eliteLoyalty + game.stability + game.popularSupport) / 3
        switch avgScore {
        case 70...: return "STRONG"
        case 50..<70: return "STABLE"
        case 30..<50: return "WAVERING"
        default: return "CRISIS"
        }
    }

    private var ratingColor: String {
        let avgScore = (game.eliteLoyalty + game.stability + game.popularSupport) / 3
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
                Text("PARTY SITUATION")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Spacer()

                Text(partyRating)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: ratingColor))
                    .cornerRadius(4)
            }

            HStack(spacing: 16) {
                PartyMetric(label: "Elite Loyalty", value: "\(game.eliteLoyalty)", color: game.eliteLoyalty >= 50 ? .green : .orange)
                PartyMetric(label: "Stability", value: "\(game.stability)", color: game.stability >= 50 ? .green : .orange)
                PartyMetric(label: "Support", value: "\(game.popularSupport)", color: game.popularSupport >= 50 ? .green : .orange)
            }

            Divider()

            HStack(spacing: 12) {
                PartyIndicator(label: "Centralism", isStrong: game.eliteLoyalty >= 60)
                PartyIndicator(label: "Discipline", isStrong: game.stability >= 60)
                PartyIndicator(label: "Mass Line", isStrong: game.popularSupport >= 60)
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

struct PartyMetric: View {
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

struct PartyIndicator: View {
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

struct PartyQuickStats: View {
    let game: Game
    let campaignCount: Int
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 12) {
            PartyStatBox(title: "NETWORK", value: "\(game.network)", icon: "person.3.fill")
            PartyStatBox(title: "STANDING", value: "\(game.standing)", icon: "arrow.up.circle.fill")
            PartyStatBox(title: "CAMPAIGNS", value: "\(campaignCount)", icon: "flag.fill")
        }
    }
}

struct PartyStatBox: View {
    let title: String
    let value: String
    let icon: String
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(Color(hex: "#CC0000"))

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

struct PartyOrganStatusCard: View {
    let game: Game
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("PARTY ORGANS")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            ForEach(PartyOrgan.allCases, id: \.self) { organ in
                PartyOrganRow(organ: organ, game: game)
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

struct PartyOrganRow: View {
    let organ: PartyOrgan
    let game: Game
    @Environment(\.theme) var theme

    private var organStatus: String {
        // Status based on relevant game state
        switch organ {
        case .organizationDept:
            return game.network >= 60 ? "Active" : "Limited"
        case .propagandaDept:
            return game.popularSupport >= 50 ? "Effective" : "Struggling"
        case .unitedFrontDept:
            return game.internationalStanding >= 50 ? "Engaged" : "Isolated"
        case .centralPartySchool:
            return game.eliteLoyalty >= 50 ? "Training" : "Undermined"
        case .disciplineInspection:
            return game.stability >= 50 ? "Vigilant" : "Compromised"
        case .secretariat, .generalOffice:
            return game.standing >= 50 ? "Functioning" : "Disrupted"
        }
    }

    var body: some View {
        HStack {
            Image(systemName: organ.iconName)
                .font(.system(size: 14))
                .foregroundColor(Color(hex: "#CC0000"))
                .frame(width: 24)

            Text(organ.displayName)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(theme.inkBlack)

            Spacer()

            Text(organStatus.uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(theme.inkGray)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Campaigns Section

struct PartyCampaignsSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private let actionService = PartyActionService.shared

    private var activeCampaigns: [PartyCampaign] {
        actionService.getActiveCampaigns(for: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if activeCampaigns.isEmpty {
                NoCampaignsView()
            } else {
                ForEach(activeCampaigns) { campaign in
                    PartyCampaignCard(campaign: campaign, game: game)
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct NoCampaignsView: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "flag.slash")
                .font(.system(size: 32))
                .foregroundColor(theme.inkLight)

            Text("No Active Campaigns")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(theme.inkGray)

            Text("Launch ideological campaigns from the Actions tab")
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

struct PartyCampaignCard: View {
    let campaign: PartyCampaign
    let game: Game
    @Environment(\.theme) var theme

    private var turnsRemaining: Int {
        max(0, campaign.completionTurn - game.turnNumber)
    }

    private var progressPercent: Double {
        let total = campaign.completionTurn - campaign.initiatedTurn
        guard total > 0 else { return 0 }
        return Double(campaign.progress) / Double(total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: campaign.organ.iconName)
                    .font(.system(size: 16))
                    .foregroundColor(Color(hex: "#CC0000"))

                Text(campaign.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(theme.inkBlack)

                Spacer()

                Text(campaign.phase.rawValue.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(phaseColor(campaign.phase))
                    .cornerRadius(4)
            }

            Text(campaign.description)
                .font(.system(size: 10))
                .foregroundColor(theme.inkGray)
                .lineLimit(2)

            // Progress bar
            VStack(alignment: .leading, spacing: 4) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(theme.inkLight.opacity(0.3))
                            .frame(height: 6)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(hex: "#CC0000"))
                            .frame(width: geometry.size.width * progressPercent, height: 6)
                    }
                }
                .frame(height: 6)

                HStack {
                    Text("Success Chance: \(campaign.successChance)%")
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
                .stroke(Color(hex: "#CC0000").opacity(0.3), lineWidth: 1)
        )
    }

    private func phaseColor(_ phase: PartyCampaignPhase) -> Color {
        switch phase {
        case .preparation: return .blue
        case .mobilization: return .orange
        case .implementation: return Color(hex: "#CC0000")
        case .concluded: return .green
        case .failed: return .gray
        }
    }
}

// MARK: - Actions Section

struct PartyActionsSection: View {
    @Bindable var game: Game
    @Environment(\.modelContext) var modelContext
    @Environment(\.theme) var theme

    private let actionService = PartyActionService.shared

    // Track authority check
    private var hasTrackAuthority: Bool {
        let playerTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        let isInTrack = playerTrack == .partyApparatus
        let isTopLeadership = game.currentPositionIndex >= 7
        return isInTrack || isTopLeadership
    }

    private var availableActions: [PartyAction] {
        // Player is General Secretary — all actions are available
        return PartyAction.allActions
    }

    private var groupedActions: [(PartyActionCategory, [PartyAction])] {
        let grouped = Dictionary(grouping: availableActions) { $0.category }
        return PartyActionCategory.allCases.compactMap { category in
            guard let actions = grouped[category], !actions.isEmpty else { return nil }
            return (category, actions)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            PartyPositionBanner(game: game)

            // Check track authority before showing actions
            if !hasTrackAuthority {
                NoTrackAuthorityView(
                    bureauName: "Party Apparatus Bureau",
                    requiredTrack: "Party Apparatus",
                    accentColor: Color(hex: "#CC0000")
                )
            } else if groupedActions.isEmpty {
                NoPartyActionsView()
            } else {
                ForEach(groupedActions, id: \.0) { category, actions in
                    PartyActionCategorySection(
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

struct NoPartyActionsView: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.xmark")
                .font(.system(size: 32))
                .foregroundColor(theme.inkLight)

            Text("No Party Actions Available")
                .font(theme.bodyFont)
                .fontWeight(.semibold)
                .foregroundColor(theme.inkBlack)

            Text("Party apparatus actions are gated. Build standing within the Party faction or pass relevant laws to unlock them.")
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

struct PartyActionCategorySection: View {
    let category: PartyActionCategory
    let actions: [PartyAction]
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

                Text(category.ccpEquivalent)
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkLight)
            }

            ForEach(actions, id: \.id) { action in
                PartyActionRow(action: action, game: game, modelContext: modelContext)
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

    private func categoryBorderColor(_ category: PartyActionCategory) -> Color {
        Color(hex: category.color).opacity(0.5)
    }
}

struct PartyActionRow: View {
    let action: PartyAction
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme
    @State private var showingConfirmation = false
    @State private var showingCadrePicker = false
    @State private var showingFactionPicker = false
    @State private var showingMotionPicker = false
    @State private var selectedCadre: GameCharacter?
    @State private var selectedFaction: GameFaction?
    @State private var selectedMotion: PlenumMotion?
    @State private var lastResult: PartyActionService.ExecutionResult?

    private let actionService = PartyActionService.shared

    private var isPlenum: Bool { action.id == PartyActionService.plenumActionId }

    /// Validation preview — once a cadre is picked this includes the target's
    /// difficulty modifier, so the confirmation chance matches the real roll.
    private var validation: ActionValidationResult {
        actionService.validateAction(action, targetCadre: selectedCadre, for: game)
    }

    private var hasSelectedTarget: Bool {
        selectedCadre != nil || selectedFaction != nil || selectedMotion != nil
    }

    /// Confirmation copy — surfaces the chosen target so the player sees
    /// exactly whom or what they are about to move against.
    private var confirmationDescription: String {
        var description = action.detailedDescription
        if let cadre = selectedCadre {
            description += "\n\nTarget: \(cadre.name)"
        } else if let faction = selectedFaction {
            description += "\n\nTarget: \(faction.name)"
        } else if let motion = selectedMotion {
            let projected = NomenklaturaService.shared.projectedVotes(on: motion, game: game) ?? 0
            description += "\n\nMotion: \(motion.title). Projected \(projected) of \(NomenklaturaCatalog.totalVotes) with you; \(NomenklaturaCatalog.majority) carry it."
        }
        return description
    }

    /// For the plenum there is no roll — the chance is the count's.
    private var confirmationChance: Int {
        guard isPlenum, let motion = selectedMotion,
              let chance = NomenklaturaService.shared.carryChance(on: motion, game: game) else {
            return validation.successChance
        }
        return chance
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: action.iconName)
                    .font(.system(size: 14))
                    .foregroundColor(Color(hex: "#CC0000"))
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
                    Button(action: { beginActionFlow() }) {
                        Text(action.actionVerb)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(hex: "#CC0000"))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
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
                    if isPlenum, let projection = NomenklaturaService.shared.projection(game: game) {
                        Text("CC with you: \(projection.withYou)/\(NomenklaturaCatalog.totalVotes)")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    } else {
                        Text("Success: \(validation.successChance)%")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    }

                    Text("Risk: \(action.riskLevel.displayName)")
                        .font(.system(size: 9))
                        .foregroundColor(riskColor(action.riskLevel))

                    if action.cooldownTurns > 1 {
                        Text("CD: \(action.cooldownTurns)t")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    }

                    if action.requiresCommitteeApproval {
                        Text("Approval Required")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.orange)
                    }
                }
            }

            if let result = lastResult {
                Text(result.description)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(result.succeeded ? .green : .red)
                    .padding(.top, 4)
            }
        }
        .padding(10)
        .background(theme.parchment)
        .cornerRadius(6)
        .sheet(isPresented: $showingCadrePicker) {
            PartyCadreSelectionSheet(
                action: action,
                game: game,
                onSelect: { cadre in
                    selectedCadre = cadre
                    showingCadrePicker = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingConfirmation = true
                    }
                },
                onCancel: {
                    showingCadrePicker = false
                }
            )
        }
        .sheet(isPresented: $showingFactionPicker) {
            PartyFactionSelectionSheet(
                action: action,
                game: game,
                onSelect: { faction in
                    selectedFaction = faction
                    showingFactionPicker = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingConfirmation = true
                    }
                },
                onCancel: {
                    showingFactionPicker = false
                }
            )
        }
        .sheet(isPresented: $showingMotionPicker) {
            PlenumMotionSelectionSheet(
                action: action,
                game: game,
                onSelect: { motion in
                    selectedMotion = motion
                    showingMotionPicker = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingConfirmation = true
                    }
                },
                onCancel: {
                    showingMotionPicker = false
                }
            )
        }
        .sheet(isPresented: $showingConfirmation) {
            ActionConfirmationSheet(
                title: action.name,
                description: confirmationDescription,
                successChance: confirmationChance,
                riskLevel: action.riskLevel.displayName,
                riskColor: riskColor(action.riskLevel),
                accentColor: Color(hex: "#CC0000"),
                actionVerb: action.actionVerb,
                onConfirm: {
                    executeAction()
                    showingConfirmation = false
                },
                onCancel: {
                    showingConfirmation = false
                    selectedCadre = nil
                    selectedFaction = nil
                    selectedMotion = nil
                }
            )
            .presentationDetents([.height(hasSelectedTarget ? 420 : 380)])
            .presentationDragIndicator(.hidden)
            .presentationBackground(Color.clear)
        }
    }

    /// Entry point for the action button: character- and faction-targeted
    /// actions route through a picker first (tap action → picker → confirm);
    /// everything else goes straight to confirmation.
    private func beginActionFlow() {
        // A plenum needs a motion before it needs a confirmation.
        if isPlenum && NomenklaturaService.shared.board(in: game) != nil {
            showingMotionPicker = true
            return
        }
        switch action.targetType {
        case .character:
            showingCadrePicker = true
        case .faction:
            showingFactionPicker = true
        default:
            showingConfirmation = true
        }
    }

    private func executeAction() {
        lastResult = actionService.executeAction(
            action,
            targetCadre: selectedCadre,
            targetDepartment: nil,
            targetFactionId: selectedFaction?.factionId,
            plenumMotion: selectedMotion,
            for: game,
            modelContext: modelContext
        )
        selectedCadre = nil
        selectedFaction = nil
        selectedMotion = nil
    }

    private func riskColor(_ risk: PartyRiskLevel) -> Color {
        switch risk {
        case .routine: return .green
        case .moderate: return .blue
        case .significant: return .orange
        case .major: return .red
        case .extreme: return .purple
        }
    }
}

// MARK: - Cadre Selection Sheet

/// Cadre picker for character-targeted party actions (e.g. Approve Senior
/// Appointments). Mirrors SecurityPortalView's TargetSelectionSheet; the
/// candidate list comes from PartyActionService.eligibleAppointmentTargets so
/// the picker shows exactly what the service will accept, and each row
/// previews the success chance including that cadre's difficulty modifier.
struct PartyCadreSelectionSheet: View {
    let action: PartyAction
    let game: Game
    let onSelect: (GameCharacter) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    private var eligibleTargets: [GameCharacter] {
        PartyActionService.shared
            .eligibleAppointmentTargets(for: game)
            .sorted { ($0.positionIndex ?? 0) > ($1.positionIndex ?? 0) }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Action info
                VStack(spacing: 8) {
                    Image(systemName: action.iconName)
                        .font(.system(size: 24))
                        .foregroundColor(Color(hex: "#CC0000"))

                    Text(action.name)
                        .font(theme.headerFont)
                        .foregroundColor(theme.inkBlack)

                    Text("Select a cadre for senior appointment")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(theme.parchmentDark)

                // Candidates list
                if eligibleTargets.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "person.slash")
                            .font(.system(size: 32))
                            .foregroundColor(theme.inkLight)

                        Text("No Eligible Cadres")
                            .font(theme.bodyFont)
                            .foregroundColor(theme.inkBlack)

                        Text("No cadres currently hold a promotable position.")
                            .font(theme.tagFont)
                            .foregroundColor(theme.inkGray)
                            .multilineTextAlignment(.center)
                    }
                    .padding(40)

                    Spacer()
                } else {
                    List(eligibleTargets, id: \.id) { cadre in
                        Button {
                            onSelect(cadre)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cadre.name)
                                        .font(theme.bodyFont)
                                        .foregroundColor(theme.inkBlack)

                                    Text("Position \(cadre.positionIndex ?? 0) - \(cadre.positionTrack ?? "Unknown")")
                                        .font(theme.tagFont)
                                        .foregroundColor(theme.inkGray)
                                }

                                Spacer()

                                // Per-cadre success preview (includes target
                                // difficulty modifier)
                                let chance = PartyActionService.shared.calculateSuccessChance(
                                    action, targetCadre: cadre, for: game
                                )
                                Text("\(chance)%")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(partySuccessChanceColor(chance))

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9))
                                    .foregroundColor(theme.inkLight)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Select Cadre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                    }
                }
            }
        }
    }
}

// MARK: - Plenum Motion Sheet

/// Motion picker for Convene Party Plenum. Each motion shows the projected
/// Central Committee count (no noise) — the plenum itself adds the hall's
/// uncertainty. 76 of 150 carries a motion.
struct PlenumMotionSelectionSheet: View {
    let action: PartyAction
    let game: Game
    let onSelect: (PlenumMotion) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    private var groups: [(title: String, motions: [PlenumMotion])] {
        let motions = NomenklaturaService.shared.availableMotions(game: game)
        let order: [(PlenumMotionKind, String)] = [
            (.endorseReport, "THE REPORT"),
            (.passBlockedPolicy, "POLICIES THE STANDING COMMITTEE BLOCKED"),
            (.removeFromCommittee, "THE STANDING COMMITTEE"),
            (.censure, "CENSURE AN OFFICIAL"),
        ]
        return order.compactMap { kind, title in
            let matching = motions.filter { $0.kind == kind }
            return matching.isEmpty ? nil : (title, matching)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Image(systemName: action.iconName)
                        .font(.system(size: 24))
                        .foregroundColor(Color(hex: "#CC0000"))
                    Text(action.name)
                        .font(theme.headerFont)
                        .foregroundColor(theme.inkBlack)
                    Text("Put a motion to the Central Committee. \(NomenklaturaCatalog.majority) of \(NomenklaturaCatalog.totalVotes) votes carry it; a defeat is public.")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(theme.parchmentDark)

                List {
                    ForEach(groups, id: \.title) { group in
                        Section(group.title) {
                            ForEach(group.motions) { motion in
                                motionRow(motion)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Choose a Motion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCancel() }
                }
            }
        }
    }

    private func motionRow(_ motion: PlenumMotion) -> some View {
        let projected = NomenklaturaService.shared.projectedVotes(on: motion, game: game) ?? 0
        return Button {
            onSelect(motion)
        } label: {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(motion.title)
                        .font(theme.bodyFont)
                        .foregroundColor(theme.inkBlack)
                    Text(motion.detail)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(projected)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(projected >= NomenklaturaCatalog.majority ? .statHigh : .statLow)
                    Text("PROJECTED")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(theme.inkLight)
                }
            }
            .padding(.vertical, 4)
        }
        .accessibilityLabel("\(motion.title). Projected \(projected) of \(NomenklaturaCatalog.totalVotes) votes with you.")
    }
}

// MARK: - Faction Selection Sheet

/// Faction picker for faction-targeted party actions (e.g. Purge Faction).
/// Lists every faction except the player's own, most hostile first — the same
/// ordering the service's auto-select fallback uses.
struct PartyFactionSelectionSheet: View {
    let action: PartyAction
    let game: Game
    let onSelect: (GameFaction) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    private var eligibleFactions: [GameFaction] {
        game.factions
            .filter { $0.factionId != game.playerFactionId }
            .sorted { ($0.playerStanding, $0.factionId) < ($1.playerStanding, $1.factionId) }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Action info
                VStack(spacing: 8) {
                    Image(systemName: action.iconName)
                        .font(.system(size: 24))
                        .foregroundColor(Color(hex: "#CC0000"))

                    Text(action.name)
                        .font(theme.headerFont)
                        .foregroundColor(theme.inkBlack)

                    Text("Select the faction to move against")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(theme.parchmentDark)

                // Factions list
                if eligibleFactions.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "person.3.sequence")
                            .font(.system(size: 32))
                            .foregroundColor(theme.inkLight)

                        Text("No Eligible Factions")
                            .font(theme.bodyFont)
                            .foregroundColor(theme.inkBlack)

                        Text("There are no rival factions to target.")
                            .font(theme.tagFont)
                            .foregroundColor(theme.inkGray)
                            .multilineTextAlignment(.center)
                    }
                    .padding(40)

                    Spacer()
                } else {
                    List(eligibleFactions, id: \.id) { faction in
                        Button {
                            onSelect(faction)
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(factionStandingColor(faction.playerStanding))
                                    .frame(width: 8, height: 8)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(faction.name)
                                        .font(theme.bodyFont)
                                        .foregroundColor(theme.inkBlack)

                                    Text("Power \(faction.power) — Standing \(faction.playerStanding)")
                                        .font(theme.tagFont)
                                        .foregroundColor(theme.inkGray)
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9))
                                    .foregroundColor(theme.inkLight)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Select Faction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                    }
                }
            }
        }
    }

    private func factionStandingColor(_ standing: Int) -> Color {
        switch standing {
        case 60...: return .green
        case 35..<60: return .orange
        default: return .red
        }
    }
}

/// Shared success-chance tint for party target pickers (matches
/// ActionConfirmationSheet's thresholds).
private func partySuccessChanceColor(_ chance: Int) -> Color {
    switch chance {
    case 70...: return .green
    case 50..<70: return .blue
    case 30..<50: return .orange
    default: return .red
    }
}
