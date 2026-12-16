//
//  MacSearchField.swift
//  MusicMomentum
//

#if os(macOS)
import AppKit
import SwiftUI

/// The toolbar's search field. AppKit's own, because the quick results are
/// driven from it: SwiftUI's field gives no word when it's clicked into, and
/// its key presses never saw ↑, ↓ or Esc, which the field editor keeps.
/// `TextFieldFocus` already sends those keys here rather than to the menus.
struct MacSearchField: NSViewRepresentable {
    let search: MacSongSearch
    /// Read here, in the view's body, so a cleared search reaches the field.
    let text: String
    var prompt = "Find a Song"

    func makeNSView(context: Context) -> NSSearchField {
        let field = ReportingSearchField()
        field.placeholderString = prompt
        field.sendsSearchStringImmediately = true
        field.sendsWholeSearchString = false
        field.delegate = context.coordinator
        // The clear button changes the text without a change notification.
        field.target = context.coordinator
        field.action = #selector(Coordinator.searched(_:))
        field.focusRingType = .default
        field.onFocus = { [weak search] in search?.fieldDidFocus() }
        search.focusField = { [weak field] in
            guard let field, let window = field.window else { return }
            window.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }
        search.blurField = { [weak field] in
            guard let field, let window = field.window, field.currentEditor() != nil else { return }
            window.makeFirstResponder(nil)
        }
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.search = search
        if field.stringValue != text {
            field.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(search: search)
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var search: MacSongSearch

        init(search: MacSongSearch) {
            self.search = search
        }

        @objc func searched(_ field: NSSearchField) {
            MainActor.assumeIsolated { search.term = field.stringValue }
        }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSSearchField else { return }
            MainActor.assumeIsolated { search.term = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            let flags = NSApp.currentEvent?.modifierFlags ?? []
            return MainActor.assumeIsolated {
                switch selector {
                case #selector(NSResponder.moveUp(_:)): search.handle(.up)
                case #selector(NSResponder.moveDown(_:)): search.handle(.down)
                // Over the full page they move the caret, as in any field.
                case #selector(NSResponder.moveLeft(_:)) where search.isQuickOpen: search.handle(.left)
                case #selector(NSResponder.moveRight(_:)) where search.isQuickOpen: search.handle(.right)
                case #selector(NSResponder.cancelOperation(_:)): search.handle(.escape)
                case #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)): search.handle(.save)
                case #selector(NSResponder.insertNewline(_:)):
                    search.handle(flags.contains(.command) ? .showAll : flags.contains(.option) ? .save : .open)
                // ⌘Return reaches the field editor as no command at all.
                case Selector(("noop:")) where isReturn(NSApp.currentEvent) && flags.contains(.command):
                    search.handle(.showAll)
                default: false
                }
            }
        }

        private func isReturn(_ event: NSEvent?) -> Bool {
            event?.keyCode == 36 || event?.keyCode == 76
        }
    }
}

/// Says when it's clicked or tabbed into, which a field's delegate only hears
/// of with the first keystroke.
private final class ReportingSearchField: NSSearchField {
    var onFocus: () -> Void = {}

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { onFocus() }
        return became
    }
}
#endif
