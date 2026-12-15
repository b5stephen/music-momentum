//
//  PlaybackKeys.swift
//  MusicMomentum
//

#if os(macOS)
import AppKit

/// The keys a menu item alone can't answer. `AppCommands` sets each action
/// from the same focused state its menu uses, so they follow its items, mini
/// player included, and are `nil` while the item is disabled.
@MainActor
enum PlaybackKeys {
    /// Space. A focused list takes it before the menu's Play does, unlike the
    /// letters, and a click in the sidebar focuses its list, so Space did
    /// nothing in Practice.
    static var playPause: (@MainActor () -> Void)?
    /// B as a second Set Loop End key, without a menu item of its own: SwiftUI
    /// can't hide a menu item and keep its key, and a second item listed Set
    /// Loop End twice. Set while A waits.
    static var setLoopEnd: (@MainActor () -> Void)?
    /// The arrows, Return and ⌥Return while the search page covers Practice or the
    /// table, where the menus would change the speed or rename a marker of a
    /// song that's out of sight. `false` while there's no page, and
    /// for ← and → in a list, which still seek.
    static var searchPage: (@MainActor (MacSongSearch.Key) -> Bool)?
    static weak var searchWindow: NSWindow?
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if let key = searchKey(event), let window = event.window, window === searchWindow,
               !(window.firstResponder is NSText), window.attachedSheet == nil, NSApp.modalWindow == nil,
               // Held down, Return would open what it had only just highlighted,
               // and go on to Rename Marker once the page had closed.
               (key == .open || key == .save) && event.isARepeat || searchPage?(key) == true { return nil }
            guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                  let action = action(for: event.charactersIgnoringModifiers?.lowercased()),
                  !(event.window?.firstResponder is NSText),
                  // In a sheet or an alert, Space presses the focused button.
                  event.window?.sheetParent == nil, NSApp.modalWindow == nil
            else { return event }
            // Held down, Space would flicker between playing and paused.
            if !event.isARepeat { action() }
            return nil
        }
    }

    private static func searchKey(_ event: NSEvent) -> MacSongSearch.Key? {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        return switch (event.keyCode, modifiers) {
        case (126, []): .up
        case (125, []): .down
        case (123, []): .left
        case (124, []): .right
        case (36, []), (76, []): .open
        case (36, .option), (76, .option): .save
        default: nil
        }
    }

    private static func action(for key: String?) -> (@MainActor () -> Void)? {
        switch key {
        case " ": playPause
        case "b": setLoopEnd
        default: nil
        }
    }
}
#endif
