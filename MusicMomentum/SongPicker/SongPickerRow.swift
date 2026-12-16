//
//  SongPickerRow.swift
//  MusicMomentum
//

import MusicKit
import Observation
import SwiftData
import SwiftUI

/// The song a Mac picker has highlighted but not yet confirmed. A Mac sheet
/// has an Open or Add button, so a click chooses and Return or a double-click
/// confirms; on iOS a tap does both and nothing is held.
@MainActor @Observable
final class PickedSong {
    var song: Song?
    /// The saved song behind a "Practised Lately" row, whose `Song` is still
    /// being looked up when it's clicked.
    var savedID: String?
    /// An artist, playlist or shelf the arrow keys are on.
    private(set) var page: LibraryPage?
    /// What the arrow keys move through, as laid out: ↑ and ↓ change line,
    /// ← and → move along one. A list's lines hold a row each.
    private(set) var lines: [[PickerRow]] = []
    /// A grid's lines run on, so ← and → carry over to the next.
    private var isGrid = false
    /// Counts the arrow keys' moves, which scroll to the pick; a click doesn't.
    private(set) var moves = 0

    var row: PickerRow? { lines.joined().first { $0.key == key } }

    private var key: AnyHashable? {
        if let savedID { return savedID }
        if let song { return song.id }
        return page
    }

    func pick(_ song: Song) {
        clear()
        self.song = song
    }

    func pick(saved: SavedSong) {
        clear()
        savedID = saved.songID
    }

    func clear() {
        song = nil
        savedID = nil
        page = nil
    }

    /// A song twice in a playlist is one stop: the second would find the
    /// first's place and send the next ↓ back up.
    func setLines(_ new: [[PickerRow]], isGrid: Bool = false) {
        var seen = Set<AnyHashable>()
        lines = new.map { $0.filter { seen.insert($0.key).inserted } }.filter { !$0.isEmpty }
        self.isGrid = isGrid
        // Saving a result moves it to the Saved section; the pick goes too.
        guard savedID == nil, let song, row == nil else { return }
        let saved = lines.joined().compactMap { row in
            if case .saved(let saved) = row.target { saved } else { nil }
        }
        if let match = saved.best(for: song) { pick(saved: match) }
    }

    enum Direction {
        case up, down, left, right
    }

    /// `false` for ← and → in a list, where they're still the song's.
    func move(_ direction: Direction) -> Bool {
        guard let first = lines.first else { return false }
        let isSideways = direction == .left || direction == .right
        guard let line = lines.firstIndex(where: { $0.contains { $0.key == key } }),
              let column = lines[line].firstIndex(where: { $0.key == key })
        else {
            guard !isSideways || isGrid || first.count > 1 else { return false }
            go(to: first[0])
            return true
        }
        guard !isSideways || isGrid || lines[line].count > 1 else { return false }

        let next: PickerRow? = switch direction {
        case .up where line > 0: lines[line - 1][min(column, lines[line - 1].count - 1)]
        case .down where line + 1 < lines.count: lines[line + 1][min(column, lines[line + 1].count - 1)]
        case .left where column > 0: lines[line][column - 1]
        case .left where isGrid && line > 0: lines[line - 1].last
        case .right where column + 1 < lines[line].count: lines[line][column + 1]
        case .right where isGrid && line + 1 < lines.count: lines[line + 1].first
        default: nil
        }
        if let next { go(to: next) }
        return true
    }

    private func go(to row: PickerRow) {
        switch row.target {
        case .song(let song): pick(song)
        case .saved(let saved): pick(saved: saved)
        case .page(let page):
            clear()
            self.page = page
        }
        moves += 1
    }
}

extension EnvironmentValues {
    @Entry var pickedSong: PickedSong?
}

/// A row that picks a song.
struct SongPickerRow<Label: View>: View {
    let song: Song
    let onSelect: (Song) -> Void
    @ViewBuilder var label: Label

    @Environment(\.pickedSong) private var picked
    @Environment(\.songPick) private var pick
    @Environment(\.pickerNavigator) private var navigator
    @Environment(\.modelContext) private var modelContext
    @State private var isHovered = false

    var body: some View {
        #if os(macOS)
        row.contextMenu { SongActions(song: song) }
        #else
        row
            .contextMenu {
                SongActions(song: song)
            } preview: {
                SongPreviewCard(song: song)
            }
            .swipeActions(edge: .leading) {
                // Saves without leaving the results, for queueing up an
                // album's tracks; the row's speed appearing says it landed.
                if pick != nil, SavedSong.find(song: song, in: modelContext) == nil {
                    Button("Save", systemImage: "bookmark") {
                        _ = SavedSong.findOrSave(song: song, in: modelContext)
                    }
                    .tint(.accentColor)
                }
            }
        #endif
    }

    @ViewBuilder
    private var row: some View {
        #if os(macOS)
        HStack(spacing: 8) {
            // Not on the whole row: an accessibility action there replaced its
            // buttons' own, so VoiceOver's press on Load only picked the row.
            label
                .contentShape(.rect)
                .onTapGesture(count: 2) { onSelect(song) }
                .simultaneousGesture(TapGesture().onEnded { picked?.pick(song) })
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { picked?.pick(song) }
            // The Mac search's page, where a row's buttons save a click
            // through its menu.
            if pick != nil, isHovered || picked?.song?.id == song.id {
                SongQuickActions(song: song)
            }
        }
        .pickerRowInsets()
        .background(.primary.opacity(picked?.song?.id == song.id ? 0.14 : isHovered ? 0.06 : 0), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .pickerRowWidth()
        #else
        HStack(spacing: 4) {
            Button {
                onSelect(song)
            } label: {
                label
            }
            .buttonStyle(.plain)
            .accessibilityActions { accessibilityActions }
            // Only where a tap practises: a sheet's rows pick for its Add.
            if pick != nil {
                RowMenuButton { SongActions(song: song) }
            }
        }
        #endif
    }

    #if os(iOS)
    @ViewBuilder
    private var accessibilityActions: some View {
        if let pick, SavedSong.find(song: song, in: modelContext) == nil {
            Button("Save & Practise") { pick.saveAndPractise(song) }
        }
        if let navigator {
            Button("Go to Album") { Task { await navigator.goToAlbum(of: song) } }
            Button("Go to Artist") { Task { await navigator.goToArtist(of: song) } }
        }
    }
    #endif
}
