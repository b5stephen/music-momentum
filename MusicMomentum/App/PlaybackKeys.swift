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
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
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

    private static func action(for key: String?) -> (@MainActor () -> Void)? {
        switch key {
        case " ": playPause
        case "b": setLoopEnd
        default: nil
        }
    }
}
#endif
