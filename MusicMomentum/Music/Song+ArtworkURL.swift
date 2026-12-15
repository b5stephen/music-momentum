//
//  Song+ArtworkURL.swift
//  MusicMomentum
//

import Foundation
import MusicKit

extension Song {
    /// A library song borrows its catalog counterpart's cover. `nil` when
    /// neither can be downloaded.
    func downloadableArtworkURL(side: Int) async -> URL? {
        if let url = artwork?.webURL(side: side) { return url }
        guard let catalogID, let catalogSong = try? await SongLookup.catalogItem(id: catalogID) else { return nil }
        var release: Song?
        if let albumTitle { release = try? await SongLookup.release(of: catalogSong, onAlbum: albumTitle) }
        return (release?.artwork ?? catalogSong.artwork)?.webURL(side: side)
    }
}
