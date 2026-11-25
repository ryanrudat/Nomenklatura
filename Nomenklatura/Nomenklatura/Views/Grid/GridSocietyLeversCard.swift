//
//  GridSocietyLeversCard.swift
//  Nomenklatura
//
//  The society levers on the Grid (design §2.9, §7.1.7): the welfare
//  level, a targeted benefit per segment, the survey and the assessment,
//  Portal responsiveness and the equal-hearing order. Each control drafts
//  an agency order through the confirmation sheet; the order is signed in
//  the directive phase, Grid points first. A control the owner refuses now
//  (`SocietyService.leverRefusal`, through GridOrderService) is drawn
//  locked and its sheet says why. Laws open the existing LawProposalSheet,
//  whose sponsor charge is the law path's; the Year 99 reassessment is
//  sponsored here for `gridLawSponsorAP` and voted at the next meeting.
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
        return max(0, last + BalanceConfig.societySurveyCooldown - readings.turn)
    }

    private func isDrafted(_ move: SocietyMove) -> Bool {
        orders.contains { $0.societyMove == move }
    }

    /// Whether the owner refuses the move now (never seeds the state).
    private func isLocked(_ move: SocietyMove) -> Bool {
        GridOrderService.shared.lockReason(for: move, game: game) != nil
    }

    var body: some View {
        GridCard(code: "LV", title: "Levers",
                 subtitle: game.isTodayLoop ? "Agency orders · signed now, 1 Hour each" : "Agency orders · signed in the directive phase",
                 accent: theme.accentGold) {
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
            if game.isTodayLoop {
                // The new loop signs with the day's Hours (`Game.signingPoints`).
                pointPips(count: game.signingPoints, cap: TodayLoop.hoursPerTurn, label: "HOURS LEFT TODAY", color: theme.accentGold)
            } else {
                pointPips(count: grid, cap: BalanceConfig.gridDirectivePointCap, label: "GRID POINTS", color: theme.accentGold)
                pointPips(count: game.directivePoints, cap: BalanceConfig.maxDirectivePoints, label: "GENERAL", color: theme.inkGray)
            }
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
                    levelButton(level: level, current: state.welfareLevel, drafted: isDrafted(.welfare(level)),
                                locked: isLocked(.welfare(level))) {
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
                    levelButton(level: level, current: state.portalResponsiveness, drafted: isDrafted(.portal(level)),
                                locked: isLocked(.portal(level))) {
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
                    .foregroundColor(isDrafted(.equalHearing(!on)) ? theme.inkOnGold : .white)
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
        let surveyLocked = isLocked(.survey)
        let own: String
        if cooldown > 0 {
            own = "SURVEY AVAILABLE IN \(cooldown)"
        } else {
            own = surveyLocked ? "SURVEY LOCKED" : "SURVEY AVAILABLE"
        }
        let survey = GridSocietyLevers.price(for: .survey)
        let assessment = GridSocietyLevers.price(for: .assessment)
        return leverRow(title: "Bought readings", own: own,
                        note: "The survey: \(game.signingPriceText(survey.dp)) + \(survey.treasury) treasury, one turn, narrow band. The assessment: \(game.signingPriceText(assessment.dp)) and the Director's reliance.") {
            HStack(spacing: 8) {
                actionButton("ANONYMOUS SURVEY", drafted: isDrafted(.survey), locked: surveyLocked) { open(.confirmOrder(.survey)) }
                actionButton("ASSESSMENT", drafted: isDrafted(.assessment), locked: isLocked(.assessment)) { open(.confirmOrder(.assessment)) }
            }
        }
    }

    // MARK: Laws

    private var lawsRow: some View {
        let reassessLocked = GridOrderService.shared.reassessmentLockReason(game: game) != nil
        let reassessed = SocietyService.shared.year99ReassessedTurn(game: game) != nil
            || (readings.hasState && !state.memoryFloorActive)
        return leverRow(title: "Laws", own: "VOTED AT THE NEXT MEETING",
                 note: "The two laws open the law sheet, where sponsoring a change costs \(BalanceConfig.gridLawSponsorAP) AP. Reassessing Year 99 costs \(BalanceConfig.gridLawSponsorAP) AP to sponsor, once.") {
            HStack(spacing: 8) {
                lawButton("ASSEMBLY", lawId: "assembly_rights")
                lawButton("RELIGIOUS PRACTICE", lawId: "religious_tolerance")
                Button {
                    open(.reassessYear99)
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("YEAR 99")
                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                            .foregroundColor(reassessLocked ? theme.inkLight : theme.inkBlack)
                        Text(reassessed ? "REASSESSED" : "REASSESS · \(BalanceConfig.gridLawSponsorAP) AP")
                            .font(.system(size: 6, weight: .medium, design: .monospaced))
                            .foregroundColor(theme.inkGray)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(theme.parchmentDark)
                    .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .disabled(reassessed)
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

    /// A level button; a locked level (a vote already pending) is drawn
    /// faint but still opens its sheet, which gives the reason.
    private func levelButton(level: Int, current: Int, drafted: Bool, locked: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("\(level)")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundColor(level == current ? theme.parchment : (locked ? theme.inkLight : theme.inkBlack))
                .frame(width: 30, height: 26)
                .background(level == current ? theme.inkBlack : (drafted ? theme.accentGold.opacity(0.25) : theme.parchmentDark))
                .overlay(Rectangle().stroke(drafted ? theme.accentGold : theme.borderTan, lineWidth: drafted ? 1 : 0.5))
        }
        .buttonStyle(.plain)
        .disabled(level == current)
    }

    /// A locked button is drawn faint but still opens its sheet, which
    /// gives the owner's reason and will not draft the order.
    private func actionButton(_ label: String, drafted: Bool, locked: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(drafted ? "\(label) · DRAFTED" : (locked ? "\(label) · LOCKED" : label))
                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                .tracking(0.5)
                .foregroundColor(locked && !drafted ? theme.inkGray : (drafted ? theme.inkOnGold : .white))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(drafted ? theme.accentGold : (locked ? theme.parchmentDark : theme.sovietRed))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The confirmation sheet (§7.1.7 "The lever contract")

/// Shows the order's four costs and price before it is drafted. The owner
/// has no `preview` yet, so the sheet says so and shows the costs only.
/// It will not draft an order the owner refuses now (the reason is shown)
/// or one drafted after the directive phase, which could never be signed.
struct GridOrderConfirmationSheet: View {
    @Bindable var game: Game
    let move: SocietyMove
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss
    @State private var drafted = false
    /// The owner's reason when a sign-now was refused (new loop).
    @State private var refused: String?

    private var price: (dp: Int, treasury: Int) { GridSocietyLevers.price(for: move) }

    private var alreadyDrafted: Bool {
        GridOrderService.shared.drafts(in: game).contains { $0.societyMove == move }
    }

    /// The draft in the same slot this order would replace, if any.
    private var replaced: GridOrder? {
        guard let order = GridOrderService.shared.makeOrder(move, game: game) else { return nil }
        return GridOrderService.shared.replacedDraft(by: order, game: game)
    }

    /// Why the order cannot be drafted now: the owner's refusal, else the
    /// phase. In the new loop, why it cannot be signed now: the owner's
    /// refusal, else the day's Hours.
    private var lockReason: String? {
        if game.isTodayLoop {
            return GridOrderService.shared.signNowLockReason(for: move, game: game)
        }
        return GridOrderService.shared.lockReason(for: move, game: game)
            ?? GridOrderService.shared.draftLockReason(game: game)
    }

    private var draftLabel: String {
        if game.isTodayLoop { return "SIGN · \(TodayLoop.hoursText(price.dp).uppercased())" }
        if alreadyDrafted { return "REDRAFT ORDER" }
        if let replaced, let previous = replaced.societyMove {
            return "REPLACES \(GridSocietyLevers.title(for: previous).uppercased())"
        }
        return "DRAFT ORDER"
    }

    var body: some View {
        let locked = lockReason ?? refused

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
                    priceCell(label: game.isTodayLoop ? "HOURS" : "DIRECTIVE POINTS", value: "\(price.dp)")
                    priceCell(label: "TREASURY", value: price.treasury > 0 ? "\(price.treasury)" : "—")
                    if game.isTodayLoop {
                        priceCell(label: "HOURS LEFT", value: "\(game.signingPoints)")
                    } else {
                        priceCell(label: "GRID · GENERAL", value: "\(GridOrderService.shared.gridPoints(in: game)) · \(game.directivePoints)")
                    }
                }

                if let locked {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9))
                        Text(locked)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundColor(theme.stampRed)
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

                Text(game.isTodayLoop
                     ? "The order is signed now and takes one of today's Hours. There is no undo after signing."
                     : "Drafted orders are signed in the directive phase, Grid points first, then general ones. Unsigned drafts lapse at turn end. There is no undo after signing.")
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
                        guard !drafted, lockReason == nil else { return }
                        if game.isTodayLoop {
                            // Signed on the spot; a refusal spends nothing
                            // and leaves the sheet open on the owner's reason.
                            guard GridOrderService.shared.sign(move, game: game) else {
                                refused = GridOrderService.shared.signNowLockReason(for: move, game: game)
                                    ?? "The office refused the order. Nothing was spent."
                                return
                            }
                            drafted = true
                        } else if GridOrderService.shared.draft(move, game: game) != nil {
                            drafted = true
                        }
                        dismiss()
                    } label: {
                        Text(locked == nil ? draftLabel : "LOCKED")
                            .font(.system(size: 9, weight: .heavy, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(locked == nil ? .white : theme.inkGray)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(locked == nil ? theme.sovietRed : theme.parchmentDark)
                    }
                    .buttonStyle(.plain)
                    .disabled(locked != nil)
                }
            }
            .padding(20)
        }
        .background(theme.parchment)
    }

    private func priceCell(label: String, value: String) -> some View {
        GridPriceCell(label: label, value: value)
    }
}

/// One price figure in a Grid confirmation sheet.
struct GridPriceCell: View {
    let label: String
    let value: String
    @Environment(\.theme) var theme

    var body: some View {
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

// MARK: - The Year 99 reassessment (§2.9, §7.1.7's law class)

/// Sponsor the reassessment: §2.9's four costs, the sponsor's AP, and the
/// owner's lock reason. Sponsoring files the item for the next Standing
/// Committee meeting; the AP is charged only when it is filed.
struct GridReassessmentSheet: View {
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let locked = GridOrderService.shared.reassessmentLockReason(game: game)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("LAW · SOCIETY · ONCE ONLY")
                        .font(.system(size: 8, weight: .heavy, design: .monospaced))
                        .tracking(2)
                        .foregroundColor(theme.sovietRed)
                    Text("REASSESS THE VERDICT ON YEAR 99")
                        .font(.system(size: 15, weight: .black, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(theme.inkBlack)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Rehabilitate the protesters of the Red Pass Spring and compensate their families. The Standing Committee votes on it at its next meeting; the men who cleared the square sit on it.")
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 12) {
                    GridPriceCell(label: "ACTION POINTS", value: "\(BalanceConfig.gridLawSponsorAP)")
                    GridPriceCell(label: "YOU HAVE", value: "\(game.actionPoints)")
                    GridPriceCell(label: "THEN", value: "VOTE")
                }

                if let locked {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9))
                        Text(locked)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundColor(theme.stampRed)
                }

                FourCostStrip(costs: GridSocietyLevers.reassessmentFourCosts,
                              levels: GridSocietyLevers.reassessmentCostLevels)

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
                        guard GridOrderService.shared.reassessmentLockReason(game: game) == nil else { return }
                        GridOrderService.shared.sponsorYear99Reassessment(game: game)
                        dismiss()
                    } label: {
                        Text(locked == nil ? "SPONSOR · \(BalanceConfig.gridLawSponsorAP) AP" : "LOCKED")
                            .font(.system(size: 9, weight: .heavy, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(locked == nil ? .white : theme.inkGray)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(locked == nil ? theme.sovietRed : theme.parchmentDark)
                    }
                    .buttonStyle(.plain)
                    .disabled(locked != nil)
                }
            }
            .padding(20)
        }
        .background(theme.parchment)
    }
}
