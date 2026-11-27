//
//  LeaderSelectView.swift
//  Nomenklatura
//
//  The menu for a new term: who takes the chair, and for which faction.
//
//  Select an official portrait to see a candidate's faction, prior office,
//  patron, and opening tradeoffs.
//  "Another comrade" lets the player choose a faction and leaves the opening
//  officeholders in place.
//
//  Upright the portraits sit above the panel; sideways they sit to the left.
//  Nothing is chosen until the button at the bottom is pressed.
//

import SwiftUI

struct LeaderSelectView: View {
    enum Pick: Hashable {
        case candidate(String)
        case comrade
    }

    let candidates: [LeaderCandidate]
    let factions: [PlayerFactionConfig]
    let onConfirm: (LeaderChoice) -> Void
    let onBack: () -> Void

    @Environment(\.theme) private var theme
    @State private var pick: Pick?
    @State private var comradeFactionId: String?

    init(candidates: [LeaderCandidate], factions: [PlayerFactionConfig],
         onConfirm: @escaping (LeaderChoice) -> Void, onBack: @escaping () -> Void,
         initialPick: Pick? = nil, initialFactionId: String? = nil) {
        self.candidates = candidates
        self.factions = factions
        self.onConfirm = onConfirm
        self.onBack = onBack
        _pick = State(initialValue: initialPick)
        _comradeFactionId = State(initialValue: initialFactionId)
    }

    private let room = Color(red: 0.115, green: 0.085, blue: 0.065)
    private let paper = Color(red: 0.93, green: 0.89, blue: 0.80)

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width > geometry.size.height
            let gridWidth = geometry.size.width * (wide ? 0.53 : 1.0)
            let columnWidth = max(0, (gridWidth - 44) / 3)
            let imageHeight = min(columnWidth, max(58, geometry.size.height * (wide ? 0.25 : 0.14)))
            VStack(spacing: 0) {
                topBar
                if wide {
                    HStack(spacing: 0) {
                        ScrollView {
                            portraits(imageHeight: imageHeight)
                        }
                        .scrollIndicators(.hidden)
                        .frame(width: gridWidth)
                        ruleVertical
                        VStack(spacing: 0) {
                            panel
                            confirmButton
                        }
                    }
                } else {
                    portraits(imageHeight: imageHeight)
                    panel
                    confirmButton
                }
            }
        }
        .background(room.ignoresSafeArea())
        .buttonStyle(.plain)
    }

    // MARK: - What is chosen

    private var pickedCandidate: LeaderCandidate? {
        guard case .candidate(let id) = pick else { return nil }
        return candidates.first { $0.id == id }
    }

    /// The choice as it stands; nil until there is enough to begin with.
    static func choice(pick: Pick?, comradeFactionId: String?, candidates: [LeaderCandidate]) -> LeaderChoice? {
        switch pick {
        case .candidate(let id):
            guard let candidate = candidates.first(where: { $0.id == id }) else { return nil }
            return LeaderChoice(templateId: candidate.id, factionId: candidate.factionId)
        case .comrade:
            return comradeFactionId.map { LeaderChoice(templateId: nil, factionId: $0) }
        case nil:
            return nil
        }
    }

    private var choice: LeaderChoice? {
        Self.choice(pick: pick, comradeFactionId: comradeFactionId, candidates: candidates)
    }

    private func faction(_ id: String?) -> PlayerFactionConfig? {
        factions.first { $0.id == id }
    }

    private func choose(_ newPick: Pick) {
        withAnimation(.easeInOut(duration: 0.25)) { pick = newPick }
    }

    // MARK: - Header

    private var topBar: some View {
        HStack(spacing: 10) {
            Button(action: onBack) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Title")
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(paper)
                .padding(.vertical, 8)
                .padding(.trailing, 8)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("leader-back")
            Spacer(minLength: 0)
            Text("WHO TAKES THE CHAIR?")
                .font(.system(size: 13, weight: .black))
                .tracking(2)
                .foregroundColor(paper)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(Color.black.opacity(0.28))
    }

    // MARK: - Candidates

    private func portraits(imageHeight: CGFloat) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: 3), spacing: 8) {
            ForEach(candidates) { candidate in
                let factionName = faction(candidate.factionId)?.name ?? ""
                portraitButton(candidate.surname.uppercased(), subtitle: factionName,
                               asset: candidate.officialPortrait, imageHeight: imageHeight,
                               isOn: pick == .candidate(candidate.id), identifier: "chair-\(candidate.id)") {
                    choose(.candidate(candidate.id))
                }
                .accessibilityLabel("\(candidate.name), \(factionName)")
            }
            portraitButton("ANOTHER COMRADE", subtitle: "Choose any faction", asset: nil, imageHeight: imageHeight,
                           isOn: pick == .comrade, identifier: "chair-comrade") {
                choose(.comrade)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.24))
    }

    private func portraitButton(_ title: String, subtitle: String, asset: String?, imageHeight: CGFloat,
                                isOn: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                GeometryReader { geometry in
                    if let asset {
                        Image(asset)
                            .resizable()
                            .scaledToFit()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    } else {
                        Image(systemName: "star.fill")
                            .font(.system(size: imageHeight * 0.30, weight: .medium))
                            .foregroundColor(theme.accentGold)
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .background(theme.stampRedDark.opacity(0.7))
                    }
                }
                .frame(height: imageHeight)
                .background(Color(red: 0.10, green: 0.105, blue: 0.10))
                .accessibilityHidden(true)

                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.7)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .opacity(isOn ? 0.85 : 0.68)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundColor(isOn ? theme.inkOnGold : paper)
                .frame(maxWidth: .infinity, minHeight: 38)
                .padding(.horizontal, 3)
                .background(isOn ? theme.accentGold : Color.white.opacity(0.055))
            }
            .overlay(Rectangle().strokeBorder(theme.accentGold.opacity(isOn ? 1 : 0.28), lineWidth: isOn ? 2 : 1))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: - The panel

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let candidate = pickedCandidate {
                    candidatePanel(candidate)
                } else if pick == .comrade {
                    comradePanel
                } else {
                    premisePanel
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .id(pick)
    }

    private var premisePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            tag("YEAR 104 OF THE REVOLUTION")
            Text("The chair is empty")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(paper)
            body("General Secretary Brennane built the Grid and broke the Red Pass Spring, then had a stroke. Brennane is alive, watching from the Central Advisory Council, and owed favors by half the Central Committee. The plenum must name a successor.")
            body("Choose a candidate to see their faction and what changes when they take the chair.")
                .opacity(0.75)
        }
    }

    private func candidatePanel(_ candidate: LeaderCandidate) -> some View {
        let faction = faction(candidate.factionId)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let faction {
                    tag("\(faction.name.uppercased()) · \(faction.subtitle.uppercased())")
                }
                Text(candidate.name)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(paper)
                Text(candidate.office)
                    .font(.custom("AmericanTypewriter", size: 13))
                    .foregroundColor(paper.opacity(0.68))
            }
            body(candidate.pitch)
            VStack(alignment: .leading, spacing: 6) {
                if let vacates = candidate.vacates {
                    fact("LEAVES VACANT", vacates)
                }
                if let patron = candidate.patron {
                    fact("OWES", patron)
                }
            }
            if let faction {
                rule
                FactionSummary(faction: faction, paper: paper)
            }
        }
    }

    private var comradePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                tag("ANOTHER COMRADE")
                Text("A name the plenum settled on")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(paper)
            }
            body(LeaderCandidate.comradePitch)
            rule
            tag("YOUR FACTION")
            ForEach(factions) { faction in
                factionRow(faction)
            }
        }
    }

    private func factionRow(_ faction: PlayerFactionConfig) -> some View {
        let isOn = comradeFactionId == faction.id
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { comradeFactionId = faction.id }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isOn ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 16))
                        .foregroundColor(isOn ? theme.accentGold : paper.opacity(0.5))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(faction.name)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(paper)
                        Text(faction.subtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(theme.accentGold)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("faction-\(faction.id)")
            .accessibilityAddTraits(isOn ? .isSelected : [])
            if isOn {
                FactionSummary(faction: faction, paper: paper, showsName: false)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(isOn ? 0.07 : 0.035))
        .overlay(Rectangle().stroke(theme.accentGold.opacity(isOn ? 0.8 : 0.22), lineWidth: 1))
    }

    // MARK: - The button

    private var confirmButton: some View {
        let title: String
        if let candidate = pickedCandidate {
            title = "TAKE THE CHAIR AS \(candidate.name.uppercased())"
        } else if pick == .comrade, let faction = faction(comradeFactionId) {
            title = "TAKE THE CHAIR FOR \(faction.name.uppercased())"
        } else if pick == .comrade {
            title = "CHOOSE YOUR FACTION"
        } else {
            title = "CHOOSE WHO TAKES THE CHAIR"
        }
        let ready = choice != nil
        return Button {
            if let choice { onConfirm(choice) }
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .tracking(1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundColor(ready ? theme.inkOnGold : paper.opacity(0.45))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .padding(.horizontal, 8)
                .background(ready ? theme.accentGold : Color.white.opacity(0.08))
                .contentShape(Rectangle())
        }
        .disabled(!ready)
        .accessibilityIdentifier("leader-confirm")
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(Color.black.opacity(0.35))
    }

    // MARK: - Pieces

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .tracking(1.5)
            .foregroundColor(theme.accentGold)
    }

    private func body(_ text: String) -> some View {
        Text(text)
            .font(.custom("AmericanTypewriter", size: 15))
            .foregroundColor(paper.opacity(0.9))
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundColor(paper.opacity(0.55))
                .frame(width: 98, alignment: .leading)
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(paper)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var rule: some View {
        Rectangle().fill(theme.accentGold.opacity(0.25)).frame(height: 1)
    }

    private var ruleVertical: some View {
        Rectangle().fill(theme.accentGold.opacity(0.25)).frame(width: 1)
    }
}

// MARK: - What a faction gives and costs

/// A faction in brief: what it is, what it adds and takes from the opening
/// numbers, its ability and its weakness.
private struct FactionSummary: View {
    let faction: PlayerFactionConfig
    let paper: Color
    var showsName = true
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsName {
                Text(faction.name.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.5)
                    .foregroundColor(theme.accentGold)
            }
            Text(faction.description)
                .font(.custom("AmericanTypewriter", size: 13))
                .foregroundColor(paper.opacity(0.78))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 14) {
                list(faction.benefitStrings.sorted(), symbol: "plus", color: Color(red: 0.55, green: 0.78, blue: 0.52))
                list(faction.drawbackStrings.sorted(), symbol: "minus", color: Color(red: 0.90, green: 0.52, blue: 0.45))
            }
            if let ability = faction.specialAbility {
                note(ability.name, ability.description)
            }
            if let vulnerability = faction.vulnerability {
                note(vulnerability.name, vulnerability.description)
            }
        }
    }

    private func list(_ lines: [String], symbol: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .black))
                        .foregroundColor(color)
                    Text(line)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(paper.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ name: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(paper)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(paper.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
