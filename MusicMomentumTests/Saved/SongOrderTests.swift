//
//  SongOrderTests.swift
//  MusicMomentumTests
//

import Foundation
import SwiftData
import Testing
@testable import MusicMomentum

/// A wrong heading files a song where nobody looks for it.
@MainActor
@Suite("Song order and sections")
struct SongOrderTests {
    private let context: ModelContext
    private let calendar: Calendar
    /// Wednesday 25 November 2026, 15:00 UTC.
    private let now: Date

    init() throws {
        context = ModelContext(try AppSchema.inMemoryContainer())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        self.calendar = calendar
        now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 15))!
    }

    private func song(_ title: String, artist: String = "", practicedDaysAgo: Double? = nil) -> SavedSong {
        let song = SavedSong(
            songID: title,
            speed: 1,
            title: title,
            artistName: artist,
            practicedAt: practicedDaysAgo.map { now.addingTimeInterval(-$0 * 86_400) }
        )
        context.insert(song)
        return song
    }

    private func headingID(daysAgo: Double) -> String {
        SongSection.dateHeading(for: now.addingTimeInterval(-daysAgo * 86_400), now: now, calendar: calendar).id
    }

    @Test("Dates fall into Today, Yesterday, the last week and the last month")
    func recentBuckets() {
        #expect(headingID(daysAgo: 0.5) == "today")
        #expect(headingID(daysAgo: 1) == "yesterday")
        #expect(headingID(daysAgo: 3) == "week")
        #expect(headingID(daysAgo: 7) == "week")
        #expect(headingID(daysAgo: 8) == "month")
        #expect(headingID(daysAgo: 30) == "month")
    }

    @Test("Older dates this year go by month, earlier years by year")
    func olderBuckets() {
        let march = calendar.date(from: DateComponents(year: 2026, month: 3, day: 10))!
        let heading = SongSection.dateHeading(for: march, now: now, calendar: calendar)
        #expect(heading.id == "month-3")
        #expect(SongSection.dateHeading(for: .distantPast, now: now, calendar: calendar).id == "year-1")
        let lastYear = calendar.date(from: DateComponents(year: 2025, month: 12, day: 31))!
        #expect(SongSection.dateHeading(for: lastYear, now: now, calendar: calendar).id == "year-2025")
    }

    @Test("The recent cutoff is where Previous 30 Days ends")
    func recentCutoffMatchesLastBucket() {
        let cutoff = SongSection.recentCutoff(now: now, calendar: calendar)
        #expect(cutoff == calendar.date(from: DateComponents(year: 2026, month: 10, day: 26))!)
        #expect(SongSection.dateHeading(for: cutoff, now: now, calendar: calendar).id == "month")
        #expect(SongSection.dateHeading(for: cutoff.addingTimeInterval(-1), now: now, calendar: calendar).id == "month-10")
    }

    @Test("A date ahead of the clock counts as today")
    func futureIsToday() {
        #expect(headingID(daysAgo: -2) == "today")
    }

    @Test("Titles file under their first letter, folded, or # when it isn't one")
    func indexLetters() {
        #expect(SongSection.indexLetter(for: "blackbird") == "B")
        #expect(SongSection.indexLetter(for: "Écoute") == "E")
        #expect(SongSection.indexLetter(for: "99 Problems") == "#")
        #expect(SongSection.indexLetter(for: "") == "#")
    }

    @Test("Title order makes one section per letter, in order, with an index")
    func titleSections() {
        let songs = ["Little Wing", "blackbird", "Bohemian Rhapsody", "4 Minutes"].map { song($0) }

        let sections = SongOrder.title.sections(songs, now: now, calendar: calendar)

        #expect(sections.map(\.title) == ["#", "B", "L"])
        #expect(sections.map(\.indexLabel) == ["#", "B", "L"])
        #expect(sections[1].songs.map(\.title) == ["blackbird", "Bohemian Rhapsody"])
    }

    @Test("Title order sorts and files past a leading The, A or An")
    func titleArticles() {
        let songs = ["The Sound of Silence", "A Day in the Life", "Blackbird", "Theme from Shaft"].map { song($0) }

        let sections = SongOrder.title.sections(songs, now: now, calendar: calendar)

        #expect(sections.map(\.title) == ["B", "D", "S", "T"])
        #expect(sections.flatMap(\.songs).map(\.title)
            == ["Blackbird", "A Day in the Life", "The Sound of Silence", "Theme from Shaft"])
    }

    @Test("Title order sorts and files past leading punctuation, as Music does")
    func titlePunctuation() {
        let songs = ["(Sittin' On) The Dock of the Bay", "Satisfaction", "\"Heroes\"", "99 Problems"].map { song($0) }

        let sections = SongOrder.title.sections(songs, now: now, calendar: calendar)

        #expect(sections.map(\.title) == ["#", "H", "S"])
        #expect(sections.flatMap(\.songs).map(\.title)
            == ["99 Problems", "\"Heroes\"", "Satisfaction", "(Sittin' On) The Dock of the Bay"])
    }

    @Test("Sorting names skip leading punctuation, then the article")
    func punctuationSortingNames() {
        #expect(SongSection.sortingName("(Sittin' On) The Dock") == "Sittin' On) The Dock")
        #expect(SongSection.sortingName("¿Quién Será?") == "Quién Será?")
        #expect(SongSection.sortingName("'The Ballad'") == "Ballad'")
        #expect(SongSection.sortingName("!!!") == "!!!")
        #expect(SongSection.sortingName("#1 Crush") == "1 Crush")
        #expect(SongSection.sortingName("$ellout") == "$ellout")
    }

    @Test("Artist order files songs under the artist's first letter, with an index")
    func artistSections() {
        let songs = [
            song("Little Wing", artist: "Jimi Hendrix"),
            song("Both Sides Now", artist: "Joni Mitchell"),
            song("Demo"),
            song("Blackbird", artist: "The Beatles"),
        ]

        let sections = SongOrder.artist.sections(songs, now: now, calendar: calendar)

        #expect(sections.map(\.title) == ["#", "B", "J"])
        #expect(sections.map(\.indexLabel) == ["#", "B", "J"])
        #expect(sections[2].songs.map(\.title) == ["Little Wing", "Both Sides Now"])
    }

    @Test("Artists sort past a leading The, A or An, as Music does")
    func artistArticles() {
        #expect(SongSection.sortingName("The Beatles") == "Beatles")
        #expect(SongSection.sortingName("the velvet underground") == "velvet underground")
        #expect(SongSection.sortingName("A Tribe Called Quest") == "Tribe Called Quest")
        #expect(SongSection.sortingName("An Horse") == "Horse")
        #expect(SongSection.sortingName("The The") == "The")
        #expect(SongSection.sortingName("The") == "The")
        #expect(SongSection.sortingName("Theo Calloway") == "Theo Calloway")
        #expect(SongSection.sortingName("ABBA") == "ABBA")

        let songs = [
            song("Paper Lanterns", artist: "The Quiet Harbors"),
            song("Copper Sky", artist: "Mara Lindqvist"),
            song("Can I Kick It?", artist: "A Tribe Called Quest"),
        ]
        let sections = SongOrder.artist.sections(songs, now: now, calendar: calendar)
        #expect(sections.map(\.title) == ["M", "Q", "T"])
        #expect(sections.flatMap(\.songs).map(\.title) == ["Copper Sky", "Paper Lanterns", "Can I Kick It?"])
    }

    @Test("Practice order puts songs never played last, under their own heading")
    func practicedSections() {
        let songs = [
            song("Never"),
            song("Old", practicedDaysAgo: 20),
            song("Fresh", practicedDaysAgo: 0.1),
        ]

        let sections = SongOrder.practiced.sections(songs, now: now, calendar: calendar)

        #expect(sections.map(\.id) == ["today", "month", "never"])
        #expect(sections.map { $0.songs.map(\.title) } == [["Fresh"], ["Old"], ["Never"]])
    }

    @Test("Only a list of twelve songs or more is grouped")
    func groupingThreshold() {
        #expect(!SongSection.groups(songCount: 0))
        #expect(!SongSection.groups(songCount: 11))
        #expect(SongSection.groups(songCount: 12))
        #expect(SongSection.groups(songCount: 300))
    }

    @Test("No songs, no sections")
    func emptyList() {
        #expect(SongOrder.title.sections([], now: now, calendar: calendar).isEmpty)
    }
}
