//
//  SongLookup.swift
//  MusicMomentum
//

import MusicKit

/// Turns a stored song ID back into a `Song`, for the player or to borrow a
/// library song's catalog cover.
enum SongLookup {
    /// Tries the library ID first, then the catalog ID: removing a song from
    /// the library orphans its library ID for good, and only the catalog ID
    /// survives that.
    ///
    /// Asked for a catalog ID, the library answers with any copy Apple matches
    /// to it, even from another album: Toto IV's Africa came back as The
    /// Essential Toto's, with that song's cover, speed and markers. Such a
    /// copy is used only from the same album, or when the catalog is out of
    /// reach.
    static func song(libraryID: String, catalogID: String?) async throws -> Song? {
        let copies = try await libraryItems(id: libraryID)
        if let copy = copies.first {
            guard copy.id.rawValue != libraryID, let original = try? await catalogItem(id: libraryID) else { return copy }
            return AlbumMatch.index(of: original.albumTitle ?? "", in: copies.map(\.albumTitle)).map { copies[$0] } ?? original
        }
        guard let catalogID else { return nil }
        return try await catalogItem(id: catalogID)
    }

    /// Needs no developer token, so it works where the catalog is out of reach.
    private static func libraryItems(id: String) async throws -> [Song] {
        var request = MusicLibraryRequest<Song>()
        request.filter(matching: \.id, equalTo: MusicItemID(id))
        return Array(try await request.response().items)
    }

    /// A 404 is the answer, not a failure: the ID belongs to the other
    /// namespace or the track has been pulled.
    static func catalogItem(id: String) async throws -> Song? {
        let request = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID(id))
        do {
            return try await request.response().items.first
        } catch let error as MusicDataRequest.Error where error.status == 404 {
            return nil
        }
    }

    /// This device's own copy from the saved album if it has one, under
    /// whichever ID, since a library ID from another device doesn't resolve
    /// here. Then the catalog's release on that album, then Apple's match,
    /// which can be on another one.
    static func song(saved: SavedSong) async throws -> Song? {
        let (songID, matchID, releaseID) = (saved.songID, saved.catalogID, saved.releaseID)
        guard let album = saved.albumTitle else {
            if let releaseID, releaseID != matchID, let song = try await song(libraryID: songID, catalogID: releaseID) {
                return song
            }
            return try await song(libraryID: songID, catalogID: matchID)
        }

        var fromAnotherAlbum: Song?
        for id in [songID, matchID, releaseID].compactMap(\.self) {
            let copies = try await libraryItems(id: id)
            if let own = copies.first(where: { $0.id.rawValue == songID }) { return own }
            if let index = AlbumMatch.index(of: album, in: copies.map(\.albumTitle)) { return copies[index] }
            fromAnotherAlbum = fromAnotherAlbum ?? copies.first
        }
        do {
            for id in songID == matchID ? [songID] : [releaseID, matchID].compactMap(\.self) {
                if let song = try await catalogItem(id: id) { return song }
            }
        } catch {
            // The right recording beats nothing with Apple Music out of reach.
            guard let fromAnotherAlbum else { throw error }
            return fromAnotherAlbum
        }
        return fromAnotherAlbum
    }

    /// The catalog has a recording once per album it's on, and the one Apple
    /// matches a library song to can be on another album, with another cover:
    /// Africa from The Essential Toto is matched to Toto IV. `nil` when no
    /// release is on `album`.
    static func release(of song: Song, onAlbum album: String) async throws -> Song? {
        if AlbumMatch.index(of: album, in: [song.albumTitle]) != nil { return song }
        guard let isrc = song.isrc else { return nil }
        let releases = Array(try await MusicCatalogResourceRequest<Song>(matching: \.isrc, equalTo: isrc).response().items)
        return AlbumMatch.index(of: album, in: releases.map(\.albumTitle)).map { releases[$0] }
    }

    static func catalogSongs(_ ids: Set<String>) async throws -> [String: Song] {
        var found: [String: Song] = [:]
        // Apple Music takes at most 300 IDs at a time.
        let ids = Array(ids)
        for start in stride(from: 0, to: ids.count, by: 300) {
            let batch = ids[start..<min(start + 300, ids.count)].map { MusicItemID($0) }
            for song in try await MusicCatalogResourceRequest<Song>(matching: \.id, memberOf: batch).response().items {
                found[song.id.rawValue] = song
            }
        }
        return found
    }

    static func librarySongs(_ ids: Set<String>) async throws -> [String: Song] {
        var request = MusicLibraryRequest<Song>()
        request.filter(matching: \.id, memberOf: ids.map { MusicItemID($0) })
        return Dictionary(try await request.response().items.map { ($0.id.rawValue, $0) }) { first, _ in first }
    }
}
