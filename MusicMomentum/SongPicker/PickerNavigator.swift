//
//  PickerNavigator.swift
//  MusicMomentum
//

import Foundation
import MusicKit
import Observation
import SwiftUI

/// The song picker's stack and search, so a song's Go to Album or Go to
/// Artist can push onto it from any row, and a search can pop it. The Search
/// tab's one lives in `RootTabView`, so its place survives switching tabs and
/// rotating in and out of the floating layout; each sheet has its own.
@MainActor @Observable
final class PickerNavigator {
    var path: [LibraryPage] = [] {
        // At once, so Return can't reach a row of the page just left while
        // the next one loads.
        didSet { if path != oldValue { picked.setLines([]) } }
    }
    var searchTerm = ""
    let picked = PickedSong()
    /// What a Go to … or Open in Music couldn't do, for the picker's alert.
    var failure: String?

    var isSearching: Bool {
        !searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func goToAlbum(of song: Song) async {
        let (song, source) = await browsable(song)
        do {
            let detailed = try await song.with([.albums], preferredSource: source.property)
            guard let album = detailed.albums?.first else {
                failure = "\u{201C}\(song.title)\u{201D} has no album to show."
                return
            }
            path.append(.album(album, source))
        } catch {
            failure = error.localizedDescription
        }
    }

    /// The first artist, as Music's Go to Artist does for a song with several.
    func goToArtist(of song: Song) async {
        let (song, source) = await browsable(song)
        do {
            let detailed = try await song.with([.artists], preferredSource: source.property)
            guard let artist = detailed.artists?.first else {
                failure = "Couldn't find \(song.artistName)."
                return
            }
            path.append(.artist(artist, source))
        } catch {
            failure = error.localizedDescription
        }
    }

    /// The Apple Music twin of a library song, so its album page has every
    /// track and its artist every album, not only what's been added to the
    /// library. A song imported with no Apple Music match, or a catalog out of
    /// reach, falls back to the library's own album and artist.
    private func browsable(_ song: Song) async -> (Song, LibraryPage.Source) {
        guard song.isLibraryItem else { return (song, .catalog) }
        if let catalogID = song.catalogID,
           let twin = try? await SongLookup.catalogItem(id: catalogID) {
            return (twin, .catalog)
        }
        return (song, .library)
    }

    /// A library song has no `url`, so its catalog twin's is used; a song
    /// imported into the library with no Apple Music match has none at all.
    /// Throws when Apple Music can't be reached, which isn't the same answer.
    func musicURL(for song: Song) async throws -> URL? {
        var url = song.url
        if url == nil, let catalogID = song.catalogID {
            url = try await SongLookup.catalogItem(id: catalogID)?.url
        }
        #if os(macOS)
        // An https link opens the browser on the Mac; this scheme opens Music.
        if let link = url?.absoluteString, link.hasPrefix("https://") {
            url = URL(string: "music://" + link.dropFirst("https://".count))
        }
        #endif
        return url
    }
}

private extension LibraryPage.Source {
    var property: MusicPropertySource {
        switch self {
        case .library: .library
        case .catalog: .catalog
        }
    }
}

extension EnvironmentValues {
    /// `nil` outside a picker, which hides the rows' Go to … items.
    @Entry var pickerNavigator: PickerNavigator?
}
