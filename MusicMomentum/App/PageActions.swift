//
//  PageActions.swift
//  MusicMomentum
//

#if os(iOS)
import SwiftUI

/// ⌘1–⌘3 on iPad: which of Practice, Saved and Search is showing, and a way
/// to show another, published by `RootTabView`.
struct PageActions {
    var showing: RootTabView.TabID
    /// Beside the floating card Practice always shows, so only Saved and
    /// Search can be chosen.
    var floats: Bool
    var show: @MainActor (RootTabView.TabID) -> Void
}

extension FocusedValues {
    @Entry var pageActions: PageActions?
}
#endif
