//
//  GridSection.swift
//  Nomenklatura
//
//  The Grid's five sections and the bar that picks one (design §7.1.1).
//  GridSectionBar is a horizontal ScrollView of text-style buttons, not
//  PortalSectionBar; GridSection still conforms to PortalSection so the
//  portal helpers can name it. The selection is remembered in
//  @AppStorage("grid.section"); the default is Society.
//

import SwiftUI

enum GridSection: String, PortalSection {
    case society
    case surveillance
    case information
    case credit
    case firms

    var title: String {
        switch self {
        case .society: return "Society"
        case .surveillance: return "Surveillance"
        case .information: return "Information"
        case .credit: return "Credit"
        case .firms: return "Firms"
        }
    }

    var icon: String {
        switch self {
        case .society: return "person.3"
        case .surveillance: return "eye"
        case .information: return "newspaper"
        case .credit: return "checklist"
        case .firms: return "building.2"
        }
    }

    var requiredLevel: Int { 0 }

    /// The phase that fills the section; Society is P1's.
    var placeholderNote: String? {
        switch self {
        case .society: return nil
        case .surveillance: return "The umbrella: ten layers, coverage by zone, the funnel, the guardians and the Stability Maintenance bill."
        case .information: return "Credibility and the line, the censor's list, the Sentiment Engine, campaigns and the Portal's settings."
        case .credit: return "The ladder, the lists, wrongful listings, registers, pilots and the cases."
        case .firms: return "The four champions, exports, the overseas layer and the components squeeze."
        }
    }

    /// The BUREAUS card's order, owning portal first (§7.1.1).
    var bureauOrder: [ExpandedCareerTrack] {
        switch self {
        case .society: return [.stateMinistry, .securityServices, .economicPlanning, .militaryPolitical, .partyApparatus]
        case .surveillance: return [.securityServices, .stateMinistry, .partyApparatus, .militaryPolitical, .economicPlanning]
        case .information, .credit: return [.partyApparatus, .securityServices, .stateMinistry, .economicPlanning, .militaryPolitical]
        case .firms: return [.economicPlanning, .stateMinistry, .partyApparatus, .securityServices, .militaryPolitical]
        }
    }
}

struct GridSectionBar: View {
    @Binding var selected: GridSection
    @Environment(\.theme) var theme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(GridSection.allCases, id: \.rawValue) { section in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selected = section
                        }
                    } label: {
                        VStack(spacing: 5) {
                            Text(section.title.uppercased())
                                .font(.system(size: 10, weight: selected == section ? .heavy : .semibold, design: .monospaced))
                                .tracking(1.5)
                                .foregroundColor(selected == section ? theme.sovietRed : theme.inkGray)
                            Rectangle()
                                .fill(selected == section ? theme.sovietRed : Color.clear)
                                .frame(height: 2)
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
        }
        .background(theme.parchment)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.borderTan)
                .frame(height: 1)
        }
    }
}

// MARK: - Card frame shared by every Grid card

struct GridCard<Content: View>: View {
    let code: String
    let title: String
    var subtitle: String? = nil
    var accent: Color? = nil
    @ViewBuilder let content: () -> Content
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(code)
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundColor(accent ?? theme.sovietRed)
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .tracking(1.5)
                    .foregroundColor(theme.inkBlack)
                Spacer()
                if let subtitle {
                    Text(subtitle.uppercased())
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .tracking(0.5)
                        .foregroundColor(theme.inkLight)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background((accent ?? theme.sovietRed).opacity(0.07))

            content()
                .padding(12)
        }
        .background(theme.parchment)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(accent ?? theme.sovietRed)
                .frame(width: 3)
        }
    }
}

/// A row divider inside a card.
struct GridRule: View {
    @Environment(\.theme) var theme
    var body: some View {
        Rectangle()
            .fill(theme.borderTan.opacity(0.6))
            .frame(height: 0.5)
    }
}
