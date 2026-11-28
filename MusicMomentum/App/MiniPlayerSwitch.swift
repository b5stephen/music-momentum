//
//  MiniPlayerSwitch.swift
//  MusicMomentum
//

#if os(macOS)
import AppKit
import SwiftUI

/// Swaps the main window and the mini player: opening the mini player hides
/// the main window, and going back closes the mini player and brings it
/// forward again. The main window is hidden, not closed, so Practice (and the
/// cover colours it samples) stays alive while the mini player plays.
@MainActor
@Observable
final class MiniPlayerSwitch {
    static let miniID = "mini-player"
    static let mainID = "main"

    private(set) var isMiniOpen = false
    /// The mini player's, for the menus: see `AppCommands.practice`.
    var actions: PracticeActions?
    /// Set by `MacWindow`; weak, so a window the user closed isn't kept alive.
    @ObservationIgnored weak var mainWindow: NSWindow?

    func toggle(open: OpenWindowAction, dismiss: DismissWindowAction) {
        if isMiniOpen {
            dismiss(id: Self.miniID)
            showMain(open: open)
        } else {
            open(id: Self.miniID)
            mainWindow?.orderOut(nil)
        }
    }

    /// Set by `MacWindow`, so ⌘1 and ⌘2 can pick its view from the mini
    /// player, where the hidden window has no focus to take the command.
    @ObservationIgnored var showMode: ((MainWindowMode) -> Void)?

    /// Leaves the mini player for one of the main window's views. A window
    /// the user closed is reopened in whatever view it restores to.
    func showMain(_ mode: MainWindowMode, open: OpenWindowAction, dismiss: DismissWindowAction) {
        if mainWindow != nil { showMode?(mode) }
        if isMiniOpen { dismiss(id: Self.miniID) }
        showMain(open: open)
    }

    /// Brings the main window forward, opening a new one if the user closed it.
    func showMain(open: OpenWindowAction) {
        NSApp.activate()
        if let mainWindow {
            if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
            mainWindow.makeKeyAndOrderFront(nil)
        } else {
            open(id: Self.mainID)
        }
    }

    func miniAppeared() {
        isMiniOpen = true
    }

    /// However the mini player went away (its own button, ⌘3, ⌘W), the main
    /// window it hid comes back, so closing it never leaves the app with no
    /// window.
    func miniDisappeared() {
        isMiniOpen = false
        if let mainWindow, !mainWindow.isVisible, !mainWindow.isMiniaturized {
            mainWindow.makeKeyAndOrderFront(nil)
        }
    }
}
#endif
