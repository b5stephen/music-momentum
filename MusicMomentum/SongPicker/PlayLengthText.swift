//
//  PlayLengthText.swift
//  MusicMomentum
//

import SwiftUI

/// A song's length at the end of a picker row, where it tells a live take or
/// an edit from the album version.
struct PlayLengthText: View {
    let seconds: TimeInterval

    var body: some View {
        Text(Self.text(seconds))
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }

    nonisolated static func text(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = total % 3600 / 60
        let rest = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, rest)
            : String(format: "%d:%02d", minutes, rest)
    }
}
