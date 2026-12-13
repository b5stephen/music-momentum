//
//  BrowseCard.swift
//  MusicMomentum
//

#if os(iOS)
import SwiftUI

/// One of the grouped cards on Search's first page, which is a scroll view
/// rather than a List: a List gives each row a single long-press menu, so
/// pressing any cover on the Played in Music shelf, or the second of two
/// songs side by side, lifted the whole row and showed the first one's.
/// Beside the floating card there's no card, as the List's clear rows had
/// none.
struct BrowseCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @Environment(\.pickerClearsRows) private var clears

    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .background {
                if !clears {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.secondarySystemGroupedBackground)
                }
            }
            .padding(.horizontal, clears ? 0 : browseCardMargin)
    }
}

private let browseCardMargin: CGFloat = 16

/// Without a generic argument, so `BrowseCard.rowInset(clears:)` reads as it should.
extension BrowseCard where Content == EmptyView {
    /// From the card's edge to a row's content.
    static func rowInset(clears: Bool) -> CGFloat { clears ? 20 : 16 }
    /// From the page's edge to a row's content, where headings and the
    /// shelf's first cover line up.
    static func contentInset(clears: Bool) -> CGFloat { clears ? 20 : browseCardMargin + 16 }
}
#endif
