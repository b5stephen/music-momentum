//
//  PickerPageBar.swift
//  MusicMomentum
//

import SwiftUI

#if os(macOS)
/// A pushed page's title and back button. The stack's own bar, in a sheet,
/// was a large glass circle beside a title and subtitle that didn't line up
/// with it; this is the compact back chevron of a Mac window instead.
struct PickerPageBar: View {
    let page: LibraryPage
    let back: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 24, height: 22)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("[", modifiers: .command)
            .help("Back")
            .accessibilityLabel("Back")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(page.title)
                    .font(.headline)
                    .lineLimit(1)
                if let source = page.source {
                    Text(source.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .layoutPriority(-1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
    }
}
#endif
