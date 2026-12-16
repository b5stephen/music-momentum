//
//  QuickResult.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit

/// A row of the quick results under the Mac's search field.
enum QuickResult: Identifiable {
    case resume(MacSongSearch.Place)
    case saved(SavedSong)
    case song(Song)
    case album(Album)
    case artist(Artist)
    /// One of Your Library's shelves, a tile beside `browse`.
    case shelf(LibraryPage)
    case browse
    case showAll

    /// A song's ID whichever group it's in, so the highlight stays on it.
    var id: String {
        switch self {
        case .resume: "resume"
        case .saved(let saved): saved.songID
        case .song(let song): song.id.rawValue
        case .album(let album): "album-" + album.id.rawValue
        case .artist(let artist): "artist-" + artist.id.rawValue
        case .shelf(let page): "shelf-" + page.title
        case .browse: "browse"
        case .showAll: "showAll"
        }
    }

    /// Drawn side by side on one line, which ← and → move along.
    var isTile: Bool {
        switch self {
        case .shelf, .browse: true
        default: false
        }
    }
}
#endif
