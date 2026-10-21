//
//  MoveSheet.swift
//  Nomenklatura
//
//  Core-loop redesign, step 1: one move, confirmed and then reported
//  (Move.swift, MoveService). Opened from a MoveListView card. Owned by lane C.
//
//  Confirm shows what the move does, who carries it out, the odds and the
//  cost, re-read from the game so a stale card can never spend an Hour it
//  should not. Spending the Hour runs the move; the sheet then shows the
//  result and the Hours left.
//

import SwiftUI
import SwiftData

struct MoveSheet: View {
    @Bindable var game: Game
    let character: GameCharacter
    let option: MoveOption
    /// Called once the move is made.
    var onResult: ((MoveResult) -> Void)? = nil

    @State private var result: MoveResult?
    @State private var refusal: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.theme) var theme

    /// The move as it stands now (the card may be stale).
    private var current: MoveOption {
        MoveService.shared.options(for: character, game: game).first { $0.kind == option.kind } ?? option
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                if let result {
                    resultBody(result)
                } else {
                    confirmBody(current)
                }
            }
            .padding(16)
        }
        .background(theme.parchment.ignoresSafeArea())
        .sheetCloseBar { dismiss() }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(result == nil ? "MOVE" : "MOVE · RESULT")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(2)
                .foregroundColor(theme.stampRed)
            Text(option.title)
                .font(.system(size: 20, weight: .bold).width(.condensed))
                .foregroundColor(theme.inkBlack)
            Text(targetLine)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(theme.inkGray)
        }
    }

    private var targetLine: String {
        if let title = character.title, !title.isEmpty {
            return "\(character.name.uppercased()), \(title)"
        }
        return character.name.uppercased()
    }

    // MARK: - Confirm

    @ViewBuilder
    private func confirmBody(_ move: MoveOption) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(move.detail)
                .font(.system(size: 13).width(.condensed))
                .foregroundColor(theme.inkBlack)
                .fixedSize(horizontal: false, vertical: true)

            Rectangle().fill(theme.borderTan).frame(height: 1)

            if let organ = move.organ {
                field("CARRIED OUT BY", value: move.organHeadName(in: game).map { "\(organ) · \($0)" } ?? organ)
            }
            if let odds = move.odds {
                field(move.kind == .watch ? "UNNOTICED" : "ODDS", value: "\(odds)%")
            }
            field("COST", value: [move.hoursText, move.treasuryText].compactMap { $0 }.joined(separator: "  "))
            field("YOU HAVE", value: MoveOption.hoursLeftText(game.actionPoints))
        }
        .padding(14)
        .background(theme.agedPaper)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))

        if let reason = refusal ?? (move.isAvailable ? nil : move.unavailableReason) {
            Text(reason)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(theme.stampRed)
                .fixedSize(horizontal: false, vertical: true)
        }

        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Text("CANCEL")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(theme.leatherBrown)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.leatherBrown, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                confirm()
            } label: {
                Text("SPEND \(move.hoursText.uppercased())")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(move.isAvailable ? theme.stampRed : theme.inkGray.opacity(0.5))
                    .cornerRadius(4)
            }
            .buttonStyle(.plain)
            .disabled(!move.isAvailable)
        }
    }

    private func confirm() {
        guard let made = MoveService.shared.perform(current, game: game, context: modelContext) else {
            refusal = current.unavailableReason ?? "The move cannot be made now."
            return
        }
        withAnimation(.easeInOut(duration: 0.2)) { result = made }
        onResult?(made)
    }

    // MARK: - Result

    @ViewBuilder
    private func resultBody(_ result: MoveResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(result.headline)
                    .font(.system(size: 16, weight: .bold).width(.condensed))
                    .foregroundColor(theme.inkBlack)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                RubberStamp(text: result.succeeded ? "DONE" : "FAILED",
                            stampType: result.succeeded ? .approved : .denied,
                            rotation: -8,
                            size: .small)
            }
            Text(result.detail)
                .font(.system(size: 13).width(.condensed))
                .foregroundColor(theme.inkBlack)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(theme.agedPaper)
        .overlay(Rectangle().stroke(theme.borderTan, lineWidth: 1))

        Text(MoveOption.hoursLeftText(game.actionPoints).uppercased())
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .tracking(1)
            .foregroundColor(game.actionPoints > 0 ? theme.inkBlack : theme.stampRed)

        Button {
            dismiss()
        } label: {
            Text("CLOSE")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(theme.leatherBrown)
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Pieces

    private func field(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundColor(theme.inkGray)
                .frame(width: 104, alignment: .leading)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundColor(theme.inkBlack)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
