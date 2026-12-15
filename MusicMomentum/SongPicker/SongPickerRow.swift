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
    /// What the arrow keys move through, in order.
    private(set) var rows: [PickerRow] = []
    /// Counts the arrow keys' moves, which scroll to the pick; a click doesn't.
    private(set) var moves = 0

    var row: PickerRow? { rows.first { $0.key == key } }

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
    func setRows(_ new: [PickerRow]) {
        var seen = Set<AnyHashable>()
        rows = new.filter { seen.insert($0.key).inserted }
        // Saving a result moves it to the Saved section; the pick goes too.
        guard savedID == nil, let song, row == nil else { return }
        for case .saved(let saved) in rows.map(\.target) where saved.matches(song) {
            pick(saved: saved)
            return
        }
    }

    func move(by step: Int) {
        guard !rows.isEmpty else { return }
        let index = rows.firstIndex { $0.key == key }
        let next = index.map { min(max($0 + step, 0), rows.count - 1) } ?? 0
        switch rows[next].target {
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
            label
            // The Mac search's page, where a row's buttons save a click
            // through its menu.
            if pick != nil, isHovered || picked?.song?.id == song.id {
                SongQuickActions(song: song)
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 6)
        .background(.primary.opacity(picked?.song?.id == song.id ? 0.14 : isHovered ? 0.06 : 0), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) { onSelect(song) }
        .simultaneousGesture(TapGesture().onEnded { picked?.pick(song) })
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { picked?.pick(song) }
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
