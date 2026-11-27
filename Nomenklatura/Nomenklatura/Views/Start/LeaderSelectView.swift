//
//  LeaderSelectView.swift
//  Nomenklatura
//
//  The menu for a new term: who takes the chair, and for which faction.
//
//  Six buttons name the choices: the five candidates, each with a faction of
//  their own, and "Another comrade", who chooses a faction and leaves the
//  opening officeholders in place. The one chosen is shown in full: their
//  official portrait in its frame, the office they hold, the post they leave
//  vacant, the patron they owe, and what their faction gives and costs.
//  Nothing begins until the button at the bottom is pressed.
//
//  The layout follows the approved Unreal chooser
//  (Renders/Nomenklatura-Startup-Chooser.png on the Unreal side). Sideways
//  the framed portrait fills the left of the screen, as it does there.
//  Upright the portrait stands beside the candidate's name under the six
//  buttons.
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

    /// The menu opens on `initialPick`, or on the first candidate when none
    /// is given.
    init(candidates: [LeaderCandidate], factions: [PlayerFactionConfig],
         onConfirm: @escaping (LeaderChoice) -> Void, onBack: @escaping () -> Void,
         initialPick: Pick? = nil, initialFactionId: String? = nil) {
        self.candidates = candidates
        self.factions = factions
        self.onConfirm = onConfirm
        self.onBack = onBack
        _pick = State(initialValue: initialPick ?? Self.openingPick(candidates: candidates))
        _comradeFactionId = State(initialValue: initialFactionId)
    }

    private let paper = StartLook.paper

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width > geometry.size.height {
                wideLayout(size: geometry.size)
            } else {
                tallLayout
            }
        }
        .background(StartLook.room.ignoresSafeArea())
        .buttonStyle(.plain)
    }

    // MARK: - Layouts

    /// Upright: the six buttons under the header, then the chosen
    /// candidate's portrait and file, then the button that begins the term.
    private var tallLayout: some View {
        VStack(spacing: 0) {
            topBar(height: 44)
            chips(height: 46)
            file(showsPortrait: true)
            confirmButton(height: 50)
        }
    }

    /// Sideways: the framed portrait on the left, everything else on the
    /// right.
    private func wideLayout(size: CGSize) -> some View {
        let portraitWidth = min(size.width * 0.36, (size.height - 62) * 0.86)
        return HStack(spacing: 0) {
            VStack(spacing: 8) {
                OfficialPortraitFrame(asset: pickedCandidate?.officialPortrait, hugsPortrait: false)
                    .id(pick)
                    .transition(.opacity)
                namePlate
            }
            .padding(.vertical, 10)
            .padding(.trailing, 14)
            .frame(width: max(0, portraitWidth))
            Rectangle()
                .fill(StartLook.line)
                .frame(width: 2)
                .ignoresSafeArea(edges: .vertical)
            VStack(spacing: 0) {
                topBar(height: 36)
                chips(height: 34)
                file(showsPortrait: false)
                confirmButton(height: 42)
            }
        }
    }

    // MARK: - What is chosen

    private var pickedCandidate: LeaderCandidate? {
        guard case .candidate(let id) = pick else { return nil }
        return candidates.first { $0.id == id }
    }

    /// The candidates in the order of their factions, which is the order the
    /// buttons are laid out in.
    static func seating(_ candidates: [LeaderCandidate], factions: [PlayerFactionConfig]) -> [LeaderCandidate] {
        func place(_ candidate: LeaderCandidate) -> Int {
            factions.firstIndex { $0.id == candidate.factionId } ?? factions.count
        }
        return candidates.enumerated()
            .sorted { (place($0.element), $0.offset) < (place($1.element), $1.offset) }
            .map(\.element)
    }

    /// Who the menu opens on: the first candidate it was given.
    static func openingPick(candidates: [LeaderCandidate]) -> Pick? {
        candidates.first.map { .candidate($0.id) }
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

    private func topBar(height: CGFloat) -> some View {
        ZStack {
            Text("WHO TAKES THE CHAIR?")
                .font(.system(size: 14, weight: .heavy))
                .tracking(1.4)
                .foregroundColor(paper)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 70)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                Button(action: onBack) {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                        Text("TITLE")
                            .font(.system(size: 12, weight: .bold))
                            .tracking(1)
                    }
                    .foregroundColor(paper)
                    .frame(minHeight: height)
                    .padding(.trailing, 12)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("leader-back")
                .accessibilityLabel("Back to the title")
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: height)
        .background {
            ZStack(alignment: .bottom) {
                StartLook.band
                Rectangle().fill(StartLook.line).frame(height: 1)
            }
            .ignoresSafeArea(edges: [.top, .horizontal])
        }
    }

    // MARK: - The six buttons

    private func chips(height: CGFloat) -> some View {
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8), count: 3)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Self.seating(candidates, factions: factions)) { candidate in
                let factionName = faction(candidate.factionId)?.name ?? ""
                chip(candidate.surname.uppercased(), subtitle: factionName.uppercased(),
                     isOn: pick == .candidate(candidate.id), height: height,
                     identifier: "chair-\(candidate.id)") {
                    choose(.candidate(candidate.id))
                }
                .accessibilityLabel("\(candidate.name), \(factionName)")
            }
            chip("ANOTHER COMRADE", subtitle: nil, isOn: pick == .comrade, height: height,
                 identifier: "chair-comrade") {
                choose(.comrade)
            }
            .accessibilityLabel("Another comrade, any faction")
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private func chip(_ title: String, subtitle: String?, isOn: Bool, height: CGFloat,
                      identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(.system(size: subtitle == nil ? 11 : 13, weight: .bold))
                    .tracking(0.6)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 8.5, weight: .bold))
                        .tracking(0.4)
                        .opacity(isOn ? 0.92 : 0.72)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundColor(isOn ? theme.inkOnGold : paper)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(isOn ? theme.accentGold : StartLook.chip, ignoresSafeAreaEdges: [])
            .overlay(Rectangle().strokeBorder(isOn ? theme.accentGold : StartLook.line, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: - The file on the one chosen

    private func file(showsPortrait: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: showsPortrait ? 14 : 10) {
                if let candidate = pickedCandidate {
                    candidateFile(candidate, showsPortrait: showsPortrait)
                } else if pick == .comrade {
                    comradeFile(showsPortrait: showsPortrait)
                } else {
                    Text("Choose a candidate")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(paper)
                    bodyText("Compare the candidates and their factions.")
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, showsPortrait ? 12 : 10)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .id(pick)
    }

    @ViewBuilder
    private func candidateFile(_ candidate: LeaderCandidate, showsPortrait: Bool) -> some View {
        let faction = faction(candidate.factionId)
        HStack(alignment: .top, spacing: 14) {
            if showsPortrait {
                OfficialPortraitFrame(asset: candidate.officialPortrait)
                    .frame(width: 136)
            }
            VStack(alignment: .leading, spacing: 0) {
                if let faction {
                    tag(faction.name.uppercased())
                }
                Text(candidate.name)
                    .font(.system(size: showsPortrait ? 26 : 22, weight: .bold))
                    .foregroundColor(paper)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 6)
                Text(candidate.office)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(paper.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                VStack(alignment: .leading, spacing: showsPortrait ? 8 : 4) {
                    if let vacates = candidate.vacates {
                        fact("LEAVES VACANT", vacates, stacked: showsPortrait)
                    }
                    if let patron = candidate.patron {
                        fact("PATRON", patron, stacked: showsPortrait)
                    }
                }
                .padding(.top, 12)
            }
        }
        bodyText(candidate.pitch, size: showsPortrait ? 15 : 14)
        if let faction {
            rule
            FactionBrief(faction: faction, showsName: true)
        }
    }

    /// Upright the comrade's story stands beside the empty portrait and the
    /// factions follow. Sideways the factions come straight after the name,
    /// so they are on screen without scrolling.
    @ViewBuilder
    private func comradeFile(showsPortrait: Bool) -> some View {
        let chosen = faction(comradeFactionId)
        HStack(alignment: .top, spacing: 14) {
            if showsPortrait {
                OfficialPortraitFrame(asset: nil)
                    .frame(width: 136)
            }
            VStack(alignment: .leading, spacing: 0) {
                tag(chosen?.name.uppercased() ?? "COMPROMISE CANDIDATE")
                Text("Another comrade")
                    .font(.system(size: showsPortrait ? 26 : 22, weight: .bold))
                    .foregroundColor(paper)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 6)
                Text(chosen?.subtitle ?? "Choose your faction.")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(paper.opacity(0.82))
                    .padding(.top, 6)
                if showsPortrait {
                    bodyText(LeaderCandidate.comradePitch, size: 13)
                        .padding(.top, 12)
                }
            }
        }
        if showsPortrait {
            tag("YOUR FACTION")
        }
        factionChips(height: showsPortrait ? 40 : 34)
        if !showsPortrait {
            bodyText(LeaderCandidate.comradePitch, size: 14)
        }
        if let chosen {
            FactionBrief(faction: chosen, showsName: false)
        }
    }

    /// The factions the comrade can come from, three to a row.
    private func factionChips(height: CGFloat) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(stride(from: 0, to: factions.count, by: 3)), id: \.self) { start in
                HStack(spacing: 8) {
                    ForEach(factions[start..<min(start + 3, factions.count)]) { faction in
                        let isOn = comradeFactionId == faction.id
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { comradeFactionId = faction.id }
                        } label: {
                            Text(faction.name.uppercased())
                                .font(.system(size: 11, weight: .bold))
                                .tracking(0.5)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .foregroundColor(isOn ? theme.inkOnGold : paper)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity, minHeight: height)
                                .background(isOn ? theme.accentGold : StartLook.chip, ignoresSafeAreaEdges: [])
                                .overlay(Rectangle().strokeBorder(isOn ? theme.accentGold : StartLook.line,
                                                                  lineWidth: 1.5))
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("faction-\(faction.id)")
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
        }
    }

    // MARK: - The portrait's name plate

    private var namePlate: some View {
        let name = pickedCandidate?.name ?? (pick == .comrade ? "Another comrade" : "")
        return Text(name.uppercased())
            .font(.system(size: 13, weight: .bold))
            .tracking(1.5)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundColor(paper)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(StartLook.chip.opacity(0.75), ignoresSafeAreaEdges: [])
            .overlay(Rectangle().strokeBorder(StartLook.line, lineWidth: 2))
            .accessibilityHidden(true)
    }

    // MARK: - The button

    private func confirmButton(height: CGFloat) -> some View {
        let title: String
        if let candidate = pickedCandidate {
            title = "TAKE THE CHAIR AS \(candidate.name.uppercased())"
        } else if pick == .comrade, let faction = faction(comradeFactionId) {
            title = "TAKE THE CHAIR FOR \(faction.name.uppercased())"
        } else if pick == .comrade {
            title = "CHOOSE A FACTION"
        } else {
            title = "CHOOSE A CANDIDATE"
        }
        return StartButton(title: title, look: choice == nil ? .idle : .gold, height: height) {
            if let choice { onConfirm(choice) }
        }
        .accessibilityIdentifier("leader-confirm")
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background {
            ZStack(alignment: .top) {
                StartLook.band
                Rectangle().fill(StartLook.line.opacity(0.6)).frame(height: 1)
            }
            .ignoresSafeArea(edges: [.bottom, .horizontal])
        }
    }

    // MARK: - Pieces

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .tracking(1.2)
            .foregroundColor(StartLook.paleBlue)
    }

    private func bodyText(_ text: String, size: CGFloat = 15) -> some View {
        Text(text)
            .font(.system(size: size, weight: .medium))
            .foregroundColor(paper.opacity(0.94))
            .lineSpacing(size >= 15 ? 4 : 3)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A line of the file: the label over its value beside the portrait,
    /// the two on one line where there is room.
    @ViewBuilder
    private func fact(_ label: String, _ value: String, stacked: Bool) -> some View {
        let name = Text(label)
            .font(.system(size: 10, weight: .bold))
            .tracking(1)
            .foregroundColor(StartLook.paleBlue)
        let detail = Text(value)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(StartLook.paleBlue)
            .fixedSize(horizontal: false, vertical: true)
        if stacked {
            VStack(alignment: .leading, spacing: 2) {
                name
                detail
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                name
                detail
            }
        }
    }

    private var rule: some View {
        Rectangle().fill(StartLook.line.opacity(0.7)).frame(height: 1)
    }
}

// MARK: - What a faction gives and costs

/// A faction in brief: what it is, its advantage and its risk, and what it
/// adds to and takes from the opening numbers.
private struct FactionBrief: View {
    let faction: PlayerFactionConfig
    /// false where the faction's name already stands above.
    let showsName: Bool

    private let paper = StartLook.paper

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsName {
                Text("\(faction.name) · \(faction.subtitle)".uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.2)
                    .foregroundColor(StartLook.paleBlue)
            }
            Text(faction.description)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(paper.opacity(0.82))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            if let ability = faction.specialAbility {
                entry("ADVANTAGE", ability.name, ability.description)
            }
            if let vulnerability = faction.vulnerability {
                entry("RISK", vulnerability.name, vulnerability.description)
            }
            let gains = faction.benefitStrings.filter { $0 != faction.specialAbility?.name }.sorted()
            let costs = faction.drawbackStrings.filter { $0 != faction.vulnerability?.name }.sorted()
            if !gains.isEmpty || !costs.isEmpty {
                HStack(alignment: .top, spacing: 14) {
                    list(gains, symbol: "plus", color: Color(red: 0.55, green: 0.78, blue: 0.52))
                    list(costs, symbol: "minus", color: Color(red: 0.90, green: 0.52, blue: 0.45))
                }
            }
        }
    }

    private func entry(_ label: String, _ name: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(label)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundColor(paper.opacity(0.6))
                Text(name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(paper)
            }
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(paper.opacity(0.74))
                .fixedSize(horizontal: false, vertical: true)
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
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(paper.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
