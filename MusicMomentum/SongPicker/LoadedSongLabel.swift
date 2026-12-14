//
//  LoadedSongLabel.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftUI

/// The song Practice has loaded, under the Mac's search page while that
/// page covers Practice, so what a pick would replace stays in sight.
struct LoadedSongLabel: View {
    let title: String
    let artist: String
    let artwork: Artwork?
    let percent: Int

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let artwork {
                    ArtworkImage(artwork, width: 36, height: 36)
                } else {
                    Rectangle()
                        .fill(.quaternary)
                        .overlay { Image(systemName: "music.note").foregroundStyle(.secondary) }
                }
            }
            .frame(width: 36, height: 36)
            .clipShape(.rect(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text("\(artist) · \(percent)%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Loaded: \(title) by \(artist), \(percent) percent")
    }
}

#Preview {
    LoadedSongLabel(title: "Slow Burn Avenue", artist: "The Kettle Lines", artwork: nil, percent: 60)
        .padding()
}
#endif
