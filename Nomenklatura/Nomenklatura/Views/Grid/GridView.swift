//
//  GridView.swift
//  Nomenklatura
//
//  The Grid tab (design §7.1): what the regime can see of the country,
//  every number with its source, next to the lever that moves it. Replaces
//  LedgerView in ContentView's tab switch; NavTab.ledger keeps its case and
//  LedgerView.swift stays for its card types, which the NATIONAL LEDGER
//  card reuses with the same CollapsibleSection storage keys.
//
//  Shell (§7.1.1): ScreenHeader, the OverallStatusBanner with the
//  tipping-point estimate as one more critical input, the TeletypeStrip,
//  the header chips (SIGHT · CREDIBILITY · TIPPING POINT · CRISES · ORDERS)
//  and the GridSectionBar. P1 fills Society; the other sections show a
//  placeholder card and the BUREAUS card until their phase lands.
//
//  Three rules hold (§7): every number has a source, numbers sit next to
//  their levers, and the regime's information is the game: hidden values
//  never appear as plain numbers during play.
//

import SwiftUI
import SwiftData

// MARK: - Drill-downs (§7.1.6)

/// Every sheet the Grid presents. Local to the Grid; `ActiveSheet` in
/// ContentView stays untouched.
enum GridSheet: Identifiable {
    case stat(String)
    case segment(SegmentId)
    case region(String)
    case instrument(SocietyInstrument)
    case crises
    case confirmOrder(SocietyMove)
    case law(String)
    case reassessYear99

    var id: String {
        switch self {
        case .stat(let key): return "stat:\(key)"
        case .segment(let segment): return "segment:\(segment.rawValue)"
        case .region(let regionId): return "region:\(regionId)"
        case .instrument(let instrument): return "instrument:\(instrument.rawValue)"
        case .crises: return "crises"
        case .confirmOrder(let move): return "order:\(GridSocietyLevers.leverKey(for: move))"
        case .law(let lawId): return "law:\(lawId)"
        case .reassessYear99: return "law:reassess_year99"
        }
    }
}

// MARK: - The Grid

struct GridView: View {
    @Bindable var game: Game
    var onWorldTap: (() -> Void)? = nil
    var onCongressTap: (() -> Void)? = nil
    var onSecurityTap: (() -> Void)? = nil
    var onEconomicTap: (() -> Void)? = nil
    var onMilitaryTap: (() -> Void)? = nil
    var onPartyTap: (() -> Void)? = nil
    var onMinistryTap: (() -> Void)? = nil
    var onBureauTap: ((ExpandedCareerTrack) -> Void)? = nil

    @Environment(\.theme) var theme
    @AppStorage("grid.section") private var sectionRaw: String = GridSection.society.rawValue
    @State private var sheet: GridSheet?
    /// StatCategoryCard's binding; folded into `sheet` so one presenter rules.
    @State private var selectedStatKey: String?

    private var section: Binding<GridSection> {
        Binding(
            get: { GridSection(rawValue: sectionRaw) ?? .society },
            set: { sectionRaw = $0.rawValue }
        )
    }

    /// Last two turns' high-importance events as the wire ticker, sorted
    /// chronologically with a stable tiebreaker (LedgerView's rule).
    private var tickerItems: [String] {
        game.events
            .filter { $0.turnNumber >= game.turnNumber - 2 && $0.importance >= 6 }
            .sorted {
                ($0.turnNumber, $0.createdAt, $0.id.uuidString)
                    < ($1.turnNumber, $1.createdAt, $1.id.uuidString)
            }
            .suffix(6)
            .map { String($0.summary.prefix(90)).uppercased() }
    }

    /// LedgerView's overallHealth with one more input (§7.1.1): the
    /// tipping-point estimate at HIGH or SEVERE counts as a critical stat.
    private func overallHealth(tippingCritical: Bool) -> OverallHealth {
        let criticalStats = [game.stability, game.popularSupport, game.foodSupply]
        var criticalCount = criticalStats.filter { $0 < 30 }.count
        if tippingCritical { criticalCount += 1 }

        if criticalCount >= 2 { return .crisis }
        if criticalCount == 1 || criticalStats.contains(where: { $0 < 20 }) { return .danger }

        let avg = (game.stability + game.popularSupport + game.militaryLoyalty +
                   game.eliteLoyalty + game.treasury + game.industrialOutput +
                   game.foodSupply + game.internationalStanding) / 8
        if avg >= 65 { return .stable }
        if avg >= 45 { return .uncertain }
        return .danger
    }

    /// The portal a bureau's BUREAUS row opens, through the existing callbacks.
    private func openPortal(_ bureau: ExpandedCareerTrack) {
        if let onBureauTap {
            onBureauTap(bureau)
            return
        }
        switch bureau {
        case .securityServices: onSecurityTap?()
        case .economicPlanning: onEconomicTap?()
        case .militaryPolitical: onMilitaryTap?()
        case .partyApparatus: onPartyTap?()
        case .stateMinistry: onMinistryTap?()
        case .foreignAffairs, .shared, .regional: break
        }
    }

    private func hasPortal(_ bureau: ExpandedCareerTrack) -> Bool {
        if onBureauTap != nil { return true }
        switch bureau {
        case .securityServices: return onSecurityTap != nil
        case .economicPlanning: return onEconomicTap != nil
        case .militaryPolitical: return onMilitaryTap != nil
        case .partyApparatus: return onPartyTap != nil
        case .stateMinistry: return onMinistryTap != nil
        case .foreignAffairs, .shared, .regional: return false
        }
    }

    var body: some View {
        let ticker = tickerItems
        let readings = GridReadings(game: game)
        let orders = GridOrderService.shared.drafts(in: game)
        let crises = CrisisResponseService.shared.activeCrises(in: game)
        let health = overallHealth(tippingCritical: readings.tippingIsCritical)
        let current = section.wrappedValue

        ZStack {
            theme.parchment.ignoresSafeArea()

            VStack(spacing: 0) {
                ScreenHeader(
                    title: "The Grid",
                    subtitle: "State of the Nation",
                    showWorldButton: onWorldTap != nil,
                    onWorldTap: onWorldTap,
                    showCongressButton: onCongressTap != nil,
                    onCongressTap: onCongressTap
                )

                OverallStatusBanner(health: health)

                if !ticker.isEmpty {
                    TeletypeStrip(items: ticker)
                        .frame(height: 22)
                }

                GridHeaderChips(
                    sight: readings.sightWord,
                    tippingWord: readings.tippingWord,
                    tippingPercent: readings.tippingPointEstimate,
                    crises: crises.count,
                    orders: orders.count,
                    onStat: { key in sheet = .stat(key) },
                    // The Crisis Panel when a case is open (§7.1.1's NEW
                    // mount), else what the chip means.
                    onCrises: { sheet = crises.isEmpty ? .stat("gridCrises") : .crises }
                )

                GridSectionBar(selected: section)

                ScrollView {
                    LazyVStack(spacing: 16) {
                        switch current {
                        case .society:
                            GridSocietySection(
                                game: game,
                                readings: readings,
                                orders: orders,
                                selectedStatKey: $selectedStatKey,
                                open: { sheet = $0 }
                            )
                        case .surveillance, .information, .credit, .firms:
                            GridPlaceholderSection(game: game, section: current)
                        }

                        GridBureausCard(
                            game: game,
                            order: current.bureauOrder.filter(hasPortal),
                            onOpen: openPortal
                        )

                        Spacer(minLength: 100)
                    }
                    .padding(15)
                }
                .scrollIndicators(.hidden)
            }
        }
        .onChange(of: selectedStatKey) { _, key in
            guard let key else { return }
            sheet = .stat(key)
            selectedStatKey = nil
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .stat(let key):
                if let description = StatDescriptions.description(for: key) {
                    StatInfoSheet(stat: description)
                } else {
                    Text("Unknown stat")
                        .onAppear { sheet = nil }
                }
            case .segment(let segment):
                SegmentDetailSheet(game: game, segment: segment, onLever: { move in
                    sheet = .confirmOrder(move)
                })
            case .region(let regionId):
                RegionDetailSheet(game: game, regionId: regionId)
            case .instrument(let instrument):
                InstrumentDetailSheet(game: game, instrument: instrument, onRequest: { move in
                    sheet = .confirmOrder(move)
                })
            case .crises:
                CrisisResponsePanel(game: game)
            case .confirmOrder(let move):
                GridOrderConfirmationSheet(game: game, move: move)
                    .presentationDetents([.medium, .large])
            case .reassessYear99:
                GridReassessmentSheet(game: game)
                    .presentationDetents([.medium, .large])
            case .law(let lawId):
                if let law = game.law(withId: lawId) {
                    LawProposalSheet(law: law, game: game)
                } else {
                    GridDeferredNote(text: "This law is not on the books in this campaign.")
                        .presentationDetents([.height(160)])
                }
            }
        }
    }
}

// MARK: - Header chips (§7.1.1)

struct GridHeaderChips: View {
    let sight: String
    let tippingWord: String?
    let tippingPercent: Double?
    let crises: Int
    let orders: Int
    let onStat: (String) -> Void
    let onCrises: () -> Void
    @Environment(\.theme) var theme

    private func color(forSight word: String) -> Color {
        switch word {
        case "FIRM": return .statHigh
        case "FAIR": return Color(hex: "689F38")
        case "POOR": return .statMedium
        default: return .statLow
        }
    }

    private func color(forTipping word: String?) -> Color {
        switch word {
        case "LOW"?: return .statHigh
        case "ELEVATED"?: return .statMedium
        case "HIGH"?: return Color(hex: "F57C00")
        case "SEVERE"?: return .statLow
        default: return theme.inkGray
        }
    }

    /// "~13% LOW (EST.)" ("20%+" at the risk floor), or a dash before any
    /// estimate exists.
    private var tippingText: String {
        guard let tippingPercent, let tippingWord else { return "—" }
        return "\(GridBandWord.tippingPercentText(tippingPercent)) \(tippingWord) (EST.)"
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip(label: "SIGHT", value: sight, color: color(forSight: sight)) { onStat("gridSight") }
                chip(label: "CREDIBILITY", value: "—", color: theme.inkGray) { onStat("gridCredibility") }
                chip(label: "TIPPING POINT", value: tippingText,
                     color: color(forTipping: tippingWord)) { onStat("gridTippingPoint") }
                chip(label: "CRISES", value: "\(crises)", color: crises > 0 ? theme.sovietRed : theme.inkGray, action: onCrises)
                chip(label: "ORDERS", value: "\(orders)", color: orders > 0 ? theme.accentGold : theme.inkGray) { onStat("gridOrders") }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(theme.parchmentDark)
    }

    private func chip(label: String, value: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundColor(theme.inkGray)
                Text(value)
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(color)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(theme.parchment)
            .overlay(Rectangle().stroke(color.opacity(0.5), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Placeholder sections (§7.1.4, §7.1.5)

struct GridPlaceholderSection: View {
    let game: Game
    let section: GridSection
    @Environment(\.theme) var theme

    var body: some View {
        // The Bureau Operations Center sits at the top of Surveillance for the
        // security track (§7.1.1).
        if section == .surveillance, game.currentCommittedTrack == .securityServices {
            BureauOperationsCenter(game: game, bureau: .securityServices)
        }

        GridCard(code: section.title.prefix(1).uppercased() + "1", title: section.title, subtitle: "Later phase") {
            VStack(alignment: .leading, spacing: 8) {
                Text("COMING WITH A LATER PHASE")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .tracking(1.5)
                    .foregroundColor(theme.inkGray)
                if let note = section.placeholderNote {
                    Text(note)
                        .font(.system(size: 10, design: .serif))
                        .italic()
                        .foregroundColor(theme.inkLight)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - BUREAUS card (§7.1.1)

struct GridBureausCard: View {
    let game: Game
    let order: [ExpandedCareerTrack]
    let onOpen: (ExpandedCareerTrack) -> Void
    @Environment(\.theme) var theme

    var body: some View {
        if !order.isEmpty {
            GridCard(code: "", title: "Bureaus", subtitle: "The portals", accent: theme.accentGold) {
                VStack(spacing: 0) {
                    ForEach(Array(order.enumerated()), id: \.element.rawValue) { index, bureau in
                        let color = ColdWarTheme.shared.bureauPrimary(for: bureau)
                        let isPlayerBureau = game.playerExpandedTrack == bureau
                        Button {
                            onOpen(bureau)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: ColdWarTheme.shared.bureauIcon(for: bureau))
                                    .font(.system(size: 13))
                                    .foregroundColor(color)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(bureau.displayName.uppercased())
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .tracking(0.5)
                                        .foregroundColor(theme.inkBlack)
                                    Text(ColdWarTheme.shared.bureauCode(for: bureau))
                                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                                        .foregroundColor(color)
                                }
                                Spacer()
                                if index == 0 {
                                    Text("OWNS THIS SECTION")
                                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                                        .tracking(0.5)
                                        .foregroundColor(theme.inkLight)
                                }
                                if isPlayerBureau {
                                    Text("YOUR BUREAU")
                                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                                        .foregroundColor(theme.accentGold)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(theme.inkLight)
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        if index < order.count - 1 { GridRule() }
                    }
                }
            }
        }
    }
}

// MARK: - A deferred note in place of a sheet

struct GridDeferredNote: View {
    let text: String
    @Environment(\.theme) var theme

    var body: some View {
        VStack(spacing: 10) {
            Text("DEFERRED")
                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                .tracking(2)
                .foregroundColor(theme.stampRed)
            Text(text)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkBlack)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.parchment)
    }
}
