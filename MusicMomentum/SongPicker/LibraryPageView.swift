//
//  LibraryPageView.swift
//  MusicMomentum
//

import MusicKit
import SwiftData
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
            layout: .artists,
            target: { .page(.artist($0, .library)) }
        ) {
            var request = MusicLibraryRequest<Artist>()
            request.sort(by: \.name, ascending: true)
            return try await request.response().items
        } row: { artist in
            #if os(macOS)
            PageTile(
                page: .artist(artist, .library), artwork: artist.artwork, title: artist.name,
                fallback: "music.microphone", isRound: true, initials: artist.initials
            )
            #else
            PickerLink(LibraryPage.artist(artist, .library)) {
                ArtistRow(artist: artist)
            }
            #endif
        }
    }

    private func albumsGrid(by artist: Artist) -> some View {
        PagedLibraryList(
            shelf: "albums",
            emptyTitle: "No albums yet",
            emptyMessage: "Nothing by this artist is in your library on this Apple ID.",
            layout: .covers,
            target: { .page(.album($0, .library)) }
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
            layout: .covers,
            target: { .page(.album($0, .catalog)) }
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
            layout: .covers,
            target: { .page(.album($0, .library)) }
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
            layout: .playlists,
            target: { .page(.playlist($0)) }
        ) {
            var request = MusicLibraryRequest<Playlist>()
            request.sort(by: \.name, ascending: true)
            return try await request.response().items
        } row: { playlist in
            #if os(macOS)
            PageTile(
                page: .playlist(playlist), artwork: playlist.artwork, title: playlist.name,
                subtitle: playlist.curatorName.flatMap { $0.isEmpty ? nil : $0 }, fallback: "music.note.list"
            )
            #else
            PickerLink(LibraryPage.playlist(playlist)) {
                PlaylistRow(playlist: playlist)
            }
            #endif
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
                .pickerRowInsets()
                .pickerRowWidth()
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
        PageTile(
            page: .album(album, source), artwork: album.artwork, title: album.title,
            subtitle: subtitle, fallback: "square.stack", side: side
        )
    }
}

/// A cover that opens a page, ringed while the Mac's arrow keys are on it.
private struct PageTile: View {
    let page: LibraryPage
    let artwork: Artwork?
    let title: String
    var subtitle: String?
    let fallback: String
    var side: CGFloat?
    var isRound = false
    var initials: String?

    @Environment(\.pickedSong) private var picked

    var body: some View {
        PickerLink(page) {
            CoverTile(
                artwork: artwork, title: title, subtitle: subtitle, fallback: fallback, side: side,
                isPicked: picked?.page == page, isRound: isRound, initials: initials
            )
        }
        .buttonStyle(.plain)
    }
}

#if os(macOS)
private extension Artist {
    /// The name's first two words', past a leading "The".
    var initials: String {
        SongSection.sortingName(name).split(separator: " ")
            .compactMap { $0.first { $0.isLetter || $0.isNumber } }
            .prefix(2)
            .map { $0.uppercased() }
            .joined()
    }
}
#endif

#if os(iOS)
private struct ArtistRow: View {
    let artist: Artist

    var body: some View {
        HStack(spacing: 12) {
            LibraryArtwork(artwork: artist.artwork, fallback: "music.microphone", isRound: true)
            Text(artist.name).lineLimit(1)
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

#endif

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

// MARK: - Previews

#if os(macOS)
/// `Artist` has no public initialiser, but decodes from Apple Music's JSON.
private func sampleArtists(_ names: [String]) -> [Artist] {
    let items = names.enumerated().map { index, name in
        ["id": "\(index)", "type": "artists", "attributes": ["name": name]] as [String: Any]
    }
    let data = try! JSONSerialization.data(withJSONObject: items)
    return try! JSONDecoder().decode([Artist].self, from: data)
}

#Preview("Artists, one picked", traits: .fixedLayout(width: 900, height: 460)) {
    let artists = sampleArtists([
        "Ada & the Static", "June Okafor", "The Kettle Lines", "Low Tide Club", "Mara Ellis", "Night Ferry Orchestra",
        "Otis Vale", "Paper Moons", "Quiet Harbour", "Rosa Lind",
    ])
    let navigator = PickerNavigator()
    let palette = ArtworkPalette(cover: OKLCH(red: 0.18, green: 0.42, blue: 0.45))
    return PagedLibraryList(
        shelf: "artists", emptyTitle: "", emptyMessage: "", layout: .artists,
        target: { .page(.artist($0, .library)) }
    ) {
        MusicItemCollection(artists)
    } row: { artist in
        PageTile(
            page: .artist(artist, .library), artwork: nil, title: artist.name,
            fallback: "music.microphone", isRound: true, initials: artist.initials
        )
    }
    .frame(width: 900, height: 460)
    .background(palette.searchShade)
    .pickerEnvironment(navigator)
    .modifier(ArtworkGround(palette: palette, isPlaying: false))
    .task {
        try? await Task.sleep(for: .milliseconds(300))
        _ = navigator.picked.move(.down)
        _ = navigator.picked.move(.down)
    }
}

private func sampleSongs(_ songs: [(title: String, artist: String, seconds: Int)]) -> [Song] {
    let items = songs.enumerated().map { index, song in
        [
            "id": "\(index)", "type": "songs",
            "attributes": [
                "name": song.title, "artistName": song.artist, "albumName": "Sample Album",
                "durationInMillis": song.seconds * 1000, "genreNames": ["Jazz"],
            ] as [String: Any],
        ] as [String: Any]
    }
    let data = try! JSONSerialization.data(withJSONObject: items)
    return try! JSONDecoder().decode([Song].self, from: data)
}

#Preview("Songs", traits: .fixedLayout(width: 1100, height: 460)) {
    let songs = sampleSongs([
        ("Blue Bossa", "Joe Henderson", 483), ("Copper Wire", "Ada & the Static", 201),
        ("Harbour Lights", "Mara Ellis", 244), ("Night Ferry", "Low Tide Club", 312),
        ("Paper Moons", "June Okafor", 187), ("Slow Burn Avenue", "The Kettle Lines", 266),
    ])
    let navigator = PickerNavigator()
    let palette = ArtworkPalette(cover: OKLCH(red: 0.18, green: 0.42, blue: 0.45))
    return PagedLibraryList(shelf: "songs", emptyTitle: "", emptyMessage: "", target: { .song($0) }) {
        MusicItemCollection(songs)
    } row: { song in
        SongPickerRow(song: song, onSelect: { _ in }) { SongRow(song: song, detail: .artistAndAlbum) }
    }
    .frame(width: 1100, height: 460)
    .background(palette.searchShade)
    .pickerEnvironment(navigator)
    .modifier(ArtworkGround(palette: palette, isPlaying: false))
    .modelContainer(try! AppSchema.inMemoryContainer())
    .task {
        try? await Task.sleep(for: .milliseconds(300))
        _ = navigator.picked.move(.down)
        _ = navigator.picked.move(.down)
    }
}
#endif
