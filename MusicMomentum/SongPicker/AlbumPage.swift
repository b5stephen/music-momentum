//
//  AlbumPage.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// An album's tracks under its cover. Every track shares the cover and,
/// mostly, the artist, so rows carry the track number and length instead.
struct AlbumPage: View {
    let album: Album
    let source: LibraryPage.Source
    let onSelect: (Song) -> Void

    /// Loaded with the tracks, for the header's link to the artist.
    @State private var artist: Artist?

    var body: some View {
        PagedLibraryList(
            shelf: "tracks",
            emptyTitle: "No tracks here",
            emptyMessage: "This album has nothing in it to play.",
            target: { (track: Track) in if case .song(let song) = track { .song(song) } else { nil } }
        ) {
            let detailed = switch source {
            case .library: try await album.with([.tracks, .artists], preferredSource: .library)
            case .catalog: try await album.with([.tracks, .artists])
            }
            artist = detailed.artists?.first
            return detailed.tracks ?? []
        } header: {
            PageHeader(
                artwork: album.artwork,
                fallback: "square.stack",
                title: album.title,
                byline: album.artistName,
                bylinePage: artist.map { .artist($0, source) },
                detail: detail
            )
        } row: { track in
            // Music videos are greyed out rather than hidden so track numbers
            // don't appear to skip.
            if case .song(let song) = track {
                SongPickerRow(song: song, onSelect: onSelect) {
                    AlbumTrackRow(track: track, albumArtist: album.artistName)
                }
            } else {
                Button {} label: {
                    AlbumTrackRow(track: track, albumArtist: album.artistName)
                }
                .buttonStyle(.plain)
                .disabled(true)
                .pickerRowInsets()
                .pickerRowWidth()
            }
        }
    }

    private var detail: String? {
        var parts: [String] = []
        if let genre = album.genreNames.first(where: { $0 != "Music" }) { parts.append(genre) }
        if let year = album.releaseYear { parts.append(year) }
        // A library album counts the whole album's tracks, not the few added.
        if source == .catalog, album.trackCount > 0 { parts.append("\(album.trackCount) \(album.trackCount == 1 ? "song" : "songs")") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

private struct AlbumTrackRow: View {
    let track: Track
    let albumArtist: String

    var body: some View {
        HStack(spacing: 12) {
            Text(track.trackNumber.map(String.init) ?? "")
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 24, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(track.title).lineLimit(1)
                    if case .song(let song) = track, song.contentRating == .explicit { ExplicitMark() }
                }
                // A compilation's tracks name their own artists.
                if let byline {
                    Text(byline)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if case .song(let song) = track { SavedSpeed(song: song) }
            if let duration = track.duration { PlayLengthText(seconds: duration) }
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
    }

    private var byline: String? {
        guard case .song = track else { return "Music video" }
        return track.artistName == albumArtist ? nil : track.artistName
    }
}
