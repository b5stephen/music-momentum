//
//  Song+CatalogID.swift
//  MusicMomentum
//

import Foundation
import MusicKit

nonisolated extension Song {
    /// The Apple Music catalog ID. For a catalog song that's `id`; for a
    /// library song `id` is a library ID (`i.…`) in a separate namespace, and
    /// the catalog ID has to be dug out of `playParameters`. `nil` for a
    /// self-imported track with no catalog counterpart.
    var catalogID: String? {
        playParameters.flatMap(PlayParameterIDs.init)?.catalogID
    }

    /// Whether `id` is a library ID, which decides whether the song's album
    /// and artist are looked up in the library or the catalog.
    var isLibraryItem: Bool {
        playParameters.flatMap(PlayParameterIDs.init)?.isLibrary == true || id.rawValue.hasPrefix("i.")
    }
}
