//
//  PickerRow.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// A row the arrow keys can reach on the Mac's search page. Each page hands
/// over its own in order, since a lazy list only knows the rows on screen.
struct PickerRow {
    enum Target {
        case song(Song)
        case saved(SavedSong)
        case page(LibraryPage)
    }

    /// The row's identity in its `ForEach`, to scroll to it.
    let id: AnyHashable
    let target: Target

    /// What `PickedSong.key` is while this row is the pick.
    var key: AnyHashable {
        switch target {
        case .song(let song): song.id
        case .saved(let saved): saved.songID
        case .page(let page): page
        }
    }
}

extension View {
    /// Goes on the scroll view or List holding the rows.
    func arrowKeyRows(_ rows: @autoclosure () -> [PickerRow]) -> some View {
        arrowKeyLines(rows().map { [$0] })
    }

    /// For rows that sit side by side, a line at a time; see `PickedSong.lines`.
    func arrowKeyLines(_ lines: @autoclosure () -> [[PickerRow]], isGrid: Bool = false) -> some View {
        #if os(macOS)
        modifier(ArrowKeyLines(lines: lines(), isGrid: isGrid))
        #else
        self
        #endif
    }

    /// A Mac row's own margin, inside its highlight; a List has its own.
    func pickerRowInsets() -> some View {
        #if os(macOS)
        padding(.vertical, 2).padding(.horizontal, 6)
        #else
        self
        #endif
    }

    /// Stops a Mac row's speed and length drifting a wide window's width from
    /// its title. On the row, not its list, whose scroller would come too.
    func pickerRowWidth() -> some View {
        #if os(macOS)
        frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct ArrowKeyLines: ViewModifier {
    let lines: [[PickerRow]]
    let isGrid: Bool

    @Environment(\.pickedSong) private var picked

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .onChange(of: lines.map { $0.map(\.key) }, initial: true) { picked?.setLines(lines, isGrid: isGrid) }
                .onChange(of: picked?.moves) {
                    // Unwrapped, as the `ForEach` knows the bare ID.
                    if let id = picked?.row?.id.base as? any Hashable { proxy.scrollTo(id) }
                }
        }
    }
}
#endif
