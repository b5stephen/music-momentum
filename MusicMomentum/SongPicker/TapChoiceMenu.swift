//
//  TapChoiceMenu.swift
//  MusicMomentum
//

import SwiftUI

/// The Search tab's toolbar button, which always says what a tap on a song
/// will do. Kept on the page rather than in Settings, so a tap never does
/// something chosen and forgotten.
struct TapChoiceMenu: View {
    @AppStorage(TapChoice.storageKey) private var tapChoice = TapChoice.practise

    var body: some View {
        Menu {
            // Toggles rather than a picker, whose rows have no second line.
            Section("Tapping a Song") {
                ForEach(TapChoice.allCases) { choice in
                    Toggle(isOn: Binding(
                        get: { tapChoice == choice },
                        set: { if $0 { tapChoice = choice } }
                    )) {
                        Text(choice.title)
                        Text(choice.detail)
                    }
                }
            }
        } label: {
            Text("Tap: \(tapChoice.title)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentText)
        }
        .accessibilityLabel("Tapping a song")
        .accessibilityValue(tapChoice.title)
    }
}
