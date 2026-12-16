//
//  MacSearchToolbarItem.swift
//  MusicMomentum
//

#if os(macOS)
import SwiftUI

/// The window's search field. Practice and Lists each place it last in their
/// own toolbar, since items added from outside a view come before its own.
struct MacSearchToolbarItem: ToolbarContent {
    let search: MacSongSearch

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            MacSearchField(search: search, text: search.term)
                .padding(.horizontal, 4)
                .frame(width: 240, height: 36)
                .glassEffect(.regular, in: .capsule)
                .padding(.horizontal, 5)
                .help("Find a song in Saved, your library or Apple Music (\u{2318}F)")
        }
        // The field draws its own capsule: in the shared one, Lists' filter
        // and + joined it, with a `ToolbarSpacer` between them or not.
        .sharedBackgroundVisibility(.hidden)
    }
}
#endif
