//
//  LibraryPageView.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// A page pushed onto the song picker's stack, from Your Library, from
/// another page or from a song's Go to Album or Go to Artist.
struct LibraryPageView: View {
    let page: LibraryPage
    let onSelect: (Song) -> Void

    var body: some View {
        #if os(iOS)
        content
            .navigationTitle(page.title)
            .navigationSubtitle(page.source?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
        #else
        // `PickerPageBar` is the Mac's title and back button, and
        // `pickerDestinations` hides the sheet's toolbar.
        content
        #endif
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .recentlyPlayed: recentlyPlayedList
        case .artists: artistsList
        case .albums: albumsGrid
        case .playlists: playlistsList
        case .songs: songsList
        case .artist(let artist, .library): albumsGrid(by: artist)
        case .artist(let artist, .catalog): CatalogArtistPage(artist: artist, onSelect: onSelect)
        case .artistAlbums(let artist): catalogAlbumsGrid(by: artist)
        case .album(let album, let source): AlbumPage(album: album, source: source, onSelect: onSelect)
        case .playlist(let playlist): trackList(of: playlist)
        }
    }

    /// Practice in this app leaves no listening history
    /// (`affectsListeningHistory`), so this is what was played in Music.
    private var recentlyPlayedList: some View {
        PagedLibraryList(
            shelf: "recently played songs",
            emptyTitle: "Nothing played lately",
            emptyMessage: "Songs you play in Music on this Apple ID show up here.",
            // Its collection claims a next batch, but asking for it is a
            // fatal error inside MusicKit ("non decodable music item type"),
            // so it's one request of the most it allows.
            pages: false,
            target: { .song($0) }
        ) {
            var request = MusicRecentlyPlayedRequest<Song>()
            request.limit = 30
            return try await request.response().items
        } row: { song in
            SongPickerRow(song: song, onSelect: onSelect) {
                SongRow(song: song, detail: .artistAndAlbum)
            }
        }
    }

    private var artistsList: some View {
        PagedLibraryList(
            shelf: "artists",
            emptyTitle: "No artists yet",
            emptyMessage: "Artists you add to your library on this Apple ID show up here.",
            target: { .page(.artist($0, .library)) }
        ) {
            var request = MusicLibraryRequest<Artist>()
            request.sort(by: \.name, ascending: true)
            return try await request.response().items
        } row: { artist in
            PickerLink(LibraryPage.artist(artist, .library)) {
                ArtistRow(artist: artist)
            }
            .pickerRowWidth()
        }
    }

    private func albumsGrid(by artist: Artist) -> some View {
        PagedLibraryList(
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Nothing by this artist is in your library on this Apple ID.",
            layout: .covers
        ) {
            var request = MusicLibraryRequest<Album>()
            request.filter(matching: \.artists, contains: artist)
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } header: {
            PageHeader(artwork: artist.artwork, fallback: "music.microphone", isRound: true, title: artist.name)
        } row: { album in
            AlbumTile(album: album, source: .library, subtitle: album.releaseYear)
        }
    }

    private func catalogAlbumsGrid(by artist: Artist) -> some View {
        PagedLibraryList(
            shelf: "albums",
            emptyTitle: "No albums",
            emptyMessage: "Apple Music has no albums by \(artist.name).",
            layout: .covers
        ) {
            try await artist.with([.albums]).albums ?? []
        } row: { album in
            AlbumTile(album: album, source: .catalog, subtitle: album.releaseYear)
        }
    }

    private var albumsGrid: some View {
        PagedLibraryList(
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Albums you add to your library on this Apple ID show up here.",
            layout: .covers
        ) {
            var request = MusicLibraryRequest<Album>()
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } row: { album in
            AlbumTile(album: album, source: .library, subtitle: album.artistName)
        }
    }

    private var playlistsList: some View {
        PagedLibraryList(
            shelf: "playlists",
            emptyTitle: "No playlists yet",
            emptyMessage: "Playlists you make or follow on this Apple ID show up here.",
            target: { .page(.playlist($0)) }
        ) {
            var request = MusicLibraryRequest<Playlist>()
            request.sort(by: \.name, ascending: true)
            return try await request.response().items
        } row: { playlist in
            PickerLink(LibraryPage.playlist(playlist)) {
                PlaylistRow(playlist: playlist)
            }
            .pickerRowWidth()
        }
    }

    private var songsList: some View {
        PagedLibraryList(
            shelf: "songs",
            emptyTitle: "No songs yet",
            emptyMessage: "Songs you add to your library on this Apple ID show up here.",
            target: { .song($0) }
        ) {
            var request = MusicLibraryRequest<Song>()
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } row: { song in
            SongPickerRow(song: song, onSelect: onSelect) {
                SongRow(song: song, detail: .artistAndAlbum)
            }
        }
    }

    /// A playlist's tracks come from many albums, so unlike an album's they
    /// keep their covers.
    private func trackList(of playlist: Playlist) -> some View {
        PagedLibraryList(
            shelf: "tracks",
            emptyTitle: "No tracks here",
            emptyMessage: "This playlist has nothing in it to play.",
            target: { (track: Track) in if case .song(let song) = track { .song(song) } else { nil } }
        ) {
            try await playlist.with([.tracks], preferredSource: .library).tracks ?? []
        } header: {
            PageHeader(
                artwork: playlist.artwork,
                fallback: "music.note.list",
                title: playlist.name,
                byline: playlist.curatorName.flatMap { $0.isEmpty ? nil : $0 }
            )
        } row: { track in
            // Music videos are greyed out rather than hidden, as on an album.
            if case .song(let song) = track {
                SongPickerRow(song: song, onSelect: onSelect) {
                    SongRow(song: song)
                }
            } else {
                Button {} label: {
                    TrackRow(track: track)
                }
                .buttonStyle(.plain)
                .disabled(true)
            }
        }
    }
}

extension Album {
    var releaseYear: String? {
        releaseDate?.formatted(.dateTime.year())
    }
}

// MARK: - Rows

/// An album in a grid or shelf, opening its page.
struct AlbumTile: View {
    let album: Album
    let source: LibraryPage.Source
    var subtitle: String?
    var side: CGFloat?

    var body: some View {
        PickerLink(LibraryPage.album(album, source)) {
            CoverTile(artwork: album.artwork, title: album.title, subtitle: subtitle, fallback: "square.stack", side: side)
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    /// A Mac song row's, so the highlight and the covers line up with one's.
    func linkRowInsets() -> some View {
        #if os(macOS)
        padding(.vertical, 2).padding(.horizontal, 6)
        #else
        self
        #endif
    }
}

private struct ArtistRow: View {
    let artist: Artist

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: artist.artwork, fallback: "music.microphone", isRound: true)
            Text(artist.name).lineLimit(1)
            Spacer(minLength: 0)
        }
        .linkRowInsets()
        .contentShape(Rectangle())
    }
}

private struct PlaylistRow: View {
    let playlist: Playlist

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: playlist.artwork, fallback: "music.note.list")
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name).lineLimit(1)
                if let curator = playlist.curatorName, !curator.isEmpty {
                    Text(curator)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .linkRowInsets()
        .contentShape(Rectangle())
    }
}

private struct TrackRow: View {
    let track: Track

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: track.artwork, fallback: "music.note")
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).lineLimit(1)
                Text("Music video")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

/// Artists are round, as everywhere in Music; a square made one look like
/// an album.
private struct LibraryArtwork: View {
    let artwork: Artwork?
    let fallback: String
    var isRound = false

    var body: some View {
        Group {
            if let artwork {
                ArtworkImage(artwork, width: SongRow.artworkSide, height: SongRow.artworkSide)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay { Image(systemName: fallback).foregroundStyle(.secondary) }
            }
        }
        .frame(width: SongRow.artworkSide, height: SongRow.artworkSide)
        .clipShape(isRound ? AnyShape(.circle) : AnyShape(.rect(cornerRadius: 6)))
    }
}
