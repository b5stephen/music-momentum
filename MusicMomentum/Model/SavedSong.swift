//
//  SavedSong.swift
//  MusicMomentum
//

import Foundation
import MusicKit
import SwiftData

/// A song on the practice list, with the speed it's practised at.
///
/// Title, artist and artwork are copied in so the list draws without asking
/// Apple Music. Artwork is the JSON-encoded `Artwork` rather than a URL:
/// `ArtworkImage` draws catalog and library-only covers alike and retries in a
/// way `AsyncImage` in a `List` doesn't — a row rebuilt mid-load under
/// `AsyncImage` sticks in a failure state that looks like loading.
///
/// `songID` is unique by convention only: CloudKit can't enforce `#Unique`,
/// so two devices saving the same song offline sync as two rows until
/// `mergeDuplicates` runs.
@Model
final class SavedSong {
    var songID: String = ""
    /// Stored separately because `songID` may be a library ID (`i.…`), which
    /// stops resolving the moment the user removes the song from their
    /// library. `nil` for a self-imported track with no catalog counterpart.
    var catalogID: String?
    /// The catalog ID of the release on the library song's own album, which
    /// `catalogID`, Apple's match for it, needn't be. Loaded in its place
    /// where the library ID doesn't resolve. `nil` until a device with the song
    /// in its library has looked, and when no release is on that album.
    var releaseID: String?
    var speed: Double = 1.0
    var title: String = ""
    var artistName: String = ""
    /// Which album's copy was saved. Apple gives copies on different albums one
    /// ID, so this is what tells a device's own copy from another's. `nil` on
    /// songs saved before it was kept, until `AlbumRepair` fills it in.
    var albumTitle: String?
    var artworkData: Data?
    /// Despite the name, when the user last changed the song or its markers;
    /// practice is `practicedAt`. It meant roughly this before practice got a
    /// field of its own, and renaming it would rename the CloudKit field that
    /// installed builds still sync.
    var lastPracticed: Date = Date.now
    /// When playback last started. `nil` until the song is first played.
    var practicedAt: Date?
    /// Optional because CloudKit requires every relationship to be.
    @Relationship(deleteRule: .cascade, inverse: \SongMarker.song)
    var markers: [SongMarker]? = []
    @Relationship(deleteRule: .cascade, inverse: \PracticeListEntry.song)
    var listEntries: [PracticeListEntry]? = []

    init(
        songID: String,
        catalogID: String? = nil,
        speed: Double,
        title: String = "",
        artistName: String = "",
        albumTitle: String? = nil,
        artworkData: Data? = nil,
        lastPracticed: Date = .now,
        practicedAt: Date? = nil
    ) {
        self.songID = songID
        self.catalogID = catalogID
        self.speed = speed
        self.title = title
        self.artistName = artistName
        self.albumTitle = albumTitle
        self.artworkData = artworkData
        self.lastPracticed = lastPracticed
        self.practicedAt = practicedAt
    }

    var percent: Int { Int((speed * 100).rounded()) }

    var artwork: Artwork? {
        guard let artworkData else { return nil }
        return try? JSONDecoder().decode(Artwork.self, from: artworkData)
    }
}

// MARK: - Storage

extension SavedSong {
    /// Falls back to the catalog ID because a library ID saved on one device
    /// doesn't resolve on another (a Mac looks up the iPhone's `i.…` ID and
    /// gets nothing), so the song loads from the catalog under its catalog ID.
    /// Matching on `songID` alone, the Mac showed saved songs as unsaved,
    /// without their markers, and saving one again duplicated it.
    static func find(songID: String, catalogID: String? = nil, albumTitle: String? = nil, in context: ModelContext) -> SavedSong? {
        let byID = FetchDescriptor<SavedSong>(predicate: #Predicate { $0.songID == songID })
        if let song = try? context.fetch(byID).first { return song }
        guard let catalogID else { return nil }
        let wanted: String? = catalogID
        let candidates = FetchDescriptor<SavedSong>(
            predicate: #Predicate { $0.songID == catalogID || $0.catalogID == wanted || $0.releaseID == wanted }
        )
        return try? context.fetch(candidates).best(songID: songID, catalogID: catalogID, albumTitle: albumTitle)
    }

    static func find(song: Song, in context: ModelContext) -> SavedSong? {
        find(songID: song.id.rawValue, catalogID: song.catalogID, albumTitle: song.albumTitle, in: context)
    }

    /// Whether the song could be this one. Two saved songs can both match, when
    /// Apple has one catalog song for copies on two albums; `best` picks
    /// between them.
    func matches(songID: String, catalogID: String?) -> Bool {
        if self.songID == songID { return true }
        guard let catalogID else { return false }
        return self.catalogID == catalogID || self.songID == catalogID || releaseID == catalogID
    }

    func matches(_ song: Song) -> Bool {
        matches(songID: song.id.rawValue, catalogID: song.catalogID)
    }

    /// Upserts. Takes plain values rather than a `Song` because MusicKit's
    /// `Song` and `Artwork` have no public initialisers, so tests can't make one.
    @discardableResult
    static func save(
        songID: String,
        catalogID: String? = nil,
        title: String,
        artistName: String,
        albumTitle: String? = nil,
        artworkData: Data?,
        speed: Double,
        in context: ModelContext
    ) -> SavedSong {
        let song: SavedSong
        // Keeps the stored `songID`: it's the ID the saving device resolves.
        if let existing = find(songID: songID, catalogID: catalogID, albumTitle: albumTitle, in: context) {
            existing.speed = speed
            // Refresh metadata too: tracks get retitled and artwork replaced.
            existing.title = title
            existing.artistName = artistName
            existing.artworkData = artworkData
            // Part of which song it is, like `songID`: one found by Apple's
            // match may have been loaded from another album.
            if existing.albumTitle == nil, songID == existing.songID { existing.albumTitle = albumTitle }
            // Loaded by its release, the song only knows that ID, and losing
            // Apple's match would leave other library copies unrecognised.
            if catalogID == nil || catalogID != existing.releaseID { existing.catalogID = catalogID }
            song = existing
        } else {
            song = SavedSong(
                songID: songID,
                catalogID: catalogID,
                speed: speed,
                title: title,
                artistName: artistName,
                albumTitle: albumTitle,
                artworkData: artworkData
            )
            context.insert(song)
        }
        song.lastPracticed = .now
        try? context.save()
        return song
    }

    @discardableResult
    static func save(song: Song, speed: Double, in context: ModelContext) -> SavedSong {
        save(
            songID: song.id.rawValue,
            catalogID: song.catalogID,
            title: song.title,
            artistName: song.artistName,
            albumTitle: song.albumTitle,
            artworkData: song.artwork.flatMap { try? JSONEncoder().encode($0) },
            speed: speed,
            in: context
        )
    }

    /// Re-adding a song keeps its tuned speed rather than resetting to 100%.
    /// It doesn't load the song: that's Change Song's job.
    @discardableResult
    static func add(song: Song, in context: ModelContext) -> SavedSong {
        if let existing = find(song: song, in: context) {
            touch(existing, in: context)
            return existing
        } else {
            return save(song: song, speed: 1.0, in: context)
        }
    }

    /// For filing a song without practising it, so unlike `add` it leaves
    /// a saved song's `lastPracticed` alone.
    static func findOrSave(song: Song, in context: ModelContext) -> SavedSong {
        find(song: song, in: context) ?? save(song: song, speed: 1.0, in: context)
    }

    static func touch(_ song: SavedSong, in context: ModelContext) {
        song.lastPracticed = .now
        try? context.save()
    }

    static func markPracticed(_ song: SavedSong, in context: ModelContext) {
        song.practicedAt = .now
        try? context.save()
    }

    /// Leaves both dates alone: a repair isn't the user's doing, and every
    /// device a sync reaches runs one, which would reshuffle all their lists.
    static func setArtwork(_ artworkData: Data, for song: SavedSong, in context: ModelContext) {
        song.artworkData = artworkData
        try? context.save()
    }

    /// Leaves the dates alone, as `setArtwork` does.
    static func setAlbum(_ albumTitle: String, for song: SavedSong, in context: ModelContext) {
        song.albumTitle = albumTitle
        try? context.save()
    }

    /// Leaves the dates alone, as `setArtwork` does. Does nothing when another
    /// song is already saved as that release: loaded by it, this one would
    /// come up with the other's speed and markers.
    static func setRelease(_ releaseID: String, for song: SavedSong, in context: ModelContext) {
        guard song.releaseID != releaseID else { return }
        let id = song.persistentModelID
        let wanted: String? = releaseID
        let taken = FetchDescriptor<SavedSong>(predicate: #Predicate {
            $0.songID == releaseID || $0.catalogID == wanted || $0.releaseID == wanted
        })
        guard let others = try? context.fetch(taken), others.allSatisfy({ $0.persistentModelID == id }) else { return }
        song.releaseID = releaseID
        try? context.save()
    }

    /// Folds rows sharing a `songID` into the most recently edited one, whose
    /// speed is the one the user chose last, keeping every marker and the
    /// latest practice. The survivor has to be chosen from synced
    /// fields alone: two devices merging at once must pick the same row, or
    /// each deletes the one the other kept.
    static func mergeDuplicates(in context: ModelContext) {
        guard let all = try? context.fetch(FetchDescriptor<SavedSong>()) else { return }
        let groups = Dictionary(grouping: all, by: \.songID).values.filter { $0.count > 1 }
        guard !groups.isEmpty else { return }
        for group in groups {
            let ordered = group.sorted {
                ($0.lastPracticed, $0.practicedAt ?? .distantPast, $0.speed)
                    > ($1.lastPracticed, $1.practicedAt ?? .distantPast, $1.speed)
            }
            let keeper = ordered[0]
            for duplicate in ordered.dropFirst() {
                if let practiced = duplicate.practicedAt, practiced > keeper.practicedAt ?? .distantPast {
                    keeper.practicedAt = practiced
                }
                if keeper.catalogID == nil { keeper.catalogID = duplicate.catalogID }
                if keeper.releaseID == nil { keeper.releaseID = duplicate.releaseID }
                if keeper.albumTitle == nil { keeper.albumTitle = duplicate.albumTitle }
                if keeper.artworkData == nil { keeper.artworkData = duplicate.artworkData }
                for marker in duplicate.markers ?? [] { marker.song = keeper }
                // An entry whose list hasn't synced yet moves too: deleting it
                // would sync the deletion and lose the membership everywhere.
                // `PracticeList.deduplicateEntries` collapses it once the list lands.
                var keeperListIDs = Set((keeper.listEntries ?? []).compactMap { $0.list?.persistentModelID })
                for entry in duplicate.listEntries ?? [] {
                    if let list = entry.list, !keeperListIDs.insert(list.persistentModelID).inserted {
                        context.delete(entry)
                    } else {
                        entry.song = keeper
                    }
                }
                context.delete(duplicate)
            }
        }
        try? context.save()
    }
}

nonisolated extension Sequence<SavedSong> {
    /// `find`'s rule, for code holding a `@Query` result rather than a context.
    /// Its own ID first, then the same album, then the closest ID: taking any
    /// match showed one album's song with the markers of another's.
    func best(songID: String, catalogID: String?, albumTitle: String? = nil) -> SavedSong? {
        let matches = filter { $0.matches(songID: songID, catalogID: catalogID) }
        return matches.first { $0.songID == songID }
            ?? albumTitle.flatMap { AlbumMatch.index(of: $0, in: matches.map(\.albumTitle)) }.map { matches[$0] }
            ?? matches.first { $0.songID == catalogID }
            ?? matches.first { $0.catalogID == catalogID }
            ?? matches.first
    }

    func best(for song: Song) -> SavedSong? {
        best(songID: song.id.rawValue, catalogID: song.catalogID, albumTitle: song.albumTitle)
    }
}

extension SavedSong {
    var sortedMarkers: [SongMarker] {
        (markers ?? []).sorted { $0.startTime < $1.startTime }
    }

    /// Clips in start order: the numbering the Mac's loop menu shows and the
    /// 1-9 keys use.
    var sortedClips: [SongMarker] {
        sortedMarkers.filter(\.isClip)
    }

    /// What the marker sheet needs to know about the rest of the song, leaving
    /// out the marker being edited.
    func pointSpans(excluding marker: SongMarker?) -> [(name: String, start: TimeInterval)] {
        sortedMarkers
            .filter { !$0.isClip && $0 !== marker }
            .map { (name: $0.name, start: $0.startTime) }
    }

    func loopNames(excluding marker: SongMarker?) -> [String] {
        sortedClips.filter { $0 !== marker }.map(\.name)
    }

    var lists: [PracticeList] {
        var seen = Set<PersistentIdentifier>()
        let raw = (listEntries ?? []).compactMap(\.list).sorted {
            ($0.sortOrder, $0.createdAt, $0.name) < ($1.sortOrder, $1.createdAt, $1.name)
        }
        return raw.filter { seen.insert($0.persistentModelID).inserted }
    }

    var isUnfiled: Bool {
        lists.isEmpty
    }

    func isInList(_ list: PracticeList) -> Bool {
        lists.contains { $0.persistentModelID == list.persistentModelID }
    }
}
