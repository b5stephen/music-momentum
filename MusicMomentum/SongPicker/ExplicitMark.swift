//
//  ExplicitMark.swift
//  MusicMomentum
//

import SwiftUI

/// Music's mark for an explicit track: without it the clean and explicit
/// versions of a song are identical rows.
struct ExplicitMark: View {
    var body: some View {
        Image(systemName: "e.square.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Explicit")
    }
}
