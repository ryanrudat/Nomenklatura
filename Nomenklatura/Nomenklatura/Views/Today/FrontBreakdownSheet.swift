//
//  FrontBreakdownSheet.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1 (lane D): one front's "why it moved"
//  (CORE_LOOP_REDESIGN.md §3, in the Crusader Kings style): where it
//  stands, then each cause that moved it in the last two quarters.
//

import SwiftUI

struct FrontBreakdownSheet: View {
    let game: Game
    let reading: FrontReading
    @Environment(\.theme) var theme
    /// The person whose line was tapped: their file opens over the sheet.
    /// (A navigation stack here pushed the breakdown up under the sheet's
    /// close bar.)
    @State private var openedPerson: GameCharacter?

    var body: some View {
        breakdown
            .sheet(item: $openedPerson) { person in
                PersonFileView(game: game, character: person)
                    .sheetCloseBar { openedPerson = nil }
                    .presentationDetents([.large])
                    .broadcastTheme()
            }
    }

    @ViewBuilder
    private var breakdown: some View {
        let standing = reading.lines.filter { $0.turn == nil }
        let causes = reading.lines.filter { $0.turn != nil }
        let color = TodayPalette.dangerColor(reading.danger, theme: theme)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 12) {
                    TodayFaceBadge(game: game, characterId: reading.faceId, label: reading.kind.title,
                                   symbol: FrontChip.symbol(for: reading.kind), size: 46)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reading.kind.title.uppercased())
                            .font(.system(size: 13, weight: .heavy, design: .monospaced))
                            .tracking(2)
                            .foregroundColor(theme.inkBlack)
                        Text(reading.status)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(theme.inkBlack)
                        if let clock = reading.clock {
                            Text(clock.uppercased())
                                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                                .tracking(1)
                                .foregroundColor(theme.stampRed)
                        }
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("DANGER")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .foregroundColor(theme.inkGray)
                        Spacer()
                        Text("\(reading.danger)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(color)
                    }
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.parchmentDark)
                            Capsule().fill(color)
                                .frame(width: geometry.size.width * CGFloat(reading.danger) / 100)
                        }
                    }
                    .frame(height: 6)
                }

                if !standing.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        TodaySectionHeader(title: "WHERE IT STANDS")
                        ForEach(standing) { line in
                            if let character = person(of: line) {
                                Button {
                                    openedPerson = character
                                } label: {
                                    row(line, valueColor: theme.inkBlack, signed: false, opensFile: true)
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Opens the file")
                            } else {
                                row(line, valueColor: theme.inkBlack, signed: false)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    TodaySectionHeader(title: "WHY IT MOVED")
                    if causes.isEmpty {
                        Text("Nothing on the record moved it in the last two quarters.")
                            .font(.system(size: 12))
                            .italic()
                            .foregroundColor(theme.inkGray)
                    } else {
                        ForEach(causes) { line in
                            row(line, valueColor: TodayPalette.deltaColor(stat: statKey(of: line), value: line.value ?? 0, theme: theme),
                                signed: true)
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(theme.parchment.ignoresSafeArea())
    }

    /// A cause line's stat (the last component of its id).
    private func statKey(of line: FrontLine) -> String {
        line.id.split(separator: ":").last.map(String.init) ?? ""
    }

    private func when(_ turn: Int?) -> String? {
        guard let turn else { return nil }
        if turn == game.turnNumber { return "This quarter" }
        if turn == game.turnNumber - 1 { return "Last quarter" }
        return RevolutionaryCalendar.formatTurnShort(turn)
    }

    /// The person a line is about: a Committee member's line
    /// ("member:<templateId>"), or the rival's or the patron's stance line
    /// (the reading's face). Nil for every other line.
    private func person(of line: FrontLine) -> GameCharacter? {
        let templateId: String?
        if line.id.hasPrefix("member:") {
            templateId = String(line.id.dropFirst("member:".count))
        } else if line.id == "stance" {
            templateId = reading.faceId
        } else {
            templateId = nil
        }
        guard let templateId else { return nil }
        return game.characters.first { $0.templateId == templateId && $0.isAlive && $0.isActive }
    }

    private func row(_ line: FrontLine, valueColor: Color, signed: Bool, opensFile: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(line.label)
                    .font(.system(size: 13))
                    .foregroundColor(theme.inkBlack)
                    .fixedSize(horizontal: false, vertical: true)
                if let when = when(line.turn) {
                    Text(when.uppercased())
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundColor(theme.inkGray)
                }
            }
            Spacer(minLength: 8)
            if let value = line.value {
                Text(signed ? TodayPalette.signed(value) : "\(value)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(valueColor)
            }
            if opensFile {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(theme.inkLight)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme.leatherBrown.opacity(0.12)).frame(height: 0.5)
        }
    }
}
