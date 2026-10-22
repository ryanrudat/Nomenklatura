//
//  DirectivePhaseView.swift
//  Nomenklatura
//
//  The Directive Phase - where the General Secretary issues orders to bureau heads.
//  Replaces passive desk-reading with active governance through bureau commands.
//
//  Every card comes from one builder, `BureauTask.directiveTasks(for:game:)`;
//  every target travels as one `DirectiveTarget`; every signature goes through
//  `TurnCoordinator.executeDirective`, the only place a directive point is
//  spent (design §10.1, rulings R17 and R21). Drafts written on the portals
//  appear in the DRAFTS block above the bureau list and are signed here.
//  Agency orders drafted on the Grid appear in the GRID ORDERS block above
//  them and are signed through GridOrderService (design §7.1.7).
//

import SwiftUI
import SwiftData

// MARK: - Directive Phase View

struct DirectivePhaseView: View {
    @Bindable var game: Game
    let onComplete: () -> Void

    @Environment(\.theme) var theme
    @Environment(\.modelContext) var modelContext

    @State private var expandedBureau: ExpandedCareerTrack?
    @State private var selectedTask: BureauTask?
    @State private var showTaskConfirmation = false
    @State private var lastResult: BureauOperationsService.TaskExecutionResult?
    @State private var showResult = false

    // One target flow: the card being signed, the picker it is waiting on,
    // the target it chose, and the Committee route decision (R21).
    @State private var pendingDirectiveTask: BureauTask?
    @State private var activePicker: TargetPicker?
    @State private var pendingTarget: DirectiveTarget?
    @State private var showRouteChoice = false
    @State private var signingDraft: DirectiveDraft?

    // Chairman's Decree state — mirrors SecurityPortalView's decree flow but for the
    // directive phase. When a player taps "EXECUTE BY DECREE" on a canBeDecree security
    // directive, we go directly to target selection (bypasses normal "AUTHORIZE"
    // confirmation overlay) and then prompt the same political-cost alert before
    // routing through TurnCoordinator.executeDirective(..., viaDecree: true).
    @State private var showDecreeConfirmAlert = false
    @State private var pendingDecreeTask: BureauTask?
    @State private var pendingDecreeTarget: DirectiveTarget?

    // The 6 bureaus available for directives
    private let bureaus: [ExpandedCareerTrack] = [
        .securityServices,
        .partyApparatus,
        .economicPlanning,
        .militaryPolitical,
        .foreignAffairs,
        .stateMinistry
    ]

    var body: some View {
        ZStack {
            // Background
            LinearGradient(
                colors: [
                    Color(hex: "1A1A1A"),
                    Color(hex: "2D2420"),
                    Color(hex: "1A1A1A")
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Subtle texture overlay
            theme.agedPaper.opacity(0.03)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                directiveHeader

                // Scrollable bureau grid
                ScrollView {
                    VStack(spacing: 12) {
                        // Directive points indicator
                        directivePointsBar

                        // Every bureau's cards, built once per render: the
                        // builder runs each service's validateAction, so the
                        // drafts block and the summaries read this snapshot.
                        let cardsByBureau = Dictionary(uniqueKeysWithValues: bureaus.map { bureau in
                            (bureau, BureauTask.directiveTasks(for: bureau, game: game))
                        })

                        // Agency orders drafted on the Grid, signed here with
                        // the Grid's points first (design §7.1.7).
                        GridOrdersBlock(game: game)

                        // Drafts written on the portals, waiting for a signature
                        let drafts = DirectiveDraftStore.drafts(in: game)
                        if !drafts.isEmpty {
                            draftsBlock(drafts, cards: cardsByBureau)
                        }

                        // Bureau cards grid
                        let crises = UrgencyAdvisor.detectCrises(game: game)

                        ForEach(bureaus, id: \.rawValue) { bureau in
                            let headInfo = bureauHead(for: bureau)
                            let availableTasks = cardsByBureau[bureau] ?? []
                            let summary = BureauOperationsService.shared.getOperationsSummary(for: bureau, game: game, tasks: availableTasks)
                            let bureauCrisis = UrgencyAdvisor.isUrgentDirective(
                                bureauTrack: bureau.rawValue, crises: crises
                            )

                            VStack(spacing: 0) {
                                BureauCommandCard(
                                    bureau: bureau,
                                    head: headInfo,
                                    activeOpsCount: summary.activeOperations,
                                    availableTaskCount: availableTasks.count,
                                    isExpanded: expandedBureau == bureau,
                                    urgentCrisis: bureauCrisis,
                                    onTap: {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            expandedBureau = expandedBureau == bureau ? nil : bureau
                                        }
                                    }
                                )

                                // Expanded task list
                                if expandedBureau == bureau {
                                    expandedTaskList(tasks: availableTasks, bureau: bureau)
                                        .transition(.opacity.combined(with: .move(edge: .top)))
                                }
                            }
                        }

                        // Skip / Complete button
                        completeButton
                            .padding(.top, 8)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 120)
                }
            }

            // Task confirmation overlay
            if showTaskConfirmation, let task = selectedTask {
                taskConfirmationOverlay(task: task)
            }

            // Result overlay
            if showResult, let result = lastResult {
                resultOverlay(result: result)
            }

            // Target selection overlay (one for every target kind)
            if let picker = activePicker, let task = pendingDirectiveTask {
                targetPickerOverlay(task: task, picker: picker)
            }

            // Committee route overlay (R21)
            if showRouteChoice, let task = pendingDirectiveTask {
                routeChoiceOverlay(task: task)
            }
        }
        // Chairman's Decree confirmation — fired after a decree-flow target is chosen.
        // Mirrors SecurityPortalView.SecurityActionCard's "Issue Chairman's Decree?" alert.
        .alert("Issue Chairman's Decree?", isPresented: $showDecreeConfirmAlert) {
            Button("CANCEL", role: .cancel) {
                clearPending()
            }
            Button("ISSUE DECREE", role: .destructive) {
                if let task = pendingDecreeTask {
                    finalizeDirective(task, target: pendingDecreeTarget, viaDecree: true)
                }
            }
        } message: {
            Text(decreeAlertMessage)
        }
    }

    // MARK: - Header

    private var directiveHeader: some View {
        VStack(spacing: 0) {
            // Top gold bar
            Rectangle()
                .fill(theme.accentGold)
                .frame(height: 3)

            HStack(spacing: 12) {
                Image(systemName: "star.fill")
                    .font(.system(size: 16))
                    .foregroundColor(theme.accentGold)

                VStack(alignment: .leading, spacing: 2) {
                    Text("BUREAU DIRECTIVES")
                        .font(.system(size: 14, weight: .black, design: .monospaced))
                        .tracking(3)
                        .foregroundColor(theme.accentGold)

                    Text("ISSUE ORDERS TO YOUR GOVERNMENT APPARATUS")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(theme.carbonCopy)
                }

                Spacer()

                // Turn indicator
                VStack(alignment: .trailing, spacing: 1) {
                    Text("TURN \(game.turnNumber)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.carbonCopy)

                    Text(RevolutionaryCalendar.formatTurnWithQuarter(game.turnNumber))
                        .font(.system(size: 8, weight: .regular, design: .monospaced))
                        .foregroundColor(theme.carbonCopy.opacity(0.7))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(hex: "1C1C1C"))

            // Bottom gold bar
            Rectangle()
                .fill(theme.accentGold.opacity(0.3))
                .frame(height: 1)
        }
    }

    // MARK: - Directive Points Bar

    private var directivePointsBar: some View {
        HStack(spacing: 12) {
            // Directive points display
            HStack(spacing: 6) {
                ForEach(0..<2, id: \.self) { index in
                    Image(systemName: index < game.directivePoints ? "seal.fill" : "seal")
                        .font(.system(size: 16))
                        .foregroundColor(index < game.directivePoints ? theme.accentGold : theme.carbonCopy.opacity(0.3))
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("DIRECTIVE AUTHORITY")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.accentGold)

                Text("\(game.directivePoints) ORDER\(game.directivePoints == 1 ? "" : "S") REMAINING")
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundColor(theme.carbonCopy)
            }

            Spacer()

            // Shared decree-charge counter — placed alongside the directive
            // points display so the player sees BOTH costs of a decree
            // (1 directive point + 1 charge) in the same row.
            DecreeChargesCounter(game: game)

            // Status
            if game.directivePoints == 0 {
                Text("ALL ORDERS ISSUED")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.approvedGreen)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(theme.approvedGreen.opacity(0.15))
                    .cornerRadius(3)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(hex: "2A2520"))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(theme.accentGold.opacity(0.3), lineWidth: 1)
        )
    }

    // MARK: - Drafts Block (R17)

    /// Portal drafts awaiting a signature. Sign runs the same flow as a card;
    /// Discard drops the draft. Unsigned drafts clear at turn end.
    private func draftsBlock(_ drafts: [DirectiveDraft], cards: [ExpandedCareerTrack: [BureauTask]]) -> some View {
        VStack(spacing: 0) {
            HStack {
                Rectangle()
                    .fill(theme.accentGold.opacity(0.3))
                    .frame(height: 1)

                Text("DRAFTS")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.accentGold)
                    .fixedSize()

                Rectangle()
                    .fill(theme.accentGold.opacity(0.3))
                    .frame(height: 1)
            }
            .padding(.vertical, 8)

            ForEach(drafts) { draft in
                draftRow(draft, card: cards[draft.bureau]?.first { $0.actionId == draft.actionId })
            }

            Text("UNSIGNED DRAFTS LAPSE AT TURN END")
                .font(.system(size: 7, weight: .medium, design: .monospaced))
                .tracking(0.5)
                .foregroundColor(theme.carbonCopy.opacity(0.7))
                .padding(.vertical, 6)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .background(theme.cardstock)
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(theme.accentGold.opacity(0.2), lineWidth: 1)
        )
    }

    /// One draft. `card` is the bureau's card for the drafted action, looked
    /// up in the render's snapshot (nil when the action is not in force).
    private func draftRow(_ draft: DirectiveDraft, card: BureauTask?) -> some View {
        let bureauColor = ColdWarTheme.shared.bureauPrimary(for: draft.bureau)
        let name = card?.name ?? draft.actionId.replacingOccurrences(of: "_", with: " ").capitalized
        let canSign = (card?.canInitiate ?? false) && game.directivePoints > 0

        return HStack(spacing: 10) {
            Image(systemName: card?.iconName ?? "doc.text")
                .font(.system(size: 12))
                .foregroundColor(bureauColor)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(name.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.inkBlack)

                HStack(spacing: 6) {
                    Text(draft.bureau.displayName.uppercased())
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .foregroundColor(bureauColor)
                    if let target = draft.target {
                        Text(target.displayLabel(in: game).uppercased())
                            .font(.system(size: 7, weight: .medium, design: .monospaced))
                            .foregroundColor(theme.carbonCopy)
                            .lineLimit(1)
                    }
                    if draft.viaCommittee {
                        Text("TO THE COMMITTEE")
                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                            .foregroundColor(theme.accentGold)
                    }
                }

                if let card = card, !card.canInitiate, let reason = card.unavailableReason {
                    Text(reason)
                        .font(.system(size: 7, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.sovietRed)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button {
                DirectiveDraftStore.remove(draft, game: game)
            } label: {
                Text("DISCARD")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(theme.carbonCopy)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(theme.agedPaper)
                    .cornerRadius(3)
            }
            .buttonStyle(.plain)

            Button {
                guard let card = card, canSign else { return }
                signingDraft = draft
                pendingDirectiveTask = card
                // A draft with no target (the Ledger's, or a portal's
                // untargeted one) goes through the picker like a card, so it
                // never signs blind; the picker's row carries the draft's
                // Committee preference on to the route step.
                if draft.target == nil, targetPicker(for: card, viaDecree: false) != nil {
                    beginSigning(card, viaDecree: false)
                    return
                }
                proceedToRoute(card, target: draft.target, viaDecree: false, preferCommittee: draft.viaCommittee)
            } label: {
                Text("SIGN")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundColor(canSign ? .white : theme.carbonCopy)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(canSign ? theme.sovietRed : theme.agedPaper)
                    .cornerRadius(3)
            }
            .buttonStyle(.plain)
            .disabled(!canSign)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
        .background(bureauColor.opacity(0.04))
        .cornerRadius(4)
    }

    // MARK: - Expanded Task List

    private func expandedTaskList(tasks: [BureauTask], bureau: ExpandedCareerTrack) -> some View {
        let bureauColor = ColdWarTheme.shared.bureauPrimary(for: bureau)

        return VStack(spacing: 0) {
            // Section header
            HStack {
                Rectangle()
                    .fill(bureauColor.opacity(0.3))
                    .frame(height: 1)

                Text("AVAILABLE DIRECTIVES")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(bureauColor)
                    .fixedSize()

                Rectangle()
                    .fill(bureauColor.opacity(0.3))
                    .frame(height: 1)
            }
            .padding(.vertical, 8)

            if tasks.isEmpty {
                Text(bureau == .economicPlanning
                     ? "Economic Planning acts through the Plan portal's attention levers"
                     : "No directives available at this time")
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundColor(theme.carbonCopy)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 12)
            } else {
                ForEach(tasks, id: \.id) { task in
                    taskRow(task: task, bureauColor: bureauColor)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .background(theme.cardstock)
        .cornerRadius(0)
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(bureauColor.opacity(0.15), lineWidth: 1)
        )
    }

    // MARK: - Task Row

    private func taskRow(task: BureauTask, bureauColor: Color) -> some View {
        VStack(spacing: 4) {
            Button {
                if task.canInitiate && game.directivePoints > 0 {
                    selectedTask = task
                    showTaskConfirmation = true
                }
            } label: {
                HStack(spacing: 10) {
                    // Task icon
                    Image(systemName: task.iconName)
                        .font(.system(size: 12))
                        .foregroundColor(task.canInitiate ? bureauColor : theme.carbonCopy.opacity(0.4))
                        .frame(width: 24)

                    // Task info
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.name.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(0.5)
                            .foregroundColor(task.canInitiate ? theme.inkBlack : theme.carbonCopy)

                        Text(task.briefDescription)
                            .font(.system(size: 8, weight: .regular, design: .monospaced))
                            .foregroundColor(theme.carbonCopy)
                            .lineLimit(2)
                    }

                    Spacer()

                    // Cooldown, when the apparatus is still busy with the last one
                    if task.cooldownRemaining > 0 {
                        Text("COOLDOWN \(task.cooldownRemaining)")
                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                            .foregroundColor(theme.bronzeGold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(theme.bronzeGold.opacity(0.12))
                            .cornerRadius(2)
                    }

                    // Risk level indicator
                    riskBadge(task.riskLevel)

                    // Availability
                    if !task.canInitiate {
                        if task.cooldownRemaining == 0, let reason = task.unavailableReason {
                            Text(reason)
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundColor(theme.sovietRed)
                                .lineLimit(1)
                        }
                    } else if game.directivePoints <= 0 {
                        Text("NO POINTS")
                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                            .foregroundColor(theme.sovietRed)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10))
                            .foregroundColor(bureauColor)
                    }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 8)
                .background(
                    task.canInitiate && game.directivePoints > 0
                        ? bureauColor.opacity(0.04)
                        : Color.clear
                )
                .cornerRadius(4)
            }
            .buttonStyle(.plain)
            .disabled(!task.canInitiate || game.directivePoints <= 0)

            // Chairman's Decree affordance — parallel to the normal AUTHORIZE flow.
            // Surfaces only on security directives whose underlying action is flagged
            // canBeDecree. Mirrors SecurityPortalView's EXECUTE BY DECREE button so the
            // player can bypass committee approval from the directive phase too.
            if decreeEligibleSecurityAction(for: task) != nil {
                decreeButton(task: task)
            }
        }
    }

    // MARK: - Decree Button (Directive Phase)

    /// Returns the SecurityAction backing this task IF the action is flagged canBeDecree.
    /// Used to gate the visibility of the EXECUTE BY DECREE button.
    private func decreeEligibleSecurityAction(for task: BureauTask) -> SecurityAction? {
        guard task.actionCategory == "security" else { return nil }
        guard let action = SecurityAction.allActions.first(where: { $0.id == task.actionId }) else {
            return nil
        }
        return action.canBeDecree ? action : nil
    }

    /// Whether the player can currently issue a decree: must have at least one charge
    /// remaining and a directive point to spend, and the underlying task must be initiable.
    private func decreeAvailable(for task: BureauTask) -> Bool {
        game.decreeChargesRemaining > 0 && game.directivePoints > 0 && task.canInitiate
    }

    /// The red EXECUTE BY DECREE pill mirrors SecurityPortalView.SecurityActionCard's
    /// secondary button: same color, same n/3 charges badge, same heavy tracking.
    /// Tapping opens target selection in decree mode (maxTargetPosition bypassed; a
    /// faction action opens the faction picker), then prompts the political-cost
    /// alert before routing through TurnCoordinator.executeDirective(..., viaDecree: true).
    private func decreeButton(task: BureauTask) -> some View {
        let isAvailable = decreeAvailable(for: task)
        return Button {
            guard isAvailable else { return }
            // Mark this as a decree flow BEFORE opening target selection.
            pendingDecreeTask = task
            beginSigning(task, viaDecree: true)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "seal.fill")
                    .font(.system(size: 11, weight: .bold))
                Text("EXECUTE BY DECREE")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .tracking(1.2)
                Spacer()
                Text("\(game.decreeChargesRemaining)/\(game.chairmanshipTier.decreeMax)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .opacity(0.85)
            }
            .foregroundColor(isAvailable ? .white : theme.carbonCopy)
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .background(isAvailable ? theme.sovietRed : theme.cardstock.opacity(0.4))
            .cornerRadius(4)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isAvailable ? theme.inkBlack.opacity(0.6) : theme.carbonCopy.opacity(0.2), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .padding(.horizontal, 8)
        .accessibilityHint(isAvailable
            ? "Bypass Standing Committee approval at a steep political cost. \(game.decreeChargesRemaining) of \(game.chairmanshipTier.decreeMax) charges remaining."
            : (game.decreeChargesRemaining == 0
                ? "No decree charges remaining. Charges regenerate slowly."
                : "Insufficient directive points."))
    }

    // MARK: - Risk Badge

    private func riskBadge(_ level: BureauRiskLevel) -> some View {
        Text(level.displayName.uppercased())
            .font(.system(size: 7, weight: .bold, design: .monospaced))
            .foregroundColor(Color(hex: level.colorHex))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color(hex: level.colorHex).opacity(0.12))
            .cornerRadius(2)
    }

    // MARK: - Complete Button

    private var completeButton: some View {
        Button {
            onComplete()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: game.directivePoints < 2 ? "checkmark.seal.fill" : "arrow.right")
                    .font(.system(size: 12))

                Text(game.directivePoints < 2 ? "PROCEED TO PERSONAL ACTIONS" : "SKIP DIRECTIVES")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1)
            }
            .foregroundColor(game.directivePoints < 2 ? theme.agedPaper : theme.carbonCopy)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(game.directivePoints < 2 ? theme.sovietRed : Color(hex: "2A2520"))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(
                        game.directivePoints < 2 ? theme.sovietRed : theme.carbonCopy.opacity(0.3),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Task Confirmation Overlay

    private func taskConfirmationOverlay(task: BureauTask) -> some View {
        let needsVote = BureauTask.requiresCommitteeApproval(
            actionId: task.actionId, category: task.actionCategory, target: nil, game: game
        )

        return ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) {
                        showTaskConfirmation = false
                        selectedTask = nil
                    }
                }

            VStack(spacing: 0) {
                // Gold header
                Rectangle()
                    .fill(theme.accentGold)
                    .frame(height: 3)

                VStack(spacing: 16) {
                    // Icon and title
                    VStack(spacing: 8) {
                        Image(systemName: task.iconName)
                            .font(.system(size: 30))
                            .foregroundColor(theme.accentGold)

                        Text("ISSUE DIRECTIVE")
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .tracking(2)
                            .foregroundColor(theme.accentGold)

                        Text(task.name.uppercased())
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(theme.inkBlack)
                    }

                    // Divider
                    Rectangle()
                        .fill(theme.carbonCopy.opacity(0.2))
                        .frame(height: 1)
                        .padding(.horizontal, 20)

                    // Description
                    Text(task.fullDescription)
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundColor(theme.inkGray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)

                    // Details grid
                    VStack(spacing: 6) {
                        detailRow(label: "PRICE", value: "\(BalanceConfig.directivePointCost) DIRECTIVE POINT", color: theme.accentGold)
                        if task.networkCost > 0 {
                            detailRow(label: "NETWORK COST", value: "-\(task.networkCost)", color: theme.sovietRed)
                        }
                        if let duration = task.estimatedDuration {
                            detailRow(label: "DURATION", value: "\(duration) TURNS", color: theme.bronzeGold)
                        }
                        if task.cooldownTurns > 0 {
                            detailRow(label: "COOLDOWN", value: "\(task.cooldownTurns) TURNS", color: theme.bronzeGold)
                        }
                        detailRow(label: "RISK", value: task.riskLevel.displayName.uppercased(), color: Color(hex: task.riskLevel.colorHex))
                        if needsVote {
                            detailRow(label: "COMMITTEE", value: "VOTE REQUIRED", color: theme.sovietRed)
                        }
                    }
                    .padding(.horizontal, 20)

                    // Effects preview
                    if !task.potentialEffects.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(task.potentialEffects, id: \.self) { effect in
                                Text(effect)
                                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                                    .foregroundColor(theme.carbonCopy)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(theme.cardstock)
                                    .cornerRadius(2)
                            }
                        }
                    }

                    // Action buttons
                    HStack(spacing: 12) {
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) {
                                showTaskConfirmation = false
                                selectedTask = nil
                            }
                        } label: {
                            Text("CANCEL")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .tracking(1)
                                .foregroundColor(theme.carbonCopy)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(theme.cardstock)
                                .cornerRadius(4)
                        }
                        .buttonStyle(.plain)

                        Button {
                            withAnimation(.easeOut(duration: 0.2)) {
                                showTaskConfirmation = false
                            }
                            beginSigning(task, viaDecree: false)
                        } label: {
                            Text("AUTHORIZE")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .tracking(1)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(theme.sovietRed)
                                .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
                .background(theme.parchment)

                // Gold footer
                Rectangle()
                    .fill(theme.accentGold)
                    .frame(height: 3)
            }
            .frame(maxWidth: 320)
            .shadow(color: .black.opacity(0.3), radius: 15, y: 8)
        }
    }

    // MARK: - Result Overlay

    private func resultOverlay(result: BureauOperationsService.TaskExecutionResult) -> some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) {
                        showResult = false
                        lastResult = nil
                    }
                }

            VStack(spacing: 16) {
                // Result icon
                Image(systemName: result.succeeded ? "checkmark.seal.fill" : "xmark.seal.fill")
                    .font(.system(size: 40))
                    .foregroundColor(result.succeeded ? theme.approvedGreen : theme.sovietRed)

                Text(result.succeeded ? "DIRECTIVE ISSUED" : (result.tookEffect ? "DIRECTIVE FAILED" : "DIRECTIVE REFUSED"))
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .tracking(2)
                    .foregroundColor(result.succeeded ? theme.approvedGreen : theme.sovietRed)

                Text(result.description)
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundColor(theme.inkGray)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)

                if result.networkCostApplied > 0 {
                    Text("NETWORK: -\(result.networkCostApplied)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(theme.sovietRed)
                }

                if !result.tookEffect {
                    Text("NO DIRECTIVE POINT SPENT")
                        .font(.system(size: 8, weight: .medium, design: .monospaced))
                        .foregroundColor(theme.carbonCopy)
                }

                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        showResult = false
                        lastResult = nil
                    }
                } label: {
                    Text("ACKNOWLEDGED")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(.white)
                        .padding(.horizontal, 30)
                        .padding(.vertical, 10)
                        .background(theme.sovietRed)
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }
            .padding(24)
            .background(theme.parchment)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(
                        result.succeeded ? theme.approvedGreen.opacity(0.5) : theme.sovietRed.opacity(0.5),
                        lineWidth: 2
                    )
            )
            .shadow(color: .black.opacity(0.3), radius: 15, y: 8)
            .frame(maxWidth: 300)
        }
    }

    // MARK: - Detail Row Helper

    private func detailRow(label: String, value: String, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundColor(theme.carbonCopy)
            Spacer()
            Text(value)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(color)
        }
    }

    // MARK: - Data Helpers

    /// Get the bureau head character info for a given bureau
    private func bureauHead(for bureau: ExpandedCareerTrack) -> BureauHeadInfo {
        // Same lookup the bureau services use for competence modifiers
        if let head = bureauChief(for: bureau.rawValue, in: game) {
            return BureauHeadInfo(
                name: head.name,
                title: head.title ?? bureau.displayName,
                loyalty: head.disposition,
                characterId: head.id
            )
        }

        // Fallback placeholder
        return BureauHeadInfo.placeholder(for: bureau)
    }

    // MARK: - Signing Flow

    /// Step 1: a card was authorized (or decreed). Open its picker, or go
    /// straight to the route decision when it needs no target.
    private func beginSigning(_ task: BureauTask, viaDecree: Bool) {
        guard game.directivePoints > 0 else { return }
        pendingDirectiveTask = task
        pendingTarget = nil

        if let picker = targetPicker(for: task, viaDecree: viaDecree) {
            withAnimation(.easeInOut(duration: 0.2)) {
                activePicker = picker
            }
            return
        }
        proceedToRoute(task, target: nil, viaDecree: viaDecree)
    }

    /// Step 2: the target is known. A decree goes to its confirmation alert; a
    /// Committee-flagged action offers its two routes (R21); anything else signs.
    private func proceedToRoute(_ task: BureauTask, target: DirectiveTarget?, viaDecree: Bool, preferCommittee: Bool = false) {
        pendingTarget = target
        withAnimation(.easeOut(duration: 0.2)) {
            activePicker = nil
        }

        if viaDecree {
            pendingDecreeTask = task
            pendingDecreeTarget = target
            showDecreeConfirmAlert = true
            return
        }

        let needsVote = BureauTask.requiresCommitteeApproval(
            actionId: task.actionId, category: task.actionCategory, target: target, game: game
        )
        let offersRoute = BureauTask.offersCommitteeRoute(actionId: task.actionId, category: task.actionCategory)
        if needsVote && offersRoute && game.standingCommittee != nil {
            if preferCommittee {
                finalizeDirective(task, target: target, viaCommittee: true)
                return
            }
            withAnimation(.easeInOut(duration: 0.2)) {
                showRouteChoice = true
            }
            return
        }

        finalizeDirective(task, target: target)
    }

    /// Step 3: sign. `TurnCoordinator.executeDirective` spends the directive
    /// point (the only place it is spent), records the bureau's use and pays
    /// the affinity. A signed draft leaves the queue.
    private func finalizeDirective(
        _ task: BureauTask,
        target: DirectiveTarget?,
        viaCommittee: Bool = false,
        viaDecree: Bool = false
    ) {
        let result = TurnCoordinator.shared.executeDirective(
            task,
            game: game,
            modelContext: modelContext,
            target: target,
            viaCommittee: viaCommittee,
            viaDecree: viaDecree
        )

        if result.tookEffect, let draft = signingDraft {
            DirectiveDraftStore.remove(draft, game: game)
        }

        clearPending()
        lastResult = result
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            showResult = true
        }
    }

    private func clearPending() {
        withAnimation(.easeOut(duration: 0.2)) {
            activePicker = nil
            showRouteChoice = false
            pendingDirectiveTask = nil
            pendingTarget = nil
            pendingDecreeTask = nil
            pendingDecreeTarget = nil
            signingDraft = nil
            selectedTask = nil
        }
    }

    // MARK: - Target Pickers

    /// The kinds of target the directive phase can pick.
    enum TargetPicker {
        case character(title: String, track: String?, maxPosition: Int?)
        case detention
        case faction
        case segment
        case region
        case theater(allowNationwide: Bool)
        case post(group: PostGroup)
        case country(requireTreaty: Bool)
        case options(title: String, [DirectiveTarget])
    }

    /// One row of a picker.
    private struct TargetOption: Identifiable {
        let id: String
        let title: String
        let subtitle: String?
        let badge: String?
        let badgeColor: Color?
        let icon: String
        let target: DirectiveTarget?
    }

    /// Which picker a card needs, from its action's target type. An owner
    /// that lists options (`DirectiveTargetOptions`) takes precedence.
    private func targetPicker(for task: BureauTask, viaDecree: Bool) -> TargetPicker? {
        if let bureau = task.bureau,
           let provider = BureauActionRegistry.owner(for: bureau) as? DirectiveTargetOptions {
            let options = provider.targetOptions(for: task.actionId, game: game)
            if !options.isEmpty {
                return .options(title: "SELECT TARGET", options)
            }
        }

        switch task.actionCategory {
        case "security":
            guard let action = SecurityAction.allActions.first(where: { $0.id == task.actionId }) else { return nil }
            switch action.targetType {
            case .character:
                // Refer for Public Trial acts on a live detention (10.2).
                if action.id == "recommend_prosecution" { return .detention }
                return .character(
                    title: viaDecree ? "DECREE TARGET" : "SELECT TARGET",
                    track: nil,
                    maxPosition: viaDecree ? nil : action.maxTargetPosition
                )
            case .faction:
                return .faction
            case .sector:
                // The Inspection Team goes to a region (§5.10).
                return .region
            case .department, .country, .none:
                return nil
            }

        case "party":
            guard let action = PartyAction.allActions.first(where: { $0.id == task.actionId }) else { return nil }
            switch action.targetType {
            case .faction: return .faction
            case .segment: return .segment
            case .none: return nil
            }

        case "military":
            // nationwide_military_purge is targetType .none but supports an optional
            // theater scope (Tier B merge) — offer the theater picker, which shows a
            // skip-for-nationwide option for this action.
            if task.actionId == "nationwide_military_purge" { return .theater(allowNationwide: true) }
            guard let action = MilitaryAction.allActions.first(where: { $0.id == task.actionId }) else { return nil }
            switch action.targetType {
            case .officer:
                return .character(title: "SELECT TARGET OFFICER", track: ExpandedCareerTrack.militaryPolitical.rawValue, maxPosition: nil)
            case .cadre:
                // The clearance hold (10.5.3): any active cadre who holds no army command.
                return .character(title: "SELECT CADRE", track: nil, maxPosition: nil)
            case .theater:
                return .theater(allowNationwide: false)
            case .none:
                return nil
            }

        case "diplomatic":
            guard let action = DiplomaticAction.allActions.first(where: { $0.id == task.actionId }) else { return nil }
            switch action.targetType {
            case .country: return .country(requireTreaty: false)
            case .treaty: return .country(requireTreaty: true)
            case .bloc, .organization, .none: return nil
            }

        case "stateMinistry":
            // The bureau's three target kinds (§10.7.1: a region, a ministry
            // post with Publish or Quiet, a redress issue) come from the
            // service's own option list; the owner path above normally
            // answers first, this is the same list when it has not registered.
            guard let action = StateMinistryAction.action(task.actionId), action.targetKind != .none else { return nil }
            let options = StateMinistryActionService.shared.targetOptions(for: task.actionId, game: game)
            if options.isEmpty { return nil }
            return .options(title: "SELECT TARGET", options)

        default:
            return nil
        }
    }

    private func pickerTitle(_ picker: TargetPicker) -> (icon: String, title: String) {
        switch picker {
        case .character(let title, _, _): return ("person.fill", title)
        case .detention: return ("lock.fill", "SELECT DETAINEE")
        case .faction: return ("person.3.fill", "SELECT FACTION")
        case .segment: return ("person.2.wave.2.fill", "SELECT GROUP")
        case .region: return ("map.fill", "SELECT REGION")
        case .theater: return ("shield.lefthalf.filled", "SELECT THEATER COMMAND")
        case .post: return ("building.columns.fill", "SELECT POST")
        case .country(let requireTreaty): return ("globe", requireTreaty ? "SELECT TREATY PARTNER" : "SELECT TARGET NATION")
        case .options(let title, _): return ("list.bullet.rectangle", title)
        }
    }

    /// The rows a picker offers, in a deterministic order.
    private func targetOptions(for task: BureauTask, picker: TargetPicker) -> [TargetOption] {
        let order = NomenklaturaService.shared.castOrder(game)

        switch picker {
        case .character(_, let track, let maxPosition):
            let isSecurity = task.actionCategory == "security"
            let candidates = game.characters.filter { character in
                guard character.isAlive && character.isActive else { return false }
                if let track = track, character.positionTrack != track { return false }
                if let maxPosition = maxPosition, (character.positionIndex ?? 0) > maxPosition { return false }
                if isSecurity {
                    // The player's own assets are never targets (10.2).
                    return BureauOperationsService.isAutoPickable(character, game: game)
                }
                return true
            }
            .sorted {
                let lhs = $0.positionIndex ?? 0
                let rhs = $1.positionIndex ?? 0
                if lhs != rhs { return lhs > rhs }
                return (order[$0.id] ?? Int.max) < (order[$1.id] ?? Int.max)
            }
            return candidates.map { character in
                TargetOption(
                    id: character.id.uuidString,
                    title: character.name,
                    subtitle: character.title ?? "Position \(character.positionIndex ?? 0)",
                    badge: dispositionLabel(character.disposition),
                    badgeColor: dispositionColor(character.disposition),
                    icon: "person.fill",
                    target: .character(character.id)
                )
            }

        case .detention:
            // The trial-referral gate (10.2) has two routes: a live Special
            // Measures hold, or a prosecution at arrest with enough evidence.
            let detentions = SecurityActionService.shared.getActiveDetentions(for: game)
                .filter { $0.outcome == nil }
                .sorted {
                    if $0.initiatedTurn != $1.initiatedTurn { return $0.initiatedTurn < $1.initiatedTurn }
                    return $0.targetName < $1.targetName
                }
            let held = Set(detentions.map(\.targetCharacterId))
            var rows: [TargetOption] = detentions.map { detention in
                TargetOption(
                    id: detention.id.uuidString,
                    title: detention.targetName,
                    subtitle: "Held since turn \(detention.initiatedTurn), phase \(detention.phase.rawValue)",
                    badge: detention.confessionObtained ? "CONFESSED" : "EVIDENCE \(detention.evidenceAccumulated)",
                    badgeColor: detention.confessionObtained ? theme.approvedGreen : theme.bronzeGold,
                    icon: "lock.fill",
                    target: .detention(detention.id)
                )
            }
            let arrested = ProsecutionPipelineService.shared.allActive(in: game)
                .filter { $0.stage == .arrest && $0.evidenceLevel >= BalanceConfig.secTrialReferralEvidenceMin }
                .filter { !held.contains($0.targetCharacterId.uuidString) }
                .compactMap { prosecution -> (GameCharacter, ProsecutionState)? in
                    guard let character = game.characters.first(where: { $0.id == prosecution.targetCharacterId }),
                          character.isAlive else { return nil }
                    return (character, prosecution)
                }
                .sorted { (order[$0.0.id] ?? Int.max) < (order[$1.0.id] ?? Int.max) }
            rows += arrested.map { pair in
                let (character, prosecution) = pair
                return TargetOption(
                    id: character.id.uuidString,
                    title: character.name,
                    subtitle: "Under arrest since turn \(prosecution.startedTurn)",
                    badge: "EVIDENCE \(prosecution.evidenceLevel)",
                    badgeColor: theme.bronzeGold,
                    icon: "doc.text.magnifyingglass",
                    target: .character(character.id)
                )
            }
            return rows

        case .faction:
            return game.factions
                .filter { $0.factionId != game.playerFactionId }
                .sorted { $0.factionId < $1.factionId }
                .map { faction in
                    TargetOption(
                        id: faction.factionId,
                        title: faction.name,
                        subtitle: "Standing with you: \(faction.playerStanding)",
                        badge: faction.playerStanding < 30 ? "HOSTILE" : (faction.playerStanding < 60 ? "WARY" : "ALIGNED"),
                        badgeColor: faction.playerStanding < 30 ? theme.sovietRed : (faction.playerStanding < 60 ? theme.bronzeGold : theme.approvedGreen),
                        icon: "person.3.fill",
                        target: .faction(faction.factionId)
                    )
                }

        case .segment:
            return SegmentId.allCases.map { segment in
                TargetOption(
                    id: segment.rawValue,
                    title: segment.displayName,
                    subtitle: "\(segment.openingShare)% of the population",
                    badge: nil,
                    badgeColor: nil,
                    icon: "person.2.wave.2.fill",
                    target: .segment(segment)
                )
            }

        case .region:
            return game.regions
                .sorted { $0.regionId < $1.regionId }
                .map { region in
                    TargetOption(
                        id: region.regionId,
                        title: region.name,
                        subtitle: "\(region.population)M · \(region.type.displayName)",
                        badge: region.status.displayName.uppercased(),
                        badgeColor: region.status.severity >= 2 ? theme.sovietRed : (region.status.severity == 1 ? theme.bronzeGold : theme.approvedGreen),
                        icon: "map.fill",
                        target: .region(region.regionId)
                    )
                }

        case .theater(let allowNationwide):
            var rows: [TargetOption] = []
            if allowNationwide {
                // Nationwide skip — nationwide_military_purge may forgo theater
                // scoping and sweep the entire armed forces (no target).
                rows.append(TargetOption(
                    id: "nationwide",
                    title: "Entire Armed Forces",
                    subtitle: "Nationwide — no theater limit",
                    badge: nil,
                    badgeColor: nil,
                    icon: "flame.fill",
                    target: nil
                ))
            }
            // Theaters travel as `.region(theater.rawValue)` (10.5.1 fix 10).
            rows += TheaterCommand.allCases.map { theater in
                TargetOption(
                    id: theater.rawValue,
                    title: theater.displayName,
                    subtitle: theater.strategicFocus,
                    badge: nil,
                    badgeColor: nil,
                    icon: "shield.lefthalf.filled",
                    target: .region(theater.rawValue)
                )
            }
            return rows

        case .post(let group):
            return NomenklaturaCatalog.posts
                .filter { $0.group == group }
                .map { post in
                    let holder = NomenklaturaService.shared.holder(of: post.id, in: game)
                    return TargetOption(
                        id: post.id,
                        title: post.title,
                        subtitle: holder?.name ?? "Vacant",
                        badge: holder == nil ? "VACANT" : nil,
                        badgeColor: theme.carbonCopy,
                        icon: "building.columns.fill",
                        target: .post(post.id, publish: false)
                    )
                }

        case .country(let requireTreaty):
            let action = DiplomaticAction.allActions.first(where: { $0.id == task.actionId })
            return game.foreignCountries
                .filter { !requireTreaty || !$0.treaties.isEmpty }
                .sorted { $0.name < $1.name }
                .map { country in
                    var chance: Int? = nil
                    if let action = action {
                        chance = DiplomaticActionService.shared.calculateSuccessChance(action, targetCountry: country, game: game)
                    }
                    return TargetOption(
                        id: country.countryId,
                        title: country.name,
                        subtitle: country.relationshipCategory,
                        badge: chance.map { "\($0)%" },
                        badgeColor: chance.map { successChanceColor($0) },
                        icon: "globe",
                        target: .country(country.countryId)
                    )
                }

        case .options(_, let targets):
            return targets.map { target in
                TargetOption(
                    id: target.leverKey,
                    title: target.displayLabel(in: game),
                    subtitle: nil,
                    badge: nil,
                    badgeColor: nil,
                    icon: "list.bullet.rectangle",
                    target: target
                )
            }
        }
    }

    /// One overlay for every target kind.
    private func targetPickerOverlay(task: BureauTask, picker: TargetPicker) -> some View {
        let header = pickerTitle(picker)
        let rows = targetOptions(for: task, picker: picker)
        let isDecreeFlow = pendingDecreeTask?.id == task.id
        let viaDecree = isDecreeFlow

        return ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture { clearPending() }

            VStack(spacing: 0) {
                Rectangle().fill(isDecreeFlow ? theme.sovietRed : theme.accentGold).frame(height: 3)

                VStack(spacing: 12) {
                    VStack(spacing: 6) {
                        Image(systemName: header.icon)
                            .font(.system(size: 24))
                            .foregroundColor(isDecreeFlow ? theme.sovietRed : theme.accentGold)

                        Text(header.title)
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .tracking(2)
                            .foregroundColor(isDecreeFlow ? theme.sovietRed : theme.accentGold)

                        Text(task.name.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(0.5)
                            .foregroundColor(theme.inkGray)

                        if isDecreeFlow {
                            Text("COMMITTEE GATES BYPASSED")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.sovietRed)
                        } else if case .character(_, _, let maxPosition) = picker, let maxPos = maxPosition {
                            Text("TARGETS POSITION \(maxPos) AND BELOW")
                                .font(.system(size: 8, weight: .medium, design: .monospaced))
                                .foregroundColor(theme.carbonCopy)
                        }
                    }
                    .padding(.top, 4)

                    Rectangle()
                        .fill(theme.carbonCopy.opacity(0.2))
                        .frame(height: 1)
                        .padding(.horizontal, 12)

                    if rows.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "person.slash")
                                .font(.system(size: 24))
                                .foregroundColor(theme.carbonCopy)

                            Text("NO ELIGIBLE TARGETS")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(theme.sovietRed)

                            Text("Nothing meets the requirements for this directive.")
                                .font(.system(size: 8, weight: .regular, design: .monospaced))
                                .foregroundColor(theme.carbonCopy)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 12)
                    } else {
                        ScrollView {
                            VStack(spacing: 2) {
                                ForEach(rows) { row in
                                    Button {
                                        proceedToRoute(task, target: row.target, viaDecree: viaDecree,
                                                       preferCommittee: signingDraft?.viaCommittee ?? false)
                                    } label: {
                                        targetRowLabel(row)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                        .frame(maxHeight: 340)
                    }

                    cancelTargetButton()
                }
                .padding(.vertical, 16)
                .background(theme.parchment)

                Rectangle().fill(isDecreeFlow ? theme.sovietRed : theme.accentGold).frame(height: 3)
            }
            .frame(maxWidth: 320)
            .shadow(color: .black.opacity(0.3), radius: 15, y: 8)
        }
    }

    private func targetRowLabel(_ row: TargetOption) -> some View {
        HStack(spacing: 10) {
            Image(systemName: row.icon)
                .font(.system(size: 11))
                .foregroundColor(row.badgeColor ?? theme.accentGold)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(row.title.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundColor(theme.inkBlack)
                    .lineLimit(1)

                if let subtitle = row.subtitle {
                    Text(subtitle)
                        .font(.system(size: 8, weight: .regular, design: .monospaced))
                        .foregroundColor(theme.carbonCopy)
                        .lineLimit(1)
                }
            }

            Spacer()

            if let badge = row.badge {
                Text(badge)
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundColor(row.badgeColor ?? theme.carbonCopy)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background((row.badgeColor ?? theme.carbonCopy).opacity(0.12))
                    .cornerRadius(2)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 9))
                .foregroundColor(theme.carbonCopy.opacity(0.5))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.cardstock.opacity(0.3))
        .cornerRadius(4)
    }

    private func cancelTargetButton() -> some View {
        Button {
            clearPending()
        } label: {
            Text("CANCEL")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundColor(theme.carbonCopy)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(theme.cardstock)
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
    }

    // MARK: - Committee Route Overlay (R21)

    /// A Committee-flagged action offers two routes: put it to the Standing
    /// Committee (the directive point is spent now; the action runs if the
    /// vote carries, with no bypass cost) or act now at the bypass cost.
    private func routeChoiceOverlay(task: BureauTask) -> some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture { clearPending() }

            VStack(spacing: 0) {
                Rectangle().fill(theme.accentGold).frame(height: 3)

                VStack(spacing: 14) {
                    VStack(spacing: 6) {
                        Image(systemName: "building.columns.fill")
                            .font(.system(size: 24))
                            .foregroundColor(theme.accentGold)

                        Text("COMMITTEE APPROVAL")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .tracking(2)
                            .foregroundColor(theme.accentGold)

                        Text(task.name.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(0.5)
                            .foregroundColor(theme.inkGray)

                        if let target = pendingTarget {
                            Text(target.displayLabel(in: game).uppercased())
                                .font(.system(size: 8, weight: .medium, design: .monospaced))
                                .foregroundColor(theme.carbonCopy)
                        }
                    }
                    .padding(.top, 4)

                    Text("This order needs the Standing Committee's approval. Put it to the vote at the next meeting, or act now and let the Committee learn of it afterwards.")
                        .font(.system(size: 9, weight: .regular, design: .monospaced))
                        .foregroundColor(theme.inkGray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)

                    VStack(spacing: 8) {
                        Button {
                            finalizeDirective(task, target: pendingTarget, viaCommittee: true)
                        } label: {
                            VStack(spacing: 2) {
                                Text("PUT TO THE COMMITTEE")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .tracking(1)
                                Text("Spends the point now; executes if the vote carries")
                                    .font(.system(size: 7, weight: .regular, design: .monospaced))
                                    .opacity(0.8)
                            }
                            .foregroundColor(theme.inkOnGold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(theme.accentGold.opacity(0.85))
                            .cornerRadius(4)
                        }
                        .buttonStyle(.plain)

                        Button {
                            finalizeDirective(task, target: pendingTarget, viaCommittee: false)
                        } label: {
                            VStack(spacing: 2) {
                                Text("ACT NOW")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .tracking(1)
                                Text("Executes at once; the Committee resents being bypassed")
                                    .font(.system(size: 7, weight: .regular, design: .monospaced))
                                    .opacity(0.8)
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(theme.sovietRed)
                            .cornerRadius(4)
                        }
                        .buttonStyle(.plain)

                        cancelTargetButton()
                            .padding(.horizontal, -12)
                    }
                    .padding(.horizontal, 12)
                }
                .padding(.vertical, 16)
                .background(theme.parchment)

                Rectangle().fill(theme.accentGold).frame(height: 3)
            }
            .frame(maxWidth: 320)
            .shadow(color: .black.opacity(0.3), radius: 15, y: 8)
        }
    }

    // MARK: - Colors

    private func successChanceColor(_ chance: Int) -> Color {
        if chance >= 70 { return theme.approvedGreen }
        if chance >= 50 { return theme.bronzeGold }
        return theme.sovietRed
    }

    private func dispositionColor(_ disposition: Int) -> Color {
        if disposition >= 60 { return theme.approvedGreen }
        if disposition >= 20 { return theme.bronzeGold }
        return theme.sovietRed
    }

    private func dispositionLabel(_ disposition: Int) -> String {
        if disposition >= 70 { return "LOYAL" }
        if disposition >= 40 { return "NEUTRAL" }
        return "HOSTILE"
    }

    // MARK: - Decree Confirmation Alert

    /// The political-cost wording mirrors SecurityPortalView.SecurityActionCard.decreeAlertMessage
    /// verbatim so the player sees identical disclosure regardless of where they invoke decree.
    private var decreeAlertMessage: String {
        let actionName = pendingDecreeTask?.name ?? "Security action"
        let targetClause: String
        if let target = pendingDecreeTarget {
            targetClause = "Target: \(target.displayLabel(in: game))"
        } else {
            targetClause = "No specific target."
        }
        var message = """
        \(actionName) — bypassing Standing Committee approval.

        \(targetClause)

        POLITICAL COST:
        \u{2022} \u{2212}20 Elite Loyalty
        \u{2022} \u{2212}10 Stability
        \u{2022} +20 Rival Threat
        \u{2022} \u{2212}15 International Standing

        This will consume 1 of \(game.decreeChargesRemaining) decree charges. The apparatus will not forget.
        """
        // Last-charge nudge — see DecreeChargesCounter.swift for shared phrasing.
        // The decree pool is shared with SecurityPortal, Crisis, and Emergency
        // surfaces, so the player should know before they spend their final charge.
        if let warning = decreeLastChargeWarning(for: game) {
            message += "\n\n" + warning
        }
        return message
    }
}
