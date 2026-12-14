//
//  MacSearchPicking.swift
//  MusicMomentum
//

#if os(macOS)
import MusicKit
import SwiftData
import SwiftUI

extension View {
    /// Hands the Mac search's results what a pick does: load into the screen
    /// it was opened from, or save, or file in a list, asking for a new
    /// list's name here and saying where an Add to List landed.
    func macSearchPicking(_ search: MacSongSearch) -> some View {
        modifier(MacSearchPicking(search: search))
    }
}

private struct MacSearchPicking: ViewModifier {
    let search: MacSongSearch

    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PracticeList.sortOrder), SortDescriptor(\PracticeList.createdAt)])
    private var lists: [PracticeList]
    @State private var listPrompt: ListPrompt?
    @State private var savingToNewList: (@MainActor () -> SavedSong)?

    func body(content: Content) -> some View {
        content
            .environment(\.macSongSearch, search)
            .environment(\.songPick, SongPick(
                practise: { search.pick($0) },
                saveAndPractise: { song in
                    SavedSong.add(song: song, in: modelContext)
                    search.pick(song)
                },
                lists: lists,
                newList: { save in savingToNewList = save; listPrompt = .create() },
                verb: search.verb,
                save: { search.save($0) },
                listTarget: search.listTarget
            ))
            .listPrompts($listPrompt) { list, _ in
                if let save = savingToNewList { PracticeList.add([save()], to: list, in: modelContext) }
                savingToNewList = nil
            }
            .listToasts()
    }
}
#endif
