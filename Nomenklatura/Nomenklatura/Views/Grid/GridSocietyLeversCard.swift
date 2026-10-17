//
//  GridSocietyLeversCard.swift
//  Nomenklatura
//
//  The society levers on the Grid (design §2.9, §7.1.7): the welfare
//  level, a targeted benefit per segment, the survey and the assessment,
//  Portal responsiveness and the equal-hearing order. Each control drafts
//  an agency order through the confirmation sheet; the order is signed in
//  the directive phase, Grid points first. Laws open the existing
//  LawProposalSheet; the Year 99 reassessment is deferred with a note until
//  its Committee category lands.
//

import SwiftUI

struct GridSocietyLeversCard: View {
    @Bindable var game: Game
    let readings: GridReadings
    let orders: [GridOrder]
    let open: (GridSheet) -> Void

    @Environment(\.theme) var theme

    private var state: SocietyState { readings.state }

    private var activeBenefits: [SocietyBenefit] {
        state.benefits.filter { $0.untilTurn >= readings.turn }
    }

    private var surveyCooldownRemaining: Int {
        guard let last = state.surveyTurns.max() else { return 0 }
        return max(0, last + BalanceConfig.gridSurveyCooldownTurns - readings.turn)
    }

    private func isDrafted(_ move: SocietyMove) -> Bool {
        orders.contains { $0.societyMove == move }
    }

    var body: some View {
        GridCard(code: "LV", title: "Levers", subtitle: "Agency orders · signed in the directive phase", accent: theme.accentGold) {
            VStack(alignment: .leading, spacing: 12) {
                budgetLine
                GridRule()
                welfareRow
                GridRule()
                benefitRow
                GridRule()
                portalRow
                GridRule()
                equalHearingRow
                GridRule()
                readingsRow
                GridRule()
                lawsRow
            }
        }
    }

    // MARK: Budget

    private var budgetLine: some View {
        let grid = GridOrderService.shared.gridPoints(in: game)
        return HStack(spacing: 10) {
            pointPips(count: grid, cap: BalanceConfig.gridDirectivePointCap, label: "GRID POINTS", color: theme.accentGold)
            pointPips(count: game.directivePoints, cap: BalanceConfig.maxDirectivePoints, label: "GENERAL", color: theme.inkGray)
            Spacer()
            if !orders.isEmpty {
                Text("\(orders.count) DRAFTED")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .foregroundColor(theme.accentGold)
            }
        }
    }

    private func pointPips(count: Int, cap: Int, label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<max(cap, 1), id: \.self) { index in
                Image(systemName: index < count ? "seal.fill" : "seal")
                    .font(.system(size: 10))
                    .foregroundColor(index < count ? color : color.opacity(0.3))
            }
            Text(label)
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .tracking(0.5)
                .foregroundColor(theme.inkGray)
        }
    }

    // MARK: Welfare

    private var welfareRow: some View {
        leverRow(title: "Welfare level", own: "LEVEL \(state.welfareLevel) · \(GridSocietyLevers.welfareName(state.welfareLevel).uppercased())",
                 note: "Levels 0 and 4 also go to a Standing Committee vote.") {
            HStack(spacing: 6) {
                ForEach(Array(GridSocietyLevers.welfareLevels), id: \.self) { level in
                    levelButton(level: level, current: state.welfareLevel, drafted: isDrafted(.welfare(level))) {
                        open(.confirmOrder(.welfare(level)))
                    }
                }
            }
        }
    }

    // MARK: Targeted benefit

    private var benefitRow: some View {
        let active = activeBenefits
        let full = active.count >= 2
        return leverRow(
            title: "Targeted benefit",
            own: active.isEmpty ? "NONE RUNNING" : active.map { benefit in
                let name = SegmentId(rawValue: benefit.segment)?.displayName ?? benefit.segment
                return "\(name.uppercased()) TO T\(benefit.untilTurn)"
            }.joined(separator: " · "),
            note: full ? "At most two benefits at once." : "Six turns for one segment; recipients go on a watch list."
        ) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(SegmentId.allCases, id: \.rawValue) { segment in
                        let running = active.contains { $0.segment == segment.rawValue }
                        Button {
                            open(.confirmOrder(.benefit(segment)))
                        } label: {
                            Text(segment.displayName.uppercased())
                                .font(.system(size: 7, weight: .bold, design: .monospaced))
                                .tracking(0.3)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .foregroundColor(running ? theme.accentGold : (full ? theme.inkLight : theme.inkBlack))
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 6)
                                .background(isDrafted(.benefit(segment)) ? theme.accentGold.opacity(0.2) : theme.parchmentDark)
                                .overlay(Rectangle().stroke(running ? theme.accentGold : (isDrafted(.benefit(segment)) ? theme.accentGold : theme.borderTan), lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                        .disabled(full || running)
                    }
            }
        }
    }

    // MARK: Portal

    private var portalRow: some View {
        leverRow(title: "Portal responsiveness", own: "LEVEL \(state.portalResponsiveness) · \(GridSocietyLevers.portalName(state.portalResponsiveness).uppercased()) · ANSWERS \(GridSocietyLevers.portalAnswerRate(state.portalResponsiveness))",
                 note: "Answering teaches that pressure works: the more petitions are answered, the easier strikes and protests are to call.") {
            HStack(spacing: 6) {
                ForEach(Array(GridSocietyLevers.portalLevels), id: \.self) { level in
                    levelButton(level: level, current: state.portalResponsiveness, drafted: isDrafted(.portal(level))) {
                        open(.confirmOrder(.portal(level)))
                    }
                }
            }
        }
    }

    // MARK: Equal hearing

    private var equalHearingRow: some View {
        let on = state.equalHearing
        return leverRow(title: "Equal-hearing order", own: on ? "IN FORCE" : "NOT ISSUED",
                        note: "Petitions in the minority language and from the March handled like any other.") {
            Button {
                open(.confirmOrder(.equalHearing(!on)))
            } label: {
                Text(on ? "REVOKE" : "ISSUE")
                    .font(.system(size: 8, weight: .heavy, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(isDrafted(.equalHearing(!on)) ? theme.accentGold : theme.sovietRed)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Survey and assessment

    private var readingsRow: some View {
        let cooldown = surveyCooldownRemaining
        return leverRow(title: "Bought readings", own: cooldown > 0 ? "SURVEY AVAILABLE IN \(cooldown)" : "SURVEY AVAILABLE",
                        note: "The survey: 1 DP + 8 treasury, one turn, narrow band. The assessment: 1 DP and the Director's reliance.") {
            HStack(spacing: 8) {
                actionButton("ANONYMOUS SURVEY", drafted: isDrafted(.survey)) { open(.confirmOrder(.survey)) }
                actionButton("ASSESSMENT", drafted: isDrafted(.assessment)) { open(.confirmOrder(.assessment)) }
            }
        }
    }

    // MARK: Laws

    private var lawsRow: some View {
        leverRow(title: "Laws", own: "1 AP TO SPONSOR · VOTED AT THE NEXT MEETING",
                 note: "The Year 99 reassessment is deferred: it arrives with its Committee category.") {
            HStack(spacing: 8) {
                lawButton("ASSEMBLY", lawId: "assembly_rights")
                lawButton("RELIGIOUS PRACTICE", lawId: "religious_tolerance")
                Text("YEAR 99 · DEFERRED")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.inkLight)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 0.5))
            }
        }
    }

    private func lawButton(_ label: String, lawId: String) -> some View {
        let law = game.law(withId: lawId)
        return Button {
            open(.law(lawId))
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundColor(law == nil ? theme.inkLight : theme.inkBlack)
                if let law {
                    Text(law.lawCurrentState.displayName.uppercased())
                        .font(.system(size: 6, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.inkGray)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(theme.parchmentDark)
            .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .disabled(law == nil)
    }

    // MARK: Pieces

    private func leverRow<Control: View>(title: String, own: String, note: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.inkBlack)
                Spacer()
                Text(own)
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.inkGray)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                SourceChip(kind: .ownLists)
            }
            control()
            Text(note)
                .font(.system(size: 8, design: .serif))
                .italic()
                .foregroundColor(theme.inkLight)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func levelButton(level: Int, current: Int, drafted: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("\(level)")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundColor(level == current ? .white : theme.inkBlack)
                .frame(width: 30, height: 26)
                .background(level == current ? theme.inkBlack : (drafted ? theme.accentGold.opacity(0.25) : theme.parchmentDark))
                .overlay(Rectangle().stroke(drafted ? theme.accentGold : theme.borderTan, lineWidth: drafted ? 1 : 0.5))
        }
        .buttonStyle(.plain)
        .disabled(level == current)
    }

    private func actionButton(_ label: String, drafted: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(drafted ? "\(label) · DRAFTED" : label)
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .tracking(0.5)
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(drafted ? theme.accentGold : theme.sovietRed)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The confirmation sheet (§7.1.7 "The lever contract")

/// Shows the order's four costs and price before it is drafted. The owner
/// has no `preview` yet, so the sheet says so and shows the costs only.
struct GridOrderConfirmationSheet: View {
    @Bindable var game: Game
    let move: SocietyMove
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss
    @State private var drafted = false

    private var price: (dp: Int, treasury: Int) { GridSocietyLevers.price(for: move) }

    private var alreadyDrafted: Bool {
        GridOrderService.shared.drafts(in: game).contains { $0.societyMove == move }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("AGENCY ORDER · SOCIETY")
                        .font(.system(size: 8, weight: .heavy, design: .monospaced))
                        .tracking(2)
                        .foregroundColor(theme.sovietRed)
                    Text(GridSocietyLevers.title(for: move).uppercased())
                        .font(.system(size: 15, weight: .black, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(GridSocietyLevers.summary(for: move))
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 12) {
                    priceCell(label: "DIRECTIVE POINTS", value: "\(price.dp)")
                    priceCell(label: "TREASURY", value: price.treasury > 0 ? "\(price.treasury)" : "—")
                    priceCell(label: "GRID · GENERAL", value: "\(GridOrderService.shared.gridPoints(in: game)) · \(game.directivePoints)")
                }

                FourCostStrip(costs: GridSocietyLevers.fourCosts(for: move), levels: GridSocietyLevers.costLevels(for: move))

                HStack(spacing: 6) {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 9))
                    Text("PREVIEW NOT YET AVAILABLE · COSTS ONLY")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .tracking(0.5)
                }
                .foregroundColor(theme.inkLight)

                Text("Drafted orders are signed in the directive phase, Grid points first, then general ones. Unsigned drafts lapse at turn end. There is no undo after signing.")
                    .font(.system(size: 9, design: .serif))
                    .italic()
                    .foregroundColor(theme.inkLight)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        Text("CANCEL")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(theme.inkGray)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(theme.parchmentDark)
                    }
                    .buttonStyle(.plain)

                    Button {
                        guard !drafted else { return }
                        if GridOrderService.shared.draft(move, game: game) != nil {
                            drafted = true
                        }
                        dismiss()
                    } label: {
                        Text(alreadyDrafted ? "REDRAFT ORDER" : "DRAFT ORDER")
                            .font(.system(size: 9, weight: .heavy, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(theme.sovietRed)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(theme.parchment)
    }

    private func priceCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 6, weight: .bold, design: .monospaced))
                .tracking(0.5)
                .foregroundColor(theme.inkGray)
            Text(value)
                .font(.system(size: 14, weight: .black, design: .monospaced))
                .foregroundColor(theme.inkBlack)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(theme.parchmentDark)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 0.5))
    }
}
