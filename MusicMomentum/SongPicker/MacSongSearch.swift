//
//  MacSongSearch.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import Observation
import SwiftData
import SwiftUI

/// The Mac window's one search, in the toolbar over Practice and Lists. Typing
/// opens quick results under the field; Show All Results, an album, an artist
/// or a shelf opens the full picker in place of the screen. A pick loads the
/// song into the screen the search was opened from. It closes the search,
/// keeping the page it was picked from for the Back to … row the next search
/// starts with, except from the page over Lists.
@MainActor @Observable
final class MacSongSearch {
    let navigator = PickerNavigator()
    private(set) var isQuickOpen = false
    private(set) var showsPage = false
    /// Where a pick goes: Practice practises, Lists loads under the table.
    var mode: MainWindowMode = .practice
    /// The list Lists is showing, which rows offer to add to.
    var listTarget: PracticeList?
    /// The quick results in order, for the arrow keys, and the one they're on.
    var items: [QuickResult] = [] {
        didSet {
            // The top hit until the arrows choose another: Show All, the
            // only row while a search loads, kept the highlight once the
            // songs arrived, even when an arrow had reached it by then. The
            // pointer's choice doesn't hold either, since the drop-down
            // opens under a pointer that hasn't moved.
            let stale = oldValue.count <= 1 || !items.contains(where: { $0.id == highlighted })
            if !chosen || stale {
                highlighted = items.first?.id
                chosen = false
            }
        }
    }
    private(set) var highlighted: QuickResult.ID?
    private var chosen = false
    /// The page last closed, by a pick or not, which the next search can go
    /// back to.
    private(set) var resume: Place?

    /// Results, or a page opened from them or from browsing.
    struct Place {
        let term: String
        let path: [LibraryPage]

        var title: String {
            path.last?.title ?? "Results for \u{201C}\(term.trimmingCharacters(in: .whitespacesAndNewlines))\u{201D}"
        }
    }

    /// Saved from these results, so they keep their row and show it as saved
    /// rather than jumping to the Saved group under the pointer.
    private(set) var savedHere: Set<String> = []

    @ObservationIgnored var focusField: () -> Void = {}
    @ObservationIgnored var blurField: () -> Void = {}
    /// Set by the window, which owns the player and the store.
    @ObservationIgnored var load: (Song) -> Void = { _ in }
    @ObservationIgnored var saveSong: (Song) -> Void = { _ in }
    /// Asks for Apple Music access when the field is clicked into, which
    /// ⌘F has already done by the time it focuses the field.
    @ObservationIgnored var authorize: () -> Void = {}

    var term: String {
        get { navigator.searchTerm }
        set {
            guard newValue != navigator.searchTerm else { return }
            navigator.searchTerm = newValue
            navigator.path.removeAll()
            navigator.picked.clear()
            resume = nil
            savedHere = []
            chosen = false
            if !showsPage { isQuickOpen = true }
        }
    }

    func highlight(_ id: QuickResult.ID, byKey: Bool = true) {
        highlighted = id
        chosen = byKey
    }

    var verb: String { mode == .lists ? "Load" : "Practise" }

    /// ⌘F: the field, with the quick results under it, or over the full page
    /// the field alone, since the page is the results.
    func focus() {
        if !showsPage { isQuickOpen = true }
        focusField()
    }

    func fieldDidFocus() {
        authorize()
        if !showsPage { isQuickOpen = true }
    }

    func closeQuick() {
        isQuickOpen = false
    }

    /// The page, at the results for what's typed, or browsing with nothing.
    func showPage(path: [LibraryPage] = []) {
        navigator.picked.clear()
        navigator.path = path
        resume = nil
        isQuickOpen = false
        showsPage = true
        blurField()
    }

    /// Back to the screen, without picking.
    func close() {
        if showsPage, navigator.isSearching || !navigator.path.isEmpty {
            resume = Place(term: navigator.searchTerm, path: navigator.path)
        }
        isQuickOpen = false
        showsPage = false
        navigator.searchTerm = ""
        navigator.path.removeAll()
        navigator.picked.clear()
        highlighted = nil
        savedHere = []
        blurField()
    }

    func pick(_ song: Song) {
        load(song)
        // Lists' player bar is under the page, so the song is already in view.
        if mode == .lists, showsPage { return }
        close()
    }

    func save(_ song: Song) {
        savedHere.insert(song.id.rawValue)
        saveSong(song)
    }

    func wasSavedHere(_ id: String) -> Bool { savedHere.contains(id) }

    // MARK: - Keys

    enum Key {
        case up, down, left, right, open, save, showAll, escape
    }

    /// The field's keys. `false` leaves the key to the field.
    func handle(_ key: Key) -> Bool {
        switch key {
        case .escape:
            if isQuickOpen || !showsPage { close() } else { blurField() }
            return true
        case .showAll:
            showPage()
            return true
        case .up where showsPage, .down where showsPage:
            _ = navigator.picked.move(key == .up ? .up : .down)
            return true
        case .left where isQuickOpen, .right where isQuickOpen:
            guard let index = items.firstIndex(where: { $0.id == highlighted }), items[index].isTile else { return false }
            let next = index + (key == .left ? -1 : 1)
            if items.indices.contains(next), items[next].isTile { highlight(items[next].id) }
            return true
        case .left, .right:
            return showsPage && navigator.picked.move(key == .left ? .left : .right)
        case .up, .down:
            guard isQuickOpen, !items.isEmpty else { return false }
            let index = items.firstIndex { $0.id == highlighted }
            let firstTile = items.firstIndex(where: \.isTile)
            let next = switch (key, index) {
            case (.down, let index?) where items[index].isTile: index
            case (.up, let index?) where items[index].isTile: max((firstTile ?? 0) - 1, 0)
            case (.down, nil): 0
            case (.up, nil): items.count - 1
            case (.down, let index?): min(index + 1, items.count - 1)
            default: max((index ?? 0) - 1, 0)
            }
            highlight(items[next].id)
            return true
        case .open:
            if showsPage, !isQuickOpen {
                openPicked()
                return true
            }
            guard isQuickOpen, let item = items.first(where: { $0.id == highlighted }) else { return false }
            open(item)
            return true
        case .save where showsPage:
            let picked = navigator.picked
            if picked.savedID == nil, let song = picked.song, !wasSavedHere(song.id.rawValue) { save(song) }
            return true
        case .save:
            guard isQuickOpen, case .song(let song)? = items.first(where: { $0.id == highlighted }),
                  !wasSavedHere(song.id.rawValue) else { return isQuickOpen }
            save(song)
            return true
        }
    }

    /// Return on the page: the row picked, or with none the first one, so a
    /// second Return opens it.
    private func openPicked() {
        blurField()
        let picked = navigator.picked
        if let song = picked.song {
            pick(song)
        } else if case .saved(let saved)? = picked.row?.target {
            open(.saved(saved))
        } else if let page = picked.page {
            navigator.path.append(page)
        } else {
            _ = picked.move(.down)
        }
    }

    /// A row's Return or click.
    func open(_ item: QuickResult) {
        switch item {
        case .resume(let place):
            navigator.searchTerm = place.term
            showPage(path: place.path)
        case .song(let song): pick(song)
        case .saved(let saved):
            Task {
                guard let song = try? await SongLookup.song(saved: saved) else {
                    navigator.failure = "\u{201C}\(saved.title)\u{201D} isn't in your library any more."
                    return
                }
                pick(song)
            }
        case .album(let album): showPage(path: [.album(album, .catalog)])
        case .artist(let artist): showPage(path: [.artist(artist, .catalog)])
        case .shelf(let page): showPage(path: [page])
        case .browse: showPage()
        case .showAll: showPage()
        }
    }
}

extension EnvironmentValues {
    /// The Mac window's search, for the screens that open it or tell it the
    /// list they're showing.
    @Entry var macSongSearch: MacSongSearch?
}
#endif
