//
//  LawProposalSheet.swift
//  Nomenklatura
//
//  Sheet for proposing changes to a law
//

import SwiftUI
import SwiftData

struct LawProposalSheet: View {
    let law: Law
    @Bindable var game: Game
    @Environment(\.theme) var theme
    @Environment(\.dismiss) var dismiss
    @State private var selectedState: LawState?
    @State private var showingConfirmation = false

    private var availableStates: [LawState] {
        // Reform-axis laws move one rung at a time; ordinary laws offer any
        // non-current state. Restoring .defaultState is proposable once a
        // law has been changed (needed for reform reversals).
        LawState.allCases.filter { state in
            guard state != law.lawCurrentState else { return false }
            if ReformLaws.isReformLaw(law) {
                return ReformLaws.isLegalTransition(law: law, to: state)
            }
            return state != .defaultState || law.lawCurrentState != .defaultState
        }
    }

    /// Structural precondition blocking this step (army acquiescence, elite
    /// pact), if any — shown to the player and enforced in canSubmit.
    private var structuralBlockReason: String? {
        guard let state = selectedState else { return nil }
        return ReformLaws.blockReason(law: law, to: state, game: game)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.parchment.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        // Current law info
                        CurrentLawInfo(law: law)

                        // State selection
                        VStack(alignment: .leading, spacing: 12) {
                            Text("PROPOSED CHANGE")
                                .font(.system(size: 12, weight: .bold))
                                .tracking(1)
                                .foregroundColor(theme.inkGray)

                            ForEach(availableStates, id: \.self) { state in
                                StateOptionRow(
                                    state: state,
                                    law: law,
                                    game: game,
                                    isSelected: selectedState == state
                                ) {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        selectedState = state
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 15)

                        // Requirements info
                        if let state = selectedState {
                            RequirementsCard(law: law, toState: state, game: game)
                                .padding(.horizontal, 15)

                            // The sitting that hears it, the count, and what passing it does.
                            LawDeskPreview(law: law, newState: state, game: game)
                                .padding(.horizontal, 15)
                        }

                        // Why it cannot be filed now (already before the Committee). No
                        // Hours left is said by the cost line below; the structural
                        // reason above.
                        if let reason = filingBlockReason, reason != structuralBlockReason,
                           hasSponsorAP || LawDeskService.pendingItem(for: law, game: game) != nil {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11))
                                Text(reason)
                                    .font(.system(size: 11, design: .serif))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .foregroundColor(theme.stampRed)
                            .padding(.horizontal, 15)
                        }

                        // Structural precondition (reform-axis laws only)
                        if let reason = structuralBlockReason {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11))
                                Text(reason)
                                    .font(.system(size: 11, design: .serif))
                            }
                            .foregroundColor(theme.stampRed)
                            .padding(.horizontal, 15)
                        }

                        // §7.1.7 "Laws are not free": sponsoring costs action points.
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: hasSponsorAP ? "bolt.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                            Text(hasSponsorAP
                                 ? "Filing this change costs \(LawDeskService.costText(LawDeskService.filingCost, game: game)), spent when it is filed."
                                 : "Filing a change costs \(LawDeskService.costText(LawDeskService.filingCost, game: game)); none is left \(game.isTodayLoop ? "today" : "this turn").")
                                .font(.system(size: 11, design: .serif))
                        }
                        .foregroundColor(hasSponsorAP ? theme.inkGray : theme.stampRed)
                        .padding(.horizontal, 15)

                        // Warning about consequences
                        ConsequenceWarning(law: law)
                            .padding(.horizontal, 15)

                        Spacer(minLength: 100)
                    }
                    .padding(.top, 15)
                }
            }
            .navigationTitle("Propose Law Change")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Submit") {
                        showingConfirmation = true
                    }
                    .disabled(selectedState == nil || !canSubmit)
                }
            }
            .alert("Submit Proposal", isPresented: $showingConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Submit", role: .destructive) {
                    submitProposal()
                }
            } message: {
                Text("It goes on the Standing Committee's agenda, to be heard \(LawDeskService.sittingText(game: game) ?? "at its next sitting"), and costs \(LawDeskService.costText(LawDeskService.filingCost, game: game)) now.")
            }
        }
    }

    /// §7.1.7: sponsoring a law costs `gridLawSponsorAP` (inherited agenda
    /// items carry no sponsor cost; the Year 99 reassessment is charged by
    /// `GridOrderService.sponsorYear99Reassessment`).
    private var hasSponsorAP: Bool {
        game.actionPoints >= LawDeskService.filingCost
    }

    /// The law desk's reason this change cannot be filed now, if any.
    private var filingBlockReason: String? {
        guard let state = selectedState else {
            return LawDeskService.pendingItem(for: law, game: game) != nil
                ? LawDeskService.boardLine(law: law, game: game) : nil
        }
        return LawDeskService.filingBlockReason(law: law, newState: state, game: game)
    }

    private var canSubmit: Bool {
        guard let state = selectedState else { return false }
        guard hasSponsorAP, filingBlockReason == nil else { return false }
        let requirements = LawChangeRequirement.requirements(for: law, toState: state, game: game)
        guard game.powerConsolidationScore >= requirements.powerRequired else { return false }

        // Faction support is a hard requirement, not just advisory —
        // every listed faction must be at or above its minimum standing.
        if let factionSupport = requirements.factionSupportRequired {
            for (factionId, requiredStanding) in factionSupport {
                let currentStanding = game.factions.first { $0.factionId == factionId }?.playerStanding ?? 0
                if currentStanding < requiredStanding { return false }
            }
        }
        // Reform-axis structural preconditions (mirrors proposeLawChange's guard)
        if structuralBlockReason != nil { return false }
        return true
    }

    private func submitProposal() {
        guard let state = selectedState else { return }
        // On the Committee's agenda for its next sitting; the Hour is spent
        // only when it is filed (§7.1.7). The law changes if the vote passes.
        LawDeskService.file(law: law, newState: state, game: game)
        dismiss()
    }
}

// MARK: - Current Law Info

struct CurrentLawInfo: View {
    let law: Law
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(law.name)
                        .font(theme.headerFont)
                        .foregroundColor(theme.inkBlack)

                    HStack(spacing: 8) {
                        HStack(spacing: 4) {
                            Image(systemName: law.lawCategory.iconName)
                                .font(.system(size: 12))
                            Text(law.lawCategory.displayName)
                                .font(theme.tagFont)
                        }
                        .foregroundColor(theme.inkGray)

                        Text("•")
                            .foregroundColor(theme.inkLight)

                        Text("Currently: \(law.lawCurrentState.displayName)")
                            .font(theme.tagFont)
                            .foregroundColor(theme.sovietRed)
                    }
                }

                Spacer()
            }

            Text(law.lawDescription)
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)
        }
        .padding(15)
        .background(theme.parchmentDark)
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
        .padding(.horizontal, 15)
    }
}

// MARK: - State Option Row

struct StateOptionRow: View {
    let state: LawState
    let law: Law
    @Bindable var game: Game
    let isSelected: Bool
    let onSelect: () -> Void
    @Environment(\.theme) var theme

    private var requirements: LawChangeRequirement {
        LawChangeRequirement.requirements(for: law, toState: state, game: game)
    }

    private var canAfford: Bool {
        game.powerConsolidationScore >= requirements.powerRequired
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                // Selection indicator
                ZStack {
                    Circle()
                        .stroke(isSelected ? theme.sovietRed : theme.inkLight, lineWidth: 2)
                        .frame(width: 22, height: 22)

                    if isSelected {
                        Circle()
                            .fill(theme.sovietRed)
                            .frame(width: 14, height: 14)
                    }
                }

                // State info
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.displayName.uppercased())
                        .font(.system(size: 12, weight: .bold))
                        .tracking(0.5)
                        .foregroundColor(canAfford ? theme.inkBlack : theme.inkLight)

                    Text(stateDescription)
                        .font(theme.bodyFontSmall)
                        .foregroundColor(theme.inkGray)
                        .lineLimit(2)
                }

                Spacer()

                // Power cost
                VStack(alignment: .trailing, spacing: 2) {
                    Text("POWER")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(0.5)
                        .foregroundColor(theme.inkLight)

                    Text("\(requirements.powerRequired)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(canAfford ? .statHigh : .statLow)
                }
            }
            .padding(12)
            .background(isSelected ? theme.sovietRed.opacity(0.1) : theme.parchment)
            .overlay(
                Rectangle()
                    .stroke(isSelected ? theme.sovietRed : theme.borderTan, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!canAfford)
        .opacity(canAfford ? 1.0 : 0.6)
    }

    private var stateDescription: String {
        switch state {
        case .defaultState:
            return "Restore to original state"
        case .modifiedWeak:
            return "Minor adjustments to the law's provisions"
        case .modifiedStrong:
            return "Significant changes to key provisions"
        case .abolished:
            return "Remove this law entirely"
        case .strengthened:
            return "Increase enforcement and penalties"
        }
    }
}

// MARK: - Requirements Card

struct RequirementsCard: View {
    let law: Law
    let toState: LawState
    @Bindable var game: Game
    @Environment(\.theme) var theme

    private var requirements: LawChangeRequirement {
        LawChangeRequirement.requirements(for: law, toState: toState, game: game)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("REQUIREMENTS")
                .font(.system(size: 12, weight: .bold))
                .tracking(1)
                .foregroundColor(theme.inkGray)

            // Power requirement
            HStack {
                Image(systemName: "bolt.fill")
                    .foregroundColor(theme.accentGold)
                Text("Power Consolidation")
                    .font(theme.bodyFontSmall)
                    .foregroundColor(theme.inkGray)

                Spacer()

                Text("\(game.powerConsolidationScore) / \(requirements.powerRequired)")
                    .font(theme.labelFont)
                    .fontWeight(.bold)
                    .foregroundColor(game.powerConsolidationScore >= requirements.powerRequired ? .statHigh : .statLow)
            }

            // Faction support if needed
            if let factionSupport = requirements.factionSupportRequired {
                Divider()

                Text("FACTION SUPPORT REQUIRED")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.5)
                    .foregroundColor(theme.inkLight)

                ForEach(Array(factionSupport.keys), id: \.self) { factionId in
                    if let requiredStanding = factionSupport[factionId] {
                        let currentStanding = getFactionStanding(factionId)
                        let isMet = currentStanding >= requiredStanding

                        HStack {
                            Image(systemName: isMet ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundColor(isMet ? .statHigh : .statLow)

                            Text(factionDisplayName(factionId))
                                .font(theme.bodyFontSmall)
                                .foregroundColor(isMet ? theme.inkGray : .statLow)

                            Spacer()

                            Text("\(currentStanding) / \(requiredStanding)")
                                .font(theme.labelFont)
                                .fontWeight(.bold)
                                .foregroundColor(isMet ? .statHigh : .statLow)
                        }
                    }
                }
            }

        }
        .padding(15)
        .background(theme.parchmentDark)
        .overlay(
            Rectangle()
                .stroke(theme.borderTan, lineWidth: 1)
        )
    }

    private func factionDisplayName(_ factionId: String) -> String {
        switch factionId {
        case "youth_league": return "Youth League"
        case "princelings": return "the Red Families"
        case "reformists": return "Reformists"
        case "old_guard": return "Proletariat Union"
        case "regional": return "Provincial Administration"
        default: return factionId.capitalized
        }
    }

    private func getFactionStanding(_ factionId: String) -> Int {
        game.factions.first { $0.factionId == factionId }?.playerStanding ?? 0
    }
}

// MARK: - Consequence Warning

struct ConsequenceWarning: View {
    let law: Law
    @Environment(\.theme) var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.statLow)
                Text("POTENTIAL CONSEQUENCES")
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1)
                    .foregroundColor(.statLow)
            }

            Text("Changing laws can trigger delayed consequences including faction backlash, popular unrest, and coalition formation against you. The more significant the change, the greater the risk.")
                .font(theme.bodyFontSmall)
                .foregroundColor(theme.inkGray)

            if law.lawId == "term_limits" {
                HStack(spacing: 6) {
                    Image(systemName: "crown.fill")
                        .foregroundColor(theme.accentGold)
                    Text("Abolishing term limits is an irreversible step toward absolute power.")
                        .font(theme.bodyFontSmall)
                        .italic()
                        .foregroundColor(theme.accentGold)
                }
                .padding(.top, 4)
            }
        }
        .padding(15)
        .background(Color.statLow.opacity(0.1))
        .overlay(
            Rectangle()
                .stroke(Color.statLow.opacity(0.3), lineWidth: 1)
        )
    }
}
