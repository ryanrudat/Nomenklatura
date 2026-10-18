//
//  SecurityPortalView.swift
//  Nomenklatura
//
//  State Security Commission Bureau (State Security) Portal - hub for security operations
//  Modeled on CCP's Central Commission for Discipline Inspection (CCDI)
//
//  Four sections:
//  - Operations: Active investigations and case management
//  - Intelligence: Position-gated security briefings
//  - Detention: Shuanggui management and interrogation
//  - Actions: Execute security actions based on position
//

import SwiftUI
import SwiftData

struct SecurityPortalView: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedSection: SecuritySection = .personal

    private var accessLevel: AccessLevel {
        AccessLevel(game: game)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            PortalHeader(
                title: "STATE PROTECTION BUREAU",
                subtitle: "Central Discipline Inspectorate",
                accentColor: theme.sovietRed
            )
            .padding(.horizontal, 15)
            .padding(.top, 10)

            // Shared decree-charge counter — visible from the Actions tab so the
            // player can see at a glance how many EXECUTE BY DECREE invocations
            // remain across Security, Directives, Crisis, and Emergency surfaces.
            HStack {
                Spacer()
                DecreeChargesCounter(game: game)
            }
            .padding(.horizontal, 15)
            .padding(.top, 6)

            // Section tabs
            PortalSectionBar(
                selectedSection: $selectedSection,
                accessLevel: accessLevel,
                featureCategory: .intelligence,
                accentColor: theme.sovietRed
            )
            .padding(.horizontal, 15)
            .padding(.vertical, 10)

            // Content
            ScrollView {
                switch selectedSection {
                case .personal:
                    PersonalSecurityView(game: game)
                case .operations:
                    SecurityOperationsSection(game: game)
                case .intelligence:
                    SecurityIntelligenceSection(game: game)
                case .detention:
                    SecurityDetentionSection(game: game)
                case .actions:
                    SecurityActionsSection(game: game)
                }
            }
        }
    }
}

// MARK: - Security Sections

enum SecuritySection: String, CaseIterable, PortalSection {
    case personal
    case operations
    case intelligence
    case detention
    case actions

    var title: String {
        switch self {
        case .personal: return "Dossier"
        case .operations: return "Ops"
        case .intelligence: return "Intel"
        case .detention: return "Detain"
        case .actions: return "Actions"
        }
    }

    var icon: String {
        switch self {
        case .personal: return "person.text.rectangle.fill"
        case .operations: return "folder.fill"
        case .intelligence: return "eye.fill"
        case .detention: return "lock.fill"
        case .actions: return "bolt.fill"
        }
    }

    var requiredLevel: Int {
        switch self {
        case .personal: return 0        // Everyone can see their own dossier
        case .operations: return 0      // All can view (filtered content)
        case .intelligence: return 1    // Position 1+ (all security personnel)
        case .detention: return 3       // Position 3+ (case officers)
        case .actions: return 1         // Position 1+ (limited actions)
        }
    }
}

// MARK: - Operations Section

struct SecurityOperationsSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private var pendingActions: [SecurityActionRecord] {
        SecurityActionService.shared.getPendingActions(for: game)
    }

    private var activeInvestigations: [SecurityActionRecord] {
        pendingActions.filter { $0.status == .inProgress }
    }

    private var awaitingApproval: [SecurityActionRecord] {
        pendingActions.filter { $0.status == .awaitingApproval }
    }

    private var completedActions: [SecurityActionRecord] {
        pendingActions.filter { $0.status == .completed }
    }

    private var sources: [SourceRecord] {
        SecurityActionService.shared.sourceRoster(for: game)
    }

    private var heldPassports: [PassportHold] {
        SecurityActionService.shared.passportHolds(for: game).filter { $0.isActive }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            SecurityPositionBanner(game: game)

            // Situation Summary
            SecuritySituationCard(game: game)

            // Active Investigations
            if !activeInvestigations.isEmpty {
                OperationsSubsection(title: "ACTIVE INVESTIGATIONS", icon: "magnifyingglass") {
                    ForEach(activeInvestigations, id: \.id) { action in
                        InvestigationCard(action: action, game: game)
                    }
                }
            }

            // Placed sources (§10.2.3)
            if !sources.isEmpty {
                OperationsSubsection(title: "SOURCES", icon: "person.badge.key.fill") {
                    ForEach(sources, id: \.sourceId) { source in
                        SourceRow(source: source, game: game)
                    }
                }
            }

            // Held exit papers (§10.2.3)
            if !heldPassports.isEmpty {
                OperationsSubsection(title: "HELD EXITS", icon: "wallet.pass.fill") {
                    ForEach(heldPassports, id: \.targetId) { hold in
                        PassportHoldRow(hold: hold, game: game)
                    }
                }
            }

            // Awaiting Approval
            if !awaitingApproval.isEmpty {
                OperationsSubsection(title: "AWAITING APPROVAL", icon: "clock.fill") {
                    ForEach(awaitingApproval, id: \.id) { action in
                        InvestigationCard(action: action, game: game)
                    }
                }
            }

            // Recent Completed
            if !completedActions.isEmpty {
                OperationsSubsection(title: "RECENTLY CONCLUDED", icon: "checkmark.circle.fill") {
                    ForEach(completedActions.prefix(5), id: \.id) { action in
                        CompletedActionCard(action: action, game: game)
                    }
                }
            }

            // Empty state
            if pendingActions.isEmpty {
                EmptyOperationsView()
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct OperationsSubsection<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(theme.sovietRed)

                Text(title)
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkBlack)
            }

            content
        }
    }
}

struct SecuritySituationCard: View {
    let game: Game
    @Environment(\.theme) var theme

    private var summary: SecuritySituationSummary {
        SecurityBriefingService.shared.generateSituationSummary(for: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SECURITY SITUATION")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Spacer()

                Text(summary.overallSecurityRating.rawValue)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: summary.overallSecurityRating.displayColor))
                    .cornerRadius(4)
            }

            HStack(spacing: 16) {
                SituationMetric(label: "Investigations", value: "\(summary.activeInvestigations)")
                SituationMetric(label: "Detentions", value: "\(summary.activeDetentions)")
                SituationMetric(label: "Pending Trials", value: "\(summary.pendingTrials)")
            }

            Divider()

            HStack(spacing: 12) {
                ThreatIndicator(label: "Domestic", level: summary.domesticUnrestThreat)
                ThreatIndicator(label: "Factions", level: summary.factionIntrigueThreat)
                ThreatIndicator(label: "Foreign", level: summary.foreignSpyThreat)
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

struct SituationMetric: View {
    let label: String
    let value: String
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(theme.inkBlack)

            Text(label)
                .font(.system(size: 9))
                .foregroundColor(theme.inkGray)
        }
    }
}

struct ThreatIndicator: View {
    let label: String
    let level: SecuritySituationSummary.ThreatLevel
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color(hex: level.displayColor))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(theme.inkGray)

                Text(level.rawValue)
                    .font(.system(size: 8))
                    .foregroundColor(theme.inkLight)
            }
        }
    }
}

struct InvestigationCard: View {
    let action: SecurityActionRecord
    let game: Game
    @Environment(\.theme) var theme

    private var target: GameCharacter? {
        guard let targetId = action.targetCharacterId else { return nil }
        return game.characters.first { $0.id.uuidString == targetId }
    }

    private var actionInfo: SecurityAction? {
        SecurityAction.action(withId: action.actionId)
    }

    var body: some View {
        HStack(spacing: 12) {
            // Status indicator
            Circle()
                .fill(action.status == .inProgress ? theme.sovietRed : Color.orange)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 4) {
                Text(target?.name ?? "Unknown Target")
                    .font(theme.bodyFont)
                    .fontWeight(.semibold)
                    .foregroundColor(theme.inkBlack)

                Text(actionInfo?.name ?? action.actionId)
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(action.successChance)%")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(theme.inkBlack)

                Text("Success")
                    .font(.system(size: 8))
                    .foregroundColor(theme.inkGray)
            }
        }
        .padding(12)
        .background(theme.parchment)
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct CompletedActionCard: View {
    let action: SecurityActionRecord
    let game: Game
    @Environment(\.theme) var theme

    private var target: GameCharacter? {
        guard let targetId = action.targetCharacterId else { return nil }
        return game.characters.first { $0.id.uuidString == targetId }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: action.result?.succeeded == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(action.result?.succeeded == true ? .green : theme.sovietRed)

            Text(target?.name ?? "Unknown")
                .font(theme.tagFont)
                .foregroundColor(theme.inkBlack)

            Spacer()

            Text(action.result?.succeeded == true ? "SUCCESS" : "FAILED")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(action.result?.succeeded == true ? .green : theme.sovietRed)
        }
        .padding(8)
        .background(theme.parchment.opacity(0.5))
        .cornerRadius(4)
    }
}

/// A placed source (§10.2.3): the official it sits beside and when it last reported.
struct SourceRow: View {
    let source: SourceRecord
    let game: Game
    @Environment(\.theme) var theme

    private var target: GameCharacter? {
        game.character(withId: source.targetId)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.badge.key.fill")
                .font(.system(size: 12))
                .foregroundColor(theme.sovietRed)

            VStack(alignment: .leading, spacing: 2) {
                Text(target?.name ?? "Unknown")
                    .font(theme.bodyFont)
                    .fontWeight(.semibold)
                    .foregroundColor(theme.inkBlack)
                Text("Placed turn \(source.placedTurn)")
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
            }

            Spacer()

            Text(source.lastReportTurn.map { "Reported turn \($0)" } ?? "No report yet")
                .font(.system(size: 9))
                .foregroundColor(theme.inkLight)
        }
        .padding(10)
        .background(theme.parchment)
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

/// An official whose exit papers are held (§10.2.3).
struct PassportHoldRow: View {
    let hold: PassportHold
    let game: Game
    @Environment(\.theme) var theme

    private var target: GameCharacter? {
        game.character(withId: hold.targetId)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wallet.pass.fill")
                .font(.system(size: 12))
                .foregroundColor(theme.sovietRed)

            VStack(alignment: .leading, spacing: 2) {
                Text(target?.name ?? "Unknown")
                    .font(theme.bodyFont)
                    .fontWeight(.semibold)
                    .foregroundColor(theme.inkBlack)
                Text("Held since turn \(hold.heldTurn)")
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
            }

            Spacer()

            if hold.leaked {
                Text("LEAKED")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.orange)
            }
        }
        .padding(10)
        .background(theme.parchment)
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }
}

struct EmptyOperationsView: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 32))
                .foregroundColor(theme.inkLight)

            Text("No Active Operations")
                .font(theme.bodyFont)
                .fontWeight(.semibold)
                .foregroundColor(theme.inkBlack)

            Text("Initiate investigations from the Actions tab to begin security operations.")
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

// MARK: - Intelligence Section

struct SecurityIntelligenceSection: View {
    @Bindable var game: Game
    @Environment(\.modelContext) var modelContext
    @Environment(\.theme) var theme

    private var briefing: DailySecurityBriefing {
        SecurityBriefingService.shared.generateDailyBriefing(for: game, modelContext: modelContext)
    }

    private var visibleItems: [SecurityBriefingItem] {
        briefing.visibleItems(forPositionIndex: game.currentPositionIndex)
    }

    private var urgentItems: [SecurityBriefingItem] {
        visibleItems.filter { $0.isUrgent }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            SecurityPositionBanner(game: game)

            // Classification legend
            ClassificationLegend(currentPosition: game.currentPositionIndex)

            // Urgent briefings
            if !urgentItems.isEmpty {
                IntelSubsection(title: "URGENT BRIEFINGS", icon: "exclamationmark.triangle.fill", isUrgent: true) {
                    ForEach(urgentItems) { item in
                        SecurityBriefingCard(item: item, positionIndex: game.currentPositionIndex)
                    }
                }
            }

            // All briefings by category
            ForEach(SecurityBriefingCategory.allCases, id: \.self) { category in
                let categoryItems = visibleItems.filter { $0.category == category && !$0.isUrgent }
                if !categoryItems.isEmpty {
                    IntelSubsection(title: category.displayName.uppercased(), icon: category.iconName, isUrgent: false) {
                        ForEach(categoryItems) { item in
                            SecurityBriefingCard(item: item, positionIndex: game.currentPositionIndex)
                        }
                    }
                }
            }

            if visibleItems.isEmpty {
                EmptyIntelligenceView()
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct ClassificationLegend: View {
    let currentPosition: Int
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("YOUR CLEARANCE LEVEL")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            HStack(spacing: 8) {
                ForEach(SecurityClassification.allCases, id: \.self) { classification in
                    // Player is General Secretary — has access to all classifications
                    ClassificationBadge(classification: classification, hasAccess: true)
                }
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
    }
}

struct ClassificationBadge: View {
    let classification: SecurityClassification
    let hasAccess: Bool
    @Environment(\.theme) var theme

    var body: some View {
        Text(classification.rawValue.prefix(3))
            .font(.system(size: 8, weight: .bold))
            .foregroundColor(hasAccess ? .white : theme.inkLight)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(hasAccess ? Color(hex: classification.displayColor) : theme.parchment)
            .cornerRadius(3)
            .opacity(hasAccess ? 1.0 : 0.5)
    }
}

struct IntelSubsection<Content: View>: View {
    let title: String
    let icon: String
    let isUrgent: Bool
    @ViewBuilder let content: Content
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(isUrgent ? theme.sovietRed : theme.inkGray)

                Text(title)
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1)
                    .foregroundColor(isUrgent ? theme.sovietRed : theme.inkBlack)
            }

            content
        }
    }
}

struct SecurityBriefingCard: View {
    let item: SecurityBriefingItem
    let positionIndex: Int
    @Environment(\.theme) var theme
    @State private var isExpanded = false

    private var content: SecurityBriefingContent {
        item.content(forPositionIndex: positionIndex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            HStack {
                // Classification badge
                Text(item.classification.rawValue)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(hex: item.classification.displayColor))
                    .cornerRadius(3)

                if let rating = content.reliabilityRating {
                    Text("[\(rating)]")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(theme.inkGray)
                }

                Spacer()

                if item.isUrgent {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.orange)
                }

                Image(systemName: item.category.iconName)
                    .font(.system(size: 10))
                    .foregroundColor(theme.inkGray)
            }

            // Headline
            Text(content.headline)
                .font(theme.bodyFont)
                .fontWeight(.semibold)
                .foregroundColor(theme.inkBlack)

            // Body (expandable)
            if isExpanded {
                Text(content.body)
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
                    .padding(.top, 4)

                if content.showsRecommendations, let actions = item.recommendedActions {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("RECOMMENDED ACTIONS:")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(theme.inkGray)

                        ForEach(actions, id: \.self) { action in
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8))
                                Text(action)
                                    .font(.system(size: 10))
                            }
                            .foregroundColor(theme.inkBlack)
                        }
                    }
                    .padding(.top, 8)
                }
            }
        }
        .padding(12)
        .background(theme.parchment)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(item.isUrgent ? theme.sovietRed.opacity(0.5) : theme.borderTan, lineWidth: 1)
        )
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
        }
    }
}

struct EmptyIntelligenceView: View {
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "eye.slash.fill")
                .font(.system(size: 32))
                .foregroundColor(theme.inkLight)

            Text("No Intelligence Available")
                .font(theme.bodyFont)
                .fontWeight(.semibold)
                .foregroundColor(theme.inkBlack)

            Text("Security briefings will appear as operations generate intelligence.")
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

// MARK: - Detention Section

struct SecurityDetentionSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private var activeDetentions: [ShuangguiDetention] {
        SecurityActionService.shared.getActiveDetentions(for: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Position indicator
            SecurityPositionBanner(game: game)

            // Detention overview. A referred hold leaves the active list the
            // turn it is referred, so "To Trial" counts the cases before the
            // court, not the holds.
            DetentionOverview(
                detentions: activeDetentions,
                beforeTheCourt: game.activeShowTrials.filter { $0.phase != .completed }.count
            )

            // Active detentions
            if !activeDetentions.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 12))
                            .foregroundColor(theme.sovietRed)

                        Text("ACTIVE SPECIAL MEASURES DETENTIONS")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1)
                            .foregroundColor(theme.inkBlack)
                    }

                    ForEach(activeDetentions) { detention in
                        DetentionCard(detention: detention, game: game)
                    }
                }
            } else {
                PortalEmptyStateView(
                    icon: "lock.open.fill",
                    title: "No Active Detentions",
                    message: "Use security actions to initiate special measures detention of suspects."
                )
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct DetentionOverview: View {
    let detentions: [ShuangguiDetention]
    /// Officials whose cases are before a public court.
    let beforeTheCourt: Int
    @Environment(\.theme) var theme

    private var confessionsObtained: Int {
        detentions.filter { $0.confessionObtained }.count
    }

    var body: some View {
        HStack(spacing: 16) {
            DetentionStat(label: "Active", value: "\(detentions.count)", color: theme.sovietRed)
            DetentionStat(label: "Confessions", value: "\(confessionsObtained)", color: .orange)
            DetentionStat(label: "To Trial", value: "\(beforeTheCourt)", color: .green)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(theme.parchmentDark)
        .cornerRadius(8)
    }
}

struct DetentionStat: View {
    let label: String
    let value: String
    let color: Color
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(color)

            Text(label)
                .font(.system(size: 10))
                .foregroundColor(theme.inkGray)
        }
        .frame(maxWidth: .infinity)
    }
}

struct DetentionCard: View {
    let detention: ShuangguiDetention
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var isExpanded = false
    // Press the Case (§10.2.3): a control on the live hold, 1 AP + treasury,
    // executed at once. Full Pressure is the renamed harsher toggle.
    @State private var fullPressure = false
    @State private var pressResult: SecurityActionService.PressResult?

    private var pressBlockedReason: String? {
        SecurityActionService.shared.pressAvailability(detention, game: game)
    }

    /// Hidden on a founder's hold (those run through Firms) and outside the
    /// interrogation and confession phases.
    private var showsPressControl: Bool {
        detention.canBePressed && !SecurityActionService.shared.pressIsHidden(detention, game: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(detention.targetName)
                        .font(theme.bodyFont)
                        .fontWeight(.bold)
                        .foregroundColor(theme.inkBlack)

                    Text("Position \(detention.targetPosition)")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                }

                Spacer()

                // Phase badge
                Text(detention.phase.displayName)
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
                    Text("Evidence")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)
                    Spacer()
                    Text("\(detention.evidenceAccumulated)%")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(theme.inkBlack)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(theme.parchmentDark)
                            .frame(height: 6)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(theme.sovietRed)
                            .frame(width: geo.size.width * CGFloat(detention.evidenceAccumulated) / 100, height: 6)
                    }
                }
                .frame(height: 6)
            }

            // Expanded details
            if isExpanded {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    PortalDetailRow(label: "Location", value: detention.location.displayName)
                    PortalDetailRow(label: "Duration", value: "\(detention.turnsInDetention) of \(detention.maxDetentionTurns) turns")
                    PortalDetailRow(label: "Guards", value: "\(detention.accompanyingProtectors)")
                    PortalDetailRow(label: "Confession", value: detention.confessionObtained ? "OBTAINED" : "Not yet")
                    PortalDetailRow(label: "Suicide Watch", value: detention.suicideWatchActive ? "Active" : "Inactive")
                    PortalDetailRow(label: "Lawyer Access", value: detention.lawyerAccessDenied ? "DENIED" : "Allowed")

                    if let bonus = detention.pressBonus, bonus > 0 {
                        PortalDetailRow(label: "Pressure", value: "+\(bonus) confession")
                    }

                    if !detention.implicatedCharacterIds.isEmpty {
                        PortalDetailRow(label: "Implicated", value: "\(detention.implicatedCharacterIds.count) others")
                    }
                }
            }

            // Press the Case
            if showsPressControl {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $fullPressure) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(SecurityAction.Press.fullPressureLabel.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .tracking(1)
                                .foregroundColor(fullPressure ? theme.sovietRed : theme.inkBlack)

                            Text(SecurityAction.Press.fullPressureDescription)
                                .font(.system(size: 9))
                                .foregroundColor(theme.inkGray)
                        }
                    }
                    .toggleStyle(SwitchToggleStyle(tint: theme.sovietRed))

                    Button(action: {
                        pressResult = SecurityActionService.shared.pressCase(detentionId: detention.id, fullPressure: fullPressure, game: game)
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "hand.raised.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(SecurityAction.Press.name.uppercased())
                                .font(.system(size: 11, weight: .heavy))
                                .tracking(1.2)
                            Spacer()
                            Text("1 AP")
                                .font(.system(size: 10, weight: .bold))
                                .opacity(0.85)
                        }
                        .foregroundColor(pressBlockedReason == nil ? .white : theme.inkLight)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .background(pressBlockedReason == nil ? theme.sovietRed : theme.parchmentDark.opacity(0.4))
                        .cornerRadius(6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(pressBlockedReason == nil ? theme.inkBlack : theme.borderTan, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(pressBlockedReason != nil)

                    if let reason = pressBlockedReason {
                        Text(reason)
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    } else if let result = pressResult {
                        Text(result.description)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(result.succeeded ? .green : .red)
                    }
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
        switch detention.phase {
        case .isolation: return .purple
        case .interrogation: return .orange
        case .confession: return .blue
        case .documentation: return .green
        case .referral: return .gray
        }
    }
}

// MARK: - Actions Section

struct SecurityActionsSection: View {
    @Bindable var game: Game
    @Environment(\.modelContext) var modelContext
    @Environment(\.theme) var theme

    private let actionService = SecurityActionService.shared

    // Track authority check
    private var hasTrackAuthority: Bool {
        let playerTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        let isInTrack = playerTrack == .securityServices
        let isTopLeadership = game.currentPositionIndex >= 7
        return isInTrack || isTopLeadership
    }

    private var availableActions: [SecurityAction] {
        // Player is General Secretary — all actions are available
        SecurityAction.allActions
    }

    private var lockedActions: [SecurityAction] {
        // Player is General Secretary — no actions are position-locked
        []
    }

    private var cooldowns: SecurityCooldownTracker {
        actionService.getSecurityCooldowns(for: game)
    }

    private var actionsByCategory: [(category: SecurityActionCategory, actions: [SecurityAction])] {
        var result: [(SecurityActionCategory, [SecurityAction])] = []
        for category in SecurityActionCategory.allCases {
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
            SecurityPositionBanner(game: game)

            // Check track authority before showing actions
            if !hasTrackAuthority {
                NoTrackAuthorityView(
                    bureauName: "State Security Commission Bureau",
                    requiredTrack: "Security Services",
                    accentColor: theme.sovietRed
                )
            } else if availableActions.isEmpty {
                PortalEmptyStateView(
                    icon: "lock.fill",
                    title: "No Security Actions Available",
                    message: lockedActions.first.map { "Advance to Position \($0.effectiveMinimumPosition) to unlock \"\($0.name)\"" } ?? "Advance in rank to unlock security actions."
                )
            } else {
                // Available actions by category
                ForEach(actionsByCategory, id: \.category) { category, actions in
                    SecurityActionCategorySection(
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
                    LockedSecurityActionsPreview(actions: lockedActions, currentPosition: game.currentPositionIndex)
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }
}

struct SecurityActionCategorySection: View {
    let category: SecurityActionCategory
    let actions: [SecurityAction]
    let cooldowns: SecurityCooldownTracker
    let currentTurn: Int
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Category header
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(hex: category.color))
                    .frame(width: 10, height: 10)

                VStack(alignment: .leading, spacing: 0) {
                    Text(category.displayName.uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)

                    Text(category.ccpEquivalent)
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkGray)
                }
            }

            // Actions
            ForEach(actions, id: \.id) { action in
                let isOnCooldown = cooldowns.isOnCooldown(actionId: action.id, currentTurn: currentTurn)
                let turnsRemaining = cooldowns.turnsRemaining(actionId: action.id, currentTurn: currentTurn)

                SecurityActionCard(
                    action: action,
                    isOnCooldown: isOnCooldown,
                    cooldownTurns: turnsRemaining,
                    game: game,
                    modelContext: modelContext
                )
            }
        }
    }
}

struct SecurityActionCard: View {
    let action: SecurityAction
    let isOnCooldown: Bool
    let cooldownTurns: Int
    @Bindable var game: Game
    let modelContext: ModelContext
    @Environment(\.theme) var theme
    @State private var showingConfirmation = false
    @State private var showingTargetSheet = false
    @State private var showingFactionSheet = false
    @State private var showingDecreeConfirm = false
    @State private var decreeTargetSheet = false
    @State private var decreeFactionSheet = false
    @State private var pendingViaDecree = false
    // Put to the Committee (R21): the faction picker is shared; this flag
    // routes the confirmation to the Committee instead of acting now.
    @State private var pendingCommitteeRoute = false
    @State private var selectedTarget: GameCharacter?
    @State private var selectedFaction: GameFaction?
    @State private var lastResult: PortalOutcome?
    @State private var committeeNotice: String?
    // Intensified variant opt-in (Tier B merge) — e.g. Mass Detentions on
    // launch_anti_corruption_campaign.
    @State private var intensified = false

    /// What the row reports after a sign or a draft.
    private struct PortalOutcome {
        let description: String
        let succeeded: Bool
    }

    private let actionService = SecurityActionService.shared

    private var isDirectivePhase: Bool {
        game.phase == GamePhase.directive.rawValue
    }

    /// A decree is a signing route (R21), so the portal offers it only where
    /// it signs: in the directive phase. Elsewhere the row drafts.
    private var decreeAvailable: Bool {
        action.canBeDecree && game.decreeChargesRemaining > 0 && !isOnCooldown && isDirectivePhase
    }

    private var committeeAvailable: Bool {
        action.requiresCommitteeApproval && game.standingCommittee != nil && !isOnCooldown
    }

    /// The one chance the service shows, stores and rolls (§10.1 rule 5):
    /// operator, network, standing, risk and the intensified bonus included.
    private var previewSuccessChance: Int {
        actionService.calculateSuccessChance(action, targetCharacter: selectedTarget, for: game, intensified: intensified && action.hasIntensifiedVariant)
    }

    /// The post that runs this action and who holds it.
    private var operatorLine: String? {
        guard let postId = action.operatorPostId,
              let post = NomenklaturaCatalog.posts.first(where: { $0.id == postId }) else { return nil }
        let holder = NomenklaturaService.shared.holder(of: postId, in: game)
        return "Operator: \(post.title)\(holder.map { " — \($0.name)" } ?? " (vacant)")"
    }

    private func beginTargeting(viaDecree: Bool, toCommittee: Bool = false) {
        pendingViaDecree = viaDecree
        pendingCommitteeRoute = toCommittee
        switch action.targetType {
        case .character:
            if viaDecree { decreeTargetSheet = true } else { showingTargetSheet = true }
        case .faction:
            if viaDecree { decreeFactionSheet = true } else { showingFactionSheet = true }
        default:
            if viaDecree { showingDecreeConfirm = true } else { showingConfirmation = true }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: {
                if !isOnCooldown {
                    beginTargeting(viaDecree: false)
                }
            }) {
                HStack(spacing: 12) {
                    // Icon
                    Image(systemName: action.iconName)
                        .font(.system(size: 20))
                        .foregroundColor(isOnCooldown ? theme.inkLight : theme.sovietRed)
                        .frame(width: 32)

                    // Info
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(action.name)
                                .font(theme.bodyFont)
                                .fontWeight(.semibold)
                                .foregroundColor(isOnCooldown ? theme.inkLight : theme.inkBlack)

                            if action.requiresCommitteeApproval {
                                Image(systemName: "person.3.fill")
                                    .font(.system(size: 8))
                                    .foregroundColor(.orange)
                            }
                        }

                        Text(action.description)
                            .font(theme.tagFont)
                            .foregroundColor(theme.inkGray)
                            .lineLimit(1)

                        if let operatorLine {
                            Text(operatorLine)
                                .font(.system(size: 9))
                                .foregroundColor(theme.inkLight)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    // Status
                    if isOnCooldown {
                        VStack {
                            Text("\(cooldownTurns)")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(theme.inkLight)
                            Text("turns")
                                .font(.system(size: 8))
                                .foregroundColor(theme.inkLight)
                        }
                    } else {
                        VStack {
                            Text("\(previewSuccessChance)%")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(intensified && action.hasIntensifiedVariant ? theme.sovietRed : theme.inkBlack)
                            Text(action.noRoll ? "no roll" : "chance")
                                .font(.system(size: 8))
                                .foregroundColor(theme.inkGray)
                            // One price on every surface (R17).
                            Text(action.treasuryCost > 0 ? "1 DP + \(Int(action.treasuryCost.rounded(.up)))" : "1 DP")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(theme.inkGray)
                        }
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12))
                        .foregroundColor(isOnCooldown ? theme.inkLight : theme.inkGray)
                }
                .padding(12)
                .background(isOnCooldown ? theme.parchmentDark.opacity(0.5) : theme.parchment)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(theme.borderTan, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(isOnCooldown)

            // Intensified variant toggle — opt into the harsher effect profile.
            // Success chance rises; the political fallout on both outcomes is worse.
            if let intensifiedLabel = action.intensifiedLabel {
                Toggle(isOn: $intensified) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(intensifiedLabel.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundColor(intensified ? theme.sovietRed : theme.inkBlack)

                        Text("+\(action.intensifiedSuccessBonus)% success — harsher methods, harsher fallout")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)
                    }
                }
                .toggleStyle(SwitchToggleStyle(tint: theme.sovietRed))
                .disabled(isOnCooldown)
                .padding(.horizontal, 12)
            }

            // Put to the Committee (R21): the vote replaces the bypass toll; a
            // pass executes with no toll, a rejection lapses the item.
            if action.requiresCommitteeApproval {
                Button(action: {
                    guard committeeAvailable else { return }
                    beginTargeting(viaDecree: false, toCommittee: true)
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("PUT TO THE COMMITTEE")
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(1.2)
                        Spacer()
                    }
                    .foregroundColor(committeeAvailable ? theme.inkBlack : theme.inkLight)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(committeeAvailable ? theme.parchmentDark : theme.parchmentDark.opacity(0.4))
                    .cornerRadius(6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(committeeAvailable ? theme.inkBlack : theme.borderTan, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(!committeeAvailable)
                .padding(.horizontal, 12)
            }

            // Secondary Chairman's Decree button — bypass Standing Committee at steep cost.
            // Only surfaces on actions flagged canBeDecree AND when player has charges.
            if action.canBeDecree {
                Button(action: {
                    guard decreeAvailable else { return }
                    beginTargeting(viaDecree: true)
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "seal.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("EXECUTE BY DECREE")
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(1.2)
                        Spacer()
                        Text("\(game.decreeChargesRemaining)/\(game.chairmanshipTier.decreeMax)")
                            .font(.system(size: 10, weight: .bold))
                            .opacity(0.85)
                    }
                    .foregroundColor(decreeAvailable ? .white : theme.inkLight)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(decreeAvailable ? theme.sovietRed : theme.parchmentDark.opacity(0.4))
                    .cornerRadius(6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(decreeAvailable ? theme.inkBlack : theme.borderTan, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(!decreeAvailable)
                .padding(.horizontal, 12)
            }

            // Inline result display
            if let result = lastResult {
                Text(result.description)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(result.succeeded ? .green : .red)
                    .padding(.horizontal, 12)
            } else if let committeeNotice {
                Text(committeeNotice)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(theme.inkGray)
                    .padding(.horizontal, 12)
            }
        }
        .sheet(isPresented: $showingTargetSheet) {
            TargetSelectionSheet(
                action: action,
                game: game,
                onSelect: { target in
                    selectedTarget = target
                    showingTargetSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingConfirmation = true
                    }
                },
                onCancel: {
                    showingTargetSheet = false
                    pendingCommitteeRoute = false
                }
            )
        }
        .sheet(isPresented: $decreeTargetSheet) {
            // Decree picker bypasses the action's maxTargetPosition — Chairman can reach
            // anyone at or below his rank (Position 8 → everyone).
            TargetSelectionSheet(
                action: action,
                game: game,
                onSelect: { target in
                    selectedTarget = target
                    decreeTargetSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingDecreeConfirm = true
                    }
                },
                onCancel: {
                    decreeTargetSheet = false
                    pendingViaDecree = false
                },
                viaDecree: true
            )
        }
        .sheet(isPresented: $showingFactionSheet) {
            // Faction actions (the campaign, the plot) run with a faction on
            // every path; the picker is how the portal names it.
            FactionSelectionSheet(
                action: action,
                game: game,
                onSelect: { faction in
                    selectedFaction = faction
                    showingFactionSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingConfirmation = true
                    }
                },
                onCancel: {
                    showingFactionSheet = false
                    pendingCommitteeRoute = false
                }
            )
        }
        .sheet(isPresented: $decreeFactionSheet) {
            FactionSelectionSheet(
                action: action,
                game: game,
                onSelect: { faction in
                    selectedFaction = faction
                    decreeFactionSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingDecreeConfirm = true
                    }
                },
                onCancel: {
                    decreeFactionSheet = false
                    pendingViaDecree = false
                }
            )
        }
        .sheet(isPresented: $showingConfirmation) {
            ActionConfirmationSheet(
                title: confirmationTitle,
                description: action.detailedDescription,
                successChance: previewSuccessChance,
                riskLevel: action.riskLevel.displayName,
                riskColor: riskColor(action.riskLevel),
                accentColor: theme.sovietRed,
                actionVerb: isDirectivePhase
                    ? (pendingCommitteeRoute ? "Put to the Committee" : action.actionVerb)
                    : "Draft",
                onConfirm: {
                    showingConfirmation = false
                    signOrDraft(viaCommittee: pendingCommitteeRoute)
                },
                onCancel: {
                    showingConfirmation = false
                    selectedTarget = nil
                    selectedFaction = nil
                    pendingCommitteeRoute = false
                }
            )
            .presentationDetents([.height(380)])
            .presentationDragIndicator(.hidden)
            .presentationBackground(Color.clear)
        }
        .alert("Issue Chairman's Decree?", isPresented: $showingDecreeConfirm) {
            Button("CANCEL", role: .cancel) {
                pendingViaDecree = false
                selectedTarget = nil
                selectedFaction = nil
            }
            Button("ISSUE DECREE", role: .destructive) {
                signOrDraft(viaCommittee: false)
            }
        } message: {
            Text(decreeAlertMessage)
        }
    }

    private var confirmationTitle: String {
        var title = intensified && action.hasIntensifiedVariant
            ? "\(action.name) — \(action.intensifiedLabel ?? "")"
            : action.name
        if let faction = selectedFaction {
            title += ": \(faction.name)"
        }
        return title
    }

    private var decreeAlertMessage: String {
        let targetClause: String
        if let target = selectedTarget {
            targetClause = "Target: \(target.name)"
        } else if let faction = selectedFaction {
            targetClause = "Target: \(faction.name)"
        } else {
            targetClause = "No specific target."
        }
        var message = """
        \(action.name) — bypassing Standing Committee approval.

        \(targetClause)

        POLITICAL COST:
        • −20 Elite Loyalty
        • −10 Stability
        • +20 Rival Threat
        • −15 International Standing

        This will consume 1 of \(game.decreeChargesRemaining) decree charges. The apparatus will not forget.
        """
        // Last-charge nudge — the pool is shared with Directives, Crisis, and
        // Emergency surfaces, so the player should know before they strand
        // themselves with no decrees left.
        if let warning = decreeLastChargeWarning(for: game) {
            message += "\n\n" + warning
        }
        return message
    }

    /// One price on every surface (R17, §10.1 rule 3): the portal drafts and
    /// the directive phase signs through `TurnCoordinator.executeDirective`,
    /// the only DP spend site. The draft carries the picked target, the
    /// Committee route and, when toggled, the intensified variant
    /// (`variantId`), which `BureauOperationsService.executeSecurityTask`
    /// reads back. In the directive phase the portal signs at once (by
    /// decree when that route was chosen); otherwise the draft waits in the
    /// directive phase's DRAFTS block. Nothing is charged here.
    private func signOrDraft(viaCommittee: Bool) {
        let target: DirectiveTarget? = selectedFaction.map { DirectiveTarget.faction($0.factionId) }
            ?? selectedTarget.map { DirectiveTarget.character($0.id) }
        let variantId = intensified && action.hasIntensifiedVariant
            ? BureauOperationsService.securityIntensifiedVariantId
            : nil
        let toCommittee = viaCommittee && !pendingViaDecree
        let draft = DirectiveDraft(
            bureau: .securityServices,
            actionId: action.id,
            variantId: variantId,
            target: target,
            viaCommittee: toCommittee,
            turn: game.turnNumber
        )
        DirectiveDraftStore.add(draft, game: game)
        committeeNotice = nil

        if isDirectivePhase {
            if let card = BureauTask.directiveTasks(for: .securityServices, game: game)
                .first(where: { $0.actionId == action.id }) {
                let result = TurnCoordinator.shared.executeDirective(
                    card,
                    game: game,
                    modelContext: modelContext,
                    target: target,
                    viaCommittee: toCommittee,
                    viaDecree: pendingViaDecree
                )
                lastResult = PortalOutcome(description: result.description, succeeded: result.succeeded)
            } else {
                lastResult = PortalOutcome(description: "\(action.name) has no directive card this turn.", succeeded: false)
            }
            // Signed or refused, the draft has done its work for this phase.
            DirectiveDraftStore.remove(draft, game: game)
        } else {
            lastResult = nil
            committeeNotice = toCommittee
                ? "Drafted for the Committee. Sign it in the directive phase for 1 directive point."
                : "Drafted. Sign it in the directive phase for 1 directive point."
        }

        selectedTarget = nil
        selectedFaction = nil
        pendingViaDecree = false
        pendingCommitteeRoute = false
    }

    private func riskColor(_ risk: SecurityRiskLevel) -> Color {
        switch risk {
        case .minimal: return .green
        case .low: return .blue
        case .moderate: return .orange
        case .high: return .red
        case .extreme: return .purple
        }
    }
}

struct LockedSecurityActionsPreview: View {
    let actions: [SecurityAction]
    let currentPosition: Int
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LOCKED ACTIONS")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            ForEach(actions.prefix(3), id: \.id) { action in
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10))
                        .foregroundColor(theme.inkLight)

                    Text(action.name)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkLight)

                    Spacer()

                    Text("Position \(action.effectiveMinimumPosition)+")
                        .font(.system(size: 9))
                        .foregroundColor(theme.inkLight)
                }
                .padding(8)
                .background(theme.parchmentDark.opacity(0.3))
                .cornerRadius(4)
            }

            if actions.count > 3 {
                Text("+ \(actions.count - 3) more locked actions")
                    .font(.system(size: 10))
                    .foregroundColor(theme.inkLight)
                    .italic()
            }
        }
    }
}

// MARK: - Target Selection Sheet

struct TargetSelectionSheet: View {
    let action: SecurityAction
    let game: Game
    let onSelect: (GameCharacter) -> Void
    let onCancel: () -> Void
    // When true (Chairman's Decree), maxTargetPosition is bypassed — Chairman can reach anyone.
    var viaDecree: Bool = false
    @Environment(\.theme) var theme

    /// Cadres only (contacts and informants are your network, not targets);
    /// detainees are listed for the trial referral alone (§10.2.4).
    private var eligibleTargets: [GameCharacter] {
        let playerPosition = game.currentPositionIndex
        let maxTargetPosition = viaDecree ? 10 : (action.maxTargetPosition ?? 10)
        let listsDetainees = action.id == "recommend_prosecution"
        let order = NomenklaturaService.shared.castOrder(game)

        // Place a Source and Hold the Passport reach vote-bearing holders only.
        let holdersOnly = action.id == "recruit_informant" || action.id == "hold_passport"

        return game.characters.filter { character in
            character.isAlive &&
            NomenklaturaService.shared.isPoliticalActor(character) &&
            (listsDetainees ? character.isDetained || character.isActive : (!character.isDetained && character.isActive)) &&
            (character.positionIndex ?? 0) <= maxTargetPosition &&
            (character.positionIndex ?? 0) <= playerPosition && // Can't target superiors
            (!holdersOnly || SecurityActionService.shared.isVoteBearingHolder(character, game: game) != false)
        }.sorted {
            let lhs = $0.positionIndex ?? 0
            let rhs = $1.positionIndex ?? 0
            if lhs != rhs { return lhs > rhs }
            return (order[$0.id] ?? 0) < (order[$1.id] ?? 0)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Action info
                VStack(spacing: 8) {
                    Image(systemName: action.iconName)
                        .font(.system(size: 24))
                        .foregroundColor(theme.sovietRed)

                    Text(action.name)
                        .font(theme.headerFont)
                        .foregroundColor(theme.inkBlack)

                    if let maxPos = action.maxTargetPosition {
                        Text("Can target positions up to \(maxPos)")
                            .font(theme.tagFont)
                            .foregroundColor(theme.inkGray)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(theme.parchmentDark)

                // Targets list
                if eligibleTargets.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "person.slash")
                            .font(.system(size: 32))
                            .foregroundColor(theme.inkLight)

                        Text("No Eligible Targets")
                            .font(theme.bodyFont)
                            .foregroundColor(theme.inkBlack)

                        Text("No characters meet the requirements for this action.")
                            .font(theme.tagFont)
                            .foregroundColor(theme.inkGray)
                            .multilineTextAlignment(.center)
                    }
                    .padding(40)
                } else {
                    List(eligibleTargets, id: \.id) { character in
                        Button {
                            onSelect(character)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(character.name)
                                        .font(theme.bodyFont)
                                        .foregroundColor(theme.inkBlack)

                                    Text("Position \(character.positionIndex ?? 0) - \(character.positionTrack ?? "Unknown")")
                                        .font(theme.tagFont)
                                        .foregroundColor(theme.inkGray)
                                }

                                Spacer()

                                if let factionId = character.factionId {
                                    Text(factionId.prefix(8))
                                        .font(.system(size: 9))
                                        .foregroundColor(theme.inkLight)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Select Target")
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

// MARK: - Faction Selection Sheet (§5.9, §10.2.2)

/// The faction a campaign or a plot is aimed at. Every faction is listed in
/// factionId order so the portal, the decree path and the card agree.
struct FactionSelectionSheet: View {
    let action: SecurityAction
    let game: Game
    let onSelect: (GameFaction) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    private var factions: [GameFaction] {
        game.factions.sorted { $0.factionId < $1.factionId }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Action info
                VStack(spacing: 8) {
                    Image(systemName: action.iconName)
                        .font(.system(size: 24))
                        .foregroundColor(theme.sovietRed)

                    Text(action.name)
                        .font(theme.headerFont)
                        .foregroundColor(theme.inkBlack)

                    Text("Name the faction")
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(theme.parchmentDark)

                if factions.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "person.3.sequence")
                            .font(.system(size: 32))
                            .foregroundColor(theme.inkLight)

                        Text("No Factions")
                            .font(theme.bodyFont)
                            .foregroundColor(theme.inkBlack)
                    }
                    .padding(40)
                } else {
                    List(factions, id: \.factionId) { faction in
                        Button {
                            onSelect(faction)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(faction.name)
                                        .font(theme.bodyFont)
                                        .foregroundColor(theme.inkBlack)

                                    Text(faction.factionId == game.playerFactionId ? "Your faction" : "Standing with you: \(faction.playerStanding)")
                                        .font(theme.tagFont)
                                        .foregroundColor(theme.inkGray)
                                }

                                Spacer()

                                Text("Power \(faction.power)")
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
}

// MARK: - Security Position Banner

struct SecurityPositionBanner: View {
    let game: Game
    @Environment(\.theme) var theme

    private var isInTrack: Bool {
        let playerTrack = ExpandedCareerTrack(rawValue: game.currentExpandedTrack) ?? .shared
        return playerTrack == .securityServices
    }

    private var isTopLeadership: Bool {
        game.currentPositionIndex >= 7
    }

    private var hasAuthority: Bool {
        isInTrack || isTopLeadership
    }

    private var positionTitle: String {
        guard hasAuthority else { return "Observer Only" }
        let config = CampaignLoader.shared.currentCampaign()
        return config.ladder.first { $0.index == game.currentPositionIndex }?.title ?? "Unknown"
    }

    private var ccdiEquivalent: String {
        guard hasAuthority else { return "No Security Authority" }
        switch game.currentPositionIndex {
        case 1...2: return "Local Discipline Inspector"
        case 3: return "Case Handler"
        case 4: return "Section Chief"
        case 5: return "Department Director"
        case 6: return "Discipline Inspectorate Directorate"
        case 7...8: return "Discipline Inspectorate Secretary"
        default: return "Observer"
        }
    }

    private var headerText: String {
        hasAuthority ? "YOUR SECURITY AUTHORITY" : "ACCESS STATUS"
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(headerText)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Text(positionTitle)
                    .font(theme.bodyFont)
                    .fontWeight(.semibold)
                    .foregroundColor(hasAuthority ? theme.inkBlack : theme.inkLight)

                Text(ccdiEquivalent)
                    .font(.system(size: 10))
                    .foregroundColor(hasAuthority ? theme.sovietRed : theme.inkGray)
            }

            Spacer()

            if hasAuthority {
                Text("Position \(game.currentPositionIndex)")
                    .font(theme.tagFont)
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(theme.sovietRed)
                    .cornerRadius(4)
            } else {
                Text("VIEW ONLY")
                    .font(theme.tagFont)
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(theme.inkLight)
                    .cornerRadius(4)
            }
        }
        .padding(12)
        .background(theme.parchmentDark)
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(hasAuthority ? theme.borderTan : theme.inkLight.opacity(0.3), lineWidth: 1)
        )
    }
}
