//
//  WindowActions.swift
//  MusicMomentum
//

import SwiftUI

/// What the menus can ask of the window around Practice, published as a
/// focused scene value by `MacWindow`, and on iOS by `PracticeView`, which
/// presents the pickers there.
struct WindowActions {
    var canPickSong = false
    /// A song picker is up; its search field is for typing.
    var isSheetOpen = false
    var changeSong: @MainActor () -> Void = {}
    /// On iOS, ⌘F: the field on the page showing, or from Practice the
    /// Search tab's.
    var focusSearch: @MainActor () -> Void = {}
    var addSong: @MainActor () -> Void = {}
    #if os(macOS)
    var mode: MainWindowMode = .practice
    var showMode: @MainActor (MainWindowMode) -> Void = { _ in }
    var playerExpanded = false
    var togglePlayer: @MainActor () -> Void = {}
    #endif
}

extension FocusedValues {
    @Entry var windowActions: WindowActions?
    /// One of Saved's sheets is up on iOS, where Practice can't see it.
    @Entry var isSavedSheetOpen: Bool?
    @Entry var newListAction: NewListAction?
}
