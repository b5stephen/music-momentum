//
//  ListToast.swift
//  MusicMomentum
//

import SwiftUI

/// Says where an Add to List pick landed. A menu closes on the tap, so its
/// tick is never seen, and the Ask Each Time card that used to show a song's
/// lists is gone.
@MainActor @Observable
final class ListToast {
    fileprivate(set) var message: String?
    private var shown = 0

    func show(_ message: String) {
        self.message = message
        shown += 1
        let generation = shown
        AccessibilityNotification.Announcement(message).post()
        Task {
            try? await Task.sleep(for: .seconds(2))
            if shown == generation { self.message = nil }
        }
    }

    static func added(to list: PracticeList) -> String { "Added to \u{201C}\(list.name)\u{201D}" }
    static func removed(from list: PracticeList) -> String { "Removed from \u{201C}\(list.name)\u{201D}" }
}

extension EnvironmentValues {
    /// `nil` where nothing shows it: the Mac's Saved and Lists, whose list
    /// menus sit beside the lists they change. Its search shows one.
    @Entry var listToast: ListToast?
}

extension View {
    /// Shows `listToast`'s messages over the bottom of this view.
    func listToasts() -> some View {
        modifier(ListToastHost())
    }
}

private struct ListToastHost: ViewModifier {
    @State private var toast = ListToast()

    func body(content: Content) -> some View {
        content
            .environment(\.listToast, toast)
            .overlay(alignment: .bottom) {
                if let message = toast.message {
                    ListToastLabel(message: message)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .id(message)
                }
            }
            .animation(.snappy, value: toast.message)
    }
}

private struct ListToastLabel: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "checkmark")
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(in: .capsule)
            .padding(.horizontal, 24)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

#Preview("Toast") {
    ListToastLabel(message: "Added to \u{201C}Blues\u{201D}")
        .padding()
}
