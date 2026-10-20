//
//  CampaignSelectView.swift
//  Nomenklatura
//
//  Campaign selection screen
//

import SwiftUI
import SwiftData

struct CampaignSelectView: View {
    let onCampaignSelected: (String) -> Void
    @Environment(\.theme) var theme
    @Environment(\.modelContext) private var modelContext
    @Query private var games: [Game]
    @State private var confirmArchiveDelete = false

    // Available campaigns
    private let campaigns: [(id: String, name: String, era: String, description: String, startRole: String, available: Bool)] = [
        (
            id: RepublicContent.campaignId,
            name: "The Grid",
            era: "Year 104 of the Revolution",
            description: "General Secretary Brennane built the Grid and broke the Red Pass Spring, then had a stroke. Brennane is alive, watching from the Central Advisory Council, and owed favors by half the Central Committee. A plenum has chosen you — a compromise candidate — to lead the People's Socialist Republic. Keep power, run the machine, and decide what it is for.",
            startRole: "General Secretary",
            available: true
        )
    ]

    /// Saves from an earlier content edition. They are not migrated.
    private var archivedGames: [Game] {
        games.filter { !RepublicContent.isCurrent($0) }
    }

    var body: some View {
        ZStack {
            // Dark background
            theme.schemeDark.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                VStack(spacing: 12) {
                    Text("WELCOME, COMRADE")
                        .font(theme.headerFontLarge)
                        .tracking(3)
                        .foregroundColor(theme.schemeText)

                    Text("The Party Awaits")
                        .font(theme.bodyFont)
                        .italic()
                        .foregroundColor(Color(hex: "888888"))
                }
                .padding(.top, 60)
                .padding(.bottom, 30)

                // Campaign cards
                ScrollView {
                    VStack(spacing: 15) {
                        if !archivedGames.isEmpty {
                            archivedDossierNotice
                        }
                        ForEach(campaigns, id: \.id) { campaign in
                            CampaignCardView(
                                name: campaign.name,
                                era: campaign.era,
                                description: campaign.description,
                                startRole: campaign.startRole,
                                isAvailable: campaign.available
                            ) {
                                if campaign.available {
                                    onCampaignSelected(campaign.id)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 40)
                }
            }
        }
        .alert("Delete the archived dossier?", isPresented: $confirmArchiveDelete) {
            Button("Delete", role: .destructive) { deleteArchivedGames() }
            Button("Keep", role: .cancel) {}
        } message: {
            Text("\(archivedGames.count) saved game\(archivedGames.count == 1 ? "" : "s") from an earlier edition will be removed. This cannot be undone.")
        }
    }

    /// An archived dossier from an earlier edition cannot be opened; it can
    /// only be deleted, after asking.
    private var archivedDossierNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ARCHIVED DOSSIER")
                .font(theme.tagFont)
                .tracking(2)
                .foregroundColor(theme.accentGold)
            Text("An archived dossier from an earlier edition cannot be opened. \(archivedGames.count) saved game\(archivedGames.count == 1 ? "" : "s") from before Year 104 remain\(archivedGames.count == 1 ? "s" : "") on this device.")
                .font(theme.bodyFontSmall)
                .foregroundColor(Color(hex: "888888"))
                .lineSpacing(4)
            Button(role: .destructive) {
                confirmArchiveDelete = true
            } label: {
                Text("DELETE ARCHIVED DOSSIER")
                    .font(theme.tagFont)
                    .tracking(1)
                    .foregroundColor(theme.schemeText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .overlay(Rectangle().stroke(Color(hex: "666666"), lineWidth: 1))
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color(hex: "1A1A1A"))
        .overlay(Rectangle().stroke(Color(hex: "444444"), lineWidth: 1))
    }

    private func deleteArchivedGames() {
        for game in archivedGames {
            modelContext.delete(game)
        }
        try? modelContext.save()
    }
}

// MARK: - Campaign Card

struct CampaignCardView: View {
    let name: String
    let era: String
    let description: String
    let startRole: String
    let isAvailable: Bool
    let onSelect: () -> Void
    @Environment(\.theme) var theme

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                // Era badge (only show if not empty)
                if !era.isEmpty {
                    Text(era.uppercased())
                        .font(theme.tagFont)
                        .tracking(2)
                        .foregroundColor(isAvailable ? theme.accentGold : Color(hex: "666666"))
                }

                // Title
                Text(name)
                    .font(theme.headerFont)
                    .foregroundColor(isAvailable ? theme.schemeText : Color(hex: "666666"))

                // Description
                Text(description)
                    .font(theme.bodyFontSmall)
                    .foregroundColor(isAvailable ? Color(hex: "888888") : Color(hex: "555555"))
                    .lineSpacing(4)

                // Starting role
                HStack {
                    Text("Start as:")
                        .font(theme.tagFont)
                        .foregroundColor(Color(hex: "666666"))
                    Text(startRole)
                        .font(theme.tagFont)
                        .italic()
                        .foregroundColor(Color(hex: "666666"))
                }
                .padding(.top, 4)

                // Coming soon badge for unavailable
                if !isAvailable {
                    Text("COMING SOON")
                        .font(theme.tagFont)
                        .tracking(1)
                        .foregroundColor(Color(hex: "555555"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(
                            Rectangle()
                                .stroke(Color(hex: "444444"), lineWidth: 1)
                        )
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(
                LinearGradient(
                    colors: [Color(hex: "2A2A2A"), Color(hex: "1A1A1A")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                Rectangle()
                    .stroke(isAvailable ? theme.schemeBorder : Color(hex: "333333"), lineWidth: 1)
            )
            .opacity(isAvailable ? 1.0 : 0.7)
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
    }
}

#Preview {
    CampaignSelectView { campaignId in
        print("Selected: \(campaignId)")
    }
    .environment(\.theme, RepublicTheme())
}
