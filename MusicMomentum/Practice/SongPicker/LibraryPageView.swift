//
//  LibraryPageView.swift
//  MusicMomentum
//

import MusicKit
import SwiftUI

/// A page pushed onto the song picker's stack, from Your Library, from another
/// page or from a song's Go to Album or Go to Artist.
struct LibraryPageView: View {
    let page: LibraryPage
    let onSelect: (Song) -> Void

    var body: some View {
        switch page {
        case .recentlyPlayed: recentlyPlayedList
        case .artists: artistsList
        case .albums: albumsList
        case .playlists: playlistsList
        case .songs: songsList
        case .artist(let artist, .library): albumsList(by: artist)
        case .artist(let artist, .catalog): CatalogArtistPage(artist: artist, onSelect: onSelect)
        case .album(let album, let source): trackList(of: album, from: source)
        case .playlist(let playlist): trackList(of: playlist)
        }
    }

    /// Practice in this app leaves no listening history
    /// (`affectsListeningHistory`), so this is what was played in Music.
    private var recentlyPlayedList: some View {
        PagedLibraryList(
            title: "Played in Music",
            shelf: "recently played songs",
            emptyTitle: "Nothing played lately",
            emptyMessage: "Songs you play in Music on this Apple ID show up here.",
            // Its collection claims a next batch, but asking for it is a
            // fatal error inside MusicKit ("non decodable music item type"),
            // so it's one request of the most it allows.
            pages: false
        ) {
            var request = MusicRecentlyPlayedRequest<Song>()
            request.limit = 30
            return try await request.response().items
        } row: { song in
            SongPickerRow(song: song, onSelect: onSelect) {
                SongRow(song: song, showsAlbum: true)
            }
        }
    }

    private var artistsList: some View {
        PagedLibraryList(
            title: "Artists",
            subtitle: LibraryPage.Source.library.name,
            shelf: "artists",
            emptyTitle: "No artists yet",
            emptyMessage: "Artists you add to your library on this Apple ID show up here."
        ) {
            var request = MusicLibraryRequest<Artist>()
            request.sort(by: \.name, ascending: true)
            return try await request.response().items
        } row: { artist in
            NavigationLink(value: LibraryPage.artist(artist, .library)) {
                ArtistRow(artist: artist)
            }
        }
    }

    private func albumsList(by artist: Artist) -> some View {
        PagedLibraryList(
            title: artist.name,
            subtitle: LibraryPage.Source.library.name,
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Nothing by this artist is in your library on this Apple ID."
        ) {
            var request = MusicLibraryRequest<Album>()
            request.filter(matching: \.artists, contains: artist)
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } row: { album in
            NavigationLink(value: LibraryPage.album(album, .library)) {
                AlbumRow(album: album)
            }
        }
    }

    private var albumsList: some View {
        PagedLibraryList(
            title: "Albums",
            subtitle: LibraryPage.Source.library.name,
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Albums you add to your library on this Apple ID show up here."
        ) {
            var request = MusicLibraryRequest<Album>()
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } row: { album in
            NavigationLink(value: LibraryPage.album(album, .library)) {
                AlbumRow(album: album)
            }
        }
    }

    private var playlistsList: some View {
        PagedLibraryList(
            title: "Playlists",
            subtitle: LibraryPage.Source.library.name,
            shelf: "playlists",
            emptyTitle: "No playlists yet",
            emptyMessage: "Playlists you make or follow on this Apple ID show up here."
        ) {
            var request = MusicLibraryRequest<Playlist>()
            request.sort(by: \.name, ascending: true)
            return try await request.response().items
        } row: { playlist in
            NavigationLink(value: LibraryPage.playlist(playlist)) {
                PlaylistRow(playlist: playlist)
            }
        }
    }

    private var songsList: some View {
        PagedLibraryList(
            title: "Songs",
            subtitle: LibraryPage.Source.library.name,
            shelf: "songs",
            emptyTitle: "No songs yet",
            emptyMessage: "Songs you add to your library on this Apple ID show up here."
        ) {
            var request = MusicLibraryRequest<Song>()
            request.sort(by: \.title, ascending: true)
            return try await request.response().items
        } row: { song in
            SongPickerRow(song: song, onSelect: onSelect) {
                SongRow(song: song, showsAlbum: true)
            }
        }
    }

    private func trackList(of album: Album, from source: LibraryPage.Source) -> some View {
        trackList(title: album.title, subtitle: source.name) {
            switch source {
            case .library: try await album.with([.tracks], preferredSource: .library).tracks ?? []
            case .catalog: try await album.with([.tracks]).tracks ?? []
            }
        }
    }

    private func trackList(of playlist: Playlist) -> some View {
        trackList(title: playlist.name, subtitle: LibraryPage.Source.library.name) {
            try await playlist.with([.tracks], preferredSource: .library).tracks ?? []
        }
    }

    private func trackList(
        title: String,
        subtitle: String,
        load: @escaping () async throws -> MusicItemCollection<Track>
    ) -> some View {
        PagedLibraryList(
            title: title,
            subtitle: subtitle,
            shelf: "tracks",
            emptyTitle: "No tracks here",
            emptyMessage: "This one has nothing in it to play.",
            load: load
        ) { track in
            // Music videos are greyed out rather than hidden so track numbers
            // don't appear to skip.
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

// MARK: - Apple Music artist

/// An artist from Apple Music, whose albums aren't in the library, so it's
/// their top songs and albums from the catalog, as Music's artist page is.
private struct CatalogArtistPage: View {
    let artist: Artist
    let onSelect: (Song) -> Void

    @State private var loaded: Artist?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let errorMessage {
                ContentUnavailableView(
                    "Couldn't load \(artist.name)",
                    systemImage: "exclamationmark.triangle",
                    description: Text(errorMessage)
                )
            } else if let loaded {
                List {
                    if let songs = loaded.topSongs, !songs.isEmpty {
                        Section("Top Songs") {
                            ForEach(songs) { song in
                                SongPickerRow(song: song, onSelect: onSelect) {
                                    SongRow(song: song, showsAlbum: true)
                                }
                            }
                        }
                    }
                    if let albums = loaded.albums, !albums.isEmpty {
                        Section("Albums") {
                            ForEach(albums) { album in
                                NavigationLink(value: LibraryPage.album(album, .catalog)) {
                                    AlbumRow(album: album)
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
            } else {
                List(0..<5, id: \.self) { index in
                    SkeletonRow()
                        .opacity(1 - Double(index) * 0.18)
                        .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .allowsHitTesting(false)
                .accessibilityLabel("Loading \(artist.name)")
            }
        }
        .navigationTitle(artist.name)
        .navigationSubtitle(LibraryPage.Source.catalog.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            guard loaded == nil else { return }
            do {
                loaded = try await artist.with([.topSongs, .albums])
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Paging

/// Loads a `MusicItemCollection` a batch at a time, and owns the loading,
/// empty and failure states.
private struct PagedLibraryList<Item: MusicItem & Identifiable, Row: View>: View {
    let title: String
    /// `nil` for Played in Music, which is listening history, not a source.
    var subtitle: String?
    /// Plural, lower case: "Couldn't load your albums".
    let shelf: String
    let emptyTitle: String
    let emptyMessage: String
    /// False for a collection whose `nextBatch()` can't be trusted.
    var pages = true
    let load: () async throws -> MusicItemCollection<Item>
    @ViewBuilder let row: (Item) -> Row

    /// `nil` until the first batch lands, as distinct from empty.
    @State private var items: MusicItemCollection<Item>?
    @State private var errorMessage: String?
    @State private var isLoadingMore = false

    var body: some View {
        Group {
            if let errorMessage {
                ContentUnavailableView {
                    Label("Couldn't load your \(shelf)", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Try Again") {
                        self.errorMessage = nil
                        Task { await loadFirstBatch() }
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                }
            } else if let items {
                if items.isEmpty {
                    ContentUnavailableView(
                        emptyTitle,
                        systemImage: "music.note",
                        description: Text(emptyMessage)
                    )
                } else {
                    List {
                        ForEach(items) { row($0) }
                        if pages, items.hasNextBatch {
                            // Rows are built lazily, so this only fetches once
                            // the user scrolls to it.
                            VStack(spacing: 12) {
                                SkeletonRow().opacity(0.5)
                                SkeletonRow().opacity(0.25)
                            }
                            .listRowSeparator(.hidden)
                            .task(id: items.count) { await loadMore() }
                        }
                    }
                    .listStyle(.plain)
                }
            } else {
                List(0..<5, id: \.self) { index in
                    SkeletonRow()
                        .opacity(1 - Double(index) * 0.18)
                        .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .allowsHitTesting(false)
                .accessibilityLabel("Loading \(shelf)")
            }
        }
        .navigationTitle(title)
        .navigationSubtitle(subtitle ?? "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await loadFirstBatch() }
    }

    private func loadFirstBatch() async {
        guard items == nil else { return }
        do {
            items = try await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard pages, let current = items, current.hasNextBatch, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            if let next = try await current.nextBatch() {
                items? += next
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Same metrics as the real rows, so nothing moves when content arrives.
private struct SkeletonRow: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 7) {
                bar(span: 6)
                bar(span: 4)
                    .opacity(0.6)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private func bar(span: Int) -> some View {
        Capsule()
            .fill(.quaternary)
            .frame(height: 11)
            .containerRelativeFrame(.horizontal, count: 10, span: span, spacing: 0)
    }
}

// MARK: - Rows

private struct ArtistRow: View {
    let artist: Artist

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: artist.artwork, fallback: "music.microphone")
            Text(artist.name).lineLimit(1)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct AlbumRow: View {
    let album: Album

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: album.artwork, fallback: "square.stack")
            VStack(alignment: .leading, spacing: 2) {
                Text(album.title).lineLimit(1)
                Text(album.artistName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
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
                Text(track.isSong ? track.artistName : "Music video")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

private struct LibraryArtwork: View {
    let artwork: Artwork?
    let fallback: String

    var body: some View {
        if let artwork {
            ArtworkImage(artwork, width: 48, height: 48)
                .clipShape(.rect(cornerRadius: 6))
        } else {
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary)
                .frame(width: 48, height: 48)
                .overlay { Image(systemName: fallback).foregroundStyle(.secondary) }
        }
    }
}

private extension Track {
    var isSong: Bool {
        if case .song = self { return true }
        return false
    }
}

// MARK: - Previews

private func albumsPreview(
    load: @escaping () async throws -> MusicItemCollection<Album>
) -> some View {
    NavigationStack {
        PagedLibraryList(
            title: "Albums",
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Albums you add to your library on this Apple ID show up here.",
            load: load
        ) { album in
            AlbumRow(album: album)
        }
    }
}

#Preview("Loading") {
    albumsPreview {
        try await Task.sleep(for: .seconds(600))
        return []
    }
}

#Preview("Empty") {
    albumsPreview { [] }
}

#Preview("Failed") {
    albumsPreview { throw URLError(.notConnectedToInternet) }
}
