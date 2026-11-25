//
//  EconomicPortalView.swift
//  Nomenklatura
//
//  Gosplan Economic Planning Bureau Portal - hub for economic planning operations
//  Modeled on Zimograd Gosplan structure with position-gated actions and projects
//
//  Three sections:
//  - Overview: Economic situation summary and key metrics
//  - Projects: Active economic projects and their progress
//  - Actions: Execute economic planning actions based on position
//

import SwiftUI
import SwiftData

// MARK: - Economic Thresholds

/// Named constants for economic health assessment thresholds
private enum EconomicThresholds {
    /// Score at or above this is "excellent"
    static let excellent = 70
    /// Score at or above this is "stable"
    static let stable = 50
    /// Score at or above this is "concerning"; below is "critical"
    static let concerning = 30
}

struct EconomicPortalView: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedSection: EconomicSection = .overview

    private var accessLevel: AccessLevel {
        AccessLevel(game: game)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            EconomicPortalHeader()
                .padding(.horizontal, 15)
                .padding(.top, 10)

            // Section tabs
            EconomicSectionBar(selectedSection: $selectedSection, accessLevel: accessLevel)
                .padding(.horizontal, 15)
                .padding(.vertical, 10)

            // Content
            ScrollView {
                switch selectedSection {
                case .overview:
                    EconomicOverviewSection(game: game)
                case .projects:
                    EconomicProjectsSection(game: game)
                case .actions:
                    EconomicActionsSection(game: game)
                }
            }
        }
    }
}

// MARK: - Economic Portal Header

struct EconomicPortalHeader: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 4) {
            Text("ECONOMIC PLANNING BUREAU")
                .font(.system(size: 14, weight: .bold))
                .tracking(2)
                .foregroundColor(theme.accentGold)

            Text("Central Plan Office")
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
                .stroke(theme.accentGold.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Economic Sections

enum EconomicSection: String, CaseIterable {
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
        case .overview: return "chart.bar.fill"
        case .projects: return "building.2.fill"
        case .actions: return "bolt.fill"
        }
    }

    var requiredLevel: Int {
        switch self {
        case .overview: return 0      // All can view
        case .projects: return 2      // Position 2+ (planners)
        case .actions: return 1       // Position 1+ (limited actions)
        }
    }
}

// MARK: - Economic Section Bar

struct EconomicSectionBar: View {
    @Binding var selectedSection: EconomicSection
    let accessLevel: AccessLevel
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 6) {
            ForEach(EconomicSection.allCases, id: \.self) { section in
                let hasAccess = accessLevel.effectiveLevel(for: .economic) >= section.requiredLevel

                EconomicSectionButton(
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

struct EconomicSectionButton: View {
    let section: EconomicSection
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
                    (isSelected ? theme.accentGold : theme.parchmentDark)
            )
            .cornerRadius(6)
            .opacity(isLocked ? 0.6 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
    }
}

// MARK: - Overview Section

struct EconomicOverviewSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private let actionService = EconomicActionService.shared

    private var activeProjects: [EconomicProject] {
        actionService.getActiveProjects(for: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            EconomicPositionBanner(game: game)

            // Economic Situation Card
            EconomicSituationCard(game: game)

            // Quick Stats
            EconomicQuickStats(game: game, projectCount: activeProjects.count)

            // Macro Economic Indicators
            MacroEconomicIndicatorsCard(game: game)

            // Sector Performance
            SectorPerformanceCard(game: game)

            // Five-Year Plan Progress
            FiveYearPlanCard(game: game)

            // Trade Partners Summary
            TradePartnersSummaryCard(game: game)
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct EconomicPositionBanner: View {
    let game: Game
    @Environment(\.theme) var theme

    private var isInTrack: Bool {
        let playerTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        return playerTrack == .economicPlanning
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
        case 0...1: return "Factory Floor"
        case 2...3: return "Planning Office"
        case 4...5: return "Sector Directorate"
        case 6: return "Deputy Chairman"
        default: return "State Plan Chairman"
        }
    }

    private var gosplanEquivalent: String {
        guard hasAuthority else { return "No Economic Authority" }
        // Player is General Secretary — all categories are available
        return EconomicActionCategory.allCases.last?.gosplanEquivalent ?? "Worker"
    }

    private var headerText: String {
        hasAuthority ? "YOUR ECONOMIC RANK" : "ACCESS STATUS"
    }

    var body: some View {
        // The new loop has no career ladder (the player is the General
        // Secretary), so it shows no rank.
        if !game.isTodayLoop {
            banner
        }
    }

    private var banner: some View {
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
                        .foregroundColor(theme.accentGold)
                } else {
                    Text("VIEW ONLY")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(theme.inkLight)
                }

                Text(gosplanEquivalent)
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkGray)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(hasAuthority ? theme.accentGold.opacity(0.3) : theme.inkLight.opacity(0.3), lineWidth: 1)
        )
    }
}

struct EconomicSituationCard: View {
    let game: Game
    @Environment(\.theme) var theme

    private var avgScore: Int {
        (game.industrialOutput + game.foodSupply + min(100, max(0, game.treasury))) / 3
    }

    private var economicRating: String {
        switch avgScore {
        case EconomicThresholds.excellent...: return "EXCELLENT"
        case EconomicThresholds.stable..<EconomicThresholds.excellent: return "STABLE"
        case EconomicThresholds.concerning..<EconomicThresholds.stable: return "CONCERNING"
        default: return "CRITICAL"
        }
    }

    private var ratingColor: String {
        switch avgScore {
        case EconomicThresholds.excellent...: return "#22c55e"
        case EconomicThresholds.stable..<EconomicThresholds.excellent: return "#3b82f6"
        case EconomicThresholds.concerning..<EconomicThresholds.stable: return "#f59e0b"
        default: return "#ef4444"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ECONOMIC SITUATION")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Spacer()

                Text(economicRating)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: ratingColor))
                    .cornerRadius(4)
            }

            HStack(spacing: 16) {
                EconomicMetric(label: "Industrial", value: "\(game.industrialOutput)", color: game.industrialOutput >= EconomicThresholds.stable ? .green : .orange)
                EconomicMetric(label: "Food Supply", value: "\(game.foodSupply)", color: game.foodSupply >= EconomicThresholds.stable ? .green : .orange)
                EconomicMetric(label: "Treasury", value: "\(game.treasury)", color: game.treasury >= EconomicThresholds.stable ? .green : .orange)
            }

            Divider()

            HStack(spacing: 12) {
                SectorIndicator(label: "Industry", isStrong: game.industrialOutput >= EconomicThresholds.stable)
                SectorIndicator(label: "Agriculture", isStrong: game.foodSupply >= EconomicThresholds.stable)
                SectorIndicator(label: "Trade", isStrong: game.treasury >= EconomicThresholds.stable)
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

struct EconomicMetric: View {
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
                .font(.system(size: 9))
                .foregroundColor(theme.inkGray)
        }
    }
}

struct SectorIndicator: View {
    let label: String
    let isStrong: Bool
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isStrong ? Color.green : Color.orange)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(theme.inkGray)

                Text(isStrong ? "Strong" : "Weak")
                    .font(.system(size: 8))
                    .foregroundColor(theme.inkLight)
            }
        }
    }
}

struct EconomicQuickStats: View {
    let game: Game
    let projectCount: Int
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 12) {
            QuickStatBox(label: "Active Projects", value: "\(projectCount)", icon: "hammer.fill")
            QuickStatBox(label: "Stability", value: "\(game.stability)%", icon: "shield.fill")
            QuickStatBox(label: "Popular Support", value: "\(game.popularSupport)%", icon: "person.3.fill")
        }
    }
}

struct QuickStatBox: View {
    let label: String
    let value: String
    let icon: String
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(theme.accentGold)

            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(theme.inkBlack)

            Text(label)
                .font(.system(size: 8))
                .foregroundColor(theme.inkGray)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(theme.parchment)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct SectorPerformanceCard: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedSector: EconomicSector?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SECTOR PERFORMANCE")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            ForEach(EconomicSector.allCases, id: \.self) { sector in
                let perf = game.sectorPerformance(for: sector)
                SectorRow(
                    sector: sector,
                    performance: perf.actualOutput,
                    focusName: game.activeFocus(for: sector)?.name
                )
                .contentShape(Rectangle())
                .onTapGesture { selectedSector = sector }
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .sheet(item: $selectedSector) { sector in
            SectorDetailView(game: game, sector: sector)
        }
    }
}

struct SectorRow: View {
    let sector: EconomicSector
    let performance: Int
    var focusName: String? = nil
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: sector.iconName)
                .font(.system(size: 12))
                .foregroundColor(theme.accentGold)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(sector.displayName)
                    .font(.system(size: 11))
                    .foregroundColor(theme.inkBlack)
                if let focusName {
                    Text(focusName)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(theme.inkGray)
                }
            }

            Spacer()

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(theme.parchment)
                        .frame(height: 8)

                    RoundedRectangle(cornerRadius: 2)
                        .fill(performanceColor)
                        .frame(width: geo.size.width * CGFloat(performance) / 100, height: 8)
                }
            }
            .frame(width: 60, height: 8)

            Text("\(performance)%")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(performanceColor)
                .frame(width: 35, alignment: .trailing)
        }
    }

    private var performanceColor: Color {
        switch performance {
        case EconomicThresholds.excellent...: return .green
        case EconomicThresholds.concerning..<EconomicThresholds.excellent: return .orange
        default: return .red
        }
    }
}

// MARK: - Macro Economic Indicators

struct MacroEconomicIndicatorsCard: View {
    let game: Game
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MACRO ECONOMIC INDICATORS")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            HStack(spacing: 0) {
                MacroIndicator(
                    label: "GDP Index",
                    value: "\(game.gdpIndex)",
                    color: game.gdpIndex >= 100 ? theme.approvedGreen : theme.sovietRed
                )
                MacroIndicator(
                    label: "Inflation",
                    value: "\(game.inflationRate)%",
                    color: game.inflationRate <= 10 ? theme.approvedGreen : (game.inflationRate <= 25 ? .orange : theme.sovietRed)
                )
                MacroIndicator(
                    label: "Unemploy.",
                    value: "\(game.unemploymentRate)%",
                    color: game.unemploymentRate <= 5 ? theme.approvedGreen : (game.unemploymentRate <= 12 ? .orange : theme.sovietRed)
                )
                MacroIndicator(
                    label: "Trade Bal.",
                    value: "\(game.tradeBalance > 0 ? "+" : "")\(game.tradeBalance)",
                    color: game.tradeBalance >= 0 ? theme.approvedGreen : theme.sovietRed
                )
                MacroIndicator(
                    label: "Gini",
                    value: "\(game.giniCoefficient)",
                    color: game.giniCoefficient <= 30 ? theme.approvedGreen : (game.giniCoefficient <= 45 ? .orange : theme.sovietRed)
                )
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

struct MacroIndicator: View {
    let label: String
    let value: String
    let color: Color
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(color)

            Text(label)
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(theme.inkGray)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Five-Year Plan

struct FiveYearPlanCard: View {
    let game: Game
    @Environment(\.theme) var theme

    private var planOrdinal: String {
        game.currentFiveYearPlan.ordinalString
    }

    private var progressFraction: Double {
        Double(game.fiveYearPlanYear) / 5.0
    }

    private var performanceColor: Color {
        switch game.planPerformanceScore {
        case EconomicThresholds.excellent...: return theme.approvedGreen
        case EconomicThresholds.stable..<EconomicThresholds.excellent: return .orange
        default: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("FIVE-YEAR PLAN")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Spacer()

                Text("\(planOrdinal) Five-Year Plan")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(theme.accentGold)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Year \(game.fiveYearPlanYear) of 5")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(theme.inkBlack)
                    Spacer()
                    Text("\(Int(progressFraction * 100))%")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.inkBlack)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(theme.parchment)
                            .frame(height: 10)

                        RoundedRectangle(cornerRadius: 3)
                            .fill(theme.accentGold)
                            .frame(width: geo.size.width * progressFraction, height: 10)
                    }
                }
                .frame(height: 10)
            }

            HStack(spacing: 0) {
                VStack(spacing: 2) {
                    Text("\(game.planTargetsMet)")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.accentGold)
                    Text("Targets Met")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(theme.inkGray)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 2) {
                    Text("\(game.planPerformanceScore)")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundColor(performanceColor)
                    Text("Performance")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(theme.inkGray)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(theme.accentGold.opacity(0.3), lineWidth: 1)
        )
    }
}

// MARK: - Trade Partners Summary

struct TradePartnersSummaryCard: View {
    let game: Game
    @Environment(\.theme) var theme

    private var topTradePartners: [ForeignCountry] {
        Array(
            game.foreignCountries
                .filter { $0.tradeVolume > 0 }
                .sorted { $0.tradeVolume > $1.tradeVolume }
                .prefix(5)
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TOP TRADE PARTNERS")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            if topTradePartners.isEmpty {
                Text("No active trade relationships established.")
                    .font(.system(size: 11))
                    .foregroundColor(theme.inkLight)
                    .padding(.vertical, 8)
            } else {
                ForEach(topTradePartners, id: \.id) { country in
                    TradePartnerRow(country: country)
                }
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

struct TradePartnerRow: View {
    let country: ForeignCountry
    @Environment(\.theme) var theme

    private var blocColor: Color {
        switch country.politicalBloc {
        case .socialist: return .red
        case .capitalist: return .blue
        case .nonAligned: return theme.approvedGreen
        case .rival: return .orange
        }
    }

    private var relationshipLabel: String {
        switch country.relationshipScore {
        case 50...: return "Friendly"
        case 0..<50: return "Neutral"
        case -50..<0: return "Cool"
        default: return "Hostile"
        }
    }

    private var relationshipColor: Color {
        switch country.relationshipScore {
        case 50...: return theme.approvedGreen
        case 0..<50: return theme.inkGray
        case -50..<0: return .orange
        default: return .red
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(blocColor)
                .frame(width: 8, height: 8)

            Text(country.name)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(theme.inkBlack)
                .lineLimit(1)

            Spacer()

            Text("Vol: \(country.tradeVolume)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(theme.accentGold)

            Text(relationshipLabel)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(relationshipColor)
                .frame(width: 50, alignment: .trailing)
        }
    }
}

// MARK: - Projects Section

struct EconomicProjectsSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private let actionService = EconomicActionService.shared

    private var activeProjects: [EconomicProject] {
        actionService.getActiveProjects(for: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            EconomicPositionBanner(game: game)

            // Active projects
            if !activeProjects.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "building.2.fill")
                            .font(.system(size: 12))
                            .foregroundColor(theme.accentGold)

                        Text("ACTIVE PROJECTS")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1)
                            .foregroundColor(theme.inkBlack)

                        Spacer()

                        // No project cap any more (design §10.4.3): the
                        // cooldowns bound what can run at once.
                        Text("\(activeProjects.count)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(theme.inkGray)
                    }

                    ForEach(activeProjects) { project in
                        ProjectCard(project: project, currentTurn: game.turnNumber)
                    }
                }
            } else {
                EmptyProjectsView()
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct ProjectCard: View {
    let project: EconomicProject
    let currentTurn: Int
    @Environment(\.theme) var theme
    @State private var isExpanded = false

    private var turnsRemaining: Int {
        max(0, project.completionTurn - currentTurn)
    }

    private var progressPercent: Double {
        let totalTurns = project.completionTurn - project.initiatedTurn
        guard totalTurns > 0 else { return 0 }
        return Double(project.progress) / Double(totalTurns)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(project.name)
                        .font(theme.bodyFont)
                        .fontWeight(.bold)
                        .foregroundColor(theme.inkBlack)

                    if let sector = project.targetSector {
                        Text(sector.displayName)
                            .font(theme.tagFont)
                            .foregroundColor(theme.inkGray)
                    }
                }

                Spacer()

                // Phase badge
                Text(project.phase.displayName)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(phaseColor)
                    .cornerRadius(4)
            }

            // Progress bar
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Progress")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)
                    Spacer()
                    Text("\(Int(progressPercent * 100))%")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(theme.inkBlack)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(theme.parchmentDark)
                            .frame(height: 6)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(theme.accentGold)
                            .frame(width: geo.size.width * progressPercent, height: 6)
                    }
                }
                .frame(height: 6)
            }

            // Expanded details
            if isExpanded {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    ProjectDetailRow(label: "Turns Remaining", value: "\(turnsRemaining)")
                    ProjectDetailRow(label: "Success Chance", value: "\(project.successChance)%")
                    ProjectDetailRow(label: "Current Phase", value: project.phase.displayName)
                }
            }

            // Tap to expand
            HStack {
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10))
                    .foregroundColor(theme.inkLight)
                Spacer()
            }
        }
        .padding(12)
        .background(theme.parchment)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(theme.borderTan, lineWidth: 1)
        )
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
        }
    }

    private var phaseColor: Color {
        switch project.phase {
        case .planning: return .purple
        case .resourceAllocation: return .orange
        case .construction: return .blue
        case .implementation: return .green
        case .completed: return .green
        case .failed: return .red
        }
    }
}

struct ProjectDetailRow: View {
    let label: String
    let value: String
    @Environment(\.theme) var theme

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(theme.inkGray)
            Spacer()
            Text(value)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(theme.inkBlack)
        }
    }
}

struct EmptyProjectsView: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "building.2.fill")
                .font(.system(size: 32))
                .foregroundColor(theme.inkLight)

            Text("No Active Projects")
                .font(theme.bodyFont)
                .fontWeight(.semibold)
                .foregroundColor(theme.inkBlack)

            Text("Initiate economic projects from the Actions tab to begin construction programs.")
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

// MARK: - Actions Section

struct EconomicActionsSection: View {
    @Bindable var game: Game
    @Environment(\.modelContext) var modelContext
    @Environment(\.theme) var theme

    private let actionService = EconomicActionService.shared

    // Track authority check
    private var hasTrackAuthority: Bool {
        let playerTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        let isInTrack = playerTrack == .economicPlanning
        let isTopLeadership = game.currentPositionIndex >= 7
        return isInTrack || isTopLeadership
    }

    private var availableActions: [EconomicAction] {
        // Player is General Secretary — all actions are available
        EconomicAction.allActions
    }

    private var lockedActions: [EconomicAction] {
        // Player is General Secretary — no actions are position-locked
        []
    }

    private var cooldowns: EconomicCooldownTracker {
        actionService.getEconomicCooldowns(for: game)
    }

    private var actionsByCategory: [(category: EconomicActionCategory, actions: [EconomicAction])] {
        var result: [(EconomicActionCategory, [EconomicAction])] = []
        for category in EconomicActionCategory.allCases {
            let categoryActions = availableActions.filter { $0.category == category }
            if !categoryActions.isEmpty {
                result.append((category, categoryActions))
            }
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            EconomicPositionBanner(game: game)

            // Check track authority before showing actions
            if !hasTrackAuthority {
                NoTrackAuthorityView(
                    bureauName: "Economic Planning Bureau",
                    requiredTrack: "Economic Planning",
                    accentColor: theme.accentGold
                )
            } else if availableActions.isEmpty {
                NoEconomicActionsView(nextUnlock: lockedActions.first)
            } else {
                // Available actions by category
                ForEach(actionsByCategory, id: \.category) { category, actions in
                    EconomicActionCategorySection(
                        category: category,
                        actions: actions,
                        cooldowns: cooldowns,
                        currentTurn: game.turnNumber,
                        game: game,
                        modelContext: modelContext
                    )
                }

                // Locked actions preview
                if !lockedActions.isEmpty {
                    LockedEconomicActionsPreview(actions: lockedActions, currentPosition: game.currentPositionIndex)
                }

                // Levers this bureau's rows merged into, owned elsewhere
                // (design §10.4.5): the portal links, at the owner's price.
                EconomicLinkedLeversSection(game: game)
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

// MARK: - Linked Levers

/// The Special Development Zone (the merged `establish_industrial_zone`,
/// designated on Plan → FISCAL) and the State Ministry's Flagship Project
/// (the merged `create_enterprise`, drafted at the Ministry's price once it
/// lands). Neither executes from here.
struct EconomicLinkedLeversSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private var zoneRegionName: String? {
        guard let regionId = game.pilotZoneRegionId else { return nil }
        return game.regions.first { $0.regionId == regionId }?.name
    }

    private var zoneStatus: String {
        if let name = zoneRegionName {
            let remaining = max(0, PilotZone.trialLength - game.pilotZoneTurnsElapsed)
            return "\(name): \(game.pilotZoneProgressLabel.capitalized), \(remaining) turn\(remaining == 1 ? "" : "s") of the trial left."
        }
        if !game.canDesignatePilotZone {
            return "A command economy has nothing to pilot. Widen the market first."
        }
        return "No zone designated. One region, an eight-turn trial, market rules inside its borders."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(theme.inkLight)
                    .frame(width: 10, height: 10)

                VStack(alignment: .leading, spacing: 0) {
                    Text("LINKED LEVERS")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)

                    Text("Run from other desks, at their price")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)
                }

                Spacer()
            }

            EconomicLinkRow(
                iconName: "building.2.fill",
                title: "Special Development Zone",
                subtitle: zoneStatus,
                footnote: "Designate it on Plan → FISCAL: \(PilotZone.designateAPCost) AP and \(PilotZone.designateTreasuryCost) treasury at signing.",
                fourCosts: EconomicActionService.shared.fourCosts(for: EconomicActionService.sdzMoveId),
                enabled: true
            )

            EconomicLinkRow(
                iconName: "building.fill",
                title: "Flagship Project",
                subtitle: "A plant for one province, built on the province's borrowing. The Council of Ministers runs it.",
                footnote: "Drafted from the State Ministry at 1 directive point. Not yet open: the Ministry's desk lands with its own pass.",
                fourCosts: nil,
                enabled: false
            )
        }
    }
}

struct EconomicLinkRow: View {
    let iconName: String
    let title: String
    let subtitle: String
    let footnote: String
    let fourCosts: FourCosts?
    let enabled: Bool
    @Environment(\.theme) var theme
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: iconName)
                    .font(.system(size: 14))
                    .foregroundColor(enabled ? theme.accentGold : theme.inkLight)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(theme.bodyFont)
                        .fontWeight(.semibold)
                        .foregroundColor(enabled ? theme.inkBlack : theme.inkLight)

                    Text(subtitle)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                        .lineLimit(isExpanded ? nil : 2)
                }

                Spacer()

                Text(enabled ? "LINK" : "SOON")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.5)
                    .foregroundColor(enabled ? theme.accentGold : theme.inkLight)
            }

            if isExpanded {
                Divider()

                Text(footnote)
                    .font(.system(size: 11))
                    .foregroundColor(theme.inkGray)

                if let fourCosts {
                    FourCostsBlock(costs: fourCosts)
                }
            }
        }
        .padding(12)
        .background(theme.parchment)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(enabled ? theme.borderTan : theme.inkLight.opacity(0.3), lineWidth: 1)
        )
        .opacity(enabled ? 1.0 : 0.7)
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
        }
    }
}

/// The four costs of a lever (design §7.1.7), shown before the player commits.
struct FourCostsBlock: View {
    let costs: FourCosts
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("FOUR COSTS")
                .font(.system(size: 9, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            costLine("Fiscal", costs.fiscal)
            costLine("Informational", costs.informational)
            costLine("Agent", costs.agent)
            costLine("Backlash", costs.backlash)
            costLine("Overused", costs.overused)
        }
    }

    private func costLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .bold))
                .tracking(0.5)
                .foregroundColor(theme.inkGray)
                .frame(width: 84, alignment: .leading)

            Text(value)
                .font(.system(size: 10))
                .foregroundColor(theme.inkBlack)
        }
    }
}

struct EconomicActionCategorySection: View {
    let category: EconomicActionCategory
    let actions: [EconomicAction]
    let cooldowns: EconomicCooldownTracker
    let currentTurn: Int
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Category header
            HStack(spacing: 8) {
                Circle()
                    .fill(categoryColor)
                    .frame(width: 10, height: 10)

                VStack(alignment: .leading, spacing: 0) {
                    Text(category.displayName.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)

                    Text(category.gosplanEquivalent)
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)
                }

                Spacer()

                Text("Pos \(category.minimumPositionIndex)+")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(theme.inkGray)
            }

            // Actions
            ForEach(actions, id: \.id) { action in
                EconomicActionCard(
                    action: action,
                    isOnCooldown: cooldowns.isOnCooldown(actionId: action.id, currentTurn: currentTurn),
                    cooldownRemaining: cooldowns.turnsRemaining(actionId: action.id, currentTurn: currentTurn),
                    validation: EconomicActionService.shared.validateAction(action, targetSector: nil, for: game),
                    game: game,
                    modelContext: modelContext
                )
            }
        }
    }

    private var categoryColor: Color {
        switch category {
        case .production: return .blue
        case .planning: return .purple
        case .allocation: return .orange
        case .reform: return .green
        case .strategic: return .red
        case .supreme: return Color(hex: "#FFD700")
        }
    }
}

struct EconomicActionCard: View {
    let action: EconomicAction
    let isOnCooldown: Bool
    let cooldownRemaining: Int
    let validation: ActionValidationResult
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme
    @State private var isExpanded = false
    @State private var showingConfirmation = false
    @State private var showingSectorSheet = false
    @State private var showingLawSheet = false
    @State private var lastResult: EconomicActionService.ExecutionResult?
    // Selected execution profile (Tier B merge) — nil means the default profile.
    // e.g. meet_quota: Pacesetter Push; reallocate_budget: Foreign Imports / Labor Transfer.
    @State private var selectedVariantId: String?
    // Which path the confirmation sheet signs (ruling R21): Act now pays the
    // Committee's toll; Put to the Committee queues the vote.
    @State private var pendingRoute: EconomicActionRoute = .actNow

    private enum EconomicActionRoute {
        case actNow
        case committee
    }

    private let actionService = EconomicActionService.shared

    private var canAffordAP: Bool { game.actionPoints >= action.costAP }
    private var isDisabled: Bool { isOnCooldown || !canAffordAP }

    /// An SC-flagged row offers the vote as well as the toll, except the
    /// Economic Constitution, whose vote route is Congress → Laws.
    private var offersCommitteeRoute: Bool {
        action.requiresCommitteeApproval
            && action.id != "command_economy_reform"
            && game.standingCommittee != nil
    }

    /// The Economic Constitution's vote path is the law itself (design
    /// §10.4.5): its Put to the Committee opens the same proposal sheet
    /// Congress → Laws does, one rung at a time, and queues no lever item.
    private var economicLaw: Law? {
        game.laws.first { $0.lawId == ReformLaws.economicLawId }
    }

    private var offersLawRoute: Bool {
        action.id == "command_economy_reform" && economicLaw != nil
    }

    /// The four costs of the selected profile (its own, else the action's).
    private var fourCosts: FourCosts? {
        actionService.fourCosts(for: EconomicActionHistory.key(actionId: action.id, variantId: selectedVariantId))
            ?? actionService.fourCosts(for: action.id)
    }

    private var selectedVariant: EconomicActionVariant? {
        action.variant(withId: selectedVariantId)
    }

    /// Validation for the selected profile — falls back to the parent-supplied
    /// default-profile validation when no variant is chosen.
    private var effectiveValidation: ActionValidationResult {
        guard selectedVariantId != nil else { return validation }
        return actionService.validateAction(action, targetSector: nil, variantId: selectedVariantId, for: game)
    }

    private var effectiveRiskLevel: EconomicRiskLevel {
        selectedVariant?.riskLevel ?? action.riskLevel
    }

    /// Label for the default (no-variant) profile pill.
    private var defaultProfileLabel: String {
        action.id == "reallocate_budget" ? "Budget" : "Standard"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: action.iconName)
                    .font(.system(size: 14))
                    .foregroundColor(isDisabled ? theme.inkLight : theme.accentGold)

                VStack(alignment: .leading, spacing: 2) {
                    Text(action.name)
                        .font(theme.bodyFont)
                        .fontWeight(.semibold)
                        .foregroundColor(isDisabled ? theme.inkLight : theme.inkBlack)

                    Text(action.description)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                        .lineLimit(isExpanded ? nil : 1)
                }

                Spacer()

                if isOnCooldown {
                    Text("\(cooldownRemaining)t")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.orange)
                } else if !canAffordAP {
                    Text("\(action.costAP) AP")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.red)
                } else {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(effectiveValidation.successChance)%")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(theme.accentGold)

                        Text("\(action.costAP) AP")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundColor(theme.inkGray)
                    }
                }
            }

            if isExpanded {
                Divider()

                Text(action.detailedDescription)
                    .font(.system(size: 11))
                    .foregroundColor(theme.inkGray)

                HStack {
                    ActionInfoBadge(label: "Cost", value: "\(action.costAP) AP")
                    ActionInfoBadge(label: "Risk", value: effectiveRiskLevel.displayName)
                    if action.executionTurns > 1 {
                        ActionInfoBadge(label: "Duration", value: "\(action.executionTurns) turns")
                    }
                    if action.requiresCommitteeApproval {
                        ActionInfoBadge(label: "Approval", value: "Required")
                    }
                }

                if let fourCosts {
                    FourCostsBlock(costs: fourCosts)
                }
            }

            // Variant picker — alternate execution profiles behind pill buttons.
            if !action.variants.isEmpty && !isOnCooldown {
                VStack(alignment: .leading, spacing: 6) {
                    Text("APPROACH")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1)
                        .foregroundColor(theme.inkGray)

                    HStack(spacing: 6) {
                        variantPill(label: defaultProfileLabel, id: nil)
                        ForEach(action.variants) { variant in
                            variantPill(label: variant.name, id: variant.id)
                        }
                    }

                    if let variant = selectedVariant {
                        Text(variant.detail)
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    }
                }
            }

            // Action button(s): one price, two paths for an SC-flagged row.
            if !isOnCooldown && effectiveValidation.canExecute {
                if offersCommitteeRoute {
                    HStack(spacing: 8) {
                        routeButton("\(action.actionVerb.uppercased()) NOW", route: .actNow, filled: false)
                        routeButton("PUT TO THE COMMITTEE", route: .committee, filled: true)
                    }

                    Text("Acting now pays the Committee's toll. The vote carries no toll, but the item waits for the next meeting and the attention is spent either way.")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)
                } else if offersLawRoute {
                    HStack(spacing: 8) {
                        routeButton("\(action.actionVerb.uppercased()) NOW", route: .actNow, filled: false)
                        pathButton("PUT TO THE COMMITTEE", filled: true) {
                            showingLawSheet = true
                        }
                    }

                    Text("Acting now pays the Committee's toll. The Economic Constitution is revised by law: the vote runs through Congress → Laws, one rung at a time.")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)
                } else {
                    routeButton(action.actionVerb.uppercased(), route: .actNow, filled: true)
                }
            }

            // Inline result display
            if let result = lastResult {
                Text(result.description)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(result.succeeded ? .green : .red)
                    .padding(.top, 4)
            }
        }
        .padding(12)
        .background(theme.parchment)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isDisabled ? theme.inkLight.opacity(0.3) : theme.borderTan, lineWidth: 1)
        )
        .opacity(isDisabled ? 0.7 : 1.0)
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
        }
        .sheet(isPresented: $showingConfirmation) {
            ActionConfirmationSheet(
                title: confirmationTitle,
                description: selectedVariant?.detail ?? action.detailedDescription,
                successChance: effectiveValidation.successChance,
                riskLevel: effectiveRiskLevel.displayName,
                riskColor: riskColor(effectiveRiskLevel),
                accentColor: theme.accentGold,
                actionVerb: pendingRoute == .committee ? "Submit" : action.actionVerb,
                onConfirm: {
                    showingConfirmation = false
                    // Actions bound to one sector (agricultural reform) skip the picker.
                    if action.targetType == .sector && action.targetSector == nil {
                        showingSectorSheet = true
                    } else {
                        executeAction(sector: nil)
                    }
                },
                onCancel: {
                    showingConfirmation = false
                }
            )
            .presentationDetents([.height(380)])
            .presentationDragIndicator(.hidden)
            .presentationBackground(Color.clear)
        }
        .sheet(isPresented: $showingSectorSheet) {
            SectorSelectionSheet(
                action: action,
                game: game,
                onSelect: { sector in
                    showingSectorSheet = false
                    executeAction(sector: sector)
                },
                onCancel: {
                    showingSectorSheet = false
                }
            )
        }
        .sheet(isPresented: $showingLawSheet) {
            if let law = economicLaw {
                LawProposalSheet(law: law, game: game)
            }
        }
    }

    private var confirmationTitle: String {
        let base = selectedVariant.map { "\(action.name) — \($0.name)" } ?? action.name
        return pendingRoute == .committee ? "Put to the Committee: \(base)" : base
    }

    private func executeAction(sector: EconomicSector?) {
        switch pendingRoute {
        case .actNow:
            lastResult = actionService.executeAction(
                action,
                targetSector: sector,
                variantId: selectedVariantId,
                for: game,
                modelContext: modelContext
            )
        case .committee:
            lastResult = actionService.putToCommittee(
                action,
                targetSector: sector,
                variantId: selectedVariantId,
                for: game
            )
        }
    }

    private func routeButton(_ label: String, route: EconomicActionRoute, filled: Bool) -> some View {
        pathButton(label, filled: filled) {
            pendingRoute = route
            showingConfirmation = true
        }
    }

    private func pathButton(_ label: String, filled: Bool, onTap: @escaping () -> Void) -> some View {
        Button(action: onTap) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(filled ? theme.inkOnGold : theme.accentGold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(filled ? theme.accentGold : theme.parchmentDark)
                .cornerRadius(4)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(theme.accentGold, lineWidth: filled ? 0 : 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func variantPill(label: String, id: String?) -> some View {
        let isSelected = selectedVariantId == id
        return Button(action: { selectedVariantId = id }) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold))
                .tracking(0.5)
                .foregroundColor(isSelected ? theme.inkOnGold : theme.inkGray)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(isSelected ? theme.accentGold : theme.parchmentDark)
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }

    private func riskColor(_ risk: EconomicRiskLevel) -> Color {
        switch risk {
        case .routine: return .green
        case .moderate: return .blue
        case .significant: return .orange
        case .major: return .red
        case .systemic: return .purple
        }
    }
}

struct ActionInfoBadge: View {
    let label: String
    let value: String
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 4) {
            Text(label + ":")
                .font(.system(size: 9))
                .foregroundColor(theme.inkGray)
            Text(value)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(theme.inkBlack)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(theme.parchmentDark)
        .cornerRadius(4)
    }
}

struct NoEconomicActionsView: View {
    let nextUnlock: EconomicAction?
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 32))
                .foregroundColor(theme.inkLight)

            Text("No Actions Available")
                .font(theme.bodyFont)
                .fontWeight(.semibold)
                .foregroundColor(theme.inkBlack)

            if let next = nextUnlock {
                Text("Next unlock at Position \(next.minimumPositionIndex): \(next.name)")
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(theme.parchmentDark.opacity(0.5))
        .cornerRadius(12)
    }
}

struct LockedEconomicActionsPreview: View {
    let actions: [EconomicAction]
    let currentPosition: Int
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundColor(theme.inkLight)

                Text("LOCKED ACTIONS")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkLight)
            }

            ForEach(actions.prefix(3), id: \.id) { action in
                HStack {
                    Text(action.name)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkLight)

                    Spacer()

                    Text("Position \(action.minimumPositionIndex)")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkLight)
                }
            }

            if actions.count > 3 {
                Text("+ \(actions.count - 3) more...")
                    .font(.system(size: 9))
                    .foregroundColor(theme.inkLight)
            }
        }
        .padding(12)
        .background(theme.parchmentDark.opacity(0.5))
        .cornerRadius(8)
    }
}

struct SectorSelectionSheet: View {
    let action: EconomicAction
    let game: Game
    let onSelect: (EconomicSector) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    var body: some View {
        NavigationView {
            List {
                ForEach(EconomicSector.allCases, id: \.self) { sector in
                    Button {
                        onSelect(sector)
                    } label: {
                        HStack {
                            Image(systemName: sector.iconName)
                                .foregroundColor(theme.accentGold)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(sector.displayName)
                                    .foregroundColor(theme.inkBlack)
                                // The ministry that will carry it out — its
                                // minister's competence scales the roll.
                                SectorMinistryLine(sector: sector, game: game)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .foregroundColor(theme.inkGray)
                        }
                    }
                }
            }
            .navigationTitle("Select Sector")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCancel() }
                }
            }
        }
    }
}

// MARK: - Phase Display Extension

extension ProjectPhase {
    var displayName: String {
        switch self {
        case .planning: return "Planning"
        case .resourceAllocation: return "Resources"
        case .construction: return "Building"
        case .implementation: return "Implementing"
        case .completed: return "Complete"
        case .failed: return "Failed"
        }
    }
}
