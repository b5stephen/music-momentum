//
//  PractisePicking.swift
//  MusicMomentum
//

import MusicKit
import SwiftData
import SwiftUI

extension View {
    /// Makes a pick load the song, saving it first for Save & Practise, and
    /// then `onPractise` (which switches to Practice). Choosing never starts
    /// playback. Goes outside the picker's stack.
    func practisePicking(controller: PlaybackController, onPractise: @escaping () -> Void) -> some View {
        modifier(PractisePicking(controller: controller, onPractise: onPractise))
    }
}

private struct PractisePicking: ViewModifier {
    let controller: PlaybackController
    let onPractise: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PracticeList.sortOrder), SortDescriptor(\PracticeList.createdAt)])
    private var lists: [PracticeList]
    @State private var listPrompt: ListPrompt?
    @State private var savingToNewList: (@MainActor () -> SavedSong)?

    func body(content: Content) -> some View {
        content
            .environment(\.songPick, SongPick(
                practise: practise, saveAndPractise: saveAndPractise,
                lists: lists, newList: { save in savingToNewList = save; listPrompt = .create() }
            ))
            .listPrompts($listPrompt) { list, _ in
                if let save = savingToNewList { PracticeList.add([save()], to: list, in: modelContext) }
                savingToNewList = nil
            }
            .listToasts()
    }

    private func practise(_ song: Song) {
        Task { await controller.select(song: song) }
        onPractise()
    }

    private func saveAndPractise(_ song: Song) {
        SavedSong.add(song: song, in: modelContext)
        practise(song)
    }
}
