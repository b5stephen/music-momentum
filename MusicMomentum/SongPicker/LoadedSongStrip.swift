//
//  LoadedSongStrip.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftUI

/// The song Practice has loaded, along the foot of the Mac's search page
/// while that page covers Practice, so what a pick would replace stays in
/// sight and can be stopped: Space types into the search field.
struct LoadedSongStrip: View {
    let title: String
    let artist: String
    let artwork: Artwork?
    let percent: Int
    let isPlaying: Bool
    /// Why it won't play, which Practice would say if it weren't covered.
    var errorMessage: String?
    let playPause: () -> Void

    @Environment(\.onAccent) private var onAccent

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                playButton
                song
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private var playButton: some View {
        Button(action: playPause) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 14))
                .foregroundStyle(onAccent)
                .frame(width: 34, height: 34)
                .background(Circle().fill(.tint))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("Play or pause (Space)")
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
    }

    private var song: some View {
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
                Text(errorMessage ?? "\(artist) · \(percent)%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(errorMessage == nil ? 1 : 2)
                    .help(errorMessage ?? "")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loaded: \(title) by \(artist), \(percent) percent")
        .accessibilityValue(errorMessage ?? "")
    }
}

#Preview("Playing") {
    LoadedSongStrip(
        title: "Slow Burn Avenue", artist: "The Kettle Lines", artwork: nil, percent: 60, isPlaying: true
    ) {}
    .frame(width: 560)
}

#Preview("Won't play") {
    LoadedSongStrip(
        title: "Slow Burn Avenue", artist: "The Kettle Lines", artwork: nil, percent: 60, isPlaying: false,
        errorMessage: "Couldn't resume: the Internet connection appears to be offline."
    ) {}
    .frame(width: 560)
}
#endif
