//
//  LibraryPage.swift
//  MusicMomentum
//

import MusicKit

/// What the song picker's stack can push. Values rather than views, so the
/// picker owns the path: a search pops it, and Go to Album pushes onto it.
enum LibraryPage: Hashable {
    case recentlyPlayed, artists, albums, playlists, songs
    case artist(Artist, Source)
    /// All of an Apple Music artist's albums, past the artist page's shelf.
    case artistAlbums(Artist)
    case album(Album, Source)
    case playlist(Playlist)

    var title: String {
        switch self {
        case .recentlyPlayed: "Played in Music"
        case .artists: "Artists"
        case .albums, .artistAlbums: "Albums"
        case .playlists: "Playlists"
        case .songs: "Songs"
        case .artist(let artist, _): artist.name
        case .album(let album, _): album.title
        case .playlist(let playlist): playlist.name
        }
    }

    /// Your Library's top level.
    static let shelves: [LibraryPage] = [.artists, .albums, .playlists, .songs]

    var systemImage: String {
        switch self {
        case .artists, .artist: "music.microphone"
        case .albums, .artistAlbums, .album: "square.stack"
        case .playlists, .playlist: "music.note.list"
        case .songs, .recentlyPlayed: "music.note"
        }
    }

    /// `nil` for Played in Music, which is listening history, not a source.
    var source: Source? {
        switch self {
        case .recentlyPlayed: nil
        case .artist(_, let source), .album(_, let source): source
        case .artistAlbums: .catalog
        case .artists, .albums, .playlists, .songs, .playlist: .library
        }
    }

    /// A library artist's albums are the ones in the library, found by
    /// filtering; a catalog artist has top songs and albums of its own.
    enum Source: Hashable {
        case library, catalog

        /// The picker's section heading for the same source, as a pushed
        /// page's subtitle: an album or artist page looks the same either way.
        var name: String {
            switch self {
            case .library: "Your Library"
            case .catalog: "Apple Music"
            }
        }
    }
}
