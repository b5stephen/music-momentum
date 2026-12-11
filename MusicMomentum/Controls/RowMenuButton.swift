//
//  RowMenuButton.swift
//  MusicMomentum
//

#if os(iOS)
import SwiftUI

/// The `…` at the end of a song row, as Music's rows have: it opens the
/// row's long-press menu, which nobody found by looking.
struct RowMenuButton<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu(content: content) {
            Image(systemName: "ellipsis")
                .font(.body.weight(.medium))
                .foregroundStyle(Color.secondaryLabel)
                .frame(width: 32, height: 44)
                .contentShape(.rect)
        }
        .menuIndicator(.hidden)
        // Plain, so a List row keeps its own tap beside it.
        .buttonStyle(.plain)
        .accessibilityLabel("More")
    }
}
#endif
