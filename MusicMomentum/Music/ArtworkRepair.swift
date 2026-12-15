//
//  ArtworkRepair.swift
//  MusicMomentum
//

import Foundation
import MusicKit
import SwiftData

/// Swaps device-local library artwork for the catalog's, so a song saved
/// from one device's library shows its cover on the others. Whichever device
/// runs it first writes the catalog artwork, and sync carries it everywhere.
///
/// Only a device with the song in its library knows which album it's from, so
/// that one also finds the release on that album for the others to load, and
/// corrects a cover taken from the wrong one.
enum ArtworkRepair {
    /// The cover each library song was last checked with on this device, so
    /// an import doesn't look every song up again, and a cover changed
    /// elsewhere since is checked afresh.
    private static let checkedKey = "checkedReleases"

    static func run(in context: ModelContext) async {
        guard MusicAuthorization.currentStatus == .authorized,
              let all = try? context.fetch(FetchDescriptor<SavedSong>())
        else { return }
        var checked = UserDefaults.standard.dictionary(forKey: checkedKey) as? [String: String] ?? [:]
        let unsettled = all.filter { song in
            guard let catalogID = song.catalogID else { return false }
            guard let cover = song.coverAddress else { return true }
            return song.songID != catalogID && checked[song.songID] != cover
        }
        guard !unsettled.isEmpty,
              let catalog = try? await catalogSongs(Set(unsettled.flatMap { [$0.catalogID, $0.releaseID].compactMap(\.self) }))
        else { return }
        let library = try? await librarySongs(Set(unsettled.map(\.songID)))

        for song in unsettled {
            let match = song.catalogID.flatMap { catalog[$0] }
            var release: Song?
            var isChecked = library != nil
            if let match, let album = library?[song.songID]?.albumTitle {
                do {
                    release = try await SongLookup.release(of: match, onAlbum: album)
                } catch {
                    isChecked = false
                }
            }
            // Deleted while a request was out.
            guard song.modelContext != nil, !song.isDeleted else { continue }
            if let release { SavedSong.setRelease(release.id.rawValue, for: song, in: context) }
            // Only the song's own album faults a cover that draws.
            if release != nil || song.coverAddress == nil,
               let artwork = (release ?? song.releaseID.flatMap { catalog[$0] } ?? match)?.artwork,
               artwork.webURL(side: 48)?.absoluteString != song.coverAddress,
               let data = try? JSONEncoder().encode(artwork) {
                SavedSong.setArtwork(data, for: song, in: context)
            }
            if isChecked { checked[song.songID] = song.coverAddress }
        }
        UserDefaults.standard.set(checked, forKey: checkedKey)
    }

    private static func catalogSongs(_ ids: Set<String>) async throws -> [String: Song] {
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

    private static func librarySongs(_ ids: Set<String>) async throws -> [String: Song] {
        var request = MusicLibraryRequest<Song>()
        request.filter(matching: \.id, memberOf: ids.map { MusicItemID($0) })
        return Dictionary(try await request.response().items.map { ($0.id.rawValue, $0) }) { first, _ in first }
    }
}

private extension SavedSong {
    var coverAddress: String? { artwork?.webURL(side: 48)?.absoluteString }
}
