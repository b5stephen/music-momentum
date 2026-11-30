//
//  SongRow.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

struct SongRow: View {
    let song: Song
    var detail: Detail = .artist

    /// What the second line says. An artist's page leaves out the artist, and
    /// a search adds the album, which tells recordings of one song apart.
    enum Detail {
        case artist, album, artistAndAlbum
    }

    #if os(macOS)
    /// The Mac's sidebar rows are 36pt, and the picker's rows sit beside them.
    static let artworkSide: CGFloat = 34
    #else
    static let artworkSide: CGFloat = 48
    #endif

    var body: some View {
        HStack(spacing: 12) {
            if let artwork = song.artwork {
                ArtworkImage(artwork, width: Self.artworkSide, height: Self.artworkSide)
                    .clipShape(.rect(cornerRadius: 6))
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .fill(.quaternary)
                    .frame(width: Self.artworkSide, height: Self.artworkSide)
                    .overlay { Image(systemName: "music.note").foregroundStyle(.secondary) }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(song.title)
                        .font(.body)
                        .lineLimit(1)
                    if song.contentRating == .explicit { ExplicitMark() }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            // Before the length, which every row has, so lengths line up.
            SavedSpeed(song: song)
            if let duration = song.duration {
                PlayLengthText(seconds: duration)
            }
        }
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        let album = song.albumTitle.flatMap { $0.isEmpty ? nil : $0 }
        switch detail {
        case .artist: return song.artistName
        case .album: return album ?? song.artistName
        case .artistAndAlbum:
            guard let album else { return song.artistName }
            return "\(song.artistName) — \(album)"
        }
    }
}
