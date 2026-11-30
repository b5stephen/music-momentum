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
    case album(Album, Source)
    case playlist(Playlist)

    /// A library artist's albums are the ones in the library, found by
    /// filtering; a catalog artist has top songs and albums of its own.
    enum Source: Hashable {
        case library, catalog
    }
}
