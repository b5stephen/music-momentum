//
//  PickerNavigator.swift
//  MusicMomentum
//

import Foundation
import MusicKit
import Observation
import SwiftUI

/// The song picker's stack, so a song's Go to Album or Go to Artist can push
/// onto it from any row, and a search can pop it.
@MainActor @Observable
final class PickerNavigator {
    var path: [LibraryPage] = []
    /// What a Go to … or Open in Music couldn't do, for the picker's alert.
    var failure: String?

    func goToAlbum(of song: Song) async {
        let source = song.source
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
        let source = song.source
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

    /// A library song has no `url`, so its catalog twin's is used; a song
    /// imported into the library with no Apple Music match has none at all.
    func musicURL(for song: Song) async -> URL? {
        var url = song.url
        if url == nil, let catalogID = song.catalogID {
            url = try? await SongLookup.catalogItem(id: catalogID)?.url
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

private extension Song {
    var source: LibraryPage.Source { isLibraryItem ? .library : .catalog }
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
