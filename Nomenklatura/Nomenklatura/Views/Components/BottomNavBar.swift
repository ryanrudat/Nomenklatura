//
//  BottomNavBar.swift
//  Nomenklatura
//
//  Bottom navigation bar component
//

import SwiftUI

/// Set by a tab's content while a full-screen overlay is up (a decision, an
/// event, a document, the paper): the bar hides so it never covers the
/// overlay's own buttons.
struct HidesBottomNavKey: PreferenceKey {
    static var defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

enum NavTab: String, CaseIterable {
    case desk
    case ledger
    case dossier
    case codex
    case economy

    var title: String {
        switch self {
        case .desk: return "Desk"
        case .ledger: return "Grid"
        case .dossier: return "Dossier"
        case .codex: return "Codex"
        case .economy: return "Plan"
        }
    }

    /// The tabs the new loop shows, in order: Today, People, Country, Codex
    /// (core-loop redesign §7; the Plan lives inside Country).
    static let todayTabs: [NavTab] = [.desk, .dossier, .ledger, .codex]

    /// The tab's label in the new loop.
    var todayTitle: String {
        switch self {
        case .desk: return "Today"
        case .dossier: return "People"
        case .ledger: return "Country"
        case .codex: return "Codex"
        case .economy: return "Plan"
        }
    }

    /// Maps each tab to a politically-charged SovietIcon kind.
    /// Falls back to SF Symbol via SovietIcon when the icon system can't render.
    var sovietIconKind: SovietIcon.Kind {
        switch self {
        case .desk: return .desk
        case .ledger: return .ledger
        case .dossier: return .dossier
        case .codex: return .codex
        case .economy: return .economy
        }
    }

    /// Convert to GameTab for notification service
    var gameTab: GameTab {
        switch self {
        case .desk: return .desk
        case .ledger: return .ledger
        case .dossier: return .dossier
        case .codex: return .codex
        case .economy: return .ladder
        }
    }
}

struct BottomNavBar: View {
    @Binding var selectedTab: NavTab
    var onMenuTap: (() -> Void)? = nil
    /// The new loop's four tabs and labels (TurnLoop.swift).
    var isTodayLoop: Bool = false
    var notificationService: NotificationService = NotificationService.shared
    @Environment(\.theme) var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(isTodayLoop ? NavTab.todayTabs : NavTab.allCases, id: \.self) { tab in
                NavBarItem(
                    tab: tab,
                    title: isTodayLoop ? tab.todayTitle : tab.title,
                    isSelected: selectedTab == tab,
                    hasNotification: notificationService.hasUnread(for: tab.gameTab)
                ) {
                    selectedTab = tab
                    // Mark notifications as read when tab is selected
                    notificationService.markAsRead(for: tab.gameTab)
                }
            }

            // Memorial button — "The Removed". Lists executed, imprisoned,
            // exiled, deceased, and disappeared characters. Replaces the
            // former Game Menu hamburger (those actions now live inside
            // SettingsView, opened from the Desk gear icon).
            if let onMenuTap = onMenuTap {
                Button(action: onMenuTap) {
                    VStack(spacing: 4) {
                        Rectangle()
                            .fill(Color.clear)
                            .frame(width: 30, height: 2)

                        Image(systemName: "person.crop.rectangle.stack.fill")
                            .font(.system(size: 20))

                        Text("REMOVED")
                            .font(theme.tagFont)
                            .tracking(1)
                    }
                    .foregroundColor(Color(hex: "666666"))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .background(theme.schemeCard)
        // The new loop's bar is flat, full width and opaque down to the
        // screen's bottom edge, so nothing shows around or below it. It
        // stands about 63 points above the home indicator; every tab's
        // scroll view ends with 100 points or more of clear space.
        .clipShape(RoundedRectangle(cornerRadius: isTodayLoop ? 0 : 15))
        .overlay(alignment: .top) {
            if isTodayLoop {
                Rectangle().fill(theme.schemeBorder).frame(height: 1)
            }
        }
        .padding(.horizontal, isTodayLoop ? 0 : 20)
        .padding(.bottom, isTodayLoop ? 0 : 25)
        .background {
            if isTodayLoop {
                theme.schemeCard.ignoresSafeArea(edges: .bottom)
            }
        }
    }
}

struct NavBarItem: View {
    let tab: NavTab
    var title: String? = nil
    let isSelected: Bool
    var hasNotification: Bool = false
    let action: () -> Void
    @Environment(\.theme) var theme

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                // Zimograd red accent bar above selected item
                Rectangle()
                    .fill(isSelected ? theme.sovietRed : Color.clear)
                    .frame(width: 30, height: 2)

                // Icon with notification badge
                ZStack(alignment: .topTrailing) {
                    SovietIcon(kind: tab.sovietIconKind, size: 20)

                    // Notification dot
                    if hasNotification && !isSelected {
                        NotificationDot(isVisible: true, color: theme.stampRed)
                            .offset(x: 4, y: -4)
                    }
                }

                Text((title ?? tab.title).uppercased())
                    .font(theme.tagFont)
                    .tracking(1)
            }
            .foregroundColor(isSelected ? theme.accentGold : theme.inkLight)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()

        VStack {
            Spacer()
            BottomNavBar(selectedTab: .constant(.desk))
        }
    }
    .environment(\.theme, RepublicTheme())
}
