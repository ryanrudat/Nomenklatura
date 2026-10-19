//
//  SheetCloseBar.swift
//  Nomenklatura
//
//  A slim bar across the top of a root sheet with a close button, so a sheet
//  can be left without knowing to swipe it down (core-loop redesign, step 0).
//

import SwiftUI

struct SheetCloseBar: ViewModifier {
    let onClose: () -> Void
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        HStack(spacing: 6) {
                            Text("CLOSE")
                                .font(.system(size: 11, weight: .bold))
                                .tracking(1.5)
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(theme.inkBlack)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 8)
                .background(theme.parchmentDark)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(theme.borderTan).frame(height: 1)
                }
            }
            .presentationDragIndicator(.visible)
    }
}

extension View {
    /// A close bar for a root sheet (see `SheetCloseBar`).
    func sheetCloseBar(_ onClose: @escaping () -> Void) -> some View {
        modifier(SheetCloseBar(onClose: onClose))
    }
}
