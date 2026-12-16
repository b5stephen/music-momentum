//
//  SavedSongTests.swift
//  MusicMomentumTests
//
//  Created by Stephen Denekamp on 05/09/2026.
//

import Foundation
import SwiftData
import Testing
@testable import MusicMomentum

/// Getting the upsert wrong silently destroys speeds the user tuned by hand.
@MainActor
@Suite("Saved songs")
struct SavedSongTests {
    private let context: ModelContext

    init() throws {
        context = ModelContext(try AppSchema.inMemoryContainer())
    }

    private func allSongs() throws -> [SavedSong] {
        try context.fetch(FetchDescriptor<SavedSong>())
    }

    @discardableResult
    private func save(
        _ songID: String,
        catalogID: String? = nil,
        title: String = "Blackbird",
        artist: String = "The Beatles",
        artworkData: Data? = nil,
        speed: Double = 1.0
    ) -> SavedSong {
        SavedSong.save(
            songID: songID,
            catalogID: catalogID,
            title: title,
            artistName: artist,
            artworkData: artworkData,
            speed: speed,
            in: context
        )
    }

    @Test("Saving a new song stores every field")
    func savesNewSong() throws {
        let art = Data("cover".utf8)
        save("i.1", title: "Little Wing", artist: "Jimi Hendrix", artworkData: art, speed: 0.6)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].songID == "i.1")
        #expect(songs[0].title == "Little Wing")
        #expect(songs[0].artistName == "Jimi Hendrix")
        #expect(songs[0].artworkData == art)
        #expect(songs[0].speed == 0.6)
    }

    @Test("Re-saving the same song updates it instead of duplicating")
    func reSaveUpdatesInPlace() throws {
        save("i.1", speed: 1.0)
        save("i.1", speed: 0.5)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].speed == 0.5)
    }

    @Test("Re-saving refreshes metadata that has gone stale")
    func reSaveRefreshesMetadata() throws {
        let old = Data("old".utf8)
        let new = Data("new".utf8)
        save("i.1", catalogID: "1", title: "Blackbrid", artist: "Beatles", artworkData: old)
        save("i.1", catalogID: "1440857781", title: "Blackbird", artist: "The Beatles", artworkData: new)

        let song = try #require(SavedSong.find(songID: "i.1", in: context))
        #expect(song.title == "Blackbird")
        #expect(song.artistName == "The Beatles")
        #expect(song.artworkData == new)
        #expect(song.catalogID == "1440857781")
    }

    @Test("Saving keeps the catalog ID alongside the library one")
    func savesCatalogID() throws {
        save("i.1", catalogID: "1440857781")
        #expect(try allSongs()[0].catalogID == "1440857781")
    }

    /// Another device can't resolve the saving device's library ID, so the
    /// song arrives from the catalog under its catalog ID.
    @Test("A song loaded by its catalog ID finds the one saved by library ID")
    func findsByCatalogID() throws {
        let saved = save("i.1", catalogID: "1440857781")

        #expect(SavedSong.find(songID: "1440857781", catalogID: "1440857781", in: context) === saved)
        #expect(saved.matches(songID: "1440857781", catalogID: "1440857781"))
        #expect(SavedSong.find(songID: "i.2", catalogID: "999", in: context) == nil)
        #expect(!saved.matches(songID: "i.2", catalogID: "999"))
    }

    @Test("A catalog song saved directly is found from its catalog ID")
    func findsCatalogSavedSong() throws {
        let saved = save("1440857781")

        #expect(SavedSong.find(songID: "i.9", catalogID: "1440857781", in: context) === saved)
        #expect(saved.matches(songID: "i.9", catalogID: "1440857781"))
    }

    @Test("Saving from the catalog updates the song saved by library ID")
    func reSaveByCatalogIDUpdatesInPlace() throws {
        save("i.1", catalogID: "1440857781", speed: 1.0)
        save("1440857781", catalogID: "1440857781", speed: 0.5)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].songID == "i.1")
        #expect(songs[0].speed == 0.5)
    }

    /// Another device loads the release on the song's own album, under an ID
    /// that is neither of the two it was saved with.
    @Test("A song loaded by its release finds the one saved from the library")
    func findsByReleaseID() throws {
        let saved = save("i.1", catalogID: "185717604")
        SavedSong.setRelease("890507696", for: saved, in: context)

        #expect(SavedSong.find(songID: "890507696", catalogID: "890507696", in: context) === saved)
        #expect(saved.matches(songID: "890507696", catalogID: "890507696"))
        #expect(SavedSong.find(songID: "185717604", catalogID: "185717604", in: context) === saved)
        #expect(!saved.matches(songID: "i.2", catalogID: nil))
    }

    /// Apple matches The Essential Toto's Africa to Toto IV's, so with both
    /// saved, Toto IV's matches either.
    @Test("With copies from two albums saved, each loaded song finds its own")
    func twoAlbumsOfOneRecording() {
        let library = save("i.1", catalogID: "185717604")
        // Not `save`, which would find the library copy.
        let catalog = SavedSong(songID: "185717604", catalogID: "185717604", speed: 1)
        context.insert(catalog)
        SavedSong.setRelease("890507696", for: library, in: context)

        for songs in [[library, catalog], [catalog, library]] {
            #expect(songs.best(songID: "185717604", catalogID: "185717604") === catalog)
            #expect(songs.best(songID: "i.1", catalogID: "185717604") === library)
            #expect(songs.best(songID: "890507696", catalogID: "890507696") === library)
            // Toto IV's own copy in the library.
            #expect(songs.best(songID: "i.2", catalogID: "185717604") === catalog)
            #expect(songs.best(songID: "i.2", catalogID: nil) == nil)
        }
        #expect(SavedSong.find(songID: "185717604", catalogID: "185717604", in: context) === catalog)
        #expect(SavedSong.find(songID: "i.1", catalogID: "185717604", in: context) === library)
        #expect(SavedSong.find(songID: "i.2", catalogID: "185717604", in: context) === catalog)
    }

    /// A device's own library copy has an ID no saved song holds, and the
    /// same Apple match whichever album it's from.
    @Test("The album tells apart copies only Apple's match ties to a saved song")
    func albumPicksBetweenMatches() {
        let toto = SavedSong(songID: "185717604", catalogID: "185717604", speed: 1, albumTitle: "Toto IV")
        let essential = SavedSong(songID: "i.1", catalogID: "185717604", speed: 1, albumTitle: "The Essential Toto")
        context.insert(toto)
        context.insert(essential)

        for songs in [[toto, essential], [essential, toto]] {
            #expect(songs.best(songID: "i.9", catalogID: "185717604", albumTitle: "The Essential Toto") === essential)
            #expect(songs.best(songID: "i.9", catalogID: "185717604", albumTitle: "Toto IV (Remastered)") === toto)
            #expect(songs.best(songID: "i.9", catalogID: "185717604", albumTitle: "Pub Songs") === toto)
            // Its own ID outranks the album, which Apple can retitle.
            #expect(songs.best(songID: "i.1", catalogID: "185717604", albumTitle: "Toto IV") === essential)
        }
        #expect(SavedSong.find(songID: "i.9", catalogID: "185717604", albumTitle: "The Essential Toto", in: context) === essential)
    }

    @Test("Saving keeps the album first saved, and fills a missing one only from the song itself")
    func savingKeepsAlbum() {
        func saveAlbum(_ songID: String, _ album: String) -> SavedSong {
            SavedSong.save(
                songID: songID, catalogID: "185717604", title: "Africa", artistName: "Toto",
                albumTitle: album, artworkData: nil, speed: 0.8, in: context
            )
        }
        let song = save("i.1", catalogID: "185717604")

        #expect(saveAlbum("185717604", "Toto IV") === song)
        #expect(song.albumTitle == nil)
        #expect(saveAlbum("i.1", "The Essential Toto") === song)
        #expect(song.albumTitle == "The Essential Toto")
        #expect(saveAlbum("185717604", "Toto IV") === song)
        #expect(song.albumTitle == "The Essential Toto")
    }

    @Test("Filling in the album keeps both dates")
    func settingAlbumKeepsDates() {
        let song = save("i.1")
        let when = Date.now.addingTimeInterval(-300)
        song.lastPracticed = when
        song.practicedAt = when

        SavedSong.setAlbum("Toto IV", for: song, in: context)

        #expect(song.albumTitle == "Toto IV")
        #expect(song.lastPracticed == when)
        #expect(song.practicedAt == when)
    }

    @Test("Saving a song loaded by its release updates it and keeps Apple's match")
    func reSaveByReleaseKeepsMatch() throws {
        SavedSong.setRelease("890507696", for: save("i.1", catalogID: "185717604"), in: context)
        save("890507696", catalogID: "890507696", speed: 0.5)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].songID == "i.1")
        #expect(songs[0].speed == 0.5)
        #expect(songs[0].catalogID == "185717604")
        #expect(songs[0].releaseID == "890507696")
    }

    @Test("A release saved as a song of its own isn't given to another")
    func releaseAlreadySaved() {
        let library = save("i.1", catalogID: "185717604", speed: 0.6)
        let catalog = save("890507696", catalogID: "890507696", speed: 0.9)

        SavedSong.setRelease("890507696", for: library, in: context)

        #expect(library.releaseID == nil)
        #expect(SavedSong.find(songID: "890507696", catalogID: "890507696", in: context) === catalog)
    }

    @Test("Setting the release keeps both dates, and may match the song's own ID")
    func settingReleaseKeepsDates() {
        let song = save("i.1", catalogID: "1")
        let when = Date.now.addingTimeInterval(-300)
        song.lastPracticed = when
        song.practicedAt = when

        SavedSong.setRelease("1", for: song, in: context)

        #expect(song.releaseID == "1")
        #expect(song.lastPracticed == when)
        #expect(song.practicedAt == when)
    }

    /// The rule behind `SavedSongsView.add`.
    @Test("Adding an already-saved song keeps its tuned speed")
    func addingExistingSongKeepsSpeed() throws {
        save("i.1", speed: 0.6)

        let existing = try #require(SavedSong.find(songID: "i.1", in: context))
        SavedSong.touch(existing, in: context)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].speed == 0.6)
    }

    /// Artwork is repaired on every device a sync reaches; bumping a date
    /// would reshuffle each of their lists.
    @Test("Replacing artwork keeps both dates")
    func settingArtworkKeepsDates() throws {
        let song = save("i.1", artworkData: Data("local".utf8))
        let when = Date.now.addingTimeInterval(-300)
        song.lastPracticed = when
        song.practicedAt = when

        SavedSong.setArtwork(Data("catalog".utf8), for: song, in: context)

        #expect(song.artworkData == Data("catalog".utf8))
        #expect(song.lastPracticed == when)
        #expect(song.practicedAt == when)
    }

    @Test("A newly saved song has never been practised")
    func newSongNeverPractised() {
        #expect(save("i.1").practicedAt == nil)
    }

    /// A "last practised" label would lie if editing moved it.
    @Test("Saving and touching change the edit date, not the practice date")
    func editsLeavePracticeDate() throws {
        let song = save("i.1", speed: 1.0)
        let when = Date.now.addingTimeInterval(-300)
        song.lastPracticed = when
        song.practicedAt = when

        save("i.1", speed: 0.8)
        #expect(song.lastPracticed > when)
        #expect(song.practicedAt == when)

        song.lastPracticed = when
        SavedSong.touch(song, in: context)
        #expect(song.lastPracticed > when)
        #expect(song.practicedAt == when)
    }

    @Test("Practising changes the practice date, not the edit date")
    func practiceLeavesEditDate() throws {
        let song = save("i.1")
        let when = Date.now.addingTimeInterval(-300)
        song.lastPracticed = when

        SavedSong.markPracticed(song, in: context)

        #expect(try #require(song.practicedAt) > when)
        #expect(song.lastPracticed == when)
    }

    @Test("Finding a song by ID")
    func findsByID() {
        save("i.1")
        #expect(SavedSong.find(songID: "i.1", in: context) != nil)
        #expect(SavedSong.find(songID: "i.2", in: context) == nil)
    }

    /// The sort behind "Practising lately", which relies on the store putting
    /// a `nil` practice date last when descending.
    @Test("Practised songs come first, then the rest by last change")
    func sortsByPractice() throws {
        // Explicit dates: the clock may not tick between saves in a row.
        save("i.1").lastPracticed = .now.addingTimeInterval(-400)
        save("i.2").lastPracticed = .now.addingTimeInterval(-100)
        save("i.3").practicedAt = .now.addingTimeInterval(-300)
        save("i.4").practicedAt = .now.addingTimeInterval(-200)

        let descriptor = FetchDescriptor<SavedSong>(sortBy: [
            SortDescriptor(\.practicedAt, order: .reverse),
            SortDescriptor(\.lastPracticed, order: .reverse),
        ])
        let ordered = try context.fetch(descriptor)
        #expect(ordered.map(\.songID) == ["i.4", "i.3", "i.2", "i.1"])
    }

    @Test("Deleting removes only the song asked for")
    func deleteRemovesOne() throws {
        save("i.1")
        save("i.2")

        context.delete(try #require(SavedSong.find(songID: "i.1", in: context)))
        try context.save()

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].songID == "i.2")
    }

    /// Inserted directly: `save` upserts, and duplicates only arrive by sync.
    @discardableResult
    private func insertDuplicate(
        _ songID: String,
        catalogID: String? = nil,
        speed: Double,
        lastPracticed: Date,
        practicedAt: Date? = nil
    ) -> SavedSong {
        let song = SavedSong(
            songID: songID, catalogID: catalogID, speed: speed,
            lastPracticed: lastPracticed, practicedAt: practicedAt
        )
        context.insert(song)
        return song
    }

    @Test("Merging keeps the most recently changed copy and every marker")
    func mergeKeepsNewestAndAllMarkers() throws {
        let older = insertDuplicate("i.1", catalogID: "1440857781", speed: 0.5, lastPracticed: .now.addingTimeInterval(-60))
        let newer = insertDuplicate("i.1", speed: 0.8, lastPracticed: .now)
        insertDuplicate("i.2", speed: 1.0, lastPracticed: .now)
        SongMarker.add(to: older, name: "Solo", startTime: 60, endTime: 90, in: context)
        SongMarker.add(to: newer, name: "Intro", startTime: 0, endTime: nil, in: context)

        SavedSong.mergeDuplicates(in: context)

        let songs = try allSongs()
        #expect(songs.count == 2)
        let merged = try #require(songs.first { $0.songID == "i.1" })
        #expect(merged.speed == 0.8)
        #expect(merged.catalogID == "1440857781")
        #expect(merged.sortedMarkers.map(\.name) == ["Intro", "Solo"])
        #expect(try context.fetch(FetchDescriptor<SongMarker>()).count == 2)
    }

    @Test("Merging keeps a release only the older copy had")
    func mergeKeepsRelease() throws {
        let duplicate = insertDuplicate("i.1", speed: 0.5, lastPracticed: .now.addingTimeInterval(-60))
        duplicate.releaseID = "890507696"
        duplicate.albumTitle = "The Essential Toto"
        insertDuplicate("i.1", speed: 0.8, lastPracticed: .now)

        SavedSong.mergeDuplicates(in: context)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].speed == 0.8)
        #expect(songs[0].releaseID == "890507696")
        #expect(songs[0].albumTitle == "The Essential Toto")
    }

    @Test("Merging keeps the latest practice from either copy")
    func mergeKeepsLatestPractice() throws {
        let practised = Date.now
        insertDuplicate("i.1", speed: 0.5, lastPracticed: .now.addingTimeInterval(-60), practicedAt: practised)
        insertDuplicate("i.1", speed: 0.8, lastPracticed: .now)

        SavedSong.mergeDuplicates(in: context)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].speed == 0.8)
        #expect(songs[0].practicedAt == practised)
    }

    @Test("Copies changed at the same moment fall back to the latest practice")
    func mergeTieBreaksOnPractice() throws {
        let when = Date.now
        insertDuplicate("i.1", speed: 0.6, lastPracticed: when, practicedAt: when)
        insertDuplicate("i.1", speed: 0.7, lastPracticed: when)

        SavedSong.mergeDuplicates(in: context)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].speed == 0.6)
    }

    @Test("Merging picks the same survivor whatever order the rows come in")
    func mergeTieBreaksOnSyncedFields() throws {
        let when = Date.now
        insertDuplicate("i.1", speed: 0.6, lastPracticed: when)
        insertDuplicate("i.1", speed: 0.7, lastPracticed: when)

        SavedSong.mergeDuplicates(in: context)

        let songs = try allSongs()
        #expect(songs.count == 1)
        #expect(songs[0].speed == 0.7)
    }

    @Test("Percent rounds the stored speed for display")
    func percentRounds() {
        #expect(save("i.1", speed: 0.755).percent == 76)
        #expect(save("i.2", speed: 1.0).percent == 100)
    }
}
