//
//  MainWindowMode.swift
//  MusicMomentum
//

#if os(macOS)
import SwiftUI

/// What the Mac's main window shows: Practice beside the Saved sidebar, or
/// Lists, a table of songs by list with a player bar for switching songs
/// mid-lesson.
enum MainWindowMode: String, CaseIterable, Identifiable {
    case practice, lists

    var id: Self { self }

    var title: String {
        switch self {
        case .practice: "Practice"
        case .lists: "Lists"
        }
    }

    /// Equal whatever it holds, since `MacWindow` only ever hands down one
    /// that sets its own mode; a bare closure would redraw every reader on
    /// every update.
    struct ShowAction: Equatable {
        var action: (MainWindowMode) -> Void = { _ in }

        func callAsFunction(_ mode: MainWindowMode) { action(mode) }

        static func == (lhs: Self, rhs: Self) -> Bool { true }
    }
}

extension EnvironmentValues {
    /// Set by `MacWindow`, for the buttons inside it that change mode.
    @Entry var showMainWindowMode = MainWindowMode.ShowAction()
}
#endif
