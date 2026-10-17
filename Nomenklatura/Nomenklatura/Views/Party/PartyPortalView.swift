//
//  PartyPortalView.swift
//  Nomenklatura
//
//  Party Apparatus Bureau Portal: the Party's machine for governing its own
//  governors (design §10.3). Three sections:
//  - Overview: Party situation and organs
//  - Campaigns: the running dissolution or campaign
//  - Actions: the bureau's actions, grouped by organ, plus the APPOINTMENTS
//    link to Dossier → BOARD. Every action costs 1 DP on every surface (R17).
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

    private var rankTitle: String {
        guard hasAuthority else { return "No Party Apparatus Authority" }
        // Player is General Secretary — all categories are available
        return PartyActionCategory.allCases.last?.rankTitle ?? "Grassroots Party Member"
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

                Text(rankTitle)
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
            // The councils Common Cause has seated (§10.3.4's organ row).
            let seated = PartyActionService.shared.commonCauseLedger(for: game).values.filter(\.active).count
            return seated == 0 ? "No councils" : "\(seated) council\(seated == 1 ? "" : "s") seated"
        case .centralPartySchool:
            return game.eliteLoyalty >= 50 ? "Training" : "Undermined"
        case .disciplineInspection:
            return game.stability >= 50 ? "Vigilant" : "Compromised"
        case .secretariat:
            // A carried report's Committee mandate, else the plenum's cooldown.
            let mandateUntil = game.intVariable(PartyActionService.plenumMandateKey)
            if mandateUntil > game.turnNumber {
                return "Mandate: \(mandateUntil - game.turnNumber)t"
            }
            let cooldowns = PartyActionService.shared.getPartyCooldowns(for: game)
            let remaining = cooldowns.turnsRemaining(actionId: PartyActionService.plenumActionId, currentTurn: game.turnNumber)
            return remaining > 0 ? "Plenum in \(remaining)t" : "Plenum available"
        case .generalOffice:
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

    /// Grouped by the organ that runs each action: rank tiers are cosmetic
    /// for a General Secretary (§10.3.4).
    private var groupedActions: [(PartyOrgan, [PartyAction])] {
        let grouped = Dictionary(grouping: availableActions) { $0.organ }
        return PartyOrgan.allCases.compactMap { organ in
            guard let actions = grouped[organ], !actions.isEmpty else { return nil }
            return (organ, actions)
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
            } else {
                // Appointments are the board's: a link, not an action (§10.3.2).
                PartyAppointmentsLinkCard(game: game)

                if groupedActions.isEmpty {
                    NoPartyActionsView()
                } else {
                    ForEach(groupedActions, id: \.0) { organ, actions in
                        PartyOrganActionSection(
                            organ: organ,
                            actions: actions,
                            game: game,
                            modelContext: modelContext
                        )
                    }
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

// MARK: - Appointments Link Card

/// APPOINTMENTS: a link to Dossier → BOARD's candidate cards for a vacant
/// post. Picking a card runs the board's Appoint with its own AP and
/// committee rules; the Party has no appointment action of its own.
struct PartyAppointmentsLinkCard: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var showingBoard = false

    private var vacancies: Int {
        NomenklaturaService.shared.vacantPosts(in: game).count
    }

    var body: some View {
        Button {
            showingBoard = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.rectangle.badge.checkmark")
                    .font(.system(size: 16))
                    .foregroundColor(Color(hex: "#CC0000"))
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text("APPOINTMENTS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundColor(theme.inkGray)

                    Text("The board owns appointments. Fill a vacant post from its candidate cards on Dossier → BOARD.")
                        .font(.system(size: 10))
                        .foregroundColor(theme.inkBlack)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(vacancies)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(vacancies > 0 ? Color(hex: "#CC0000") : theme.inkGray)
                    Text("VACANT")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(theme.inkLight)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkLight)
            }
            .padding(12)
            .background(theme.parchmentDark)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(theme.borderTan, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingBoard) {
            NavigationStack {
                ScrollView {
                    NomenklaturaBoardView(game: game)
                        .padding(.horizontal, 15)
                        .padding(.bottom, 40)
                }
                .background(theme.parchment)
                .navigationTitle("The Board")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingBoard = false }
                    }
                }
            }
        }
    }
}

struct PartyOrganActionSection: View {
    let organ: PartyOrgan
    let actions: [PartyAction]
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: organ.iconName)
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: "#CC0000"))

                Text(organ.displayName.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Spacer()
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
                .stroke(Color(hex: "#CC0000").opacity(0.35), lineWidth: 1)
        )
    }
}

struct PartyActionRow: View {
    let action: PartyAction
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme
    @State private var showingConfirmation = false
    @State private var showingFactionPicker = false
    @State private var showingSegmentPicker = false
    @State private var showingMotionPicker = false
    @State private var selectedFaction: GameFaction?
    @State private var selectedSegment: SegmentId?
    @State private var selectedMotion: PlenumMotion?
    /// Put to the Committee (R21) instead of acting now.
    @State private var committeePath = false
    @State private var lastResult: PortalOutcome?

    private let actionService = PartyActionService.shared

    /// What the row reports after a confirmation: a draft queued, or the
    /// directive phase's signing result.
    struct PortalOutcome {
        let text: String
        let succeeded: Bool
    }

    private var isPlenum: Bool { action.id == PartyActionService.plenumActionId }

    /// In the directive phase the portal signs at once; in any other phase it
    /// drafts for that phase (R17).
    private var isDirectivePhase: Bool {
        game.phase == GamePhase.directive.rawValue
    }

    /// A Committee-flagged action other than the plenum offers Put to the
    /// Committee; the plenum is the Standing Committee overruled (R21).
    private var offersCommitteePath: Bool {
        action.requiresCommitteeApproval && !isPlenum
    }

    private var currentTarget: DirectiveTarget? {
        if let faction = selectedFaction { return .faction(faction.factionId) }
        if let segment = selectedSegment { return .segment(segment) }
        return nil
    }

    /// Validation preview against the chosen target, so the confirmation
    /// chance matches the chance the service will roll.
    private var validation: ActionValidationResult {
        actionService.validateAction(action, target: currentTarget, for: game)
    }

    private var hasSelectedTarget: Bool {
        selectedFaction != nil || selectedSegment != nil || selectedMotion != nil
    }

    /// The one price every surface shows (R17): 1 DP plus the one-off treasury.
    private var priceLabel: String {
        action.treasuryCost > 0 ? "1 DP + \(action.treasuryCost) treasury" : "1 DP"
    }

    /// Confirmation copy — surfaces the chosen target and the four costs so
    /// the player sees exactly whom or what they are about to move against,
    /// and what it costs the regime.
    private var confirmationDescription: String {
        var description = action.detailedDescription
        if committeePath {
            description += "\n\nPut to the Standing Committee: the item is voted at its next meeting and launches only if it carries. The cooldown runs from the signing; the treasury is charged if it passes."
        }
        if !isDirectivePhase {
            description += "\n\nDrafted now; signed in the directive phase."
        }
        if let faction = selectedFaction {
            description += "\n\nTarget: \(faction.name)"
        } else if let segment = selectedSegment {
            description += "\n\nTarget: \(segment.displayName) — \(PartyActionService.commonCauseChannelName(segment))"
        } else if let motion = selectedMotion {
            let projected = NomenklaturaService.shared.projectedVotes(on: motion, game: game) ?? 0
            description += "\n\nMotion: \(motion.title). Projected \(projected) of \(NomenklaturaCatalog.totalVotes) with you; \(NomenklaturaCatalog.majority) carry it."
        }
        description += "\n\nPrice: \(priceLabel)."
        if !action.rollsDice {
            description += " No roll: it takes effect when signed."
        }
        let costs = action.fourCosts
        description += "\n\nFiscal: \(costs.fiscal)\nInformational: \(costs.informational)\nAgent: \(costs.agent)\nBacklash: \(costs.backlash)\nOverused: \(costs.overused)"
        return description
    }

    /// For the plenum there is no roll — the chance is the count's. The other
    /// no-roll actions show 100.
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
                    HStack(spacing: 6) {
                        if offersCommitteePath {
                            Button(action: { beginActionFlow(viaCommittee: true) }) {
                                Text("TO COMMITTEE")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(Color(hex: "#CC0000"))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4)
                                            .stroke(Color(hex: "#CC0000").opacity(0.6), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        Button(action: { beginActionFlow(viaCommittee: false) }) {
                            Text(action.actionVerb)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color(hex: "#CC0000"))
                                .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                    }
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
                    Text(priceLabel)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(theme.inkBlack)

                    if isPlenum, let projection = NomenklaturaService.shared.projection(game: game) {
                        Text("CC with you: \(projection.withYou)/\(NomenklaturaCatalog.totalVotes)")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    } else if action.rollsDice {
                        Text("Success: \(validation.successChance)%")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    } else {
                        Text("No roll")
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
                Text(result.text)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(result.succeeded ? .green : .red)
                    .padding(.top, 4)
            }
        }
        .padding(10)
        .background(theme.parchment)
        .cornerRadius(6)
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
                    committeePath = false
                }
            )
        }
        .sheet(isPresented: $showingSegmentPicker) {
            PartySegmentSelectionSheet(
                action: action,
                game: game,
                onSelect: { segment in
                    selectedSegment = segment
                    showingSegmentPicker = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingConfirmation = true
                    }
                },
                onCancel: {
                    showingSegmentPicker = false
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
                title: committeePath ? "\(action.name) — To the Committee" : action.name,
                description: confirmationDescription,
                successChance: confirmationChance,
                riskLevel: action.riskLevel.displayName,
                riskColor: riskColor(action.riskLevel),
                accentColor: Color(hex: "#CC0000"),
                actionVerb: isDirectivePhase ? (committeePath ? "QUEUE" : action.actionVerb) : "DRAFT",
                onConfirm: {
                    executeAction()
                    showingConfirmation = false
                },
                onCancel: {
                    showingConfirmation = false
                    clearSelection()
                }
            )
            .presentationDetents([.height(hasSelectedTarget ? 520 : 480)])
            .presentationDragIndicator(.hidden)
            .presentationBackground(Color.clear)
        }
    }

    /// Entry point for the action buttons: faction- and segment-targeted
    /// actions route through a picker first (tap action → picker → confirm);
    /// the plenum picks its motion; everything else goes straight to confirmation.
    private func beginActionFlow(viaCommittee: Bool) {
        committeePath = viaCommittee
        // A plenum needs a motion before it needs a confirmation.
        if isPlenum && NomenklaturaService.shared.board(in: game) != nil {
            showingMotionPicker = true
            return
        }
        switch action.targetType {
        case .faction:
            showingFactionPicker = true
        case .segment:
            showingSegmentPicker = true
        default:
            showingConfirmation = true
        }
    }

    /// One price on every surface (R17): the portal drafts and the directive
    /// phase signs through `TurnCoordinator.executeDirective`, the only DP
    /// spend site. The draft carries the target, the Committee route and, for
    /// the plenum, the motion picked on the sheet (`variantId`), which the
    /// service reads back when the card passes none. In the directive phase
    /// the portal signs at once; otherwise the draft waits in the directive
    /// phase's DRAFTS block. Nothing is charged here.
    private func executeAction() {
        let draft = DirectiveDraft(
            bureau: .partyApparatus,
            actionId: action.id,
            variantId: selectedMotion?.id,
            target: currentTarget,
            viaCommittee: committeePath,
            turn: game.turnNumber
        )
        DirectiveDraftStore.add(draft, game: game)

        if isDirectivePhase {
            if let card = BureauTask.directiveTasks(for: .partyApparatus, game: game)
                .first(where: { $0.actionId == action.id }) {
                let result = TurnCoordinator.shared.executeDirective(
                    card,
                    game: game,
                    modelContext: modelContext,
                    target: currentTarget,
                    viaCommittee: committeePath
                )
                lastResult = PortalOutcome(text: result.description, succeeded: result.succeeded)
            } else {
                lastResult = PortalOutcome(text: "\(action.name) has no directive card this turn.", succeeded: false)
            }
            // Signed or refused, the draft has done its work for this phase.
            DirectiveDraftStore.remove(draft, game: game)
        } else {
            let route = committeePath ? " for the Committee" : ""
            lastResult = PortalOutcome(
                text: "\(action.name)\(route) is drafted. Sign it in the directive phase: \(priceLabel).",
                succeeded: true
            )
        }
        clearSelection()
    }

    private func clearSelection() {
        selectedFaction = nil
        selectedSegment = nil
        selectedMotion = nil
        committeePath = false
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

// MARK: - Segment Selection Sheet

/// Segment picker for Common Cause Work. Lists the six segments a channel
/// reaches (no periphery channel), with the post that runs each channel, its
/// holder and whether a council already sits.
struct PartySegmentSelectionSheet: View {
    let action: PartyAction
    let game: Game
    let onSelect: (SegmentId) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    private let service = PartyActionService.shared

    private var councils: [String: PartyActionService.CommonCauseCouncil] {
        service.commonCauseLedger(for: game)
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

                    Text("Choose whose leaders to seat. At most \(BalanceConfig.partyCommonCauseMaxActive) councils sit at once; a repeat refreshes a council that already sits.")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(theme.parchmentDark)

                List(PartyActionService.commonCauseSegments, id: \.self) { segment in
                    segmentRow(segment)
                }
                .listStyle(.plain)
            }
            .navigationTitle("Select Segment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCancel() }
                }
            }
        }
    }

    private func segmentRow(_ segment: SegmentId) -> some View {
        let holder = service.commonCauseChannelHolder(for: segment, game: game)
        let council = councils[segment.rawValue]
        let sitting = council?.active == true
        return Button {
            onSelect(segment)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(segment.displayName)
                        .font(theme.bodyFont)
                        .foregroundColor(theme.inkBlack)

                    Text(PartyActionService.commonCauseChannelName(segment).capitalizedFirst)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(holder.map { "Run through \($0.name)" } ?? "Channel's post vacant")
                        .font(theme.tagFont)
                        .foregroundColor(holder == nil ? .orange : theme.inkGray)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    if sitting, let council {
                        Text("SITTING")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(Color(hex: "#CC0000"))
                        Text("\(max(0, council.untilTurn - game.turnNumber))t left")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    } else {
                        Text(String(format: "e %.2f", service.commonCauseEfficacy(for: segment, game: game)))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(theme.inkGray)
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkLight)
            }
            .padding(.vertical, 4)
        }
    }
}

private extension String {
    var capitalizedFirst: String {
        guard let first = first else { return self }
        return first.uppercased() + dropFirst()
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

/// Faction picker for faction-targeted party actions (the Snap Check, Dissolve
/// a Faction). Lists every faction except the player's own, most hostile
/// first — the same ordering the service's auto-select fallback uses. A
/// faction already under a faction-scale purge is shown locked (R20).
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
                        let lock = PartyActionService.shared.factionCampaignLock(factionId: faction.factionId, game: game)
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

                                    if let lock {
                                        Text("Under \(lock)")
                                            .font(theme.tagFont)
                                            .foregroundColor(.orange)
                                    }
                                }

                                Spacer()

                                Image(systemName: lock == nil ? "chevron.right" : "lock.fill")
                                    .font(.system(size: 9))
                                    .foregroundColor(theme.inkLight)
                            }
                            .padding(.vertical, 4)
                        }
                        .disabled(lock != nil)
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
