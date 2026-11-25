//
//  EmbassyPortalView.swift
//  Nomenklatura
//
//  Diplomatic Intelligence Center - hub for foreign affairs information
//

import SwiftUI
import SwiftData

struct EmbassyPortalView: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedSection: EmbassySection = .dossiers

    private var accessLevel: AccessLevel {
        AccessLevel(game: game)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Section tabs
            PortalSectionBar(
                selectedSection: $selectedSection,
                accessLevel: accessLevel,
                featureCategory: .diplomatic,
                accentColor: theme.sovietRed
            )
            .padding(.horizontal, 15)
            .padding(.vertical, 10)

            // Content
            ScrollView {
                switch selectedSection {
                case .dossiers:
                    NationDossiersSection(game: game)
                case .treaties:
                    TreatiesSection(game: game)
                case .intelligence:
                    IntelligenceSection(game: game)
                case .actions:
                    DiplomaticActionsSection(game: game)
                }
            }
        }
    }
}

// MARK: - Embassy Sections

enum EmbassySection: String, CaseIterable, PortalSection {
    case dossiers
    case treaties
    case intelligence
    case actions

    var title: String {
        switch self {
        case .dossiers: return "Dossiers"
        case .treaties: return "Treaties"
        case .intelligence: return "Intel"
        case .actions: return "Actions"
        }
    }

    var icon: String {
        switch self {
        case .dossiers: return "folder.fill"
        case .treaties: return "doc.text.fill"
        case .intelligence: return "eye.fill"
        case .actions: return "paperplane.fill"
        }
    }

    var requiredLevel: Int {
        switch self {
        case .dossiers: return 0       // Public info
        case .treaties: return 4        // Position 4+
        case .intelligence: return 6    // Position 6+
        case .actions: return 1         // Position 1+ (all can access, limited actions)
        }
    }
}

// MARK: - Nation Dossiers Section

struct NationDossiersSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @State private var selectedCountry: ForeignCountry?

    /// Grouped by the bloc enum, so every bloc's states show (the old string
    /// key never matched the rival bloc's raw value and dropped it).
    private var countriesByBloc: [(bloc: PoliticalBloc, countries: [ForeignCountry])] {
        let grouped = Dictionary(grouping: game.foreignCountries) { $0.politicalBloc }
        let order: [PoliticalBloc] = [.socialist, .rival, .nonAligned, .capitalist]
        return order.compactMap { bloc in
            guard let countries = grouped[bloc], !countries.isEmpty else { return nil }
            return (bloc, countries.sorted { $0.name < $1.name })
        }
    }

    var body: some View {
        LazyVStack(spacing: 16) {
            if game.foreignCountries.isEmpty {
                Text("No foreign nations in the current campaign.")
                    .font(theme.bodyFont)
                    .foregroundColor(theme.inkLight)
                    .padding()
            } else {
                ForEach(countriesByBloc, id: \.bloc) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(blocDisplayName(group.bloc))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1.5)
                            .foregroundColor(blocColor(group.bloc))
                            .padding(.horizontal, 4)

                        ForEach(group.countries, id: \.countryId) { country in
                            CountryDossierRow(country: country) {
                                selectedCountry = country
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
        .sheet(item: $selectedCountry) { country in
            CountryDossierDetailView(country: country, game: game)
        }
    }

    private func blocDisplayName(_ bloc: PoliticalBloc) -> String {
        switch bloc {
        case .socialist: return "THE FRATERNAL COMPACT"
        case .rival: return "THE RIVAL POWER"
        case .nonAligned: return "THE UNALIGNED"
        case .capitalist: return "THE CONCORD"
        }
    }

    private func blocColor(_ bloc: PoliticalBloc) -> Color {
        switch bloc {
        case .socialist: return Color(hex: "CD5C5C")
        case .rival: return Color(hex: "FF8C00")
        case .nonAligned: return Color(hex: "808080")
        case .capitalist: return Color(hex: "4169E1")
        }
    }
}

struct CountryDossierRow: View {
    let country: ForeignCountry
    let onTap: () -> Void
    @Environment(\.theme) var theme

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Status indicator
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)

                VStack(alignment: .leading, spacing: 2) {
                    Text(country.name)
                        .font(theme.bodyFont)
                        .fontWeight(.semibold)
                        .foregroundColor(theme.inkBlack)

                    HStack(spacing: 8) {
                        Text(country.relationshipCategory)
                            .font(theme.tagFont)
                            .foregroundColor(theme.inkGray)

                        if country.hasNuclearWeapons {
                            Text("NUCLEAR")
                                .font(.system(size: 7, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color(hex: "8B0000"))
                                .cornerRadius(2)
                        }
                    }
                }

                Spacer()

                // Relationship score gauge
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(country.relationshipScore)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(relationshipColor)

                    Text(country.leaderName.isEmpty ? "Unknown" : country.leaderName)
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundColor(theme.inkLight)
                        .lineLimit(1)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10))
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
    }

    private var statusColor: Color {
        switch country.status {
        case .allied: return Color(hex: "228B22")
        case .friendly: return Color(hex: "32CD32")
        case .neutral: return .gray
        case .strained: return .orange
        case .hostile: return Color(hex: "CD5C5C")
        case .atWar: return Color(hex: "8B0000")
        case .noRelations: return Color(hex: "2F2F2F")
        }
    }

    private var relationshipColor: Color {
        if country.relationshipScore > 30 { return Color(hex: "228B22") }
        if country.relationshipScore > -30 { return .gray }
        return Color(hex: "CD5C5C")
    }
}

// MARK: - Country Dossier Detail View

struct CountryDossierDetailView: View {
    let country: ForeignCountry
    @Bindable var game: Game
    @Environment(\.dismiss) var dismiss
    @Environment(\.theme) var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    VStack(alignment: .leading, spacing: 4) {
                        Text(country.officialName.isEmpty ? country.name : country.officialName)
                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                            .foregroundColor(theme.inkBlack)

                        HStack(spacing: 8) {
                            Text(country.governmentType.displayName)
                                .font(theme.tagFont)
                                .foregroundColor(theme.inkGray)

                            Text("•")
                                .foregroundColor(theme.inkLight)

                            Text(country.politicalBloc.displayName)
                                .font(theme.tagFont)
                                .foregroundColor(theme.inkGray)

                            if !country.leaderName.isEmpty {
                                Text("•")
                                    .foregroundColor(theme.inkLight)
                                Text("\(country.leaderTitle) \(country.leaderName)")
                                    .font(theme.tagFont)
                                    .foregroundColor(theme.inkGray)
                            }
                        }
                    }

                    if !country.countryDescription.isEmpty {
                        Text(country.countryDescription)
                            .font(theme.bodyFont)
                            .foregroundColor(theme.inkBlack)
                    }

                    Divider()

                    // Diplomatic Status
                    dossierSection(title: "DIPLOMATIC STATUS") {
                        dossierRow("Status", country.status.displayName)
                        dossierRow("Relationship", "\(country.relationshipScore) (\(country.relationshipCategory))")
                        dossierRow("Tension", "\(country.diplomaticTension)%")
                        dossierRow("Trade Volume", "\(country.tradeVolume)")
                    }

                    // Military Assessment
                    dossierSection(title: "MILITARY ASSESSMENT") {
                        dossierRow("Strength", "\(country.militaryStrength)/100")
                        dossierRow("Nuclear Capable", country.hasNuclearWeapons ? "YES" : "No")
                        dossierRow("Our Bases Present", country.hasOurMilitaryBases ? "YES" : "No")
                    }

                    // Economic Profile
                    dossierSection(title: "ECONOMIC PROFILE") {
                        dossierRow("Economic Power", "\(country.economicPower)/100")
                        dossierRow("GDP Growth", "\(country.gdpGrowth)%")
                        dossierRow("Inflation", "\(country.countryInflationRate)%")
                        dossierRow("Trade Balance", "\(country.countryTradeBalance)")
                        if !country.strategicResources.isEmpty {
                            dossierRow("Resources", country.strategicResources.joined(separator: ", "))
                        }
                    }

                    // Intelligence
                    dossierSection(title: "INTELLIGENCE") {
                        dossierRow("Their Espionage", "\(country.espionageActivity)/100")
                        dossierRow("Our Assets", "\(country.ourIntelligenceAssets)/100")
                    }

                    // Treaties
                    if !country.treaties.isEmpty {
                        dossierSection(title: "ACTIVE TREATIES") {
                            ForEach(country.treaties, id: \.id) { treaty in
                                dossierRow(treaty.type.displayName, "Active")
                            }
                        }
                    }

                    // Strategic Assessment
                    if !country.strategicImportance.isEmpty {
                        dossierSection(title: "STRATEGIC ASSESSMENT") {
                            Text(country.strategicImportance)
                                .font(theme.bodyFont)
                                .foregroundColor(theme.inkBlack)
                        }
                    }

                    if !country.relationshipHistory.isEmpty {
                        dossierSection(title: "RELATIONSHIP HISTORY") {
                            Text(country.relationshipHistory)
                                .font(theme.bodyFont)
                                .foregroundColor(theme.inkBlack)
                        }
                    }
                }
                .padding(20)
            }
            .background(theme.parchment)
            .navigationTitle(country.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                        .foregroundColor(theme.sovietRed)
                }
            }
        }
    }

    @ViewBuilder
    private func dossierSection(title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1.5)
                .foregroundColor(theme.inkGray)

            VStack(alignment: .leading, spacing: 6) {
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.parchmentDark)
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(theme.borderTan, lineWidth: 1)
            )
        }
    }

    private func dossierRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(theme.inkGray)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(theme.inkBlack)
        }
    }
}

// MARK: - Signing a directive from the portal

/// The portal row has one price, 1 directive point (R17, §10.1 rule 3). In
/// the directive phase it signs through `TurnCoordinator.executeDirective`,
/// the one place a DP is spent, with its `DirectiveTarget` and the Committee
/// route; in any other phase it files a `DirectiveDraft`, which the directive
/// phase's DRAFTS block signs.
@MainActor
enum EmbassyDirectiveSigner {
    enum Kind {
        /// Filed for the directive phase; nothing spent yet.
        case drafted
        /// Validation refused it; nothing spent.
        case refused
        /// Signed: on the Committee's agenda, or a multi-turn action under way.
        case queued, initiated
        /// Signed and rolled.
        case succeeded, failed
    }

    struct Outcome {
        let kind: Kind
        let message: String

        var title: String {
            switch kind {
            case .drafted: return "Draft Filed"
            case .queued, .initiated: return "Directive Signed"
            case .succeeded: return "Action Succeeded"
            case .refused, .failed: return "Action Failed"
            }
        }
    }

    static func sign(
        _ action: DiplomaticAction,
        country: ForeignCountry?,
        treatyId: String? = nil,
        viaCommittee: Bool = false,
        game: Game,
        modelContext: ModelContext
    ) -> Outcome {
        let target: DirectiveTarget? = treatyId.map { DirectiveTarget.treaty($0) }
            ?? country.map { DirectiveTarget.country($0.countryId) }
        let toCommittee = viaCommittee && action.requiresCommitteeApproval

        // The new loop has no directive phase to sign a draft in (and drafts
        // lapse at night), so there the action signs on the spot for an Hour.
        guard game.phase == GamePhase.directive.rawValue || game.isTodayLoop else {
            DirectiveDraftStore.add(
                DirectiveDraft(bureau: .foreignAffairs, actionId: action.id, target: target, viaCommittee: toCommittee, turn: game.turnNumber),
                game: game
            )
            return Outcome(kind: .drafted, message: "\(action.name) is drafted. The Ministry files it for the directive phase, where it signs for 1 DP.")
        }

        // The owner registers on first use; the builder reads its availability.
        _ = DiplomaticActionService.shared
        guard let task = BureauTask.directiveTasks(for: .foreignAffairs, game: game).first(where: { $0.actionId == action.id }) else {
            return Outcome(kind: .refused, message: "\(action.name) has no directive card this turn.")
        }

        let result = TurnCoordinator.shared.executeDirective(
            task,
            game: game,
            modelContext: modelContext,
            target: target,
            viaCommittee: toCommittee
        )

        let kind: Kind
        if !result.tookEffect {
            kind = .refused
        } else if toCommittee {
            kind = .queued
        } else if action.executionTurns > 0 {
            kind = .initiated
        } else {
            kind = result.succeeded ? .succeeded : .failed
        }
        return Outcome(kind: kind, message: result.description)
    }
}

// MARK: - Treaties Section

struct TreatiesSection: View {
    @Bindable var game: Game
    @Environment(\.modelContext) var modelContext
    @Environment(\.theme) var theme
    @State private var withdrawalCandidate: TreatyRow?
    @State private var showingResultAlert = false
    @State private var resultMessage = ""
    @State private var resultTitle = ""

    struct TreatyRow: Identifiable {
        let country: ForeignCountry
        let treaty: ActiveTreaty
        var id: String { treaty.id }
    }

    private var allTreaties: [TreatyRow] {
        game.foreignCountries.flatMap { country in
            country.treaties.map { TreatyRow(country: country, treaty: $0) }
        }.sorted {
            ($0.country.name, $0.treaty.signedTurn, $0.treaty.type.rawValue)
                < ($1.country.name, $1.treaty.signedTurn, $1.treaty.type.rawValue)
        }
    }

    private var withdrawAction: DiplomaticAction? {
        DiplomaticAction.action(withId: "abrogate_treaty")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ACTIVE TREATIES")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1.5)
                .foregroundColor(theme.inkGray)

            if allTreaties.isEmpty {
                Text("No active treaties with foreign nations.")
                    .font(theme.bodyFont)
                    .foregroundColor(theme.inkLight)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(theme.parchmentDark)
                    .cornerRadius(8)
            } else {
                ForEach(allTreaties) { row in
                    treatyRow(row)
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
        .confirmationDialog(
            withdrawalCandidate.map { "Withdraw from the \($0.treaty.type.displayName) with \($0.country.name)?" } ?? "",
            isPresented: Binding(
                get: { withdrawalCandidate != nil },
                set: { if !$0 { withdrawalCandidate = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let row = withdrawalCandidate, let action = withdrawAction {
                let chance = DiplomaticActionService.shared.calculateSuccessChance(action, targetCountry: row.country, game: game)
                Button("Withdraw (\(game.signingPriceText()), \(chance)%)", role: .destructive) {
                    let outcome = EmbassyDirectiveSigner.sign(
                        action, country: row.country, treatyId: row.treaty.id,
                        game: game, modelContext: modelContext
                    )
                    resultMessage = outcome.message
                    resultTitle = outcome.title
                    showingResultAlert = true
                    withdrawalCandidate = nil
                }
            }
            Button("Cancel", role: .cancel) { withdrawalCandidate = nil }
        } message: {
            if let action = withdrawAction {
                Text(action.description)
            }
        }
        .alert(resultTitle, isPresented: $showingResultAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(resultMessage)
        }
    }

    private func treatyRow(_ row: TreatyRow) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.text.fill")
                .font(.system(size: 14))
                .foregroundColor(theme.inkGray)

            VStack(alignment: .leading, spacing: 2) {
                Text(row.treaty.type.displayName)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(theme.inkBlack)

                Text("with \(row.country.name)")
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)

                if let expiry = row.treaty.expirationTurn {
                    Text("Exp: T\(expiry)")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(theme.inkLight)
                }
            }

            Spacer()

            Text("ACTIVE")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(Color(hex: "228B22"))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color(hex: "228B22").opacity(0.1))
                .cornerRadius(3)

            if let action = withdrawAction {
                let lock = DiplomaticActionService.shared.availability(of: action.id, target: .treaty(row.treaty.id), game: game)
                Button {
                    withdrawalCandidate = row
                } label: {
                    Text("WITHDRAW")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(lock == nil ? theme.sovietRed : theme.inkLight)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(lock == nil ? theme.sovietRed : theme.inkLight.opacity(0.4), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(lock != nil)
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

// MARK: - Intelligence Section

struct IntelligenceSection: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private var hostileCountries: [ForeignCountry] {
        game.foreignCountries.filter { $0.espionageActivity > 50 }
            .sorted { $0.espionageActivity > $1.espionageActivity }
    }

    private var highValueAssets: [ForeignCountry] {
        game.foreignCountries.filter { $0.ourIntelligenceAssets > 40 }
            .sorted { $0.ourIntelligenceAssets > $1.ourIntelligenceAssets }
    }

    private var threats: [ForeignCountry] {
        game.foreignCountries.filter { $0.isThreat }
            .sorted { $0.militaryStrength > $1.militaryStrength }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Espionage threats
            intelSection(title: "HOSTILE INTELLIGENCE ACTIVITY", icon: "exclamationmark.triangle.fill") {
                if hostileCountries.isEmpty {
                    Text("No significant foreign espionage activity detected.")
                        .font(theme.bodyFont)
                        .foregroundColor(theme.inkLight)
                } else {
                    ForEach(hostileCountries, id: \.countryId) { country in
                        intelRow(
                            country.name,
                            detail: "Espionage: \(country.espionageActivity)%",
                            severity: country.espionageActivity > 70 ? .high : .medium
                        )
                    }
                }
            }

            // Our assets abroad
            intelSection(title: "OUR INTELLIGENCE ASSETS", icon: "eye.fill") {
                if highValueAssets.isEmpty {
                    Text("No significant intelligence assets in place.")
                        .font(theme.bodyFont)
                        .foregroundColor(theme.inkLight)
                } else {
                    ForEach(highValueAssets, id: \.countryId) { country in
                        intelRow(
                            country.name,
                            detail: "Asset strength: \(country.ourIntelligenceAssets)%",
                            severity: .info
                        )
                    }
                }
            }

            // Military threats
            intelSection(title: "MILITARY THREAT ASSESSMENT", icon: "shield.lefthalf.filled") {
                if threats.isEmpty {
                    Text("No immediate military threats identified.")
                        .font(theme.bodyFont)
                        .foregroundColor(theme.inkLight)
                } else {
                    ForEach(threats, id: \.countryId) { country in
                        intelRow(
                            country.name,
                            detail: "Strength: \(country.militaryStrength) | \(country.hasNuclearWeapons ? "NUCLEAR" : "Conventional")",
                            severity: country.hasNuclearWeapons ? .high : .medium
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
    }

    private enum IntelSeverity {
        case info, medium, high
        var color: Color {
            switch self {
            case .info: return Color(hex: "4169E1")
            case .medium: return .orange
            case .high: return Color(hex: "CD5C5C")
            }
        }
    }

    @ViewBuilder
    private func intelSection(title: String, icon: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundColor(theme.inkGray)
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.5)
                    .foregroundColor(theme.inkGray)
            }

            VStack(spacing: 6) {
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.parchmentDark)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(theme.borderTan, lineWidth: 1)
            )
        }
    }

    private func intelRow(_ name: String, detail: String, severity: IntelSeverity) -> some View {
        HStack {
            Circle()
                .fill(severity.color)
                .frame(width: 6, height: 6)
            Text(name)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(theme.inkBlack)
            Spacer()
            Text(detail)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(theme.inkGray)
        }
    }
}

// MARK: - Diplomatic Actions Section

/// An action with its target chosen, waiting for the price confirmation.
struct PendingDiplomaticDirective: Identifiable {
    let action: DiplomaticAction
    let country: ForeignCountry?
    let treatyId: String?
    var id: String { "\(action.id):\(country?.countryId ?? "none"):\(treatyId ?? "none")" }
}

struct DiplomaticActionsSection: View {
    @Bindable var game: Game
    @Environment(\.modelContext) var modelContext
    @Environment(\.theme) var theme
    @State private var selectedAction: DiplomaticAction?
    @State private var pendingDirective: PendingDiplomaticDirective?
    @State private var showingResultAlert = false
    @State private var resultMessage = ""
    @State private var resultTitle = ""

    private let actionService = DiplomaticActionService.shared

    private var availableActions: [DiplomaticAction] {
        actionService.availableActions(for: game)
    }

    private var cooldowns: [String: Int] {
        actionService.actionsOnCooldown(for: game)
    }

    private var actionsByCategory: [(category: DiplomaticActionCategory, actions: [DiplomaticAction])] {
        var result: [(DiplomaticActionCategory, [DiplomaticAction])] = []
        for category in DiplomaticActionCategory.allCases {
            let categoryActions = availableActions.filter { $0.category == category }
            if !categoryActions.isEmpty {
                result.append((category, categoryActions))
            }
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            DirectivePointsBanner(game: game)

            ForEach(actionsByCategory, id: \.category) { category, actions in
                ActionCategorySection(
                    category: category,
                    actions: actions,
                    cooldowns: cooldowns,
                    game: game
                ) { action in
                    switch action.targetType {
                    case .country, .treaty:
                        selectedAction = action
                    case .bloc, .organization, .none:
                        pendingDirective = PendingDiplomaticDirective(action: action, country: nil, treatyId: nil)
                    }
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 120)
        .sheet(item: $selectedAction) { action in
            if action.targetType == .treaty {
                TreatySelectionSheet(
                    action: action,
                    game: game,
                    onSelect: { country, treaty in
                        selectedAction = nil
                        pendingDirective = PendingDiplomaticDirective(action: action, country: country, treatyId: treaty.id)
                    },
                    onCancel: { selectedAction = nil }
                )
            } else {
                CountrySelectionSheet(
                    action: action,
                    game: game,
                    onSelect: { country in
                        selectedAction = nil
                        pendingDirective = PendingDiplomaticDirective(action: action, country: country, treatyId: nil)
                    },
                    onCancel: { selectedAction = nil }
                )
            }
        }
        .confirmationDialog(
            pendingDirective.map { confirmationTitle(for: $0) } ?? "",
            isPresented: Binding(
                get: { pendingDirective != nil },
                set: { if !$0 { pendingDirective = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let pending = pendingDirective {
                if pending.action.requiresCommitteeApproval {
                    // The motion needs a seated Committee (R21); without one
                    // the only route is Act now.
                    if game.standingCommittee != nil {
                        Button("Put to the Committee (\(game.signingPriceText()))") { sign(pending, viaCommittee: true) }
                    }
                    Button("Act now (\(game.signingPriceText()); the Committee notes it)") { sign(pending, viaCommittee: false) }
                } else {
                    Button("Sign (\(game.signingPriceText()))") { sign(pending, viaCommittee: false) }
                }
            }
            Button("Cancel", role: .cancel) { pendingDirective = nil }
        } message: {
            if let pending = pendingDirective {
                Text(confirmationMessage(for: pending))
            }
        }
        .alert(resultTitle, isPresented: $showingResultAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(resultMessage)
        }
    }

    private func confirmationTitle(for pending: PendingDiplomaticDirective) -> String {
        if let country = pending.country {
            return "\(pending.action.name): \(country.name)"
        }
        return pending.action.name
    }

    private func confirmationMessage(for pending: PendingDiplomaticDirective) -> String {
        let chance = actionService.calculateSuccessChance(pending.action, targetCountry: pending.country, game: game)
        var lines = ["Success chance \(chance)%."]
        if let costs = actionService.fourCosts(for: pending.action.id) {
            lines.append("Fiscal: \(costs.fiscal)")
            lines.append("Backlash: \(costs.backlash)")
        }
        return lines.joined(separator: "\n")
    }

    private func sign(_ pending: PendingDiplomaticDirective, viaCommittee: Bool) {
        let outcome = EmbassyDirectiveSigner.sign(
            pending.action,
            country: pending.country,
            treatyId: pending.treatyId,
            viaCommittee: viaCommittee,
            game: game,
            modelContext: modelContext
        )
        resultMessage = outcome.message
        resultTitle = outcome.title
        showingResultAlert = true
        pendingDirective = nil
    }
}

// MARK: - Directive Points Banner

/// The one price: every action here signs for 1 directive point from the
/// general pool, the same point the directive phase spends (R17).
struct DirectivePointsBanner: View {
    let game: Game
    @Environment(\.theme) var theme

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(game.isTodayLoop ? "HOURS" : "DIRECTIVE POINTS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1)
                    .foregroundColor(theme.inkGray)

                Text(game.isTodayLoop
                     ? "Each action signs now for 1 Hour of your day."
                     : "Each action signs for 1 DP from the general pool.")
                    .font(theme.tagFont)
                    .foregroundColor(theme.inkGray)
            }

            Spacer()

            Text(game.isTodayLoop ? TodayLoop.hoursText(game.signingPoints) : "\(game.directivePoints) DP")
                .font(theme.tagFont)
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(game.signingPoints > 0 ? theme.sovietRed : theme.inkLight)
                .cornerRadius(4)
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

// MARK: - Action Category Section

struct ActionCategorySection: View {
    let category: DiplomaticActionCategory
    let actions: [DiplomaticAction]
    let cooldowns: [String: Int]
    let game: Game
    let onActionTap: (DiplomaticAction) -> Void
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Category header
            Text(category.displayName.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            // Actions grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(actions, id: \.id) { action in
                    ActionButton(
                        action: action,
                        cooldownTurns: cooldowns[action.id],
                        game: game,
                        onTap: { onActionTap(action) }
                    )
                }
            }
        }
    }
}

// MARK: - Action Button

struct ActionButton: View {
    let action: DiplomaticAction
    let cooldownTurns: Int?
    let game: Game
    let onTap: () -> Void
    @Environment(\.theme) var theme

    private var isOnCooldown: Bool {
        cooldownTurns != nil && cooldownTurns! > 0
    }

    /// Availability with no target (item 17's nil-target mode): locked while
    /// no country can take the action, with the reason.
    private var lockReason: String? {
        guard let lock = DiplomaticActionService.shared.availability(of: action.id, target: nil, game: game) else {
            return nil
        }
        switch lock {
        case .cooldownActive(let remaining): return "\(remaining) turns"
        case .other(let reason): return reason
        default: return "Unavailable"
        }
    }

    /// The chance with no target: the shared terms, before any country's.
    private var baseChance: Int {
        DiplomaticActionService.shared.calculateSuccessChance(action, targetCountry: nil, game: game)
    }

    private var isLocked: Bool {
        isOnCooldown || lockReason != nil
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                // Icon and name
                HStack(spacing: 6) {
                    Image(systemName: action.iconName)
                        .font(.system(size: 14))
                        .foregroundColor(isLocked ? theme.inkLight : Color(hex: action.category.color))

                    Text(action.name)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(isLocked ? theme.inkLight : theme.inkBlack)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                // Status indicators
                HStack(spacing: 4) {
                    if isOnCooldown, let turns = cooldownTurns {
                        Text("\(turns) turns")
                            .font(.system(size: 9))
                            .foregroundColor(.orange)
                    } else if let reason = lockReason {
                        Text(reason)
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkLight)
                            .lineLimit(1)
                    } else {
                        Text("\(baseChance)%")
                            .font(.system(size: 9))
                            .foregroundColor(theme.inkGray)

                        Text(game.signingPriceText())
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(theme.inkGray)
                    }

                    if action.requiresCommitteeApproval {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 8))
                            .foregroundColor(theme.inkLight)
                    }

                    if action.riskLevel == .high || action.riskLevel == .extreme {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.orange)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isLocked ? theme.parchmentDark.opacity(0.5) : theme.parchmentDark)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isLocked ? theme.inkLight.opacity(0.3) : theme.borderTan, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
    }
}

// MARK: - Country Selection Sheet

struct CountrySelectionSheet: View {
    let action: DiplomaticAction
    let game: Game
    let onSelect: (ForeignCountry) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    private var sortedCountries: [ForeignCountry] {
        game.foreignCountries.sorted { $0.name < $1.name }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(action.description)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                }

                Section("Select Target Nation") {
                    ForEach(sortedCountries, id: \.id) { country in
                        let validation = DiplomaticActionService.shared.validateAction(action, targetCountry: country, for: game)
                        Button {
                            onSelect(country)
                        } label: {
                            HStack {
                                Circle()
                                    .fill(blocColor(for: country.politicalBloc))
                                    .frame(width: 10, height: 10)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(country.name)
                                        .font(theme.bodyFont)
                                        .foregroundColor(validation.canExecute ? theme.inkBlack : theme.inkLight)

                                    Text(validation.canExecute ? country.relationshipCategory : (validation.reason ?? "Unavailable"))
                                        .font(theme.tagFont)
                                        .foregroundColor(theme.inkGray)
                                }

                                Spacer()

                                if validation.canExecute {
                                    // Success chance preview: the chance that will be rolled.
                                    Text("\(validation.successChance)%")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(chanceColor(validation.successChance))
                                }
                            }
                        }
                        .disabled(!validation.canExecute)
                    }
                }
            }
            .navigationTitle(action.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { onCancel() }
                }
            }
        }
    }

    private func blocColor(for bloc: PoliticalBloc) -> Color {
        switch bloc {
        case .socialist: return .red
        case .capitalist: return .blue
        case .nonAligned: return .gray
        case .rival: return .orange
        }
    }

    private func chanceColor(_ chance: Int) -> Color {
        if chance >= 70 { return .green }
        if chance >= 50 { return .orange }
        return .red
    }
}

// MARK: - Treaty Selection Sheet

/// The picker for Withdraw from a Treaty: the countries that hold treaties,
/// then their treaties, so the directive carries one treaty id (item 7).
struct TreatySelectionSheet: View {
    let action: DiplomaticAction
    let game: Game
    let onSelect: (ForeignCountry, ActiveTreaty) -> Void
    let onCancel: () -> Void
    @Environment(\.theme) var theme

    private var countriesWithTreaties: [ForeignCountry] {
        game.foreignCountries
            .filter { !$0.treaties.isEmpty }
            .sorted { $0.name < $1.name }
    }

    private func sortedTreaties(of country: ForeignCountry) -> [ActiveTreaty] {
        country.treaties.sorted { ($0.signedTurn, $0.type.rawValue) < ($1.signedTurn, $1.type.rawValue) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(action.description)
                        .font(theme.tagFont)
                        .foregroundColor(theme.inkGray)
                }

                if countriesWithTreaties.isEmpty {
                    Section {
                        Text("No treaty is held.")
                            .font(theme.bodyFont)
                            .foregroundColor(theme.inkLight)
                    }
                } else {
                    ForEach(countriesWithTreaties, id: \.id) { country in
                        Section(country.name) {
                            let chance = DiplomaticActionService.shared.calculateSuccessChance(action, targetCountry: country, game: game)
                            ForEach(sortedTreaties(of: country), id: \.id) { treaty in
                                Button {
                                    onSelect(country, treaty)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(treaty.type.displayName)
                                                .font(theme.bodyFont)
                                                .foregroundColor(theme.inkBlack)

                                            Text(treaty.expirationTurn.map { "Signed T\(treaty.signedTurn) · Exp: T\($0)" } ?? "Signed T\(treaty.signedTurn)")
                                                .font(theme.tagFont)
                                                .foregroundColor(theme.inkGray)
                                        }

                                        Spacer()

                                        Text("\(chance)%")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(chanceColor(chance))
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(action.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { onCancel() }
                }
            }
        }
    }

    private func chanceColor(_ chance: Int) -> Color {
        if chance >= 70 { return .green }
        if chance >= 50 { return .orange }
        return .red
    }
}

// MARK: - Preview

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: Game.self, configurations: config)
    let game = Game(campaignId: "cold_war")

    EmbassyPortalView(game: game)
        .modelContainer(container)
        .environment(\.theme, RepublicTheme())
}
