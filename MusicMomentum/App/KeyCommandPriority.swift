//
//  KeyCommandPriority.swift
//  MusicMomentum
//

#if os(iOS)
import UIKit

/// UIKit gives a scroll view and keyboard focus the arrow keys and Space
/// ahead of the menu, so on an iPad ↑ scrolled Practice instead of speeding
/// up. SwiftUI has no say in that, so once the menu is built its bare and
/// ⌥ arrow and Space commands are marked to go first. Typing is one of the
/// behaviours that marking overrides, so while text is being edited the menu
/// is rebuilt without it: Space in Search played the song instead of typing,
/// and ← and → moved the playhead rather than the caret.
///
/// B's Set Loop End is hidden here too: it repeats A's item while A waits,
/// and a hidden key command still answers its key.
final class KeyCommandPriority: UIResponder, UIApplicationDelegate {
    private static let inputs: Set<String> = [
        UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow,
        UIKeyCommand.inputLeftArrow, UIKeyCommand.inputRightArrow, " ",
    ]

    private var isEditingText = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let editing: [(Notification.Name, Bool)] = [
            (UITextField.textDidBeginEditingNotification, true),
            (UITextField.textDidEndEditingNotification, false),
            (UITextView.textDidBeginEditingNotification, true),
            (UITextView.textDidEndEditingNotification, false),
        ]
        for (name, isEditing) in editing {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.isEditingText != isEditing else { return }
                    self.isEditingText = isEditing
                    UIMenuSystem.main.setNeedsRebuild()
                }
            }
        }
        return true
    }

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        Self.prioritise(builder.menu(for: .root)?.children ?? [], whileEditing: isEditingText)
    }

    private static func prioritise(_ elements: [UIMenuElement], whileEditing isEditing: Bool) {
        for element in elements {
            if let menu = element as? UIMenu {
                prioritise(menu.children, whileEditing: isEditing)
            } else if let command = element as? UIKeyCommand,
                      command.modifierFlags.isDisjoint(with: [.command, .control]),
                      let input = command.input {
                if inputs.contains(input) { command.wantsPriorityOverSystemBehavior = !isEditing }
                if input == "b", command.modifierFlags.isEmpty { command.attributes.insert(.hidden) }
            }
        }
    }
}
#endif
