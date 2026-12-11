//
//  SongPreviewCard.swift
//  MusicMomentum
//

#if os(iOS)
import MusicKit
import SwiftData
import SwiftUI

/// What a long press on a picker row lifts over its menu: the cover, the
/// names and the facts the row has no room for. It took over from the Ask
/// Each Time card's header when that card went.
struct SongPreviewCard<Artwork: View>: View {
    let title: String
    let subtitle: String
    let facts: String
    @ViewBuilder let artwork: Artwork

    static var artworkSide: CGFloat { 72 }

    var body: some View {
        HStack(spacing: 14) {
            artwork
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .lineLimit(2)
                Text(subtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if !facts.isEmpty {
                    Text(facts)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 320)
    }

    nonisolated static func facts(album: String?, duration: TimeInterval?) -> String {
        var parts: [String] = []
        if let album, !album.isEmpty { parts.append(album) }
        if let duration { parts.append(PlayLengthText.text(duration)) }
        return parts.joined(separator: " · ")
    }
}

extension SongPreviewCard where Artwork == CoverArt {
    init(song: Song) {
        self.init(
            title: song.title, subtitle: song.artistName,
            facts: Self.facts(album: song.albumTitle, duration: song.duration)
        ) {
            CoverArt(artwork: song.artwork, songID: song.id.rawValue, side: Self.artworkSide, radius: 10)
        }
    }
}

extension SongPreviewCard where Artwork == SavedSongArtwork {
    init(saved: SavedSong) {
        let markers = (saved.markers ?? []).count
        var facts = "Saved at \(saved.percent)%"
        if markers > 0 { facts += " · \(markers) \(markers == 1 ? "marker" : "markers")" }
        self.init(title: saved.title, subtitle: saved.artistName, facts: facts) {
            SavedSongArtwork(song: saved, side: Self.artworkSide)
        }
    }
}

#Preview("Catalog song") {
    SongPreviewCard(
        title: "Little Wing", subtitle: "Jimi Hendrix",
        facts: SongPreviewCard<Color>.facts(album: "Axis: Bold as Love", duration: 145)
    ) {
        Color.orange.frame(width: 72, height: 72).clipShape(.rect(cornerRadius: 10))
    }
}

#Preview("Saved song") {
    let container = try! AppSchema.inMemoryContainer()
    let song = SavedSong.save(songID: "1", title: "Blackbird", artistName: "The Beatles", artworkData: nil, speed: 0.75, in: container.mainContext)
    return SongPreviewCard(saved: song)
        .modelContainer(container)
}
#endif
