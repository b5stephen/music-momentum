//
//  AlbumRepair.swift
//  MusicMomentum
//

import MusicKit
import SwiftData

/// Fills in the album of songs saved before it was kept. Any device can answer
/// for a song saved from the catalog or with a known release; for the rest only
/// one with the song in its library can, and sync carries it to the others.
enum AlbumRepair {
    /// Songs the catalog has been asked about since launch, so an import
    /// doesn't ask again for one it no longer has.
    private static var asked: Set<String> = []

    static func run(in context: ModelContext) async {
        guard MusicAuthorization.currentStatus == .authorized,
              let all = try? context.fetch(FetchDescriptor<SavedSong>())
        else { return }
        let missing = all.filter { $0.albumTitle == nil }
        guard !missing.isEmpty else { return }

        // Never the library for a catalog ID: its copy may be another album's.
        let fromLibrary = Set(missing.filter { $0.songID != $0.catalogID }.map(\.songID))
        let library = fromLibrary.isEmpty ? [:] : (try? await SongLookup.librarySongs(fromLibrary)) ?? [:]
        let wanted = Set(missing.filter { library[$0.songID] == nil }.compactMap(\.ownCatalogID)).subtracting(asked)
        var catalog: [String: Song] = [:]
        if !wanted.isEmpty, let found = try? await SongLookup.catalogSongs(wanted) {
            catalog = found
            asked.formUnion(wanted)
        }

        for song in missing {
            // Deleted, or filled in by a sync, while a request was out.
            guard song.modelContext != nil, !song.isDeleted, song.albumTitle == nil,
                  let album = (library[song.songID] ?? song.ownCatalogID.flatMap { catalog[$0] })?.albumTitle,
                  !album.isEmpty
            else { continue }
            SavedSong.setAlbum(album, for: song, in: context)
        }
    }
}

private extension SavedSong {
    /// The catalog's ID for the saved album's copy; `catalogID` alone may be
    /// another album's.
    var ownCatalogID: String? { songID == catalogID ? songID : releaseID }
}
