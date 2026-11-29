//
//  SongSection.swift
//  MusicMomentum
//

import Foundation

/// A run of saved songs under one heading, as `SongOrder.sections` splits them.
struct SongSection: Identifiable {
    let id: String
    let title: String
    /// The letter in the side index; the date order has none.
    let indexLabel: String?
    var songs: [SavedSong]

    /// About a phone screen of rows: a shorter list needs no headers, and
    /// over a few songs each header sat over a single row.
    nonisolated static func groups(songCount: Int) -> Bool {
        songCount >= 12
    }

    struct Heading {
        let id: String
        let title: String
        var indexLabel: String?
    }

    /// Notes' and Mail's buckets: the last month by day range, then this
    /// year's months, then whole years. A date ahead of `now`, from another
    /// device's clock, counts as today.
    nonisolated static func dateHeading(for date: Date, now: Date, calendar: Calendar) -> Heading {
        let today = calendar.startOfDay(for: now)
        if date >= today { return .init(id: "today", title: "Today") }
        func daysAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: today) ?? today }
        if date >= daysAgo(1) { return .init(id: "yesterday", title: "Yesterday") }
        if date >= daysAgo(7) { return .init(id: "week", title: "Previous 7 Days") }
        if date >= recentCutoff(now: now, calendar: calendar) { return .init(id: "month", title: "Previous 30 Days") }

        let year = calendar.component(.year, from: date)
        if year == calendar.component(.year, from: now) {
            let month = calendar.component(.month, from: date)
            var style = Date.FormatStyle.dateTime.month(.wide)
            style.calendar = calendar
            style.timeZone = calendar.timeZone
            return .init(id: "month-\(month)", title: date.formatted(style))
        }
        return .init(id: "year-\(year)", title: String(year))
    }

    /// Where "Previous 30 Days" ends, which is also how far back the Mac's
    /// Recently Practiced reaches, so its last heading is never cut short.
    nonisolated static func recentCutoff(now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -30, to: today) ?? today
    }

    /// The name Music sorts a title or artist by, since MusicKit doesn't
    /// expose the library's own sort name: leading punctuation is skipped, so
    /// "(Sittin' On) The Dock of the Bay" files under S as it does in Music,
    /// and then a leading "The", "A" or "An", so The Beatles file under B. A
    /// name that's only punctuation, or only the article, keeps it.
    nonisolated static func sortingName(_ name: String) -> Substring {
        let unpunctuated = name.drop { $0.isPunctuation || $0.isWhitespace }
        let base = unpunctuated.isEmpty ? Substring(name) : unpunctuated
        for article in ["The ", "A ", "An "] {
            guard base.count > article.count,
                  base.prefix(article.count).caseInsensitiveCompare(article) == .orderedSame
            else { continue }
            return base.dropFirst(article.count).drop(while: \.isWhitespace)
        }
        return base
    }

    /// The first letter of a `sortingName`, folded so "É" files under "E";
    /// a digit or symbol goes under "#".
    nonisolated static func indexLetter<S: StringProtocol>(for title: S) -> String {
        guard let first = title.first, first.isLetter else { return "#" }
        return String(first)
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .uppercased()
    }
}
