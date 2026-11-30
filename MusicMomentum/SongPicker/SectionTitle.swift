//
//  SectionTitle.swift
//  MusicMomentum
//

import SwiftUI

/// A plain list's section header on iOS; on the Mac, where the picker lays
/// rows out itself rather than in a list, the sidebar's small headings.
struct SectionTitle: View {
    let title: String
    /// A heading that's also a link to the whole list.
    var showsChevron = false

    init(_ title: String, showsChevron: Bool = false) {
        self.title = title
        self.showsChevron = showsChevron
    }

    var body: some View {
        HStack(spacing: 4) {
            text
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        #if os(macOS)
        .padding(.leading, 6)
        .padding(.top, 12)
        .padding(.bottom, 2)
        #endif
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var text: some View {
        #if os(macOS)
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
        #else
        Text(title)
        #endif
    }
}
